import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MissingPluginException;

import 'api.dart';
import 'preview_page.dart';

enum ApkImportOutcome { previewOpened, cancelled, noPending, abandoned, busy }

/// Serializes imports and prevents pending previews from stacking. A picker
/// launched from the visible preview can replace that route without waiting
/// for the route it is replacing to close.
class ApkImportFlow {
  ApkImportFlow._();

  static final _instances = Expando<ApkImportFlow>('ApkImportFlow');

  static ApkImportFlow of(BuildContext context) {
    final navigator = Navigator.of(context);
    return _instances[navigator] ??= ApkImportFlow._();
  }

  Future<void> _tail = Future<void>.value();
  _PreviewLease? _visiblePreview;
  Object? _replaceImportToken;

  Future<ApkImportOutcome> pick(
    BuildContext context,
    AppManagerApi api, {
    bool replacePreview = false,
  }) {
    if (!replacePreview) {
      return _enqueue(context, api, pick: true);
    }
    if (_replaceImportToken != null) {
      return Future.value(ApkImportOutcome.busy);
    }
    final token = Object();
    _replaceImportToken = token;
    return _run(
      context,
      api,
      pick: true,
      replacePreview: true,
      onPreviewPresented: () {
        if (identical(_replaceImportToken, token)) _replaceImportToken = null;
      },
    ).whenComplete(() {
      if (identical(_replaceImportToken, token)) _replaceImportToken = null;
    });
  }

  Future<ApkImportOutcome> pending(
    BuildContext context,
    AppManagerApi api,
  ) =>
      _enqueue(context, api, pick: false);

  Future<ApkImportOutcome> _enqueue(
    BuildContext context,
    AppManagerApi api, {
    required bool pick,
  }) {
    final previous = _tail;
    final released = Completer<void>();
    _tail = released.future;
    void release() {
      if (!released.isCompleted) released.complete();
    }

    return () async {
      try {
        await previous;
        await _waitForVisiblePreview();
        return await _run(
          context,
          api,
          pick: pick,
          onPreviewPresented: release,
        );
      } finally {
        release();
      }
    }();
  }

  Future<void> _waitForVisiblePreview() async {
    while (true) {
      final lease = _visiblePreview;
      if (lease == null) return;
      await lease.closed.future;
    }
  }

  void _trackPreview(Future<void> routeFuture) {
    final lease = _PreviewLease();
    _visiblePreview = lease;
    void close() {
      if (!lease.closed.isCompleted) lease.closed.complete();
      if (identical(_visiblePreview, lease)) _visiblePreview = null;
    }

    unawaited(
      routeFuture.then<void>(
        (_) => close(),
        onError: (Object _, StackTrace __) => close(),
      ),
    );
  }

  Future<ApkImportOutcome> _run(
    BuildContext context,
    AppManagerApi api, {
    required bool pick,
    bool replacePreview = false,
    required VoidCallback onPreviewPresented,
  }) async {
    if (!context.mounted) return ApkImportOutcome.abandoned;
    final navigator = Navigator.of(context);
    final progress = ValueNotifier<_ApkProgressSnapshot?>(null);
    var finished = false;
    var cancelSentAfterDispose = false;
    var lastId = '';
    var lastBytes = 0;
    DateTime? lastSampleAt;
    double? smoothedRate;
    Timer? pollTimer;
    Completer<void>? pollWaiter;
    DialogRoute<void>? progressRoute;

    void finish() {
      finished = true;
      pollTimer?.cancel();
      pollTimer = null;
      final waiter = pollWaiter;
      pollWaiter = null;
      if (waiter != null && !waiter.isCompleted) waiter.complete();
    }

    void showProgressIfReady(bool delayElapsed) {
      if (!delayElapsed ||
          finished ||
          progress.value == null ||
          progressRoute != null ||
          !context.mounted ||
          !navigator.mounted) {
        return;
      }
      final route = DialogRoute<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ApkImportProgressDialog(
          api: api,
          progress: progress,
        ),
      );
      progressRoute = route;
      unawaited(
        navigator.push<void>(route).then<void>(
          (_) {},
          onError: (Object _, StackTrace __) {},
        ),
      );
    }

