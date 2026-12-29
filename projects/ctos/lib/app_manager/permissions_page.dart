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

class _AppPermissionsPageState extends State<AppPermissionsPage> {
  final _search = TextEditingController();
  List<AppPermissionRow> _rows = const [];
  _PermissionBrowseMode _mode = _PermissionBrowseMode.application;
  _PermissionStateFilter _stateFilter = _PermissionStateFilter.all;
  bool _loading = true;
  bool _changing = false;
  bool _changeNoticeError = false;
  String? _error;
  String? _changeNotice;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _search.text = widget.initialPackage?.trim() ?? '';
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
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
    if (_loading || _changing || !row.canChangeRuntimePermission) return;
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

  Widget _permissionRow(AppPermissionRow row, ColorScheme colors) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: Key(
            'permission-by-app-${row.userId}-${row.package}-${row.permission}',
          ),
          borderRadius: BorderRadius.circular(8),
          onTap: () => _showPermission(row.permission),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_statusIcon(row), size: 20, color: _statusColor(row, colors)),
              const SizedBox(width: 10),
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
                      Text(note, style: Theme.of(context).textTheme.bodySmall),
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
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 20, color: colors.onSurfaceVariant),
            ],
          ),
        ),
        if (row.canChangeRuntimePermission)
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
        onPressed: _loading || _changing
            ? null
            : () => _changePermission(row, grant: grant),
        icon: Icon(grant ? Icons.lock_open_outlined : Icons.lock_outline),
        label: Text(grant ? '授权' : '撤销'),
      ),
    );
  }

  Widget _applicationGroup(
    _ApplicationPermissionGroup group,
    ColorScheme colors,
  ) {
    final app = group.app;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.merge(
                                    const TextStyle(fontFamily: 'monospace'),
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${app.system ? '系统应用' : '用户应用'} · 用户 ${app.userId} · UID ${app.uid} · 版本 ${app.versionCode} · ${group.rows.length} 项权限',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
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
              const Divider(height: 20),
              for (var index = 0; index < group.rows.length; index++) ...[
                if (index > 0) const Divider(height: 1),
                _permissionRow(group.rows[index], colors),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _applicationRow(AppPermissionRow row, ColorScheme colors) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: Key('permission-by-permission-${row.userId}-${row.package}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => _showApplication(row.package),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.android_outlined, size: 20, color: colors.primary),
              const SizedBox(width: 10),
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
                      Text(note, style: Theme.of(context).textTheme.bodySmall),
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
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 20, color: colors.onSurfaceVariant),
            ],
          ),
        ),
        if (row.canChangeRuntimePermission)
          Padding(
            padding: const EdgeInsets.only(left: 30),
            child: _permissionChangeButton(row),
          ),
      ],
    ),
  );

  Widget _permissionGroup(
    _PermissionApplicationGroup group,
    ColorScheme colors,
  ) {
    final permission = group.permission;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                '${permission.kindLabel} · ${group.rows.length} 个应用',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Divider(height: 20),
              for (var index = 0; index < group.rows.length; index++) ...[
                if (index > 0) const Divider(height: 1),
                _applicationRow(group.rows[index], colors),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = _visibleRows;
    return PopScope<Object?>(
      canPop: !_changing,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('权限查看'),
          actions: [
            IconButton(
              key: const Key('app-permissions-refresh'),
              tooltip: '刷新权限列表',
              onPressed: _loading || _changing ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => ListView(
              key: const PageStorageKey('app-permissions-scroll'),
              padding: workbenchPadding(constraints.maxWidth),
              children: [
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
                  onSelectionChanged: (selected) {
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
                if (_changeNotice case final notice?) ...[
                  const SizedBox(height: 8),
                  WorkbenchNotice(
                    key: const Key('app-permissions-change-result'),
                    text: notice,
                    error: _changeNoticeError,
                    icon: _changeNoticeError
                        ? Icons.error_outline
                        : Icons.check_circle_outline,
                  ),
                ],
                const SizedBox(height: 12),
                if (_loading && _rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_loading && _rows.isNotEmpty)
                  const LinearProgressIndicator(),
                if (_error != null) ...[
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
                        onPressed: _loading ? null : _load,
                        icon: const Icon(Icons.refresh),
                        label: const Text('重试'),
                      ),
                    ],
                  ),
                ],
                if (!_loading && _error == null && _rows.isEmpty)
                  const WorkbenchNotice(
                    key: Key('app-permissions-empty'),
                    text: '当前用户没有可显示的权限信息。',
                    icon: Icons.security_outlined,
                  ),
                if (_rows.isNotEmpty && rows.isEmpty)
                  const WorkbenchNotice(
                    key: Key('app-permissions-no-match'),
                    text: '没有匹配的权限。',
                    icon: Icons.search_off,
                  ),
                if (rows.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '显示 ${rows.length} 条权限记录',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  if (_mode == _PermissionBrowseMode.application)
                    for (final group in _applicationGroups)
                      _applicationGroup(group, colors)
                  else
                    for (final group in _permissionGroups)
                      _permissionGroup(group, colors),
                ],
              ],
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
