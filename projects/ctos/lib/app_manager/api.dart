import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const appsChannel = MethodChannel('ctos/apps');

const _invalidApp = FormatException('应用数据无效');
const _invalidPermissionRow = FormatException('权限数据无效');
const _invalidPreview = FormatException('APK 预览无效');
const _invalidApkHandler = FormatException('APK 处理方式状态无效');
const _invalidInstallPermissionSettings =
    FormatException('安装授权设置结果无效');

const _permissionKinds = {'runtime', 'appop', 'special', 'other', 'unknown'};

const _permissionDisplayNames = <String, String>{
  'android.permission.ACCESS_BACKGROUND_LOCATION': '后台位置',
  'android.permission.ACCESS_COARSE_LOCATION': '大致位置',
  'android.permission.ACCESS_FINE_LOCATION': '精确位置',
  'android.permission.ACTIVITY_RECOGNITION': '身体活动',
  'android.permission.BLUETOOTH_CONNECT': '附近设备',
  'android.permission.CALL_PHONE': '拨打电话',
  'android.permission.CAMERA': '相机',
  'android.permission.INTERNET': '网络访问',
  'android.permission.MANAGE_EXTERNAL_STORAGE': '所有文件访问',
  'android.permission.POST_NOTIFICATIONS': '通知',
  'android.permission.READ_CONTACTS': '读取联系人',
  'android.permission.READ_MEDIA_AUDIO': '音乐和音频',
  'android.permission.READ_MEDIA_IMAGES': '照片和图片',
  'android.permission.READ_MEDIA_VIDEO': '视频',
  'android.permission.READ_PHONE_STATE': '读取手机状态',
  'android.permission.READ_SMS': '读取短信',
  'android.permission.READ_EXTERNAL_STORAGE': '读取共享存储',
  'android.permission.RECORD_AUDIO': '麦克风',
  'android.permission.SEND_SMS': '发送短信',
  'android.permission.WRITE_CONTACTS': '修改联系人',
  'android.permission.WRITE_EXTERNAL_STORAGE': '写入共享存储',
};

String permissionDisplayName(String permission) =>
    _permissionDisplayNames[permission] ?? permission;

Map<String, dynamic> _map(Object? value, FormatException error) {
  if (value is! Map) throw error;
  final result = <String, dynamic>{};
  for (final entry in value.entries) {
    if (entry.key is! String) throw error;
    result[entry.key as String] = entry.value;
  }
  return result;
}

String _text(
  Object? value,
  FormatException error, {
  bool empty = false,
}) {
  if (value is! String ||
      (!empty && value.isEmpty) ||
      value.contains('\u0000')) {
    throw error;
  }
  return value;
}

int _integer(Object? value, FormatException error) {
  if (value is! int || value < 0) throw error;
  return value;
}

bool _boolean(Object? value, FormatException error) {
  if (value is! bool) throw error;
  return value;
}

bool? _optionalBoolean(Object? value, FormatException error) {
  if (value == null) return null;
  if (value is! bool) throw error;
  return value;
}

String? _optionalText(Object? value, FormatException error) {
  if (value == null) return null;
  return _text(value, error, empty: true);
}

List<String> _stringList(
  Object? value,
  FormatException error, {
  bool optional = false,
}) {
  if (value == null && optional) return const [];
  if (value is! List || value.length > 4096) throw error;
  final result = <String>[];
  for (final item in value) {
    result.add(_text(item, error));
  }
  return List.unmodifiable(result);
}

@immutable
class ManagedApp {
  const ManagedApp({
    required this.package,
    required this.label,
    required this.version,
    required this.versionCode,
    required this.uid,
    required this.system,
    required this.source,
    this.certs = const [],
    this.pastCerts = const [],
    this.permissions = const [],
    this.granted = const [],
  });