    var delayElapsed = false;
    final displayTimer = Timer(const Duration(milliseconds: 300), () {
      delayElapsed = true;
      showProgressIfReady(delayElapsed);
    });
    final request = Future<ApkPreview?>.sync(
      () => pick ? api.pick() : api.pending(),
    ).then<ApkPreview?>(
      (preview) {
        finish();
        return preview;
      },
      onError: (Object error, StackTrace stackTrace) {
        finish();
        Error.throwWithStackTrace(error, stackTrace);
      },
    );

    Future<void> poll() async {
      while (!finished) {
        try {
          final sample = await api.importProgress();
          if (finished) break;
          if (sample != null && sample.pick == pick) {
            final now = DateTime.now();
            if (sample.id != lastId) {
              lastId = sample.id;
              lastBytes = sample.bytes;
              lastSampleAt = now;
              smoothedRate = null;
            } else {
              final previousAt = lastSampleAt;
              final delta = sample.bytes - lastBytes;
              if (previousAt != null && delta > 0) {
                final seconds = now.difference(previousAt).inMicroseconds /
                    Duration.microsecondsPerSecond;
                if (seconds > 0) {
                  final currentRate = delta / seconds;
                  smoothedRate = smoothedRate == null
                      ? currentRate
                      : smoothedRate! * 0.65 + currentRate * 0.35;
                }
              }
              lastBytes = sample.bytes;
              lastSampleAt = now;
            }
            if (context.mounted) {
              progress.value = _ApkProgressSnapshot(sample, smoothedRate);
              showProgressIfReady(delayElapsed);
            } else if (!cancelSentAfterDispose) {
              cancelSentAfterDispose = true;
              try {
                await api.cancelImport(sample.id);
              } catch (_) {}
            }
          }
        } on MissingPluginException {
          break;
        } on FormatException {
          break;
        } catch (_) {
          // Progress is an optional display channel. Keep the import result
          // authoritative if an older host does not provide progress yet.
        }
        if (!finished) {
          final waiter = Completer<void>();
          pollWaiter = waiter;
          pollTimer = Timer(const Duration(milliseconds: 250), () {
            if (identical(pollWaiter, waiter)) {
              pollWaiter = null;
              pollTimer = null;
            }
            if (!waiter.isCompleted) waiter.complete();
          });
          await waiter.future;
        }
      }
    }

    final poller = poll();
    ApkPreview? preview;
    try {
      preview = await request;
    } finally {
      finish();
      displayTimer.cancel();
      await poller;
      final route = progressRoute;
      if (route != null && route.isActive && navigator.mounted) {
        navigator.removeRoute(route);
      }
      progress.dispose();
    }

    if (preview == null) {
      return pick ? ApkImportOutcome.cancelled : ApkImportOutcome.noPending;
    }
    if (!context.mounted || !navigator.mounted) {
      try {
        await api.discard(preview.token);
      } catch (_) {}
      return ApkImportOutcome.abandoned;
    }

    final route = MaterialPageRoute<void>(
      builder: (_) => ApkPreviewPage(preview: preview!, api: api),
    );
    final routeFuture = replacePreview
        ? navigator.pushReplacement<void, void>(route)
        : navigator.push<void>(route);
    _trackPreview(routeFuture);
    onPreviewPresented();
    await routeFuture;
    return ApkImportOutcome.previewOpened;
  }
}

class _ApkProgressSnapshot {
  const _ApkProgressSnapshot(this.progress, this.bytesPerSecond);

  final ApkImportProgress progress;
  final double? bytesPerSecond;
}

class _PreviewLease {
  final closed = Completer<void>();
}

class _ApkImportProgressDialog extends StatefulWidget {
  const _ApkImportProgressDialog({
    required this.api,
    required this.progress,
  });

  final AppManagerApi api;
  final ValueListenable<_ApkProgressSnapshot?> progress;

  @override
  State<_ApkImportProgressDialog> createState() =>
      _ApkImportProgressDialogState();
}

class _ApkImportProgressDialogState extends State<_ApkImportProgressDialog> {
  bool _sending = false;
  bool _cancelAccepted = false;
  bool _continueAccepted = false;
  String? _message;

