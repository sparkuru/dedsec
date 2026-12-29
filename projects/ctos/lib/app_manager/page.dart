import 'package:flutter/material.dart';

import '../ui/ctos_theme.dart';
import '../workbench/controls.dart';
import 'api.dart';
import 'detail_page.dart';
import 'preview_page.dart';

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

  @override
  void initState() {
    super.initState();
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

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pick() async {
    if (_picking) return;
    setState(() => _picking = true);
    ApkPreview? preview;
    try {
      preview = await widget.api.pick();
    } catch (error) {
      if (mounted) _showMessage(appManagerError(error));
      return;
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    final next = preview;
    if (!mounted) {
      if (next != null) {
        try {
          await widget.api.discard(next.token);
        } catch (_) {}
      }
      return;
    }
    if (next == null) {
      _showMessage('已取消选择 APK。');
      return;
    }
    final chosen = next;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ApkPreviewPage(preview: chosen, api: widget.api),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openDetail(ManagedApp app) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AppDetailPage(
          package: app.package,
          api: widget.api,
        ),
      ),
    );
    if (mounted) _load();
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
            onPressed: _loading ? null : _load,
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