  factory ManagedApp.fromMap(Object? raw) {
    final value = _map(raw, _invalidApp);
    return ManagedApp(
      package: _text(value['package'], _invalidApp),
      label: _text(value['label'], _invalidApp, empty: true),
      version: _text(value['version'], _invalidApp, empty: true),
      versionCode: _integer(value['versionCode'], _invalidApp),
      uid: _integer(value['uid'], _invalidApp),
      system: _boolean(value['system'], _invalidApp),
      source: _text(value['source'], _invalidApp, empty: true),
      certs: _stringList(value['certs'], _invalidApp, optional: true),
      pastCerts: _stringList(value['pastCerts'], _invalidApp, optional: true),
      permissions: _stringList(
        value['permissions'],
        _invalidApp,
        optional: true,
      ),
      granted: _stringList(value['granted'], _invalidApp, optional: true),
    );
  }

  final String package, label, version, source;
  final int versionCode, uid;
  final bool system;
  final List<String> certs, pastCerts, permissions, granted;

  String get title => label.isEmpty ? package : label;
  String get versionText => version.isEmpty ? '$versionCode' : '$version ($versionCode)';
  bool isGranted(String permission) => granted.contains(permission);
}

@immutable
class AppPermissionRow {
  const AppPermissionRow({
    required this.package,
    required this.label,
    required this.permission,
    required this.title,
    required this.kind,
    required this.granted,
    required this.system,
    required this.uid,
    required this.userId,
    required this.versionCode,
    required this.lastUpdateTime,
    this.blockedReason,
  });

  factory AppPermissionRow.fromMap(Object? raw) {
    final value = _map(raw, _invalidPermissionRow);
    final kind = _text(value['kind'], _invalidPermissionRow);
    if (!_permissionKinds.contains(kind)) throw _invalidPermissionRow;
    return AppPermissionRow(
      package: _text(value['package'], _invalidPermissionRow),
      label: _text(value['label'], _invalidPermissionRow, empty: true),
      permission: _text(value['permission'], _invalidPermissionRow),
      title: _text(value['title'], _invalidPermissionRow, empty: true),
      kind: kind,
      granted: _optionalBoolean(value['granted'], _invalidPermissionRow),
      system: _boolean(value['system'], _invalidPermissionRow),
      uid: _integer(value['uid'], _invalidPermissionRow),
      userId: _integer(value['userId'], _invalidPermissionRow),
      versionCode: _integer(value['versionCode'], _invalidPermissionRow),
      lastUpdateTime: _integer(value['lastUpdateTime'], _invalidPermissionRow),
      blockedReason: _optionalText(
        value['blockedReason'],
        _invalidPermissionRow,
      ),
    );
  }

  final String package, label, permission, title, kind;
  final String? blockedReason;
  final bool? granted;
  final bool system;
  final int uid, userId, versionCode, lastUpdateTime;

  String get appTitle => label.trim().isEmpty ? package : label;
  String get permissionTitle =>
      _permissionDisplayNames[permission] ??
      (title.trim().isEmpty ? permission : title.trim());

  bool get canChangeRuntimePermission =>
      !system &&
      kind == 'runtime' &&
      granted != null &&
      blockedReason?.isNotEmpty != true;

  String? get readOnlyReason {
    final blocked = blockedReason;
    if (blocked != null && blocked.isNotEmpty) {
      final text = blocked.trim();
      return text.isEmpty ? '权限当前只读。' : text;
    }
    if (system) return '系统应用权限只读。';
    if (kind != 'runtime') return '仅支持调整运行时权限。';
    if (granted == null) return '授权状态未知，无法调整。';
    return null;
  }

  String get kindLabel => switch (kind) {
    'runtime' => '运行时权限',
    'appop' => 'AppOps',
    'special' => '特殊访问',
    'other' => '其他权限',
    _ => '类型未知',
  };

  String get grantLabel => switch (granted) {
    true => '包已授权',
    false => '包未授权',
    null => '授权状态未知',
  };

  String? get effectiveStateNote => switch (kind) {
    'appop' => 'AppOps 实际状态未知',
    'special' => '特殊访问状态未知',
    'unknown' => '权限类型未知，实际状态未判定',
    _ => null,
  };
}

enum ApkHandlerState { self, other, chooser, unknown }

enum ApkEnhancementOperation { inspect, enable, restore, restoreLegacy }

enum ApkEnhancementState {
  absent,
  owned,
  legacy,
  conflict,
  unsupported,
  denied,
  error,
}

