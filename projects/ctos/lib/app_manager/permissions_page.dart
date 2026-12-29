import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../workbench/controls.dart';
import 'api.dart';

class AppPermissionsPage extends StatefulWidget {
  const AppPermissionsPage({
    super.key,
    this.api = const AppManagerApi(),
    this.initialPackage,
    this.onOpenApplication,
  });

  final AppManagerApi api;
  final String? initialPackage;
  final ValueChanged<String>? onOpenApplication;

  @override
  State<AppPermissionsPage> createState() => _AppPermissionsPageState();
}

enum _PermissionBrowseMode { application, permission }

enum _PermissionStateFilter { all, granted, notGranted, unknown }

enum _PermissionBatchStatus { success, failed, skipped, unknown }

String _permissionIdentity(AppPermissionRow row) => [
  '${row.userId}',
  row.package,
  '${row.uid}',
  '${row.versionCode}',
  '${row.lastUpdateTime}',
  row.permission,
].join('\u0000');

String _permissionSelectionKey(AppPermissionRow row) =>
    'permission-select-${row.userId}-${row.package}-${row.uid}-${row.versionCode}-${row.lastUpdateTime}-${row.permission}';

class _PermissionListEntry {
  const _PermissionListEntry.group({
    required this.row,
    required this.mode,
    required this.count,
  }) : result = null,
       isGroupHeader = true;

  const _PermissionListEntry.permission({
    required this.row,
    required this.mode,
  }) : result = null,
       count = 0,
       isGroupHeader = false;

  const _PermissionListEntry.batchResult(this.result)
    : row = null,
      mode = null,
      count = 0,
      isGroupHeader = false;

  final AppPermissionRow? row;
  final _PermissionBrowseMode? mode;
  final int count;
  final _PermissionBatchResult? result;
  final bool isGroupHeader;
}

class _PermissionBatchPlan {
  const _PermissionBatchPlan({
    required this.snapshot,
    required this.row,
    required this.current,
    required this.skipReason,
  });

  final AppPermissionRow snapshot;
  final AppPermissionRow row;
  final AppPermissionRow? current;
  final String? skipReason;

  bool get canExecute => current != null && skipReason == null;
}

class _PermissionBatchResult {
  const _PermissionBatchResult({
    required this.row,
    required this.grant,
    required this.status,
    required this.detail,
  });

  final AppPermissionRow row;
  final bool grant;
  final _PermissionBatchStatus status;
  final String detail;

  String get statusLabel => switch (status) {
    _PermissionBatchStatus.success => '成功',
    _PermissionBatchStatus.failed => '失败',
    _PermissionBatchStatus.skipped => '跳过',
    _PermissionBatchStatus.unknown => '未知',
  };
}

class _ApplicationPermissionGroup {
  _ApplicationPermissionGroup(List<AppPermissionRow> rows)
    : rows = List.unmodifiable(
        rows..sort((a, b) => _compareText(a.permissionTitle, b.permissionTitle)),
      );

  final List<AppPermissionRow> rows;

  AppPermissionRow get app => rows.first;
}

class _PermissionApplicationGroup {
  _PermissionApplicationGroup(List<AppPermissionRow> rows)
    : rows = List.unmodifiable(
        rows..sort((a, b) => _compareText(a.appTitle, b.appTitle)),
      );

  final List<AppPermissionRow> rows;

  AppPermissionRow get permission => rows.first;
}

int _compareText(String left, String right) =>
    left.toLowerCase().compareTo(right.toLowerCase());

