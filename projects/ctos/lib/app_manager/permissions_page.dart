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

enum _PermissionAppCategory { thirdParty, system }

enum _PermissionBatchStatus { success, failed, skipped, unknown }

enum _PermissionDetailAction { grant, revoke, openApplication }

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
    required this.groupKey,
    required this.rows,
  }) : result = null,
       isGroupHeader = true;

  const _PermissionListEntry.permission({
    required this.row,
    required this.mode,
  }) : result = null,
       groupKey = '',
       rows = const [],
       isGroupHeader = false;

  const _PermissionListEntry.batchResult(this.result)
    : row = null,
      mode = null,
      groupKey = '',
      rows = const [],
      isGroupHeader = false;

  final AppPermissionRow? row;
  final _PermissionBrowseMode? mode;
  final String groupKey;
  final List<AppPermissionRow> rows;
  final _PermissionBatchResult? result;
  final bool isGroupHeader;

  int get count => rows.length;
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
        _deduplicatePermissionRows(rows)
          ..sort((a, b) => _compareText(a.permissionTitle, b.permissionTitle)),
      );

  final List<AppPermissionRow> rows;

  AppPermissionRow get app => rows.first;
}

class _PermissionApplicationGroup {
  _PermissionApplicationGroup(List<AppPermissionRow> rows)
    : rows = List.unmodifiable(
        _deduplicateApplicationRows(rows)
          ..sort((a, b) => _compareText(a.appTitle, b.appTitle)),
      );

  final List<AppPermissionRow> rows;

  AppPermissionRow get permission => rows.first;
}

int _compareText(String left, String right) =>
    left.toLowerCase().compareTo(right.toLowerCase());

List<AppPermissionRow> _deduplicatePermissionRows(
  Iterable<AppPermissionRow> rows,
) {
  final unique = <String, AppPermissionRow>{};
  for (final row in rows) {
    final previous = unique[row.permission];
    if (previous == null || _preferPermissionRow(row, previous)) {
      unique[row.permission] = row;
    }
  }
  return unique.values.toList();
}

List<AppPermissionRow> _deduplicateApplicationRows(
  Iterable<AppPermissionRow> rows,
) {
  final unique = <String, AppPermissionRow>{};
  for (final row in rows) {
    final key = '${row.userId}\u0000${row.package}';
    final previous = unique[key];
    if (previous == null || _preferPermissionRow(row, previous)) {
      unique[key] = row;
    }
  }
  return unique.values.toList();
}

bool _preferPermissionRow(AppPermissionRow candidate, AppPermissionRow current) {
  if (candidate.canChangeRuntimePermission !=
      current.canChangeRuntimePermission) {
    return candidate.canChangeRuntimePermission;
  }
  if ((candidate.granted != null) != (current.granted != null)) {
    return candidate.granted != null;
  }
  return false;
}