@immutable
class ApkRequestStatus {
  const ApkRequestStatus({required this.state, this.candidate, this.label});

  factory ApkRequestStatus.fromMap(Object? raw) {
    final value = _map(raw, _invalidApkHandler);
    final state = switch (_text(value['state'], _invalidApkHandler)) {
      'self' => ApkHandlerState.self,
      'other' => ApkHandlerState.other,
      'chooser' => ApkHandlerState.chooser,
      'unknown' => ApkHandlerState.unknown,
      _ => throw _invalidApkHandler,
    };
    final rawLabel = value['label'];
    return ApkRequestStatus(
      state: state,
      candidate: _optionalBoolean(value['candidate'], _invalidApkHandler),
      label: rawLabel == null
          ? null
          : _text(rawLabel, _invalidApkHandler, empty: true),
    );
  }

  final ApkHandlerState state;
  final bool? candidate;
  final String? label;
}

@immutable
class ApkHandlerStatus extends ApkRequestStatus {
  const ApkHandlerStatus({
    required super.state,
    required super.candidate,
    required this.canInstall,
    required super.label,
    this.installRequest = const ApkRequestStatus(state: ApkHandlerState.unknown),
    this.enabled,
    this.enhancementSupported,
    this.enhancementCleanupOnly,
  });

  factory ApkHandlerStatus.fromMap(Object? raw) {
    final value = _map(raw, _invalidApkHandler);
    final view = ApkRequestStatus.fromMap(value);
    final install = value['installRequest'];
    return ApkHandlerStatus(
      state: view.state,
      candidate: view.candidate,
      label: view.label,
      installRequest: install == null
          ? const ApkRequestStatus(state: ApkHandlerState.unknown)
          : ApkRequestStatus.fromMap(install),
      canInstall: _optionalBoolean(value['canInstall'], _invalidApkHandler),
      enabled: _optionalBoolean(value['enabled'], _invalidApkHandler),
      enhancementSupported: _optionalBoolean(
        value['enhancementSupported'],
        _invalidApkHandler,
      ),
      enhancementCleanupOnly: _optionalBoolean(
        value['enhancementCleanupOnly'],
        _invalidApkHandler,
      ),
    );
  }

  final ApkRequestStatus installRequest;
  final bool? canInstall;
  final bool? enabled;
  final bool? enhancementSupported;
  final bool? enhancementCleanupOnly;
}

@immutable
class ApkPreview {
  const ApkPreview({
    required this.app,
    required this.token,
    required this.installed,
    required this.signature,
    required this.compatibility,
    this.signatureValid,
    this.signatureCompatible,
    this.compatible,
    required this.rootAvailable,
    required this.minSdk,
    required this.abis,
    required this.size,
  });

  factory ApkPreview.fromMap(Object? raw) {
    final value = _map(raw, _invalidPreview);
    final installedRaw = value['installed'];
    return ApkPreview(
      app: ManagedApp.fromMap(value),
      token: _text(value['token'], _invalidPreview),
      installed: installedRaw == null
          ? null
          : ManagedApp.fromMap(installedRaw),
      signature: _text(value['signature'], _invalidPreview, empty: true),
      compatibility: _text(value['compatibility'], _invalidPreview, empty: true),
      signatureValid: _optionalBoolean(
        value['signatureValid'],
        _invalidPreview,
      ),
      signatureCompatible: _optionalBoolean(
        value['signatureCompatible'],
        _invalidPreview,
      ),
      compatible: _optionalBoolean(value['compatible'], _invalidPreview),
      rootAvailable: _boolean(value['rootAvailable'], _invalidPreview),
      minSdk: _integer(value['minSdk'], _invalidPreview),
      abis: _stringList(value['abis'], _invalidPreview),
      size: _integer(value['size'], _invalidPreview),
    );
  }

  final ManagedApp app;
  final String token;
  final ManagedApp? installed;
  final String signature, compatibility;
  final bool? signatureValid, signatureCompatible, compatible;
  final bool rootAvailable;
  final int minSdk, size;
  final List<String> abis;
}

enum ApkImportStage { copy, check, confirm }