  Future<void> _cancel(ApkImportProgress progress) async {
    if (_sending || _cancelAccepted) return;
    setState(() {
      _sending = true;
      _message = null;
    });
    try {
      final accepted = await widget.api.cancelImport(progress.id);
      if (!mounted) return;
      setState(() {
        _cancelAccepted = accepted;
        if (!accepted) _message = '请求已结束，正在接收最终结果。';
      });
    } catch (error) {
      if (mounted) setState(() => _message = appManagerError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _continue(ApkImportProgress progress) async {
    if (_sending || _continueAccepted) return;
    setState(() {
      _sending = true;
      _message = null;
    });
    try {
      final accepted = await widget.api.continueImport(progress.id);
      if (!mounted) return;
      setState(() {
        _continueAccepted = accepted;
        if (!accepted) _message = '空间检查尚未允许继续，可等待更新或取消导入。';
      });
    } catch (error) {
      if (mounted) setState(() => _message = appManagerError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<_ApkProgressSnapshot?>(
        valueListenable: widget.progress,
        builder: (context, snapshot, _) {
          final progress = snapshot?.progress;
          if (progress == null) {
            return const AlertDialog(
              key: Key('apk-import-progress'),
              title: Text('正在处理 APK'),
              content: LinearProgressIndicator(),
            );
          }
          final copying = progress.stage == ApkImportStage.copy;
          final confirming = progress.stage == ApkImportStage.confirm;
          final fraction = copying && progress.total > 0
              ? (progress.bytes / progress.total).clamp(0.0, 1.0).toDouble()
              : null;
          final title = switch (progress.stage) {
            ApkImportStage.copy => '正在导入 APK',
            ApkImportStage.check => '正在复核 APK',
            ApkImportStage.confirm => '确认继续导入',
          };
          final description = switch (progress.stage) {
            ApkImportStage.copy => progress.total < 0
                ? '已复制 ${_formatBytes(progress.bytes)} · 总大小未知'
                : '已复制 ${_formatBytes(progress.bytes)} / ${_formatBytes(progress.total)}',
            ApkImportStage.check => '正在复核安全快照与安装信息。',
            ApkImportStage.confirm =>
              '已复制 ${_formatBytes(progress.bytes)}。来源大小未知或与声明不符，复制量已达到本次可用空间的一半。继续后仍会保留系统预留空间。',
          };
          final rate = snapshot?.bytesPerSecond;
          final eta =
              rate != null && rate > 0 && progress.total > progress.bytes
              ? Duration(
                  seconds: ((progress.total - progress.bytes) / rate).ceil(),
                )
              : null;
          return PopScope<void>(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) unawaited(_cancel(progress));
            },
            child: AlertDialog(
              scrollable: true,
              key: const Key('apk-import-progress'),
              title: Text(title),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (progress.stage != ApkImportStage.confirm)
                    LinearProgressIndicator(value: fraction),
                  const SizedBox(height: 12),
                  Text(description),
                  if (copying && rate != null && rate > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${_formatBytes(rate.round())}/秒'
                      '${eta == null ? '' : ' · 预计 ${_formatDuration(eta)}'}',
                    ),
                  ],
                  if (_message != null) ...[
                    const SizedBox(height: 12),
                    Text(_message!),
                  ],
                  if (_cancelAccepted) ...[
                    const SizedBox(height: 12),
                    const Text('正在取消导入…'),
                  ],
                ],
              ),
              actions: [
                if (confirming && !_continueAccepted)
                  FilledButton(
                    key: const Key('apk-import-continue'),
                    onPressed: _sending ? null : () => _continue(progress),
                    child: const Text('继续导入'),
                  ),
                TextButton(
                  key: const Key('apk-import-cancel'),
                  onPressed: _sending || _cancelAccepted
                      ? null
                      : () => _cancel(progress),
                  child: Text(_cancelAccepted ? '正在取消…' : '取消导入'),
                ),
              ],
            ),
          );
        },
      );
}

String _formatBytes(num bytes) {
  const units = ['B', 'KiB', 'MiB', 'GiB', 'TiB'];
  var amount = bytes.toDouble();
  var unit = 0;
  while (amount >= 1024 && unit < units.length - 1) {
    amount /= 1024;
    unit++;
  }
  final digits = unit == 0 || amount >= 100 ? 0 : 1;
  return '${amount.toStringAsFixed(digits)} ${units[unit]}';
}

String _formatDuration(Duration duration) {
  final totalSeconds = duration.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  if (hours > 0) return '${hours}小时${minutes}分';
  if (minutes > 0) return '${minutes}分${seconds}秒';
  return '${seconds}秒';
}
