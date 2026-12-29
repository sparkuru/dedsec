import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ui/ctos_theme.dart';
import '../workbench/controls.dart';
import 'api.dart';
import 'import_flow.dart';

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

class _ApkPreviewPageState extends State<ApkPreviewPage>
    with WidgetsBindingObserver {
  bool _busy = false;
  bool _pickingAnother = false;
  bool _tokenRejected = false;
  bool _permissionInstallPending = false;
  bool _permissionAutoSettingsAttempted = false;
  bool _permissionSettingsCallInFlight = false;
  bool _permissionSettingsOpening = false;
  bool _permissionSettingsOpened = false;
  bool _permissionSettingsLeftApp = false;
  bool _permissionResumePending = false;
  bool _permissionStatusChecking = false;
  String? _permissionFeedback;
  AppOperationResult? _result;
  int _previewGeneration = 0;
  int _permissionSettingsGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant ApkPreviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preview.token == widget.preview.token) return;
    _previewGeneration++;
    _permissionSettingsGeneration++;
    _busy = false;
    _pickingAnother = false;
    _tokenRejected = false;
    _permissionInstallPending = false;
    _permissionAutoSettingsAttempted = false;
    _permissionSettingsOpening = false;
    _permissionSettingsOpened = false;
    _permissionSettingsLeftApp = false;
    _permissionResumePending = false;
    _permissionStatusChecking = false;
    _permissionFeedback = null;
    _result = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (_permissionSettingsOpening || _permissionSettingsOpened) {
        _permissionSettingsLeftApp = true;
      }
      return;
    }
    if (state != AppLifecycleState.resumed || !_permissionSettingsLeftApp) {
      return;
    }
    _permissionSettingsLeftApp = false;
    if (_permissionSettingsOpening) {
      _permissionResumePending = true;
    } else if (_permissionSettingsOpened) {
      _permissionSettingsOpened = false;
      unawaited(
        _afterInstallPermissionSettings(
          token: widget.preview.token,
          previewGeneration: _previewGeneration,
          settingsGeneration: _permissionSettingsGeneration,
        ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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

  Future<void> _copyCertificate(String value) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
    } catch (_) {
      if (mounted) _showMessage('复制失败，请重试。');
      return;
    }
    if (mounted) _showMessage('已复制证书。');
  }

  bool _isCurrentPreview(String token, int generation) =>
      mounted &&
      widget.preview.token == token &&
      _previewGeneration == generation;

  bool get _permissionFlowBusy =>
      _permissionSettingsCallInFlight ||
      _permissionSettingsOpening ||
      _permissionSettingsOpened ||
      _permissionStatusChecking;

  bool get _canSystemInstall =>
      !_busy &&
      !_permissionFlowBusy &&
      !_tokenRejected &&
      !_isBlocked(widget.preview);

  bool _isPermissionRequired(AppOperationResult result) =>
      result.code.trim().toUpperCase() == 'PERMISSION_REQUIRED';

  Future<void> _install(
    bool root, {
    String? expectedToken,
    int? expectedGeneration,
    bool fromPermissionReturn = false,
  }) async {
    final token = expectedToken ?? widget.preview.token;
    final generation = expectedGeneration ?? _previewGeneration;
    if (_busy ||
        _tokenRejected ||
        _isBlocked(widget.preview) ||
        !_isCurrentPreview(token, generation)) {
      return;
    }
    if (root) {
      final confirmed = await _confirmRootInstall();
      if (confirmed != true || !_isCurrentPreview(token, generation)) return;
    }
    setState(() {
      _busy = true;
      _result = null;
      _permissionFeedback = null;
    });
    AppOperationResult result;
    try {
      result = await widget.api.install(token, root: root);
    } catch (error) {
      result = AppOperationResult.fromError(error);
    }
    if (!_isCurrentPreview(token, generation)) return;
    final permissionRequired = !root && _isPermissionRequired(result);
    setState(() {
      _busy = false;
      _result = result;
      _permissionInstallPending = permissionRequired;
      if (!result.ok &&
          (isTokenRejectedCode(result.code) ||
              result.message.contains('预览已过期') ||
              result.message.contains('重新选择 APK'))) {
        _tokenRejected = true;
      }
    });

    if (permissionRequired &&
        !fromPermissionReturn &&
        !_permissionAutoSettingsAttempted) {
      _permissionAutoSettingsAttempted = true;
      unawaited(
        _openInstallPermissionSettings(
          token: token,
          previewGeneration: generation,
        ),
      );
    }
  }

  Future<void> _openInstallPermissionSettings({
    required String token,
    required int previewGeneration,
  }) async {
    if (!_permissionInstallPending ||
        _permissionFlowBusy ||
        _busy ||
        !_isCurrentPreview(token, previewGeneration)) {
      return;
    }
    final settingsGeneration = ++_permissionSettingsGeneration;
    setState(() {
      _permissionSettingsCallInFlight = true;
      _permissionSettingsOpening = true;
      _permissionSettingsOpened = false;
      _permissionSettingsLeftApp = false;
      _permissionResumePending = false;
      _permissionFeedback = '已打开系统授权设置，完成后返回此页。';
    });

    var opened = false;
    String? errorText;
    try {
      opened = await widget.api.openInstallPermissionSettings();
    } catch (error) {
      errorText = _installPermissionSettingsError(error);
    }
    if (!mounted) return;
    if (!_isCurrentPreview(token, previewGeneration) ||
        settingsGeneration != _permissionSettingsGeneration) {
      setState(() {
        _permissionSettingsCallInFlight = false;
        _permissionSettingsOpening = false;
      });
      return;
    }

    final refreshNow = opened && _permissionResumePending;
    setState(() {
      _permissionSettingsCallInFlight = false;
      _permissionSettingsOpening = false;
      _permissionSettingsOpened = opened && !refreshNow;
      _permissionSettingsLeftApp = false;
      _permissionResumePending = false;
      _permissionFeedback = errorText ??
          (opened
              ? '已打开系统授权设置，完成后返回此页。'
              : '无法打开系统授权设置，请稍后重试。');
    });
    if (refreshNow) {
      await _afterInstallPermissionSettings(
        token: token,
        previewGeneration: previewGeneration,
        settingsGeneration: settingsGeneration,
      );
    }
  }

  Future<void> _afterInstallPermissionSettings({
    required String token,
    required int previewGeneration,
    required int settingsGeneration,
  }) async {
    if (!_permissionInstallPending ||
        _permissionStatusChecking ||
        !_isCurrentPreview(token, previewGeneration) ||
        settingsGeneration != _permissionSettingsGeneration) {
      return;
    }
    setState(() {
      _permissionStatusChecking = true;
      _permissionFeedback = null;
    });

    ApkHandlerStatus? status;
    String? errorText;
    try {
      status = await widget.api.apkHandlerStatus();
    } catch (error) {
      errorText = _installPermissionStatusError(error);
    }
    if (!_isCurrentPreview(token, previewGeneration) ||
        settingsGeneration != _permissionSettingsGeneration) {
      return;
    }
    if (status?.canInstall == true) {
      setState(() {
        _permissionStatusChecking = false;
        _permissionFeedback = null;
      });
      await _install(
        false,
        expectedToken: token,
        expectedGeneration: previewGeneration,
        fromPermissionReturn: true,
      );
      return;
    }

    setState(() {
      _permissionStatusChecking = false;
      _permissionFeedback = errorText ??
          (switch (status?.canInstall) {
            false => '尚未允许 ctOS 安装未知来源应用，可稍后重试。',
            null => '系统未能确认安装授权状态，可重新打开设置后重试。',
            true => null,
          });
    });
  }

  String _installPermissionSettingsError(Object error) {
    if (error is MissingPluginException) return '当前版本不支持打开安装授权设置。';
    if (error is FormatException) return '系统返回了无效的安装授权设置结果。';
    return appManagerError(error);
  }

  String _installPermissionStatusError(Object error) {
    if (error is MissingPluginException) return '当前版本不支持读取安装授权状态。';
    if (error is FormatException) return '系统返回了无效的安装授权状态。';
    return appManagerError(error);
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
    if (_busy || _pickingAnother) return;
    _previewGeneration++;
    _permissionSettingsGeneration++;
    setState(() {
      _pickingAnother = true;
      _permissionInstallPending = false;
      _permissionSettingsOpening = false;
      _permissionSettingsOpened = false;
      _permissionSettingsLeftApp = false;
      _permissionResumePending = false;
      _permissionStatusChecking = false;
      _permissionFeedback = null;
    });
    ApkImportOutcome outcome;
    try {
      outcome = await ApkImportFlow.of(context).pick(
        context,
        widget.api,
        replacePreview: true,
      );
    } catch (error) {
      if (mounted) _showMessage(appManagerError(error));
      return;
    } finally {
      if (mounted) setState(() => _pickingAnother = false);
    }
    if (!mounted || outcome == ApkImportOutcome.abandoned) return;
    if (outcome == ApkImportOutcome.cancelled) {
      _showMessage('已取消选择 APK。');
    }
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

  Widget? _permissionSection(ApkPreview preview) {
    final diff = comparePermissions(preview.installed, preview.app);
    if (diff.isNew ? diff.declared.isEmpty : diff.unchanged) return null;
    final theme = Theme.of(context);
    return _PreviewCard(
      title: '权限变化',
      icon: Icons.security_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            diff.isNew
                ? '新安装将声明 ${diff.declared.length} 项权限。'
                : '新增 ${diff.added.length} 项，移除 ${diff.removed.length} 项。',
          ),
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

  Widget _checksDetails(ApkPreview preview) {
    final installed = preview.installed;
    final incoming = preview.app;
    List<Widget> certs(String label, List<String> values, {required bool empty}) => [
      if (values.isEmpty && empty)
        _FieldRow(label: label, value: '未提供')
      else
        for (var i = 0; i < values.length; i++)
          _FieldRow(
            label: values.length == 1 ? label : '$label ${i + 1}',
            value: values[i],
            stacked: true,
            onCopy: () => _copyCertificate(values[i]),
          ),
    ];
    List<Widget> side(String label, String history, ManagedApp app) => [
      ...certs(label, app.certs, empty: true),
      ...certs(history, app.pastCerts, empty: false),
    ];
    return ExpansionTile(
      key: const PageStorageKey('apk-check-details'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(top: 4),
      shape: const Border(),
      collapsedShape: const Border(),
      title: Text('检查详情', style: Theme.of(context).textTheme.titleSmall),
      children: [
        _FieldRow(
          label: '签名说明',
          value: preview.signature.isEmpty ? '未提供' : preview.signature,
        ),
        _FieldRow(
          label: '兼容性说明',
          value: preview.compatibility.isEmpty ? '未提供' : preview.compatibility,
        ),
        if (installed != null) ...side('已安装证书', '已安装历史证书', installed),
        ...side('APK 证书', 'APK 历史证书', incoming),
      ],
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

    final signatureState = _signatureState(preview);
    final compatibilityState = _compatibilityState(preview);
    final installedCerts = installed?.certs.toSet() ?? const <String>{};
    final incomingCerts = preview.app.certs.toSet();
    final hasCerts =
        installed != null &&
        installedCerts.isNotEmpty &&
        incomingCerts.isNotEmpty;
    final sameCerts =
        hasCerts &&
        installedCerts.length == incomingCerts.length &&
        installedCerts.containsAll(incomingCerts);
    final signaturePass =
        preview.signatureValid == true &&
        preview.signatureCompatible == true;
    final signatureText = signatureInvalid
        ? '签名无效'
        : signatureMismatch
        ? (hasCerts && !sameCerts ? '签名不一致' : '未通过')
        : signaturePass
        ? (installed == null
              ? '签名有效'
              : sameCerts
              ? '签名一致'
              : '签名兼容')
        : '未知';
    final compatibilityText = switch (compatibilityState) {
      _CheckState.pass => '兼容',
      _CheckState.fail => '不兼容',
      _CheckState.unknown => '未知',
    };
    final sameVersion =
        version.relation == AppVersionRelation.same &&
        version.previousText == version.nextText;
    final versionText =
        version.previousText == null || sameVersion
        ? '${version.label} · ${version.nextText}'
        : '${version.label} · ${version.previousText} → ${version.nextText}';
    final permissionText = permissions.isNew
        ? (permissions.declared.isEmpty
              ? '未声明权限'
              : '新声明 ${permissions.declared.length} 项')
        : permissions.unchanged
        ? '无变化'
        : '新增 ${permissions.added.length} · 移除 ${permissions.removed.length}';
    Color? stateColor(_CheckState state) => state == _CheckState.fail
        ? theme.colorScheme.error
        : state == _CheckState.unknown
        ? theme.colorScheme.onSurfaceVariant
        : null;

    return _PreviewCard(
      key: const Key('apk-preview-verdict'),
      title: title,
      icon: icon,
      titleColor: color,
      iconColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FieldRow(label: '版本', value: versionText),
          _FieldRow(
            label: '签名',
            value: signatureText,
            valueColor: stateColor(signatureState),
          ),
          _FieldRow(
            label: '兼容性',
            value: compatibilityText,
            valueColor: stateColor(compatibilityState),
          ),
          _FieldRow(label: '权限', value: permissionText),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(
              detail,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 4),
          const Divider(height: 24),
          _checksDetails(preview),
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
    final permissionSection = _permissionSection(preview);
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
                  _PreviewCard(
                    title: '当前已安装',
                    icon: Icons.inventory_2_outlined,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _FieldRow(label: 'UID', value: '${installed.uid}'),
                        _FieldRow(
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
                if (permissionSection != null) ...[
                  permissionSection,
                  const SizedBox(height: 16),
                ],
                _PreviewCard(
                  title: '技术参数',
                  icon: Icons.tune_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _FieldRow(label: '最低 SDK', value: '${preview.minSdk}'),
                      _FieldRow(
                        label: 'ABI',
                        value: preview.abis.isEmpty
                            ? '未提供'
                            : preview.abis.join(', '),
                      ),
                      _FieldRow(label: '大小', value: formatAppSize(preview.size)),
                    ],
                  ),
                ),
                if (_result != null) ...[
                  const SizedBox(height: 16),
                  _resultNotice(_result!),
                ],
                if (_permissionInstallPending) ...[
                  const SizedBox(height: 10),
                  WorkbenchNotice(
                    key: const Key('apk-install-permission-required'),
                    text: _permissionFeedback ??
                        '允许 ctOS 安装未知来源应用后，返回此页继续。',
                    error: true,
                    icon: Icons.info_outline,
                  ),
                  const SizedBox(height: 8),
                  WorkbenchActions(
                    compact: true,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('apk-open-install-permission-settings'),
                        onPressed: _permissionFlowBusy || _busy
                            ? null
                            : () => _openInstallPermissionSettings(
                                token: preview.token,
                                previewGeneration: _previewGeneration,
                              ),
                        icon: _permissionSettingsOpening ||
                                _permissionStatusChecking
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.settings_outlined),
                        label: Text(
                          _permissionSettingsOpening
                              ? '正在打开…'
                              : _permissionStatusChecking
                              ? '正在检查授权…'
                              : _permissionSettingsOpened
                              ? '等待返回…'
                              : '前往授权设置',
                        ),
                      ),
                    ],
                  ),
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
                        onPressed: _canSystemInstall
                            ? () => _install(false)
                            : null,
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
                          blocked
                              ? '未检测到已授权的 Root。'
                              : '未检测到已授权的 Root，仅可使用系统安装。',
                          style: theme.textTheme.bodySmall,
                        ),
                      OutlinedButton.icon(
                        key: const Key('apk-pick-another'),
                        onPressed: _busy || _pickingAnother ? null : _pickAnother,
                        icon: const Icon(Icons.folder_open_outlined),
                        label: Text(_pickingAnother ? '正在检查…' : '重新选择 APK'),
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

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.titleColor,
    this.iconColor,
  });

  final String title;
  final Widget child;
  final IconData? icon;
  final Color? titleColor;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 22,
                    color: iconColor ?? theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: titleColor,
                      fontWeight: titleColor == null ? null : FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.stacked = false,
    this.onCopy,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool stacked;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium
        ?.merge(CtosTheme.numeric)
        .copyWith(color: valueColor);
    final labelWidget = Text(label, style: theme.textTheme.bodySmall);
    final valueRow = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(value, style: style)),
        if (onCopy != null)
          IconButton(
            tooltip: '复制证书',
            visualDensity: VisualDensity.compact,
            onPressed: onCopy,
            icon: const Icon(Icons.copy_outlined, size: 18),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow =
            stacked ||
            constraints.maxWidth < 220 ||
            MediaQuery.textScalerOf(context).scale(14) > 20;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: narrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    labelWidget,
                    const SizedBox(height: 4),
                    valueRow,
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 72, child: labelWidget),
                    const SizedBox(width: 12),
                    Expanded(child: valueRow),
                  ],
                ),
        );
      },
    );
  }
}