@immutable
class ApkImportProgress {
  const ApkImportProgress({
    required this.id,
    required this.pick,
    required this.bytes,
    required this.total,
    required this.stage,
  });

  factory ApkImportProgress.fromMap(Object? raw) {
    const error = FormatException('APK 导入进度无效');
    final value = _map(raw, error);
    final total = value['total'];
    if (total is! int || total < -1) throw error;
    final stage = switch (value['stage']) {
      'copy' => ApkImportStage.copy,
      'check' => ApkImportStage.check,
      'confirm' => ApkImportStage.confirm,
      _ => throw error,
    };
    return ApkImportProgress(
      id: _text(value['id'], error),
      pick: _boolean(value['pick'], error),
      bytes: _integer(value['bytes'], error),
      total: total,
      stage: stage,
    );
  }

  final String id;
  final bool pick;
  final int bytes;
  final int total;
  final ApkImportStage stage;
}

@immutable
class AppOperationResult {
  const AppOperationResult({
    required this.ok,
    required this.message,
    required this.code,
  });

  factory AppOperationResult.fromMap(Object? raw) {
    final value = _map(raw, const FormatException('操作结果无效'));
    return AppOperationResult(
      ok: _boolean(value['ok'], const FormatException('操作结果无效')),
      message: _text(
        value['message'],
        const FormatException('操作结果无效'),
        empty: true,
      ),
      code: _text(
        value['code'],
        const FormatException('操作结果无效'),
        empty: true,
      ),
    );
  }

  factory AppOperationResult.fromError(Object error) => AppOperationResult(
    ok: false,
    message: appManagerError(error),
    code: error is PlatformException
        ? error.code
        : error is MissingPluginException
        ? 'UNSUPPORTED'
        : error is FormatException
        ? 'INVALID_RESPONSE'
        : 'FAILED',
  );

  final bool ok;
  final String message, code;
}

@immutable
class AppPermissionChangeResult {
  const AppPermissionChangeResult({
    required this.ok,
    required this.code,
    required this.message,
    required this.granted,
  });

  factory AppPermissionChangeResult.fromMap(Object? raw) {
    const invalid = FormatException('权限变更结果无效');
    final value = _map(raw, invalid);
    return AppPermissionChangeResult(
      ok: _boolean(value['ok'], invalid),
      code: _text(value['code'], invalid, empty: true),
      message: _text(value['message'], invalid, empty: true),
      granted: _optionalBoolean(value['granted'], invalid),
    );
  }

  final bool ok;
  final String code, message;
  final bool? granted;
}

enum AppVersionRelation { install, upgrade, same, downgrade }

@immutable
class AppVersionDiff {
  const AppVersionDiff({
    required this.relation,
    required this.previousText,
    required this.nextText,
  });

  final AppVersionRelation relation;
  final String? previousText;
  final String nextText;

  String get label => switch (relation) {
    AppVersionRelation.install => '新装',
    AppVersionRelation.upgrade => '升级',
    AppVersionRelation.same => '同版',
    AppVersionRelation.downgrade => '降级',
  };
}

AppVersionDiff compareVersions(ManagedApp? installed, ManagedApp incoming) {
  final next = incoming.versionText;
  if (installed == null) {
    return AppVersionDiff(
      relation: AppVersionRelation.install,
      previousText: null,
      nextText: next,
    );
  }
  final relation = incoming.versionCode > installed.versionCode
      ? AppVersionRelation.upgrade
      : incoming.versionCode == installed.versionCode
      ? AppVersionRelation.same
      : AppVersionRelation.downgrade;
  return AppVersionDiff(
    relation: relation,
    previousText: installed.versionText,
    nextText: next,
  );
}

@immutable
class AppPermissionDiff {
  const AppPermissionDiff({
    required this.isNew,
    required this.added,
    required this.removed,
    required this.declared,
  });

  final bool isNew;
  final List<String> added, removed, declared;

  bool get unchanged => added.isEmpty && removed.isEmpty;
}

