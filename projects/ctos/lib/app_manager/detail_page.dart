import 'package:flutter/material.dart';

import '../ui/ctos_components.dart';
import '../ui/ctos_theme.dart';
import '../workbench/controls.dart';
import 'api.dart';
import 'permissions_page.dart';

class AppDetailPage extends StatefulWidget {
  const AppDetailPage({
    super.key,
    required this.package,
    this.api = const AppManagerApi(),
  });

  final String package;
  final AppManagerApi api;

  @override
  State<AppDetailPage> createState() => _AppDetailPageState();
}

class _AppDetailPageState extends State<AppDetailPage> {
  ManagedApp? _app;
  bool _loading = true;
  bool _busy = false;
  bool _uninstalled = false;
  String? _error;
  AppOperationResult? _result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final app = await widget.api.detail(widget.package);
      if (mounted) {
        setState(() {
          _app = app;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = appManagerError(error));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _uninstall() async {
    final app = _app;
    if (_busy || app == null || app.system || _uninstalled) return;
    final theme = Theme.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
        title: const Text('卸载应用？'),
        content: Text(
          '将卸载 ${app.title}（${app.package}）及其应用数据，此操作无法撤销。',
        ),
        actions: [
          TextButton(
            key: const Key('uninstall-cancel'),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('uninstall-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('卸载'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    AppOperationResult result;
    try {
      result = await widget.api.uninstall(app.package);
    } catch (error) {
      result = AppOperationResult.fromError(error);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
      if (result.ok) _uninstalled = true;
    });
  }

  Future<void> _openPermissions(String package) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AppPermissionsPage(
          api: widget.api,
          initialPackage: package,
        ),
      ),
    );
  }

  String _resultText(AppOperationResult result) {
    final message = result.message.trim();
    if (message.isNotEmpty) return message;
    if (result.ok) return '卸载完成。';
    if (isCancelledResult(result)) return '操作已取消。';
    return '操作未完成，请稍后重试。';
  }

  Widget _resultNotice(AppOperationResult result) {
    final cancelled = isCancelledResult(result);
    return WorkbenchNotice(
      key: const Key('app-detail-result'),
      text: _resultText(result),
      error: !result.ok && !cancelled,
      icon: result.ok
          ? Icons.check_circle_outline
          : cancelled
          ? Icons.cancel_outlined
          : Icons.error_outline,
    );
  }

  Widget _permissionsSection(ManagedApp app) {
    final declared = app.permissions.toSet();
    final granted = app.granted.toSet();
    final permissions = <String>[];
    final seen = <String>{};
    for (final permission in app.permissions) {
      if (seen.add(permission)) permissions.add(permission);
    }
    for (final permission in app.granted) {
      if (seen.add(permission)) permissions.add(permission);
    }
    final theme = Theme.of(context);
    final subtitle = permissions.isEmpty
        ? null
        : '已声明 ${declared.length} 项 · 已授权 ${granted.length} 项';
    return WorkbenchSection(
      title: '权限',
      icon: Icons.security_outlined,
      subtitle: subtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (permissions.isEmpty)
            const Text('无权限信息。')
          else
            for (final permission in permissions)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      granted.contains(permission)
                          ? Icons.check_circle_outline
                          : Icons.remove_circle_outline,
                      size: 18,
                      color: granted.contains(permission)
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (permissionDisplayName(permission) != permission)
                            Text(
                              permissionDisplayName(permission),
                              style: theme.textTheme.bodyMedium,
                            ),
                          SelectableText(
                            permission,
                            style: theme.textTheme.bodySmall?.merge(
                              const TextStyle(fontFamily: 'monospace'),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            granted.contains(permission) ? '已授权' : '未授权',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: granted.contains(permission)
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('app-detail-permissions-open'),
            onPressed: () => _openPermissions(app.package),
            icon: const Icon(Icons.manage_search_outlined),
            label: const Text('查看权限状态'),
          ),
        ],
      ),
    );
  }

  Widget _content(ManagedApp app, EdgeInsets padding) {
    final theme = Theme.of(context);
    return ListView(
      key: const PageStorageKey('app-detail-scroll'),
      padding: padding,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.android_outlined,
              size: 32,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(app.title, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 2),
                  SelectableText(
                    app.package,
                    style: theme.textTheme.bodySmall?.merge(CtosTheme.numeric),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        WorkbenchSection(
          title: '基本信息',
          icon: Icons.info_outline,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CtosDataField(label: '包名', value: app.package),
              CtosDataField(label: '版本', value: app.versionText),
              CtosDataField(label: 'UID', value: '${app.uid}'),
              CtosDataField(
                label: '来源',
                value: app.source.isEmpty ? '未知' : app.source,
              ),
              CtosDataField(
                label: '类型',
                value: app.system ? '系统应用' : '用户应用',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        WorkbenchSection(
          title: '签名证书',
          icon: Icons.verified_outlined,
          child: app.certs.isEmpty
              ? const Text('无签名证书信息。')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < app.certs.length; index++)
                      CtosDataField(
                        label: '证书 ${index + 1}',
                        value: app.certs[index],
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 16),
        _permissionsSection(app),
        if (_result != null) ...[
          const SizedBox(height: 16),
          _resultNotice(_result!),
        ],
        if (_busy) ...[
          const SizedBox(height: 16),
          const LinearProgressIndicator(),
        ],
        const SizedBox(height: 24),
        if (app.system)
          const WorkbenchNotice(
            text: '系统应用不可卸载。',
            icon: Icons.lock_outline,
          )
        else
          WorkbenchActions(
            compact: true,
            children: [
              OutlinedButton.icon(
                key: const Key('app-uninstall'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                onPressed: _busy || _uninstalled ? null : _uninstall,
                icon: const Icon(Icons.delete_outline),
                label: Text(
                  _busy
                      ? '正在卸载…'
                      : _uninstalled
                      ? '已卸载'
                      : '卸载应用',
                ),
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('应用详情')),
    body: SafeArea(
      child: _loading && _app == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, constraints) {
                final padding = workbenchPadding(constraints.maxWidth);
                if (_app != null && _error == null) {
                  return _content(_app!, padding);
                }
                return ListView(
                  padding: padding,
                  children: [
                    WorkbenchNotice(
                      key: const Key('app-detail-error'),
                      text: _error ?? '无法读取应用详情，请重试。',
                      error: true,
                      icon: Icons.error_outline,
                    ),
                    const SizedBox(height: 16),
                    WorkbenchActions(
                      compact: true,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('app-detail-retry'),
                          onPressed: _loading ? null : _load,
                          icon: const Icon(Icons.refresh),
                          label: const Text('重试'),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
    ),
  );
}
