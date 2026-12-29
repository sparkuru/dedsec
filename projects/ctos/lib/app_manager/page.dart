import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/ctos_theme.dart';
import '../workbench/controls.dart';
import 'api.dart';
import 'detail_page.dart';
import 'import_flow.dart';
import 'permissions_page.dart';

class AppManagerPage extends StatefulWidget {
  const AppManagerPage({super.key, this.api = const AppManagerApi()});

  final AppManagerApi api;

  @override
  State<AppManagerPage> createState() => _AppManagerPageState();
}

enum _AppCategory { thirdParty, system }

class _AppManagerPageState extends State<AppManagerPage> {
  final _search = TextEditingController();
  List<ManagedApp> _apps = const [];
  Set<_AppCategory> _categories = {_AppCategory.thirdParty};
  Set<_AppCategory> _previousCategories = {_AppCategory.thirdParty};
  bool _loading = true;
  bool _picking = false;
  String? _error;
  int _loadGeneration = 0;
  ApkHandlerStatus? _handlerStatus;
  bool _handlerLoading = true;
  String? _handlerError;
  int _handlerGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _loadHandlerStatus();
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
    });
    try {
      final apps = await widget.api.list();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _apps = apps;
        _error = null;
      });
    } catch (error) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _error = appManagerError(error));
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadHandlerStatus() async {
    final generation = ++_handlerGeneration;
    setState(() {
      _handlerLoading = true;
      _handlerError = null;
    });
    try {
      final status = await widget.api.apkHandlerStatus();
      if (!mounted || generation != _handlerGeneration) return;
      setState(() {
        _handlerStatus = status;
        _handlerError = null;
      });
    } catch (error) {
      if (mounted && generation == _handlerGeneration) {
        setState(() => _handlerError = _apkHandlerError(error));
      }
    } finally {
      if (mounted && generation == _handlerGeneration) {
        setState(() => _handlerLoading = false);
      }
    }
  }

  void _refresh() {
    _load();
    _loadHandlerStatus();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pick() async {
    if (_picking) return;
    setState(() => _picking = true);
    ApkImportOutcome outcome;
    try {
      outcome = await ApkImportFlow.of(context).pick(context, widget.api);
    } catch (error) {
      if (mounted) _showMessage(appManagerError(error));
      return;
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    if (!mounted || outcome == ApkImportOutcome.abandoned) return;
    if (outcome == ApkImportOutcome.cancelled) {
      _showMessage('已取消选择 APK。');
      return;
    }
    if (mounted) _load();
  }

  Future<void> _openDetail(ManagedApp app) => _openDetailPackage(app.package);

  Future<void> _openDetailPackage(String package) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AppDetailPage(
          package: package,
          api: widget.api,
        ),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _openPermissions() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AppPermissionsPage(
          api: widget.api,
          onOpenApplication: (package) {
            _openDetailPackage(package);
          },
        ),
      ),
    );
  }

  Future<void> _openHandlerDetails() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ApkHandlerDetailSheet(
        api: widget.api,
        initialStatus: _handlerStatus,
        initialError: _handlerError,
      ),
    );
    if (mounted) _loadHandlerStatus();
  }

  String get _handlerSubtitle {
    final status = _handlerStatus;
    if (status == null) {
      if (_handlerLoading) return '正在检测 APK 打开方式…';
      return 'APK 打开方式状态暂不可用';
    }
    final state = switch (status.state) {
      ApkHandlerState.self => '当前由 ctOS 处理',
      ApkHandlerState.other =>
        '当前由 ${status.label?.trim().isNotEmpty == true ? status.label : '其他应用'} 处理',
      ApkHandlerState.chooser => '系统每次显示选择器',
      ApkHandlerState.unknown => '当前处理方式未知',
    };
    final candidate = switch (status.candidate) {
      true => 'ctOS 可选',
      false => 'ctOS 不在候选项中',
      null => '候选资格未知',
    };
    return '$state · $candidate';
  }

  bool get _allCategoriesSelected =>
      _categories.contains(_AppCategory.thirdParty) &&
      _categories.contains(_AppCategory.system);

  void _selectAllCategories() {
    if (_allCategoriesSelected) {
      setState(() {
        _categories = Set<_AppCategory>.of(_previousCategories);
      });
      return;
    }
    setState(() {
      _previousCategories = Set<_AppCategory>.of(_categories);
      _categories = {_AppCategory.thirdParty, _AppCategory.system};
    });
  }

  void _toggleCategory(_AppCategory category) {
    final next = Set<_AppCategory>.of(_categories);
    if (!next.remove(category)) next.add(category);
    setState(() {
      _categories = next;
      if (next.length < 2) {
        _previousCategories = Set<_AppCategory>.of(next);
      }
    });
  }

  bool _matchesCategory(ManagedApp app) {
    final category = app.system ? _AppCategory.system : _AppCategory.thirdParty;
    return _categories.contains(category);
  }

  bool _matchesQuery(ManagedApp app, String query) {
    if (query.isEmpty) return true;
    return app.label.toLowerCase().contains(query) ||
        app.package.toLowerCase().contains(query) ||
        app.version.toLowerCase().contains(query) ||
        app.source.toLowerCase().contains(query) ||
        '${app.uid}'.contains(query);
  }

  Widget _filterChip({
    required Key key,
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final background =
        theme.chipTheme.backgroundColor ?? colors.surfaceContainerLow;
    return FilterChip(
      key: key,
      selected: selected,
      onSelected: (_) => onSelected(),
      showCheckmark: false,
      backgroundColor: background,
      selectedColor: background,
      side: BorderSide(
        color: selected ? colors.primary : colors.outlineVariant,
        width: selected ? 2 : 1,
      ),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      padding: EdgeInsets.all(selected ? 3 : 4),
      label: Wrap(
        alignment: WrapAlignment.center,
        runAlignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Text(
            label,
            maxLines: 3,
            softWrap: true,
            textAlign: TextAlign.center,
          ),
          Text(
            '$count',
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall,
          ),
        ],
      ),
    );
  }

  Widget _appTile(ManagedApp app) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        key: Key('app-${app.package}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openDetail(app),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            app.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        if (app.system) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '系统',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    _PackageText(
                      app.package,
                      key: Key('app-package-${app.package}'),
                      style: theme.textTheme.bodySmall?.merge(
                        CtosTheme.numeric,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '版本 ${app.versionText} · UID ${app.uid}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final thirdPartyCount = _apps.where((app) => !app.system).length;
    final systemCount = _apps.length - thirdPartyCount;
    final showAll = _allCategoriesSelected;
    final visible = _apps
        .where(
          (app) => _matchesCategory(app) && _matchesQuery(app, query),
        )
        .toList(growable: false);
    final globalMatchCount =
        _categories.isNotEmpty && query.isNotEmpty && visible.isEmpty
        ? _apps.where((app) => _matchesQuery(app, query)).length
        : 0;
    final canSearchAll = globalMatchCount > 0;
    final narrowed = !showAll || query.isNotEmpty;
    final String searchHint;
    if (_categories.isEmpty) {
      searchHint = '搜索应用名称、包名或版本';
    } else {
      final String searchScopeLabel;
      final int searchScopeCount;
      if (showAll) {
        searchScopeLabel = '应用';
        searchScopeCount = _apps.length;
      } else if (_categories.contains(_AppCategory.thirdParty)) {
        searchScopeLabel = '第三方应用';
        searchScopeCount = thirdPartyCount;
      } else {
        searchScopeLabel = '系统预装应用';
        searchScopeCount = systemCount;
      }
      searchHint = '在 $searchScopeCount 个$searchScopeLabel中搜索';
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('应用管理'),
        actions: [
          IconButton(
            key: const Key('app-manager-refresh'),
            tooltip: '刷新应用列表',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            key: const PageStorageKey('app-manager-scroll'),
            padding: workbenchPadding(constraints.maxWidth),
            children: [
              TextField(
                key: const Key('app-search'),
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: searchHint,
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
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
              Wrap(
                spacing: 4,
                runSpacing: 8,
                children: [
                  _filterChip(
                    key: const Key('app-filter-all'),
                    label: '全部',
                    count: _apps.length,
                    selected: showAll,
                    onSelected: _selectAllCategories,
                  ),
                  _filterChip(
                    key: const Key('app-filter-third-party'),
                    label: '第三方应用',
                    count: thirdPartyCount,
                    selected: _categories.contains(_AppCategory.thirdParty),
                    onSelected: () =>
                        _toggleCategory(_AppCategory.thirdParty),
                  ),
                  _filterChip(
                    key: const Key('app-filter-system'),
                    label: '系统预装应用',
                    count: systemCount,
                    selected: _categories.contains(_AppCategory.system),
                    onSelected: () => _toggleCategory(_AppCategory.system),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              WorkbenchActions(
                compact: true,
                children: [
                  FilledButton.icon(
                    key: const Key('pick-apk'),
                    onPressed: _picking ? null : _pick,
                    icon: _picking
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.install_mobile_outlined),
                    label: Text(_picking ? '正在打开…' : '安装本地 APK'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: InkWell(
                  key: const Key('app-manager-permission-management-entry'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: _openPermissions,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.tune_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '权限管理',
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '查看权限并调整支持的运行时授权',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: InkWell(
                  key: const Key('apk-handler-entry'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: _openHandlerDetails,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.apps_outlined,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'APK 打开方式',
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _handlerSubtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_loading && _apps.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text('正在读取应用…', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              if (_loading && _apps.isNotEmpty) const LinearProgressIndicator(),
              if (_error != null) ...[
                const SizedBox(height: 8),
                WorkbenchNotice(
                  key: const Key('app-manager-error'),
                  text: _error!,
                  error: true,
                  icon: Icons.error_outline,
                ),
                const SizedBox(height: 8),
                WorkbenchActions(
                  compact: true,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('app-manager-retry'),
                      onPressed: _loading ? null : _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('重试'),
                    ),
                  ],
                ),
              ],
              if (_apps.isNotEmpty) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    narrowed
                        ? '显示 ${visible.length} / ${_apps.length} 个应用'
                        : '共 ${_apps.length} 个应用',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
              if (!_loading && _error == null && _apps.isEmpty)
                const WorkbenchNotice(
                  key: Key('app-empty'),
                  text: '未找到当前用户应用。',
                  icon: Icons.apps_outlined,
                ),
              if (_apps.isNotEmpty && visible.isEmpty) ...[
                WorkbenchNotice(
                  key: const Key('app-empty-filtered'),
                  text: _emptyFilteredText(query),
                  icon: query.isEmpty || _categories.isEmpty
                      ? Icons.filter_alt_off_outlined
                      : Icons.search_off,
                ),
                if (canSearchAll) ...[
                  const SizedBox(height: 8),
                  WorkbenchActions(
                    compact: true,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('app-search-all-categories'),
                        onPressed: _selectAllCategories,
                        icon: const Icon(Icons.search),
                        label: Text(
                          '在全部应用中搜索（$globalMatchCount 个匹配）',
                        ),
                      ),
                    ],
                  ),
                ],
              ],
              for (final app in visible)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _appTile(app),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _emptyFilteredText(String query) {
    if (_categories.isEmpty) return '请选择应用分类';
    if (query.isNotEmpty) return '没有匹配的应用。';
    final thirdParty = _categories.contains(_AppCategory.thirdParty);
    final system = _categories.contains(_AppCategory.system);
    if (thirdParty && !system) return '没有第三方应用。';
    if (!thirdParty && system) return '没有系统预装应用。';
    return '没有匹配的应用。';
  }
}

String _apkHandlerError(Object error) {
  if (error is MissingPluginException) return '此系统未提供 APK 打开方式检测。';
  if (error is FormatException) return '系统返回了无效的 APK 打开方式状态。';
  return appManagerError(error);
}

String _apkHandlerSettingsError(Object error) {
  if (error is MissingPluginException) return '此系统未提供应用设置入口。';
  if (error is FormatException) return '系统返回了无效的应用设置结果。';
  return appManagerError(error);
}

class _ApkHandlerDetailSheet extends StatefulWidget {
  const _ApkHandlerDetailSheet({
    required this.api,
    required this.initialStatus,
    required this.initialError,
  });

  final AppManagerApi api;
  final ApkHandlerStatus? initialStatus;
  final String? initialError;

  @override
  State<_ApkHandlerDetailSheet> createState() =>
      _ApkHandlerDetailSheetState();
}

class _ApkHandlerDetailSheetState extends State<_ApkHandlerDetailSheet>
    with WidgetsBindingObserver {
  late ApkHandlerStatus? _status = widget.initialStatus;
  late String? _statusError = widget.initialError;
  bool _loading = false;
  bool _openingSettings = false;
  bool _settingsOpened = false;
  bool _resumePending = false;
  String? _actionError;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_status == null && _statusError == null) _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_openingSettings) {
      _resumePending = true;
    } else if (_settingsOpened) {
      _settingsOpened = false;
      _refreshStatus();
    }
  }

  Future<void> _refreshStatus() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _statusError = null;
    });
    try {
      final status = await widget.api.apkHandlerStatus();
      if (!mounted || generation != _generation) return;
      setState(() {
        _status = status;
        _statusError = null;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _statusError = _apkHandlerError(error));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openSettings() async {
    if (_openingSettings) return;
    setState(() {
      _openingSettings = true;
      _resumePending = false;
      _actionError = null;
    });
    var opened = false;
    String? errorText;
    try {
      opened = await widget.api.openApkHandlerSettings();
    } catch (error) {
      errorText = _apkHandlerSettingsError(error);
    }
    if (!mounted) return;
    final refreshNow = opened && _resumePending;
    setState(() {
      _openingSettings = false;
      _settingsOpened = opened && !refreshNow;
      _actionError = errorText ?? (opened ? null : '无法打开系统应用设置。');
    });
    if (refreshNow) _refreshStatus();
  }

  String _resolvedHandler(ApkHandlerStatus status) => switch (status.state) {
    ApkHandlerState.self => 'ctOS',
    ApkHandlerState.other => status.label?.trim().isNotEmpty == true
        ? status.label!
        : '其他应用',
    ApkHandlerState.chooser => '系统选择器',
    ApkHandlerState.unknown => '无法确认',
  };

  String _candidateText(ApkHandlerStatus status) => switch (status.candidate) {
    true => 'ctOS 是此 APK 请求的候选应用。',
    false => 'ctOS 当前不是此 APK 请求的候选应用。',
    null => '系统未提供 ctOS 候选资格信息。',
  };

  String _installText(ApkHandlerStatus status) => switch (status.canInstall) {
    true => '已允许安装未知来源应用。',
    false => '未允许安装未知来源应用。',
    null => '系统未提供安装未知来源应用的授权状态。',
  };

  String _guidance(ApkHandlerStatus status) {
    if (status.candidate == false) {
      final retry = switch (status.state) {
        ApkHandlerState.self =>
          '清除 ctOS 的默认打开设置后，重新打开 APK 并再次选择。',
        ApkHandlerState.other =>
          '清除 ${_resolvedHandler(status)} 的默认打开设置后，重新打开 APK 并查看系统选择器。',
        ApkHandlerState.chooser => '系统目前会显示选择器。',
        ApkHandlerState.unknown =>
          '若已有默认处理应用，请清除它的默认设置后重新打开 APK。',
      };
      return '$retry 若选择器中仍没有 ctOS，当前 ROM 可能不提供此候选项。';
    }
    return switch (status.state) {
      ApkHandlerState.self =>
        '当前 APK 打开请求交给 ctOS 处理。要重新选择应用，请清除 ctOS 的默认打开设置后再打开 APK。',
      ApkHandlerState.other =>
        '如需更换默认应用，请在系统设置中清除 ${_resolvedHandler(status)} 的默认打开设置，再重新打开 APK 并选择 ctOS，选“始终”可设为默认。',
      ApkHandlerState.chooser =>
        '系统目前会显示选择器。选择 ctOS 后选“始终”可设为默认处理应用；如果没有该选项，ROM 可能有限制。',
      ApkHandlerState.unknown =>
        '系统无法确认当前处理应用。可尝试清除已有默认设置后重新打开 APK；部分 ROM 不提供该查询或选择入口。',
    };
  }

  Widget _value(String label, String value, {Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 3),
        Text(value, style: Theme.of(context).textTheme.bodyMedium),
      ],
    ),
  );

  Widget _statusContent() {
    final status = _status;
    if (status == null) {
      if (_loading) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: LinearProgressIndicator(),
        );
      }
      return WorkbenchNotice(
        key: const Key('apk-handler-unavailable'),
        text: _statusError ?? '无法读取 APK 打开方式状态。',
        error: true,
        icon: Icons.info_outline,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _value(
          '标准 APK 请求的当前处理方式',
          _resolvedHandler(status),
          key: const Key('apk-handler-result'),
        ),
        _value(
          'ctOS 候选资格',
          _candidateText(status),
          key: const Key('apk-handler-candidate'),
        ),
        _value(
          '安装未知来源应用授权',
          _installText(status),
          key: const Key('apk-handler-install'),
        ),
        WorkbenchNotice(
          key: const Key('apk-handler-guide'),
          text: _guidance(status),
          icon: Icons.lightbulb_outline,
        ),
        if (_statusError != null) ...[
          const SizedBox(height: 8),
          WorkbenchNotice(
            key: const Key('apk-handler-refresh-error'),
            text: _statusError!,
            error: true,
            icon: Icons.error_outline,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .88,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'APK 打开方式',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                '检测按系统标准 APK 打开请求执行，不会更改默认应用。',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              _statusContent(),
              if (_actionError != null) ...[
                const SizedBox(height: 8),
                WorkbenchNotice(
                  key: const Key('apk-handler-settings-error'),
                  text: _actionError!,
                  error: true,
                  icon: Icons.error_outline,
                ),
              ],
              const SizedBox(height: 12),
              WorkbenchActions(
                compact: true,
                children: [
                  OutlinedButton.icon(
                    key: const Key('apk-handler-refresh'),
                    onPressed: _loading ? null : _refreshStatus,
                    icon: _loading
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    label: Text(_loading ? '正在检测…' : '重新检测'),
                  ),
                  FilledButton.icon(
                    key: const Key('apk-handler-settings'),
                    onPressed: _openingSettings ? null : _openSettings,
                    icon: _openingSettings
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.settings_outlined),
                    label: Text(
                      _openingSettings ? '正在打开…' : '打开处理应用设置',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PackageText extends StatelessWidget {
  const _PackageText(this.package, {super.key, required this.style});

  final String package;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = style ?? Theme.of(context).textTheme.bodySmall;
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final fitted = _fitPackage(
          package,
          effectiveStyle,
          textDirection,
          textScaler,
          constraints.maxWidth,
        );
        return Text(
          fitted,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: effectiveStyle,
          semanticsLabel: package,
        );
      },
    );
  }

  static String _fitPackage(
    String package,
    TextStyle? style,
    TextDirection textDirection,
    TextScaler textScaler,
    double maxWidth,
  ) {
    bool fits(String value) {
      final painter = TextPainter(
        text: TextSpan(text: value, style: style),
        maxLines: 1,
        textDirection: textDirection,
        textScaler: textScaler,
      )..layout();
      final result = painter.width <= maxWidth;
      painter.dispose();
      return result;
    }

    if (package.isEmpty || (maxWidth.isFinite && fits(package))) return package;
    if (!maxWidth.isFinite || maxWidth <= 0) return package;

    var low = 2;
    var high = package.length - 1;
    var best = 0;
    while (low <= high) {
      final count = (low + high) ~/ 2;
      final head = count ~/ 2;
      final tail = count - head;
      final candidate =
          '${package.substring(0, head)}…'
          '${package.substring(package.length - tail)}';
      if (fits(candidate)) {
        best = count;
        low = count + 1;
      } else {
        high = count - 1;
      }
    }
    if (best == 0) return '…';
    final head = best ~/ 2;
    final tail = best - head;
    return '${package.substring(0, head)}…'
        '${package.substring(package.length - tail)}';
  }
}