class _AppPermissionsPageState extends State<AppPermissionsPage>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  List<AppPermissionRow> _rows = const [];
  Map<String, AppPermissionRow> _selectedRows = {};
  List<_PermissionBatchResult> _batchResults = const [];
  _PermissionBrowseMode _mode = _PermissionBrowseMode.application;
  _PermissionStateFilter _stateFilter = _PermissionStateFilter.all;
  bool _loading = true;
  bool _changing = false;
  bool _selecting = false;
  bool _batchBusy = false;
  bool _batchExecuting = false;
  bool _routeExited = false;
  bool _appBackgrounded = false;
  bool _refreshOnResume = false;
  bool _changeNoticeError = false;
  ApkHandlerStatus? _installPermissionStatus;
  bool _installPermissionLoading = true;
  bool _installPermissionSettingsOpening = false;
  bool _installPermissionSettingsOpened = false;
  bool _installPermissionSettingsLeftApp = false;
  bool _installPermissionResumePending = false;
  String? _error;
  String? _installPermissionError;
  String? _installPermissionActionError;
  String? _changeNotice;
  String? _batchStopReason;
  bool? _lastBatchGrant;
  int _loadGeneration = 0;
  int _installPermissionGeneration = 0;
  int _installPermissionSettingsGeneration = 0;

  bool get _busy => _changing || _batchBusy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _search.text = widget.initialPackage?.trim() ?? '';
    _load();
    _loadInstallPermissionStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appBackgrounded = false;
      if (_installPermissionSettingsLeftApp) {
        _installPermissionSettingsLeftApp = false;
        if (_installPermissionSettingsOpening) {
          _installPermissionResumePending = true;
        } else if (_installPermissionSettingsOpened) {
          _installPermissionSettingsOpened = false;
          _loadInstallPermissionStatus();
        }
      }
      if (_refreshOnResume && mounted && !_batchBusy) {
        _refreshOnResume = false;
        _load();
      }
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (_installPermissionSettingsOpening ||
          _installPermissionSettingsOpened) {
        _installPermissionSettingsLeftApp = true;
      }
    }

    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _appBackgrounded = true;
      if (_batchBusy) {
        _batchStopReason = '应用已退到后台，后续项目未执行。';
      }
      if (_batchExecuting) {
        _refreshOnResume = true;
      }
    }
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
      _rows = const [];
    });
    try {
      final rows = await widget.api.permissionRows();
      if (!mounted || generation != _loadGeneration) return;
      setState(() => _rows = rows);
    } catch (error) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _error = _permissionRowsError(error));
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadInstallPermissionStatus() async {
    final generation = ++_installPermissionGeneration;
    setState(() {
      _installPermissionLoading = true;
      _installPermissionError = null;
    });
    try {
      final status = await widget.api.apkHandlerStatus();
      if (!mounted || generation != _installPermissionGeneration) return;
      setState(() {
        _installPermissionStatus = status;
        _installPermissionError = null;
      });
    } catch (error) {
      if (mounted && generation == _installPermissionGeneration) {
        setState(() {
          _installPermissionStatus = null;
          _installPermissionError = _installPermissionStatusError(error);
        });
      }
    } finally {
      if (mounted && generation == _installPermissionGeneration) {
        setState(() => _installPermissionLoading = false);
      }
    }
  }

  void _refresh() {
    _load();
    _loadInstallPermissionStatus();
  }

  Future<void> _openInstallPermissionSettings() async {
    if (_installPermissionSettingsOpening ||
        _installPermissionSettingsOpened ||
        _busy) {
      return;
    }
    final generation = ++_installPermissionSettingsGeneration;
    setState(() {
      _installPermissionSettingsOpening = true;
      _installPermissionSettingsOpened = false;
      _installPermissionSettingsLeftApp = false;
      _installPermissionResumePending = false;
      _installPermissionActionError = null;
    });

    var opened = false;
    String? errorText;
    try {
      opened = await widget.api.openInstallPermissionSettings();
    } catch (error) {
      errorText = _installPermissionSettingsError(error);
    }
    if (!mounted || generation != _installPermissionSettingsGeneration) return;

    final refreshNow = opened && _installPermissionResumePending;
    setState(() {
      _installPermissionSettingsOpening = false;
      _installPermissionSettingsOpened = opened && !refreshNow;
      _installPermissionSettingsLeftApp = false;
      _installPermissionResumePending = false;
      _installPermissionActionError = errorText ??
          (opened ? null : '无法打开系统安装授权设置。');
    });
    if (refreshNow) _loadInstallPermissionStatus();
  }

  Widget _installPermissionCard() {
    final status = _installPermissionStatus;
    final statusText = _installPermissionLoading && status == null
        ? '正在读取安装授权状态…'
        : status == null
        ? _installPermissionError ?? '无法读取安装授权状态。'
        : switch (status.canInstall) {
            true => '已允许 ctOS 安装未知来源应用。',
            false => '尚未允许 ctOS 安装未知来源应用。',
            null => '系统未提供安装授权状态。',
          };
    final theme = Theme.of(context);
    return Card(
      key: const Key('install-permission-status'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('安装未知来源应用', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(statusText, style: theme.textTheme.bodyMedium),
            if (_installPermissionActionError != null) ...[
              const SizedBox(height: 8),
              WorkbenchNotice(
                key: const Key('install-permission-settings-error'),
                text: _installPermissionActionError!,
                error: true,
                icon: Icons.error_outline,
              ),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('install-permission-settings'),
                onPressed: _installPermissionSettingsOpening ||
                        _installPermissionSettingsOpened ||
                        _busy
                    ? null
                    : _openInstallPermissionSettings,
                icon: _installPermissionSettingsOpening
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.settings_outlined),
                label: Text(
                  _installPermissionSettingsOpening
                      ? '正在打开…'
                      : _installPermissionSettingsOpened
                      ? '等待返回…'
                      : '打开系统授权设置',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _changePermission(
    AppPermissionRow row, {
    required bool grant,
  }) async {
    if (_loading || _busy || !row.canChangeRuntimePermission) return;
    setState(() {
      _changing = true;
      _changeNotice = null;
    });
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: Icon(
            grant ? Icons.security_outlined : Icons.warning_amber_outlined,
          ),
          title: Text(grant ? '授权此权限？' : '撤销此权限？'),
          content: Text(
            '目标：${row.appTitle}（${row.package}）\n'
            '用户 ${row.userId} · UID ${row.uid}\n'
            '权限：${row.permissionTitle}（${row.permission}）\n'
            '当前状态：${row.grantLabel}\n'
            '确认后将${grant ? '授权' : '撤销'}此运行时权限。'
            '${grant ? '' : '\n撤销可能导致应用进程结束或重启。'}',
          ),
          actions: [
            TextButton(
              key: const Key('permission-change-cancel'),
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('permission-change-confirm'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(grant ? '确认授权' : '确认撤销'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      late final String message;
      late final bool failed;
      try {
        final result = await widget.api.changePermission(row, grant: grant);
        failed = !result.ok || result.granted != grant;
        if (result.ok && result.granted == grant) {
          message = grant ? '权限已授权。' : '权限已撤销。';
        } else if (!result.ok) {
          final detail = result.message.trim();
          message = detail.isNotEmpty
              ? detail
              : result.code.trim().isNotEmpty
              ? '权限变更未完成（${result.code}），请以刷新后的状态为准。'
              : '权限变更未完成，请以刷新后的状态为准。';
        } else if (result.granted == null) {
          message = '操作结果已返回，但授权状态未能确认，请以刷新后的状态为准。';
        } else {
          message = '回读状态与请求不一致，请以刷新后的状态为准。';
        }
      } catch (error) {
        failed = true;
        message = '${appManagerError(error)} 请以刷新后的状态为准。';
      }

      if (!mounted) return;
      setState(() {
        _changeNotice = message;
        _changeNoticeError = failed;
      });
      await _load();
    } finally {
      if (mounted) setState(() => _changing = false);
    }
  }

  void _toggleSelected(AppPermissionRow row) {
    if (_busy) return;
    final identity = _permissionIdentity(row);
    setState(() {
      if (_selectedRows.containsKey(identity)) {
        _selectedRows.remove(identity);
      } else {
        _selectedRows[identity] = row;
      }
    });
  }

  List<_PermissionBatchPlan> _buildBatchPlans(
    Iterable<AppPermissionRow> snapshots, {
    required bool grant,
  }) {
    final currentRows = {
      for (final row in _rows) _permissionIdentity(row): row,
    };
    return [
      for (final snapshot in snapshots)
        _planPermissionChange(
          snapshot,
          currentRows[_permissionIdentity(snapshot)],
          grant: grant,
        ),
    ];
  }

  _PermissionBatchPlan _planPermissionChange(
    AppPermissionRow snapshot,
    AppPermissionRow? current, {
    required bool grant,
  }) {
    String? skipReason;
    if (current == null) {
      skipReason = _error == null
          ? '权限记录或包身份已变化，请刷新后重新选择。'
          : '无法读取最新权限状态，请刷新后再试。';
    } else if (!current.canChangeRuntimePermission) {
      skipReason = current.readOnlyReason ?? '该权限当前不可修改。';
    } else if (current.granted == grant) {
      skipReason = '当前状态已符合目标，无需变更。';
    }
    return _PermissionBatchPlan(
      snapshot: snapshot,
      row: current ?? snapshot,
      current: current,
      skipReason: skipReason,
    );
  }

  Future<void> _reviewBatch(
    Iterable<AppPermissionRow> snapshots, {
    required bool grant,
    bool retryOnly = false,
  }) async {
    final targets = snapshots.toList(growable: false);
    if (_loading || _busy || targets.isEmpty) return;
    final plans = _buildBatchPlans(targets, grant: grant);
    setState(() {
      _batchBusy = true;
      _changeNotice = null;
      _batchStopReason = null;
    });

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final viewportHeight = MediaQuery.sizeOf(dialogContext).height;
          final previewHeight = viewportHeight * 0.5 > 380
              ? 380.0
              : viewportHeight * 0.5;
          final executableCount = plans.where((plan) => plan.canExecute).length;
          final skippedCount = plans.length - executableCount;
          return AlertDialog(
            scrollable: true,
            icon: Icon(
              grant ? Icons.security_outlined : Icons.warning_amber_outlined,
            ),
            title: Text(grant ? '确认批量授权？' : '确认批量撤销？'),
            content: SizedBox(
              width: double.maxFinite,
              height: previewHeight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '共 ${plans.length} 项：$executableCount 项将执行，'
                    '$skippedCount 项跳过。每项按顺序单独复核。',
                  ),
                  if (!grant) ...[
                    const SizedBox(height: 8),
                    const Text('撤销可能导致应用进程结束或重启。'),
                  ],
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      key: const Key('permission-batch-preview-list'),
                      itemCount: plans.length,
                      itemBuilder: (context, index) {
                        final plan = plans[index];
                        return Padding(
                          key: Key(
                            'permission-batch-preview-${_permissionSelectionKey(plan.snapshot)}',
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${plan.row.appTitle} · ${plan.row.permissionTitle}',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${plan.row.package} · 用户 ${plan.row.userId} · UID ${plan.row.uid}\n'
                                '版本 ${plan.row.versionCode} · 更新时间 '
                                '${DateTime.fromMillisecondsSinceEpoch(plan.row.lastUpdateTime).toLocal()}',
                              ),
                              Text(
                                '${plan.row.permission}\n'
                                '当前：${plan.row.grantLabel} · 目标：${grant ? '授权' : '撤销'}',
                              ),
                              if (plan.skipReason case final reason?)
                                Text('跳过：$reason'),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actionsOverflowDirection: VerticalDirection.down,
            actionsOverflowButtonSpacing: 8,
            actions: [
              TextButton(
                key: const Key('permission-batch-cancel'),
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('返回修改'),
              ),
              FilledButton(
                key: const Key('permission-batch-confirm'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(grant ? '确认批量授权' : '确认批量撤销'),
              ),
            ],
          );
        },
      );
      if (confirmed != true || !mounted) return;

      setState(() {
        _batchExecuting = true;
      });
      final attempt = <_PermissionBatchResult>[];
      for (final plan in plans) {
        if (!mounted) return;
        final stopReason = _batchStopReasonForNextItem();
        if (stopReason != null) {
          attempt.add(
            _PermissionBatchResult(
              row: plan.row,
              grant: grant,
              status: _PermissionBatchStatus.skipped,
              detail: plan.skipReason ?? stopReason,
            ),
          );
          continue;
        }
        if (!plan.canExecute) {
          attempt.add(
            _PermissionBatchResult(
              row: plan.row,
              grant: grant,
              status: _PermissionBatchStatus.skipped,
              detail: plan.skipReason ?? '当前项目不可执行。',
            ),
          );
          continue;
        }

        try {
          final result = await widget.api.changePermission(
            plan.current!,
            grant: grant,
          );
          if (!mounted) return;
          final status = result.ok && result.granted == grant
              ? _PermissionBatchStatus.success
              : result.code == 'ROOT_TIMEOUT' || result.granted == null
              ? _PermissionBatchStatus.unknown
              : _PermissionBatchStatus.failed;
          final detail = status == _PermissionBatchStatus.success
              ? '权限已${grant ? '授权' : '撤销'}并回读确认。'
              : result.message.trim().isNotEmpty
              ? result.message.trim()
              : result.code.trim().isNotEmpty
              ? '操作结果：${result.code}'
              : '操作结果未能确认。';
          attempt.add(
            _PermissionBatchResult(
              row: plan.row,
              grant: grant,
              status: status,
              detail: detail,
            ),
          );
        } catch (error) {
          if (!mounted) return;
          attempt.add(
            _PermissionBatchResult(
              row: plan.row,
              grant: grant,
              status: _PermissionBatchStatus.unknown,
              detail: '${appManagerError(error)} 请刷新后核实。',
            ),
          );
        }
      }

      if (!mounted || _routeExited) return;
      setState(() {
        if (retryOnly) {
          _mergeBatchResults(attempt);
        } else {
          _batchResults = List.unmodifiable(attempt);
        }
        _lastBatchGrant = grant;
        _batchExecuting = false;
        _selectedRows = {
          for (final result in _batchResults)
            if (result.status == _PermissionBatchStatus.failed)
              _permissionIdentity(result.row): result.row,
        };
        _selecting = _selectedRows.isNotEmpty;
      });

      if (_appBackgrounded) {
        _refreshOnResume = true;
      } else {
        _refreshOnResume = false;
        await _load();
      }
    } finally {
      if (mounted && !_routeExited) {
        final refreshNow = _refreshOnResume && !_appBackgrounded;
        setState(() {
          _batchExecuting = false;
          _batchBusy = false;
        });
        if (refreshNow) {
          _refreshOnResume = false;
          await _load();
        }
      }
    }
  }

  String? _batchStopReasonForNextItem() {
    if (_routeExited || ModalRoute.of(context)?.isCurrent == false) {
      return '权限页面已退出，后续项目未执行。';
    }
    if (_batchStopReason != null) return _batchStopReason;
    if (_appBackgrounded) return '应用已退到后台，后续项目未执行。';
    return null;
  }

  void _mergeBatchResults(List<_PermissionBatchResult> attempt) {
    final merged = List<_PermissionBatchResult>.of(_batchResults);
    for (final result in attempt) {
      final identity = _permissionIdentity(result.row);
      final index = merged.indexWhere(
        (previous) => _permissionIdentity(previous.row) == identity,
      );
      if (index < 0) {
        merged.add(result);
      } else {
        merged[index] = result;
      }
    }
    _batchResults = List.unmodifiable(merged);
  }

  Future<void> _retryFailedBatchItems() async {
    final grant = _lastBatchGrant;
    final failed = _batchResults
        .where((result) => result.status == _PermissionBatchStatus.failed)
        .map((result) => result.row)
        .toList(growable: false);
    if (grant == null || failed.isEmpty) return;
    await _reviewBatch(failed, grant: grant, retryOnly: true);
  }

  List<AppPermissionRow> get _visibleRows {
    final query = _search.text.trim().toLowerCase();
    return _rows.where((row) {
      final matchesState = switch (_stateFilter) {
        _PermissionStateFilter.all => true,
        _PermissionStateFilter.granted => row.granted == true,
        _PermissionStateFilter.notGranted => row.granted == false,
        _PermissionStateFilter.unknown => row.granted == null,
      };
      if (!matchesState || query.isEmpty) return matchesState;
      return [
        row.appTitle,
        row.package,
        row.permissionTitle,
        row.permission,
        row.kindLabel,
        '${row.uid}',
        '${row.userId}',
        '${row.versionCode}',
      ].any((value) => value.toLowerCase().contains(query));
    }).toList(growable: false);
  }

  List<_ApplicationPermissionGroup> get _applicationGroups {
    final grouped = <String, List<AppPermissionRow>>{};
    for (final row in _visibleRows) {
      final key = '${row.userId}\u0000${row.package}';
      grouped.putIfAbsent(key, () => []).add(row);
    }
    final groups = grouped.values
        .map(_ApplicationPermissionGroup.new)
        .toList();
    groups.sort((left, right) {
      final title = _compareText(left.app.appTitle, right.app.appTitle);
      if (title != 0) return title;
      final package = _compareText(left.app.package, right.app.package);
      if (package != 0) return package;
      return left.app.userId.compareTo(right.app.userId);
    });
    return groups;
  }

  List<_PermissionApplicationGroup> get _permissionGroups {
    final grouped = <String, List<AppPermissionRow>>{};
    for (final row in _visibleRows) {
      final key = '${row.permission}\u0000${row.kind}';
      grouped.putIfAbsent(key, () => []).add(row);
    }
    final groups = grouped.values.map(_PermissionApplicationGroup.new).toList();
    groups.sort((left, right) {
      final title = _compareText(
        left.permission.permissionTitle,
        right.permission.permissionTitle,
      );
      if (title != 0) return title;
      return _compareText(
        left.permission.permission,
        right.permission.permission,
      );
    });
    return groups;
  }

  void _showPermission(String permission) {
    _search.value = TextEditingValue(
      text: permission,
      selection: TextSelection.collapsed(offset: permission.length),
    );
    setState(() => _mode = _PermissionBrowseMode.permission);
  }

  void _showApplication(String package) {
    _search.value = TextEditingValue(
      text: package,
      selection: TextSelection.collapsed(offset: package.length),
    );
    setState(() => _mode = _PermissionBrowseMode.application);
  }

  Widget _stateFilterChip({
    required Key key,
    required String label,
    required _PermissionStateFilter value,
  }) =>
      FilterChip(
        key: key,
        selected: _stateFilter == value,
        showCheckmark: false,
        label: Text(label),
        onSelected: (_) => setState(() => _stateFilter = value),
      );

  IconData _statusIcon(AppPermissionRow row) => switch (row.granted) {
    true => Icons.check_circle_outline,
    false => Icons.remove_circle_outline,
    null => Icons.help_outline,
  };

  Color _statusColor(AppPermissionRow row, ColorScheme colors) =>
      row.granted == true ? colors.primary : colors.onSurfaceVariant;

  Widget _selectionControl(AppPermissionRow row) => SizedBox(
    width: 48,
    height: 48,
    child: Checkbox(
      key: Key(_permissionSelectionKey(row)),
      value: _selectedRows.containsKey(_permissionIdentity(row)),
      onChanged: _busy ? null : (_) => _toggleSelected(row),
    ),
  );

  Widget _itemCard(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Card(
      margin: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    ),
  );

  Widget _permissionRow(AppPermissionRow row, ColorScheme colors) =>
      _itemCard(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: Key(
                'permission-by-app-${row.userId}-${row.package}-${row.permission}',
              ),
              borderRadius: BorderRadius.circular(8),
              onTap: _selecting ? null : () => _showPermission(row.permission),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_selecting)
                      _selectionControl(row)
                    else ...[
                      Icon(
                        _statusIcon(row),
                        size: 20,
                        color: _statusColor(row, colors),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(row.permissionTitle),
                          const SizedBox(height: 2),
                          SelectableText(
                            row.permission,
                            style: Theme.of(context).textTheme.bodySmall?.merge(
                              const TextStyle(fontFamily: 'monospace'),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${row.kindLabel} · ${row.grantLabel}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (row.effectiveStateNote case final note?) ...[
                            const SizedBox(height: 2),
                            Text(
                              note,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                          if (row.readOnlyReason case final reason?) ...[
                            const SizedBox(height: 2),
                            Text(
                              reason,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!_selecting) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (row.canChangeRuntimePermission && !_selecting)
              Padding(
                padding: const EdgeInsets.only(left: 30),
                child: _permissionChangeButton(row),
              ),
          ],
        ),
      );

  Widget _permissionChangeButton(AppPermissionRow row) {
    final grant = row.granted == false;
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: Key(
          'permission-change-${row.userId}-${row.package}-${row.permission}',
        ),
        onPressed: _loading || _busy
            ? null
            : () => _changePermission(row, grant: grant),
        icon: Icon(grant ? Icons.lock_open_outlined : Icons.lock_outline),
        label: Text(grant ? '授权' : '撤销'),
      ),
    );
  }

  Widget _applicationHeader(
    AppPermissionRow app,
    int permissionCount,
    ColorScheme colors,
  ) =>
      _itemCard(
        InkWell(
          key: Key('permission-app-detail-${app.userId}-${app.package}'),
          borderRadius: BorderRadius.circular(8),
          onTap: widget.onOpenApplication == null
              ? null
              : () => widget.onOpenApplication!(app.package),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.android_outlined, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.appTitle,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        app.package,
                        style: Theme.of(context).textTheme.bodySmall?.merge(
                          const TextStyle(fontFamily: 'monospace'),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${app.system ? '系统应用' : '用户应用'} · 用户 ${app.userId} · UID ${app.uid} · 版本 ${app.versionCode} · $permissionCount 项权限',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (widget.onOpenApplication != null)
                  Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        ),
      );

  Widget _applicationRow(AppPermissionRow row, ColorScheme colors) =>
      _itemCard(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: Key('permission-by-permission-${row.userId}-${row.package}'),
              borderRadius: BorderRadius.circular(8),
              onTap: _selecting ? null : () => _showApplication(row.package),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_selecting)
                      _selectionControl(row)
                    else ...[
                      Icon(Icons.android_outlined, size: 20, color: colors.primary),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(row.appTitle),
                          const SizedBox(height: 2),
                          SelectableText(
                            row.package,
                            style: Theme.of(context).textTheme.bodySmall?.merge(
                              const TextStyle(fontFamily: 'monospace'),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '用户 ${row.userId} · UID ${row.uid} · ${row.grantLabel}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (row.effectiveStateNote case final note?) ...[
                            const SizedBox(height: 2),
                            Text(
                              note,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                          if (row.readOnlyReason case final reason?) ...[
                            const SizedBox(height: 2),
                            Text(
                              reason,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!_selecting) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (row.canChangeRuntimePermission && !_selecting)
              Padding(
                padding: const EdgeInsets.only(left: 30),
                child: _permissionChangeButton(row),
              ),
          ],
        ),
      );

  Widget _permissionHeader(
    AppPermissionRow permission,
    int applicationCount,
  ) =>
      _itemCard(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              permission.permissionTitle,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 2),
            SelectableText(
              permission.permission,
              style: Theme.of(context).textTheme.bodySmall?.merge(
                const TextStyle(fontFamily: 'monospace'),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${permission.kindLabel} · $applicationCount 个应用',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );

  List<_PermissionListEntry> _listEntries(List<AppPermissionRow> rows) {
    final entries = <_PermissionListEntry>[
      for (final result in _batchResults)
        _PermissionListEntry.batchResult(result),
    ];
    if (rows.isEmpty) return entries;

    if (_mode == _PermissionBrowseMode.application) {
      for (final group in _applicationGroups) {
        entries.add(
          _PermissionListEntry.group(
            row: group.app,
            mode: _PermissionBrowseMode.application,
            count: group.rows.length,
          ),
        );
        for (final row in group.rows) {
          entries.add(
            _PermissionListEntry.permission(
              row: row,
              mode: _PermissionBrowseMode.application,
            ),
          );
        }
      }
    } else {
      for (final group in _permissionGroups) {
        entries.add(
          _PermissionListEntry.group(
            row: group.permission,
            mode: _PermissionBrowseMode.permission,
            count: group.rows.length,
          ),
        );
        for (final row in group.rows) {
          entries.add(
            _PermissionListEntry.permission(
              row: row,
              mode: _PermissionBrowseMode.permission,
            ),
          );
        }
      }
    }
    return entries;
  }

  List<Widget> _headerWidgets(List<AppPermissionRow> rows) {
    final children = <Widget>[
      _installPermissionCard(),
      const SizedBox(height: 12),
      TextField(
        key: const Key('app-permissions-search'),
        controller: _search,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: '搜索应用名称、包名或权限',
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  key: const Key('app-permissions-search-clear'),
                  tooltip: '清除搜索',
                  onPressed: () {
                    _search.clear();
                    setState(() {});
                  },
                  icon: const Icon(Icons.clear),
                ),
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      SegmentedButton<_PermissionBrowseMode>(
        segments: const [
          ButtonSegment(
            value: _PermissionBrowseMode.application,
            label: Text('按应用'),
          ),
          ButtonSegment(
            value: _PermissionBrowseMode.permission,
            label: Text('按权限'),
          ),
        ],
        selected: {_mode},
        showSelectedIcon: false,
        expandedInsets: EdgeInsets.zero,
        onSelectionChanged: _busy
            ? null
            : (selected) {
                if (selected.isEmpty) return;
                setState(() => _mode = selected.first);
              },
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          _stateFilterChip(
            key: const Key('permission-filter-all'),
            label: '全部',
            value: _PermissionStateFilter.all,
          ),
          _stateFilterChip(
            key: const Key('permission-filter-granted'),
            label: '已授权',
            value: _PermissionStateFilter.granted,
          ),
          _stateFilterChip(
            key: const Key('permission-filter-not-granted'),
            label: '未授权',
            value: _PermissionStateFilter.notGranted,
          ),
          _stateFilterChip(
            key: const Key('permission-filter-unknown'),
            label: '未知',
            value: _PermissionStateFilter.unknown,
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        '授权状态只反映包级授予情况；AppOps 与特殊访问的实际状态可能未知。',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
      _batchToolbar(),
    ];

    if (_batchResults.isNotEmpty) {
      final failedCount = _batchResults
          .where((result) => result.status == _PermissionBatchStatus.failed)
          .length;
      final uncertain = _batchResults.any(
        (result) => result.status == _PermissionBatchStatus.failed ||
            result.status == _PermissionBatchStatus.unknown,
      );
      children.addAll([
        const SizedBox(height: 8),
        WorkbenchNotice(
          key: const Key('app-permissions-batch-summary'),
          text: _batchSummaryText(),
          error: uncertain,
          icon: uncertain ? Icons.error_outline : Icons.check_circle_outline,
        ),
        if (failedCount > 0) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('permission-batch-retry-failed'),
              onPressed: _busy || _loading || _error != null
                  ? null
                  : _retryFailedBatchItems,
              icon: const Icon(Icons.refresh),
              label: const Text('预览并重试失败项'),
            ),
          ),
        ],
      ]);
    }

    if (_changeNotice case final notice?) {
      children.addAll([
        const SizedBox(height: 8),
        WorkbenchNotice(
          key: const Key('app-permissions-change-result'),
          text: notice,
          error: _changeNoticeError,
          icon: _changeNoticeError
              ? Icons.error_outline
              : Icons.check_circle_outline,
        ),
      ]);
    }

    children.add(const SizedBox(height: 12));
    if (_loading && _rows.isEmpty) {
      children.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (_loading && _rows.isNotEmpty) {
      children.add(const LinearProgressIndicator());
    }
    if (_error != null) {
      children.addAll([
        WorkbenchNotice(
          key: const Key('app-permissions-error'),
          text: _error!,
          error: true,
          icon: Icons.error_outline,
        ),
        const SizedBox(height: 8),
        WorkbenchActions(
          compact: true,
          children: [
            OutlinedButton.icon(
              key: const Key('app-permissions-retry'),
              onPressed: _loading || _busy ? null : _load,
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ),
      ]);
    }
    if (!_loading && _error == null && _rows.isEmpty) {
      children.add(
        const WorkbenchNotice(
          key: Key('app-permissions-empty'),
          text: '当前用户没有可显示的权限信息。',
          icon: Icons.security_outlined,
        ),
      );
    }
    if (_rows.isNotEmpty && rows.isEmpty) {
      children.add(
        const WorkbenchNotice(
          key: Key('app-permissions-no-match'),
          text: '没有匹配的权限。',
          icon: Icons.search_off,
        ),
      );
    }
    if (rows.isNotEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '显示 ${rows.length} 条权限记录',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }
    return children;
  }

  Widget _batchToolbar() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            key: const Key('permission-multiselect-toggle'),
            onPressed: _busy
                ? null
                : () => setState(() {
                    if (_selecting) {
                      _selecting = false;
                      _selectedRows.clear();
                    } else {
                      _selecting = true;
                    }
                  }),
            icon: Icon(
              _selecting ? Icons.close : Icons.checklist_outlined,
            ),
            label: Text(_selecting ? '取消多选' : '多选'),
          ),
          if (_selecting)
            OutlinedButton.icon(
              key: const Key('permission-batch-grant'),
              onPressed: _loading || _busy || _selectedRows.isEmpty
                  ? null
                  : () => _reviewBatch(
                      _selectedRows.values.toList(growable: false),
                      grant: true,
                    ),
              icon: const Icon(Icons.lock_open_outlined),
              label: const Text('批量授权'),
            ),
          if (_selecting)
            OutlinedButton.icon(
              key: const Key('permission-batch-revoke'),
              onPressed: _loading || _busy || _selectedRows.isEmpty
                  ? null
                  : () => _reviewBatch(
                      _selectedRows.values.toList(growable: false),
                      grant: false,
                    ),
              icon: const Icon(Icons.lock_outline),
              label: const Text('批量撤销'),
            ),
        ],
      ),
      if (_selecting) ...[
        const SizedBox(height: 4),
        Text(
          '已选 ${_selectedRows.length} 项权限记录。选择跨视图保留；执行前会重新核对身份和状态。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ],
  );

  String _batchSummaryText() {
    final counts = {
      for (final status in _PermissionBatchStatus.values)
        status: _batchResults.where((result) => result.status == status).length,
    };
    final action = _lastBatchGrant == true ? '授权' : '撤销';
    return '批量$action结果：成功 ${counts[_PermissionBatchStatus.success]} 项，'
        '失败 ${counts[_PermissionBatchStatus.failed]} 项，'
        '跳过 ${counts[_PermissionBatchStatus.skipped]} 项，'
        '未知 ${counts[_PermissionBatchStatus.unknown]} 项。';
  }

  Widget _batchResultCard(
    _PermissionBatchResult result,
    ColorScheme colors,
  ) {
    final statusColor = switch (result.status) {
      _PermissionBatchStatus.success => colors.primary,
      _PermissionBatchStatus.failed => colors.error,
      _PermissionBatchStatus.skipped => colors.onSurfaceVariant,
      _PermissionBatchStatus.unknown => colors.tertiary,
    };
    return _itemCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${result.statusLabel} · ${result.row.appTitle} · ${result.row.permissionTitle}',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: statusColor,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(result.row.package),
          Text(
            '${result.row.permission} · 用户 ${result.row.userId} · UID ${result.row.uid}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            '目标：${result.grant ? '授权' : '撤销'} · ${result.detail}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _listEntryWidget(_PermissionListEntry entry, ColorScheme colors) {
    if (entry.result case final result?) {
      return _batchResultCard(result, colors);
    }
    final row = entry.row!;
    if (entry.isGroupHeader) {
      return entry.mode == _PermissionBrowseMode.application
          ? _applicationHeader(row, entry.count, colors)
          : _permissionHeader(row, entry.count);
    }
    return entry.mode == _PermissionBrowseMode.application
        ? _permissionRow(row, colors)
        : _applicationRow(row, colors);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = _visibleRows;
    final header = _headerWidgets(rows);
    final entries = _listEntries(rows);
    return PopScope<Object?>(
      canPop: !_changing,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) return;
        _routeExited = true;
        _batchStopReason = '权限页面已退出，后续项目未执行。';
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('权限管理'),
          actions: [
            IconButton(
              key: const Key('app-permissions-refresh'),
              tooltip: '刷新权限和授权状态',
              onPressed: _loading || _busy || _installPermissionLoading
                  ? null
                  : _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => ListView.builder(
              key: const PageStorageKey('app-permissions-scroll'),
              padding: workbenchPadding(constraints.maxWidth),
              itemCount: header.length + entries.length,
              itemBuilder: (context, index) => index < header.length
                  ? header[index]
                  : _listEntryWidget(entries[index - header.length], colors),
            ),
          ),
        ),
      ),
    );
  }
}

String _permissionRowsError(Object error) {
  if (error is MissingPluginException) return '当前版本不支持读取权限列表。';
  if (error is FormatException) {
    final message = error.message.toString().trim();
    return message.isEmpty ? '权限数据无效，请重试。' : message;
  }
  return appManagerError(error);
}

String _installPermissionStatusError(Object error) {
  if (error is MissingPluginException) return '当前版本不支持读取安装授权状态。';
  if (error is FormatException) return '系统返回了无效的安装授权状态。';
  return appManagerError(error);
}

String _installPermissionSettingsError(Object error) {
  if (error is MissingPluginException) return '当前版本不支持打开安装授权设置。';
  if (error is FormatException) return '系统返回了无效的安装授权设置结果。';
  return appManagerError(error);
}
