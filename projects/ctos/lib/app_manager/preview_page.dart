import 'dart:async';

import 'package:flutter/material.dart';

import '../ui/ctos_components.dart';
import '../ui/ctos_theme.dart';
import '../workbench/controls.dart';
import 'api.dart';

class ApkPreviewPage extends StatefulWidget {
  const ApkPreviewPage({
    super.key,
    required this.preview,
    this.api = const AppManagerApi(),
  });

  final ApkPreview preview;
  final AppManagerApi api;

  @override
  State<ApkPreviewPage> createState() => _ApkPreviewPageState();
}

class _ApkPreviewPageState extends State<ApkPreviewPage> {
  bool _busy = false;
  bool _tokenRejected = false;
  AppOperationResult? _result;

  @override
  void dispose() {
    unawaited(
      widget.api.discard(widget.preview.token).catchError((Object _) {}),
    );
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _install(bool root) async {
    if (_busy || _tokenRejected) return;
    if (root) {
      final confirmed = await _confirmRootInstall();
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _result = null;
    });
    AppOperationResult result;
    try {
      result = await widget.api.install(widget.preview.token, root: root);
    } catch (error) {
      result = AppOperationResult.fromError(error);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
      if (!result.ok &&
          (isTokenRejectedCode(result.code) ||
              result.message.contains('预览已过期') ||
              result.message.contains('重新选择 APK'))) {
        _tokenRejected = true;
      }
    });
  }

  Future<bool> _confirmRootInstall() async {
    final app = widget.preview.app;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.admin_panel_settings_outlined),
        title: const Text('使用 Root 安装？'),
        content: Text(
          '将使用已授权 Root 安装 ${app.title}（${app.package}），绕过系统安装确认。仅提交当前预览的 APK。',
        ),
        actions: [
          TextButton(
            key: const Key('root-install-cancel'),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('root-install-confirm'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Root 安装'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _pickAnother() async {
    if (_busy) return;
    ApkPreview? next;
    try {
      next = await widget.api.pick();
    } catch (error) {
      if (mounted) _showMessage(appManagerError(error));
      return;
    }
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
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ApkPreviewPage(preview: chosen, api: widget.api),
      ),
    );
  }

  Widget _permissionRow(String mark, String permission, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 16,
          child: Text(
            mark,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: SelectableText(
            permission,
            style: Theme.of(context).textTheme.bodySmall?.merge(
              const TextStyle(fontFamily: 'monospace'),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _permissionSection(ApkPreview preview) {
    final diff = comparePermissions(preview.installed, preview.app);
    final theme = Theme.of(context);
    return WorkbenchSection(
      title: '权限变化',
      icon: Icons.security_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (diff.isNew)
            Text(
              diff.declared.isEmpty
                  ? '新安装未声明权限。'
                  : '新安装将声明 ${diff.declared.length} 项权限。',
            )
          else if (diff.unchanged)
            const Text('权限声明无变化。')
          else
            Text('新增 ${diff.added.length} 项，移除 ${diff.removed.length} 项。'),
          if (diff.added.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('新增权限', style: theme.textTheme.labelLarge),
            for (final permission in diff.added)
              _permissionRow('+', permission, theme.colorScheme.primary),
          ],
          if (diff.removed.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('移除权限', style: theme.textTheme.labelLarge),
            for (final permission in diff.removed)
              _permissionRow('-', permission, theme.colorScheme.error),
          ],
          if (diff.isNew && diff.declared.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('声明权限', style: theme.textTheme.labelLarge),
            for (final permission in diff.declared)
              _permissionRow('·', permission, theme.colorScheme.onSurfaceVariant),
          ],
        ],
      ),
    );
  }

  String _resultText(AppOperationResult result) {
    final message = result.message.trim();
    if (message.isNotEmpty) return message;
    if (result.ok) return '安装完成。';
    if (isCancelledResult(result)) return '操作已取消。';
    return '操作未完成，请稍后重试。';
  }

  Widget _resultNotice(AppOperationResult result) {
    final cancelled = isCancelledResult(result);
    return WorkbenchNotice(
      key: const Key('apk-operation-result'),
      text: _resultText(result),
      error: !result.ok && !cancelled,
      icon: result.ok
          ? Icons.check_circle_outline
          : cancelled
          ? Icons.cancel_outlined
          : Icons.error_outline,
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final app = preview.app;
    final installed = preview.installed;
    final version = compareVersions(installed, app);
    final theme = Theme.of(context);
    final versionText = version.previousText == null
        ? '${version.label} · ${version.nextText}'
        : '${version.label} · ${version.previousText} → ${version.nextText}';
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('APK 预览')),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => ListView(
              key: const PageStorageKey('apk-preview-scroll'),
              padding: workbenchPadding(constraints.maxWidth),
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
                          Text(
                            app.title,
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          SelectableText(
                            app.package,
                            style: theme.textTheme.bodySmall?.merge(
                              CtosTheme.numeric,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                WorkbenchSection(
                  title: '安装检查',
                  icon: Icons.fact_check_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CtosDataField(label: '版本变化', value: versionText),
                      CtosDataField(
                        label: '签名',
                        value: preview.signature.isEmpty
                            ? '未提供'
                            : preview.signature,
                      ),
                      CtosDataField(
                        label: '兼容性',
                        value: preview.compatibility.isEmpty
                            ? '未提供'
                            : preview.compatibility,
                      ),
                      CtosDataField(label: '最低 SDK', value: '${preview.minSdk}'),
                      CtosDataField(
                        label: 'ABI',
                        value: preview.abis.isEmpty
                            ? '未提供'
                            : preview.abis.join(', '),
                      ),
                      CtosDataField(
                        label: '大小',
                        value: formatAppSize(preview.size),
                      ),
                    ],
                  ),
                ),
                if (installed != null) ...[
                  const SizedBox(height: 16),
                  WorkbenchSection(
                    title: '当前已安装',
                    icon: Icons.inventory_2_outlined,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CtosDataField(
                          label: '版本',
                          value: installed.versionText,
                        ),
                        CtosDataField(label: 'UID', value: '${installed.uid}'),
                        CtosDataField(
                          label: '来源',
                          value: installed.source.isEmpty
                              ? '未知'
                              : installed.source,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                _permissionSection(preview),
                if (_result != null) ...[
                  const SizedBox(height: 16),
                  _resultNotice(_result!),
                ],
                if (_busy) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
                const SizedBox(height: 24),
                if (_result?.ok == true)
                  WorkbenchActions(
                    compact: true,
                    children: [
                      FilledButton.icon(
                        key: const Key('apk-finish'),
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.check),
                        label: const Text('完成'),
                      ),
                    ],
                  )
                else
                  WorkbenchActions(
                    compact: true,
                    children: [
                      FilledButton.icon(
                        key: const Key('apk-install-system'),
                        onPressed: _busy || _tokenRejected
                            ? null
                            : () => _install(false),
                        icon: const Icon(Icons.install_mobile_outlined),
                        label: Text(_busy ? '正在安装…' : '系统安装'),
                      ),
                      if (preview.rootAvailable)
                        OutlinedButton.icon(
                          key: const Key('apk-install-root'),
                          onPressed: _busy || _tokenRejected
                              ? null
                              : () => _install(true),
                          icon: const Icon(Icons.admin_panel_settings_outlined),
                          label: const Text('Root 安装'),
                        )
                      else
                        Text(
                          '未检测到已授权的 Root，仅可使用系统安装。',
                          style: theme.textTheme.bodySmall,
                        ),
                      OutlinedButton.icon(
                        key: const Key('apk-pick-another'),
                        onPressed: _busy ? null : _pickAnother,
                        icon: const Icon(Icons.folder_open_outlined),
                        label: const Text('重新选择 APK'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
