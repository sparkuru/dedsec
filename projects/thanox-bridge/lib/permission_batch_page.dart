import 'dart:async';

import 'package:flutter/material.dart';

import 'permission_batch.dart';

/// Selects and applies verified operations for one frozen app identity.
class PermissionBatchPage extends StatefulWidget {
  const PermissionBatchPage({
    super.key,
    required this.initial,
    required this.targetLabel,
    required this.read,
    required this.write,
    required this.stateLabel,
    required this.errorLabel,
    required this.onResults,
  });

  final BatchSnapshot initial;
  final String targetLabel;
  final Future<BatchSnapshot> Function() read;
  final Future<BatchWriteResult> Function(int code, String mode) write;
  final String Function(String) stateLabel;
  final String Function(Object) errorLabel;
  final ValueChanged<List<BatchItemResult>> onResults;

  @override
  State<PermissionBatchPage> createState() => _PermissionBatchPageState();
}

class _PermissionBatchPageState extends State<PermissionBatchPage>
    with WidgetsBindingObserver {
  final Map<int, String> _selected = {};
  List<BatchItemResult> _results = const [];
  bool _running = false;
  bool _started = false;
  bool _interrupted = false;
  late bool _foreground;
  String? _unexpectedError;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _interrupted = true;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (!mounted) return;
    setState(() {
      _foreground = foreground;
      if (!foreground && _running) _interrupted = true;
    });
  }

  void _stop() {
    if (!_running || _interrupted) return;
    setState(() => _interrupted = true);
  }

  void _publish(List<BatchItemResult> results) {
    if (!mounted) return;
    final copy = List<BatchItemResult>.unmodifiable(results);
    setState(() => _results = copy);
    widget.onResults(copy);
  }

  void _apply() {
    if (_running || _started || !_foreground || _selected.isEmpty) return;
    final choices = List<BatchChoice>.unmodifiable([
      for (final operation in widget.initial.operations)
        if (_selected[operation.code] case final String mode)
          BatchChoice(code: operation.code, mode: mode),
    ]);
    setState(() {
      _running = true;
      _started = true;
      _interrupted = false;
      _unexpectedError = null;
    });
    final runner = PermissionBatchRunner(
      initial: widget.initial,
      read: widget.read,
      write: widget.write,
      canContinue: () => mounted && _foreground && !_interrupted,
      onProgress: _publish,
    );
    unawaited(_run(runner, choices));
  }

  Future<void> _run(
    PermissionBatchRunner runner,
    List<BatchChoice> choices,
  ) async {
    try {
      await runner.run(choices);
    } catch (error) {
      if (!mounted) return;
      final previous = {for (final result in _results) result.code: result};
      final recovered = <BatchItemResult>[
        for (final choice in choices)
          if (previous[choice.code] case final BatchItemResult result)
            if (result.outcome == BatchOutcome.inFlight)
              BatchItemResult(
                code: result.code,
                mode: result.mode,
                outcome: BatchOutcome.uncertain,
                submitted: result.submitted,
                observedState: result.observedState,
                reason: BatchReason.invalidResponse,
                error: error,
              )
            else if (result.outcome == BatchOutcome.pending)
              BatchItemResult(
                code: result.code,
                mode: result.mode,
                outcome: BatchOutcome.skipped,
                submitted: false,
                reason: BatchReason.invalidResponse,
                error: error,
              )
            else
              result
          else
            BatchItemResult(
              code: choice.code,
              mode: choice.mode,
              outcome: BatchOutcome.skipped,
              submitted: false,
              reason: BatchReason.invalidResponse,
              error: error,
            ),
      ];
      _publish(recovered);
      setState(() => _unexpectedError = widget.errorLabel(error));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.initial.target;
    final operations = widget.initial.operations
        .where((operation) => operation.allowedStates.isNotEmpty)
        .toList();
    final duplicateCodes =
        widget.initial.operations
            .map((operation) => operation.code)
            .toSet()
            .length !=
        widget.initial.operations.length;
    final available =
        widget.initial.serviceError == null &&
        target.identityToken != null &&
        target.identityToken!.trim().isNotEmpty &&
        !duplicateCodes;
    final selectable = available && !_running && !_started && _foreground;
    final completed = _results
        .where(
          (item) =>
              item.outcome != BatchOutcome.pending &&
              item.outcome != BatchOutcome.inFlight,
        )
        .length;

    return PopScope<Object?>(
      canPop: !_running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _running) _stop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('批量修改权限')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.targetLabel,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              SelectableText(
                '${target.packageName}\n用户 ${target.userId} · UID ${target.uid}',
              ),
              const SizedBox(height: 16),
              const Text('仅列出已验证可修改的 Thanox 操作；Android 授权状态仍需单独查看。'),
              const SizedBox(height: 8),
              const Text('修改会依次处理，已完成的修改不会自动回滚。'),
              const SizedBox(height: 8),
              const Text('最终核对仅覆盖所选操作；系统或 Thanox 可能同时影响其他权限。'),
              const SizedBox(height: 8),
              const Text('离开或切到后台会停止提交后续修改；已提交的请求仍可能开始或完成。'),
              if (!available) ...[
                const SizedBox(height: 16),
                const Text('无法确认应用身份或可用操作，请返回详情并刷新。'),
              ] else if (operations.isEmpty) ...[
                const SizedBox(height: 16),
                const Text('当前没有可批量修改的操作。'),
              ],
              if (available)
                for (final operation in operations)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          operation.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (operation.permission != null)
                          Text(operation.permission!),
                        Text('当前：${widget.stateLabel(operation.state)}'),
                        Semantics(
                          label: '为 ${operation.name} 选择状态',
                          child: DropdownButton<String>(
                            key: ValueKey('batch-choice-${operation.code}'),
                            value: _selected[operation.code] ?? '',
                            isExpanded: true,
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('不修改'),
                              ),
                              for (final mode
                                  in operation.allowedStates.toSet())
                                if (mode.isNotEmpty)
                                  DropdownMenuItem(
                                    value: mode,
                                    child: Text(widget.stateLabel(mode)),
                                  ),
                            ],
                            onChanged: selectable
                                ? (mode) => setState(() {
                                    if (mode == null || mode.isEmpty) {
                                      _selected.remove(operation.code);
                                    } else {
                                      _selected[operation.code] = mode;
                                    }
                                  })
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 24),
              if (!_started)
                FilledButton(
                  onPressed: selectable && _selected.isNotEmpty ? _apply : null,
                  child: Text('应用 ${_selected.length} 项修改'),
                ),
              if (_running) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text('正在处理 $completed / ${_results.length} 项'),
                ),
                if (_interrupted)
                  const Text('已停止提交后续修改；已提交的请求仍可能开始或完成。正在等待结果。'),
                OutlinedButton(
                  onPressed: _interrupted ? null : _stop,
                  child: const Text('停止后续修改'),
                ),
              ],
              if (_unexpectedError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _unexpectedError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (_results.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text('逐项结果', style: Theme.of(context).textTheme.titleLarge),
                const Text('读取结果只是当时的快照；未确认的操作请稍后刷新核对，已提交的请求可能继续。'),
                BatchResultsView(
                  initial: widget.initial,
                  results: _results,
                  stateLabel: widget.stateLabel,
                  errorLabel: widget.errorLabel,
                  running: _running,
                ),
              ],
              if (_started && !_running) ...[
                const SizedBox(height: 16),
                const Text('返回详情并刷新后，可再次选择修改。'),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('返回详情'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a batch's retained per-item results without implying atomicity.
class BatchResultsView extends StatelessWidget {
  const BatchResultsView({
    super.key,
    required this.initial,
    required this.results,
    required this.stateLabel,
    required this.errorLabel,
    required this.running,
  });

  final BatchSnapshot initial;
  final List<BatchItemResult> results;
  final String Function(String) stateLabel;
  final String Function(Object) errorLabel;
  final bool running;

  @override
  Widget build(BuildContext context) {
    final names = {for (final op in initial.operations) op.code: op.name};
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final result in results)
            Padding(
              key: ValueKey('batch-result-${result.code}'),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    names[result.code] ?? '操作 ${result.code}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(_outcomeLabel(result.outcome, running)),
                  Text(
                    '请求：${stateLabel(result.mode)}'
                    '${result.observedState == null ? '' : ' · 读取：${stateLabel(result.observedState!)}'}',
                  ),
                  if (result.reason != null) Text(_reasonLabel(result.reason!)),
                  if (result.error != null)
                    Text(
                      result.error is String
                          ? result.error! as String
                          : errorLabel(result.error!),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

String _outcomeLabel(BatchOutcome outcome, bool running) => switch (outcome) {
  BatchOutcome.pending => '未开始',
  BatchOutcome.inFlight => '已提交，结果待确认',
  BatchOutcome.provisional => running ? '已回读，等待最终核对' : '已回读，但最终状态未确认',
  BatchOutcome.confirmed => '已在最终读取中确认',
  BatchOutcome.unchanged => '无需更改，已核对',
  BatchOutcome.mismatch => '状态不一致',
  BatchOutcome.uncertain => '结果未确认',
  BatchOutcome.skipped => '未执行',
};

String _reasonLabel(BatchReason reason) => switch (reason) {
  BatchReason.interrupted => '已停止提交后续修改；已提交的请求仍可能开始或完成。',
  BatchReason.targetChanged => '应用身份已变化，请返回详情并刷新。',
  BatchReason.serviceUnavailable => 'Thanox 暂时不可用，请返回详情并刷新。',
  BatchReason.operationChanged => '操作或可用状态已变化，请返回详情并重新选择。',
  BatchReason.stateChanged => '读取的状态已变化，请核对当前状态。',
  BatchReason.readFailed => '无法读取状态，请返回详情刷新。',
  BatchReason.writeFailed => '操作结果未确认，请核对当前状态。',
  BatchReason.invalidResponse => '返回信息不一致，请核对当前状态。',
  BatchReason.finalReadFailed => '最终核对失败，请返回详情刷新。',
};