class _AppPermissionsPageState extends State<AppPermissionsPage>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  List<AppPermissionRow> _rows = const [];
  Map<String, AppPermissionRow> _selectedRows = {};
  List<_PermissionBatchResult> _batchResults = const [];
  Set<String> _expandedGroups = <String>{};
  Set<_PermissionAppCategory> _categories = {
    _PermissionAppCategory.thirdParty,
  };
  Set<_PermissionAppCategory> _previousCategories = {
    _PermissionAppCategory.thirdParty,
  };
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
  String? _error;
  String? _changeNotice;
  String? _batchStopReason;
  bool? _lastBatchGrant;
  int _loadGeneration = 0;

  bool get _busy => _changing || _batchBusy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initialPackage = widget.initialPackage?.trim() ?? '';
    _search.text = initialPackage;
    if (initialPackage.isNotEmpty) {
      _categories = {
        _PermissionAppCategory.thirdParty,
        _PermissionAppCategory.system,
      };
      _previousCategories = Set.of(_categories);
    }
    _load();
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
      if (_refreshOnResume && mounted && !_batchBusy) {
        _refreshOnResume = false;
        _load();
      }
      return;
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

  Future<void> _changePermission(
    AppPermissionRow row, {
    required bool grant,
  }) async {
    if (_loading || _busy || !row.canChangeRuntimePermission) return;
    final appIdentity = row.appTitle == row.package
        ? row.package
        : '${row.appTitle}（${row.package}）';
    final permissionIdentity = row.permissionTitle == row.permission
        ? row.permission
        : '${row.permissionTitle}（${row.permission}）';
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
            '目标：$appIdentity\n'
            '用户 ${row.userId} · UID ${row.uid}\n'
            '权限：$permissionIdentity\n'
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

  bool _matchesSelectedCategory(AppPermissionRow row) => _categories.contains(
    row.system ? _PermissionAppCategory.system : _PermissionAppCategory.thirdParty,
  );

  bool get _allCategoriesSelected =>
      _categories.contains(_PermissionAppCategory.thirdParty) &&
      _categories.contains(_PermissionAppCategory.system);

  void _selectAllCategories() {
    if (_allCategoriesSelected) {
      setState(() => _categories = Set.of(_previousCategories));
      return;
    }
    setState(() {
      _previousCategories = Set.of(_categories);
      _categories = {
        _PermissionAppCategory.thirdParty,
        _PermissionAppCategory.system,
      };
    });
  }

  void _toggleCategory(_PermissionAppCategory category) {
    final next = Set<_PermissionAppCategory>.of(_categories);
    if (!next.remove(category)) next.add(category);
    setState(() {
      _categories = next;
      if (next.length < 2) _previousCategories = Set.of(next);
    });
  }

  int _appCountFor(_PermissionAppCategory category) => _rows
      .where((row) =>
          (row.system
              ? _PermissionAppCategory.system
              : _PermissionAppCategory.thirdParty) ==
          category)
      .map((row) => '${row.userId}\u0000${row.package}')
      .toSet()
      .length;

  bool _matchesState(AppPermissionRow row) => switch (_stateFilter) {
    _PermissionStateFilter.all => true,
    _PermissionStateFilter.granted => row.granted == true,
    _PermissionStateFilter.notGranted => row.granted == false,
    _PermissionStateFilter.unknown => row.granted == null,
  };

  bool _matchesQuery(AppPermissionRow row, String query) => query.isEmpty ||
      [
        row.appTitle,
        row.package,
        row.permissionTitle,
        row.permission,
        row.kindLabel,
        '${row.uid}',
        '${row.userId}',
        '${row.versionCode}',
      ].any((value) => value.toLowerCase().contains(query));

  List<AppPermissionRow> get _visibleRows {
    final query = _search.text.trim().toLowerCase();
    return _rows.where((row) {
      return _matchesSelectedCategory(row) &&
          _matchesState(row) &&
          _matchesQuery(row, query);
    }).toList(growable: false);
  }

  int get _allCategoryMatchCount {
    final query = _search.text.trim().toLowerCase();
    return _rows
        .where((row) => _matchesState(row) && _matchesQuery(row, query))
        .length;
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
      final key = row.permission;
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
        onSelected: _busy ? null : (_) => setState(() => _stateFilter = value),
      );

  IconData _statusIcon(AppPermissionRow row) => switch (row.granted) {
    true => Icons.check_circle_outline,
    false => Icons.remove_circle_outline,
    null => Icons.help_outline,
  };

  Color _statusColor(AppPermissionRow row, ColorScheme colors) =>
      row.granted == true
          ? colors.primary
          : row.granted == null
          ? colors.tertiary
          : colors.onSurfaceVariant;

  Widget _selectionControl(AppPermissionRow row) => SizedBox(
    width: 48,
    height: 48,
    child: Checkbox(
      key: Key(_permissionSelectionKey(row)),
      value: _selectedRows.containsKey(_permissionIdentity(row)),
      onChanged: _busy ? null : (_) => _toggleSelected(row),
    ),
  );

  Future<void> _showPermissionDetail(AppPermissionRow row) async {
    final action = await showModalBottomSheet<_PermissionDetailAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final grant = row.granted == false;
        return FractionallySizedBox(
          heightFactor: 0.88,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        row.permissionTitle == row.permission
                            ? '权限详情'
                            : row.permissionTitle,
                        key: const Key('permission-detail-title'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      key: const Key('permission-detail-close'),
                      tooltip: '关闭详情',
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  row.appTitle,
                  key: const Key('permission-detail-application'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  row.grantLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    key: const PageStorageKey('permission-detail-scroll'),
                    children: [
                      if (row.permissionTitle != row.permission)
                        _detailValue('权限名称', row.permissionTitle),
                      _detailValue('权限标识', row.permission, monospace: true),
                      _detailValue('类型', row.kindLabel),
                      _detailValue('授权状态', row.grantLabel),
                      _detailValue('应用', row.appTitle),
                      _detailValue('包名', row.package, monospace: true),
                      _detailValue('用户 ID', '${row.userId}'),
                      _detailValue('UID', '${row.uid}'),
                      _detailValue('版本号', '${row.versionCode}'),
                      _detailValue(
                        '更新时间',
                        DateTime.fromMillisecondsSinceEpoch(
                          row.lastUpdateTime,
                        ).toLocal().toString(),
                      ),
                      _detailValue('应用类型', row.system ? '系统应用' : '第三方应用'),
                      if (row.effectiveStateNote case final note?)
                        _detailValue('状态说明', note),
                      if (row.readOnlyReason case final reason?)
                        _detailValue('只读原因', reason),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (widget.onOpenApplication != null)
                      OutlinedButton.icon(
                        key: Key('permission-detail-open-app-${row.package}'),
                        onPressed: () => Navigator.pop(
                          sheetContext,
                          _PermissionDetailAction.openApplication,
                        ),
                        icon: const Icon(Icons.open_in_new_outlined),
                        label: const Text('应用详情'),
                      ),
                    if (row.canChangeRuntimePermission)
                      FilledButton.icon(
                        key: Key(
                          'permission-change-${row.userId}-${row.package}-${row.permission}',
                        ),
                        onPressed: _loading || _busy
                            ? null
                            : () => Navigator.pop(
                                sheetContext,
                                grant
                                    ? _PermissionDetailAction.grant
                                    : _PermissionDetailAction.revoke,
                              ),
                        icon: Icon(
                          grant
                              ? Icons.lock_open_outlined
                              : Icons.lock_outline,
                        ),
                        label: Text(grant ? '授权权限' : '撤销权限'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    switch (action) {
      case _PermissionDetailAction.grant:
        await _changePermission(row, grant: true);
        break;
      case _PermissionDetailAction.revoke:
        await _changePermission(row, grant: false);
        break;
      case _PermissionDetailAction.openApplication:
        widget.onOpenApplication?.call(row.package);
        break;
      case null:
        break;
    }
  }

  Widget _detailValue(String label, String value, {bool monospace = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 3),
            SelectableText(
              value,
              style: monospace
                  ? Theme.of(context).textTheme.bodyMedium?.merge(
                      const TextStyle(fontFamily: 'monospace'),
                    )
                  : Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      );

  void _beginSelectionWith(AppPermissionRow row) {
    if (_busy) return;
    setState(() {
      _selecting = true;
      _selectedRows[_permissionIdentity(row)] = row;
    });
  }

  void _toggleExpanded(String groupKey) {
    setState(() {
      if (!_expandedGroups.remove(groupKey)) _expandedGroups.add(groupKey);
    });
  }

  Widget _permissionRow(AppPermissionRow row, ColorScheme colors) => Column(
    children: [
      ListTile(
        key: Key(
          'permission-by-app-${row.userId}-${row.package}-${row.permission}',
        ),
        contentPadding: const EdgeInsets.only(left: 28, right: 4),
        leading: _selecting
            ? _selectionControl(row)
            : Icon(
                _statusIcon(row),
                size: 20,
                color: _statusColor(row, colors),
              ),
        title: Text(
          row.permissionTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text('${row.kindLabel} · ${row.grantLabel}'),
        trailing: _selecting
            ? null
            : Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
        onTap: _selecting
            ? () => _toggleSelected(row)
            : () => _showPermissionDetail(row),
        onLongPress: _selecting
            ? () => _toggleSelected(row)
            : () => _beginSelectionWith(row),
      ),
      const Divider(height: 1, indent: 76),
    ],
  );

  Widget _applicationRow(AppPermissionRow row, ColorScheme colors) => Column(
    children: [
      ListTile(
        key: Key('permission-by-permission-${row.userId}-${row.package}'),
        contentPadding: const EdgeInsets.only(left: 28, right: 4),
        leading: _selecting
            ? _selectionControl(row)
            : Icon(Icons.android_outlined, color: colors.primary),
        title: Text(
          row.appTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text('用户 ${row.userId} · ${row.grantLabel}'),
        trailing: _selecting
            ? null
            : Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
        onTap: _selecting
            ? () => _toggleSelected(row)
            : () => _showPermissionDetail(row),
        onLongPress: _selecting
            ? () => _toggleSelected(row)
            : () => _beginSelectionWith(row),
      ),
      const Divider(height: 1, indent: 76),
    ],
  );

  Widget _groupHeader(_PermissionListEntry entry, ColorScheme colors) {
    final row = entry.row!;
    final isApplication = entry.mode == _PermissionBrowseMode.application;
    final granted = entry.rows.where((item) => item.granted == true).length;
    final notGranted = entry.rows.where((item) => item.granted == false).length;
    final unknown = entry.rows.where((item) => item.granted == null).length;
    final noun = isApplication ? '项权限' : '个应用';
    final status = '已授权 $granted · 未授权 $notGranted · 未知 $unknown';
    final appCategory = row.system ? '系统应用 · 只读' : '第三方应用';
    final subtitle = isApplication
        ? '$appCategory · ${entry.count} $noun\n$status'
        : '${row.kindLabel} · ${entry.count} $noun\n$status';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: Key(entry.groupKey),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _toggleExpanded(entry.groupKey),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  isApplication ? Icons.android_outlined : Icons.security_outlined,
                  color: colors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isApplication ? row.appTitle : row.permissionTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (isApplication && row.appTitle != row.package)
                        Text(
                          row.package,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (isApplication && widget.onOpenApplication != null)
                  IconButton(
                    key: Key(
                      'permission-app-detail-${row.userId}-${row.package}',
                    ),
                    tooltip: '打开应用详情',
                    onPressed: () => widget.onOpenApplication!(row.package),
                    icon: const Icon(Icons.open_in_new_outlined),
                  ),
                Icon(
                  _expandedGroups.contains(entry.groupKey)
                      ? Icons.expand_less
                      : Icons.expand_more,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<_PermissionListEntry> _listEntries(List<AppPermissionRow> rows) {
    final entries = <_PermissionListEntry>[
      for (final result in _batchResults)
        _PermissionListEntry.batchResult(result),
    ];
    if (rows.isEmpty) return entries;

    if (_mode == _PermissionBrowseMode.application) {
      for (final group in _applicationGroups) {
        final groupKey = 'permission-group-app-${group.app.userId}-${group.app.package}';
        entries.add(
          _PermissionListEntry.group(
            row: group.app,
            mode: _PermissionBrowseMode.application,
            groupKey: groupKey,
            rows: group.rows,
          ),
        );
        if (_expandedGroups.contains(groupKey)) {
          for (final row in group.rows) {
            entries.add(
              _PermissionListEntry.permission(
                row: row,
                mode: _PermissionBrowseMode.application,
              ),
            );
          }
        }
      }
    } else {
      for (final group in _permissionGroups) {
        final groupKey = 'permission-group-permission-${group.permission.permission}';
        entries.add(
          _PermissionListEntry.group(
            row: group.permission,
            mode: _PermissionBrowseMode.permission,
            groupKey: groupKey,
            rows: group.rows,
          ),
        );
        if (_expandedGroups.contains(groupKey)) {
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
    }
    return entries;
  }

  List<Widget> _headerWidgets(List<AppPermissionRow> rows) {
    final children = <Widget>[
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          _categoryChip(
            key: const Key('permission-app-filter-all'),
            label: '全部',
            count: _appCountFor(_PermissionAppCategory.thirdParty) +
                _appCountFor(_PermissionAppCategory.system),
            selected: _allCategoriesSelected,
            onSelected: _selectAllCategories,
          ),
          _categoryChip(
            key: const Key('permission-app-filter-third-party'),
            label: '第三方应用',
            count: _appCountFor(_PermissionAppCategory.thirdParty),
            selected: _categories.contains(_PermissionAppCategory.thirdParty),
            onSelected: () => _toggleCategory(_PermissionAppCategory.thirdParty),
          ),
          _categoryChip(
            key: const Key('permission-app-filter-system'),
            label: '系统预装应用',
            count: _appCountFor(_PermissionAppCategory.system),
            selected: _categories.contains(_PermissionAppCategory.system),
            onSelected: () => _toggleCategory(_PermissionAppCategory.system),
          ),
        ],
      ),
      const SizedBox(height: 8),
      TextField(
        key: const Key('app-permissions-search'),
        controller: _search,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: _searchHint,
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
      const SizedBox(height: 8),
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
      const SizedBox(height: 8),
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
      const SizedBox(height: 6),
      Text(
        '仅显示当前用户的包级权限状态；特殊访问的实际状态可能未知。',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 8),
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
          text: '请选择应用分类，或调整搜索和状态筛选。',
          icon: Icons.search_off,
        ),
      );
      if (_categories.isNotEmpty &&
          _search.text.trim().isNotEmpty &&
          _allCategoryMatchCount > 0) {
        children.add(
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('permission-search-all-apps'),
              onPressed: _selectAllCategories,
              icon: const Icon(Icons.search),
              label: Text('在全部应用中搜索（$_allCategoryMatchCount 项匹配）'),
            ),
          ),
        );
      }
    }
    if (rows.isNotEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '显示 ${_permissionRecordCount(rows)} 条权限记录',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }
    return children;
  }

  String get _searchHint {
    if (_categories.isEmpty) return '搜索应用名称、包名或权限';
    if (_allCategoriesSelected) return '搜索应用名称、包名或权限';
    final count = _appCountFor(
      _categories.contains(_PermissionAppCategory.thirdParty)
          ? _PermissionAppCategory.thirdParty
          : _PermissionAppCategory.system,
    );
    final scope = _categories.contains(_PermissionAppCategory.thirdParty)
        ? '第三方应用'
        : '系统预装应用';
    return '在 $count 个${scope}中搜索';
  }

  int _permissionRecordCount(Iterable<AppPermissionRow> rows) => rows
      .map((row) => '${row.userId}\u0000${row.package}\u0000${row.permission}')
      .toSet()
      .length;

  Widget _categoryChip({
    required Key key,
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return FilterChip(
      key: key,
      selected: selected,
      showCheckmark: false,
      onSelected: _busy ? null : (_) => onSelected(),
      backgroundColor: theme.chipTheme.backgroundColor,
      selectedColor: theme.chipTheme.backgroundColor,
      side: BorderSide(
        color: selected ? colors.primary : colors.outlineVariant,
        width: selected ? 2 : 1,
      ),
      label: Text('$label · $count'),
    );
  }

  Widget _selectionBar() {
    final theme = Theme.of(context);
    final hasSelection = _selectedRows.isNotEmpty;
    final targets = _selectedRows.values.toList(growable: false);
    return SafeArea(
      top: false,
      child: Material(
        color: theme.colorScheme.surfaceContainerLow,
        elevation: 6,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '已选 ${_selectedRows.length} 项权限',
                      key: const Key('permission-selection-count'),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  TextButton(
                    key: const Key('permission-selection-cancel'),
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _selecting = false;
                            _selectedRows.clear();
                          }),
                    child: const Text('取消'),
                  ),
                ],
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const Key('permission-batch-grant'),
                    onPressed: _loading || _busy || !hasSelection
                        ? null
                        : () => _reviewBatch(targets, grant: true),
                    icon: const Icon(Icons.lock_open_outlined),
                    label: const Text('批量授权'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('permission-batch-revoke'),
                    onPressed: _loading || _busy || !hasSelection
                        ? null
                        : () => _reviewBatch(targets, grant: false),
                    icon: const Icon(Icons.lock_outline),
                    label: const Text('批量撤销'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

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
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: ListTile(
        key: Key('permission-batch-result-${_permissionSelectionKey(result.row)}'),
        tileColor: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        title: Text(
          '${result.statusLabel} · ${result.row.appTitle} · ${result.row.permissionTitle}',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: statusColor,
          ),
        ),
        subtitle: Text(
          '${result.row.package} · 用户 ${result.row.userId} · UID ${result.row.uid}\n'
          '目标：${result.grant ? '授权' : '撤销'} · ${result.detail}',
        ),
        isThreeLine: true,
      ),
    );
  }

  Widget _listEntryWidget(_PermissionListEntry entry, ColorScheme colors) {
    if (entry.result case final result?) {
      return _batchResultCard(result, colors);
    }
    final row = entry.row!;
    if (entry.isGroupHeader) {
      return _groupHeader(entry, colors);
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
              key: const Key('permission-multiselect-toggle'),
              tooltip: _selecting ? '取消多选' : '多选',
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
            ),
            IconButton(
              key: const Key('app-permissions-refresh'),
              tooltip: '刷新权限列表',
              onPressed: _loading || _busy ? null : _load,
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
        bottomNavigationBar: _selecting ? _selectionBar() : null,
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
