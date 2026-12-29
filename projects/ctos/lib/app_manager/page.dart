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

class _AppManagerPageState extends State<AppManagerPage> {
  final _search = TextEditingController();
  List<ManagedApp> _apps = const [];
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

  Widget _appTile(ManagedApp app) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        key: Key('app-${app.package}'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primary.withValues(alpha: .12),
          foregroundColor: theme.colorScheme.primary,
          child: const Icon(Icons.android_outlined),
        ),
        title: Text(
          app.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            SelectableText(
              app.package,
              maxLines: 1,
              style: theme.textTheme.bodySmall?.merge(CtosTheme.numeric),
            ),
            const SizedBox(height: 2),
            Text(
              '版本 ${app.versionText} · UID ${app.uid}',
              style: theme.textTheme.bodySmall,
            ),
            if (app.source.isNotEmpty)
              Text(
                '来源 ${app.source}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (app.system)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('系统', style: theme.textTheme.labelSmall),
              ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right),
          ],
        ),
        onTap: () => _openDetail(app),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final visible = query.isEmpty
        ? _apps
        : _apps
              .where(
                (app) =>
                    app.label.toLowerCase().contains(query) ||
                    app.package.toLowerCase().contains(query) ||
                    app.version.toLowerCase().contains(query) ||
                    app.source.toLowerCase().contains(query) ||
                    '${app.uid}'.contains(query),
              )
              .toList(growable: false);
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
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: '搜索应用名称、包名或版本',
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
                        : const Icon(Icons.folder_open_outlined),
                    label: Text(_picking ? '正在打开…' : '选择 APK'),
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
                    query.isEmpty
                        ? '共 ${_apps.length} 个应用'
                        : '显示 ${visible.length} / ${_apps.length} 个应用',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
              if (!_loading && _error == null && _apps.isEmpty)
                const WorkbenchNotice(
                  text: '未找到当前用户应用。',
                  icon: Icons.apps_outlined,
                ),
              if (_apps.isNotEmpty && visible.isEmpty)
                const WorkbenchNotice(
                  text: '没有匹配的应用。',
                  icon: Icons.search_off,
                ),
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
}