AppPermissionDiff comparePermissions(
  ManagedApp? installed,
  ManagedApp incoming,
) {
  final declared = incoming.permissions.toSet().toList()..sort();
  if (installed == null) {
    return AppPermissionDiff(
      isNew: true,
      added: const [],
      removed: const [],
      declared: List.unmodifiable(declared),
    );
  }
  final before = installed.permissions.toSet();
  final after = incoming.permissions.toSet();
  final added = after.difference(before).toList()..sort();
  final removed = before.difference(after).toList()..sort();
  return AppPermissionDiff(
    isNew: false,
    added: List.unmodifiable(added),
    removed: List.unmodifiable(removed),
    declared: List.unmodifiable(declared),
  );
}

bool isCancelledCode(String code) =>
    code.toUpperCase().contains('CANCEL');

bool isCancelledResult(AppOperationResult result) =>
    !result.ok &&
    (isCancelledCode(result.code) || result.message.contains('取消'));

bool isTokenRejectedCode(String code) {
  final upper = code.toUpperCase();
  if (upper.contains('EXPIRED') || upper.contains('STALE')) return true;
  if (!upper.contains('TOKEN')) return false;
  return upper.contains('INVALID') ||
      upper.contains('UNKNOWN') ||
      upper.contains('REJECT') ||
      upper.contains('NOT_FOUND') ||
      upper.contains('MISSING');
}

String formatAppSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  return '${(mb / 1024).toStringAsFixed(1)} GB';
}

String _fallbackCodeMessage(String code) {
  final upper = code.toUpperCase();
  if (isTokenRejectedCode(upper)) return 'APK 预览已过期，请重新选择 APK。';
  if (upper.contains('CANCEL')) return '操作已取消。';
  if (upper.contains('PERMISSION') ||
      upper.contains('SECURITY') ||
      upper.contains('DENIED') ||
      upper.contains('AUTH')) {
    return '权限不足或未获授权，请重新选择 APK 后重试。';
  }
  if (upper.contains('PARSE') ||
      upper.contains('INVALID') ||
      upper.contains('NOT_APK') ||
      upper.contains('CORRUPT')) {
    return '所选文件损坏或不是有效的 APK。';
  }
  if (upper.contains('COMPAT') || upper.contains('SDK')) {
    return '此 APK 与当前系统不兼容。';
  }
  if (upper.contains('SIGN')) return 'APK 签名不满足安装要求。';
  if (upper.contains('ROOT')) return 'Root 不可用或授权失败，请改用系统安装。';
  if (upper.contains('IO') || upper.contains('READ')) {
    return '读取或写入 APK 失败，请重试。';
  }
  if (upper.contains('UNSUPPORTED')) return '当前设备不支持此操作。';
  return '操作未完成，请稍后重试。';
}

String appManagerError(Object error) {
  if (error is PlatformException) {
    final message = error.message?.trim();
    if (message != null && message.isNotEmpty) return message;
    return _fallbackCodeMessage(error.code);
  }
  if (error is MissingPluginException) return '当前版本不支持应用管理。';
  if (error is FormatException) {
    final message = error.message.trim();
    return message.isEmpty ? '应用管理返回了无效数据。' : message;
  }
  return '应用管理操作失败，请重试。';
}

class AppManagerApi {
  const AppManagerApi({this.channel = appsChannel});

  final MethodChannel channel;

  Future<List<ManagedApp>> list() async {
    final raw = await channel.invokeMethod<Object?>('list');
    if (raw is! List) throw const FormatException('应用列表格式无效');
    final apps = <ManagedApp>[];
    final packages = <String>{};
    for (final item in raw) {
      final app = ManagedApp.fromMap(item);
      if (!packages.add(app.package)) {
        throw const FormatException('应用列表包含重复包名');
      }
      apps.add(app);
    }
    return List.unmodifiable(apps);
  }

  Future<ManagedApp> detail(String package) async {
    final raw = await channel.invokeMethod<Object?>('detail', {
      'package': package,
    });
    return ManagedApp.fromMap(raw);
  }

  Future<List<AppPermissionRow>> permissionRows() async {
    final raw = await channel.invokeMethod<Object?>('permissionRows');
    if (raw is! List) throw const FormatException('权限列表格式无效');
    return List.unmodifiable(raw.map(AppPermissionRow.fromMap));
  }

