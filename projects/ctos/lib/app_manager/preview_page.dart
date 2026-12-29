import 'dart:async';

import 'package:flutter/material.dart';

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
    if (_busy || _tokenRejected || _isBlocked(widget.preview)) return;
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

  static bool _isBlocked(ApkPreview preview) =>
      preview.signatureValid == false ||
      preview.signatureCompatible == false ||
      preview.compatible == false;

  static bool _checksComplete(ApkPreview preview) =>
      preview.signatureValid != null &&
      preview.signatureCompatible != null &&
      preview.compatible != null;

  static _CheckState _signatureState(ApkPreview preview) {
    if (preview.signatureValid == false ||
        preview.signatureCompatible == false) {
      return _CheckState.fail;
    }
    if (preview.signatureValid == true && preview.signatureCompatible == true) {
      return _CheckState.pass;
    }
    return _CheckState.unknown;
  }

  static _CheckState _compatibilityState(ApkPreview preview) =>
      switch (preview.compatible) {
        true => _CheckState.pass,
        false => _CheckState.fail,
        null => _CheckState.unknown,
      };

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
          child: Text(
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

  Widget _verdictCard({
    required ApkPreview preview,
    required AppVersionDiff version,
    required AppPermissionDiff permissions,
  }) {
    final theme = Theme.of(context);
    final palette = CtosColors.of(context);
    final installed = preview.installed;
    final blocked = _isBlocked(preview);
    final checksComplete = _checksComplete(preview);
    final signatureInvalid = preview.signatureValid == false;
    final signatureMismatch = preview.signatureCompatible == false;
    final incompatible = preview.compatible == false;
    final signatureBlocked = signatureInvalid || signatureMismatch;

    final String title;
    final String? detail;
    final IconData icon;
    final Color color;

    if (blocked) {
      color = theme.colorScheme.error;
      if (signatureBlocked && incompatible) {
        title = '无法安装';
        detail = '请更换匹配签名且适配设备的 APK。';
        icon = Icons.block;
      } else if (incompatible) {
        title = '与当前系统不兼容';
        detail = '请选择适配当前设备的 APK。';
        icon = Icons.phonelink_erase_outlined;
      } else if (signatureInvalid) {
        title = '签名无效，无法安装';
        detail = '请重新签名或选择有效 APK。';
        icon = Icons.gpp_bad_outlined;
      } else {
        title = installed == null ? '签名不匹配，无法安装' : '不能覆盖安装';
        detail = installed == null
            ? '请选择有效签名的 APK。'
            : '请选择与已安装应用同签名的 APK。';
        icon = Icons.gpp_bad_outlined;
      }
    } else if (version.relation == AppVersionRelation.downgrade) {
      title = '降级可能被拒绝';
      detail = checksComplete
          ? '检查结果正常，但系统可能拒绝降级。'
          : '部分检查信息未提供，且系统可能拒绝降级。';
      icon = Icons.warning_amber_outlined;
      color = palette.warning;
    } else if (!checksComplete) {
      title = '部分检查信息未提供';
      detail = '由系统或 Root 在安装时复核。';
      icon = Icons.help_outline;
      color = theme.colorScheme.onSurfaceVariant;
    } else {
      final decision = switch (version.relation) {
        AppVersionRelation.upgrade => (
          '可以尝试升级覆盖',
          Icons.system_update_alt_outlined,
        ),
        AppVersionRelation.same => (
          '可以尝试覆盖安装',
          Icons.replay_outlined,
        ),
        AppVersionRelation.install => (
          '可以尝试安装',
          Icons.install_mobile_outlined,
        ),
        AppVersionRelation.downgrade => (
          '降级可能被拒绝',
          Icons.warning_amber_outlined,
        ),
      };
      title = decision.$1;
      icon = decision.$2;
      detail = null;
      color = theme.colorScheme.primary;
    }

    final signatureText = preview.signature.isEmpty
        ? '未提供'
        : preview.signature;
    final compatibilityText = preview.compatibility.isEmpty
        ? '未提供'
        : preview.compatibility;
    final permissionBrief = permissions.isNew
        ? (permissions.declared.isEmpty
              ? '未声明权限'
              : '新声明 ${permissions.declared.length} 项')
        : permissions.unchanged
        ? '无变化'
        : '新增 ${permissions.added.length} · 移除 ${permissions.removed.length}';

    return Container(
      key: const Key('apk-preview-verdict'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: CtosShapes.groupRadius,
        border: Border.all(color: color.withValues(alpha: .32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 28, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (detail != null) ...[
                      const SizedBox(height: 4),
                      Text(detail, style: theme.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ReasonRow(
            label: '签名',
            value: signatureText,
            state: _signatureState(preview),
          ),
          const SizedBox(height: 8),
          _ReasonRow(
            label: '兼容性',
            value: compatibilityText,
            state: _compatibilityState(preview),
          ),
          Divider(
            height: 20,
            color: color.withValues(alpha: .22),
          ),
          Text(
            version.previousText == null
                ? '${version.label} · ${version.nextText}'
                : '${version.label} · ${version.previousText} → ${version.nextText}',
            style: theme.textTheme.bodyMedium?.merge(CtosTheme.numeric),
          ),
          const SizedBox(height: 6),
          Text(
            '权限摘要：$permissionBrief',
            style: theme.textTheme.bodyMedium?.merge(CtosTheme.numeric),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final app = preview.app;
    final installed = preview.installed;
    final version = compareVersions(installed, app);
    final permissions = comparePermissions(installed, app);
    final blocked = _isBlocked(preview);
    final theme = Theme.of(context);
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
                          Text(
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
                const SizedBox(height: 16),
                _verdictCard(
                  preview: preview,
                  version: version,
                  permissions: permissions,
                ),
                const SizedBox(height: 16),
                if (installed != null) ...[
                  WorkbenchSection(
                    title: '当前已安装',
                    icon: Icons.inventory_2_outlined,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _CompactField(label: 'UID', value: '${installed.uid}'),
                        _CompactField(
                          label: '来源',
                          value: installed.source.isEmpty
                              ? '未知'
                              : installed.source,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                _permissionSection(preview),
                const SizedBox(height: 16),
                WorkbenchSection(
                  title: '技术参数',
                  icon: Icons.tune_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _CompactField(
                        label: '最低 SDK',
                        value: '${preview.minSdk}',
                      ),
                      _CompactField(
                        label: 'ABI',
                        value: preview.abis.isEmpty
                            ? '未提供'
                            : preview.abis.join(', '),
                      ),
                      _CompactField(
                        label: '大小',
                        value: formatAppSize(preview.size),
                      ),
                    ],
                  ),
                ),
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
                        onPressed: _busy || _tokenRejected || blocked
                            ? null
                            : () => _install(false),
                        icon: const Icon(Icons.install_mobile_outlined),
                        label: Text(_busy ? '正在安装…' : '系统安装'),
                      ),
                      if (preview.rootAvailable)
                        OutlinedButton.icon(
                          key: const Key('apk-install-root'),
                          onPressed: _busy || _tokenRejected || blocked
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

enum _CheckState { pass, fail, unknown }

class _ReasonRow extends StatelessWidget {
  const _ReasonRow({
    required this.label,
    required this.value,
    required this.state,
  });

  final String label;
  final String value;
  final _CheckState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, color) = switch (state) {
      _CheckState.pass => (
        Icons.check_circle_outline,
        theme.colorScheme.primary,
      ),
      _CheckState.fail => (Icons.error_outline, theme.colorScheme.error),
      _CheckState.unknown => (
        Icons.help_outline,
        theme.colorScheme.onSurfaceVariant,
      ),
    };
    final failed = state == _CheckState.fail;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: failed
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurface,
                  fontWeight: failed ? FontWeight.w600 : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CompactField extends StatelessWidget {
  const _CompactField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.merge(CtosTheme.numeric),
            ),
          ),
        ],
      ),
    );
  }
}