  Future<AppPermissionChangeResult> changePermission(
    AppPermissionRow row, {
    required bool grant,
  }) async {
    final expectedGranted = row.granted;
    if (expectedGranted == null) {
      throw const FormatException('授权状态未知，不能修改权限');
    }
    final raw = await channel.invokeMethod<Object?>('changePermission', {
      'package': row.package,
      'permission': row.permission,
      'uid': row.uid,
      'userId': row.userId,
      'versionCode': row.versionCode,
      'lastUpdateTime': row.lastUpdateTime,
      'expectedGranted': expectedGranted,
      'grant': grant,
    });
    return AppPermissionChangeResult.fromMap(raw);
  }

  Future<ApkHandlerStatus> apkHandlerStatus() async {
    final raw = await channel.invokeMethod<Object?>('apkHandlerStatus');
    return ApkHandlerStatus.fromMap(raw);
  }

  Future<bool> openApkHandlerSettings() async {
    final raw = await channel.invokeMethod<Object?>(
      'openApkHandlerSettings',
    );
    if (raw is! bool) throw _invalidApkHandler;
    return raw;
  }

  Future<bool> openInstallPermissionSettings() async {
    final raw = await channel.invokeMethod<Object?>(
      'openInstallPermissionSettings',
    );
    if (raw is! bool) throw _invalidInstallPermissionSettings;
    return raw;
  }

  Future<ApkPreview?> pick() async {
    final raw = await channel.invokeMethod<Object?>('pick');
    return raw == null ? null : ApkPreview.fromMap(raw);
  }

  Future<ApkPreview?> pending() async {
    final raw = await channel.invokeMethod<Object?>('pending');
    return raw == null ? null : ApkPreview.fromMap(raw);
  }

  Future<ApkImportProgress?> importProgress() async {
    final raw = await channel.invokeMethod<Object?>('importProgress');
    return raw == null ? null : ApkImportProgress.fromMap(raw);
  }

  Future<bool> cancelImport(String id) async {
    final raw = await channel.invokeMethod<Object?>('cancelImport', {
      'id': id,
    });
    if (raw is! bool) throw const FormatException('APK 取消结果无效');
    return raw;
  }

  Future<bool> continueImport(String id) async {
    final raw = await channel.invokeMethod<Object?>('continueImport', {
      'id': id,
    });
    if (raw is! bool) throw const FormatException('APK 继续结果无效');
    return raw;
  }

  Future<AppOperationResult> install(String token, {required bool root}) async {
    final raw = await channel.invokeMethod<Object?>('install', {
      'token': token,
      'root': root,
    });
    return AppOperationResult.fromMap(raw);
  }

  Future<AppOperationResult> uninstall(String package) async {
    final raw = await channel.invokeMethod<Object?>('uninstall', {
      'package': package,
    });
    return AppOperationResult.fromMap(raw);
  }

  Future<void> discard(String token) =>
      channel.invokeMethod<void>('discard', {'token': token});
}

// Keep the existing AppManagerApi interface compatible with implementations
// that predate the optional APK receiver controls.
extension ApkReceiverControls on AppManagerApi {
  Future<bool> setApkReceiverEnabled(bool enabled) async {
    final raw = await channel.invokeMethod<Object?>('setApkReceiverEnabled', {
      'enabled': enabled,
    });
    if (raw is! bool) throw _invalidApkHandler;
    return raw;
  }

  Future<ApkEnhancementState> apkEnhancement(
    ApkEnhancementOperation operation,
  ) async {
    final raw = await channel.invokeMethod<Object?>('apkEnhancement', {
      'operation': operation.name,
    });
    return switch (raw) {
      'absent' => ApkEnhancementState.absent,
      'owned' => ApkEnhancementState.owned,
      'legacy' => ApkEnhancementState.legacy,
      'conflict' => ApkEnhancementState.conflict,
      'unsupported' => ApkEnhancementState.unsupported,
      'denied' => ApkEnhancementState.denied,
      'error' => ApkEnhancementState.error,
      _ => throw _invalidApkHandler,
    };
  }
}
