import 'package:ctos/app_manager/api.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _app({
  String package = 'com.example.demo',
  String label = '示例应用',
  String version = '1.0.0',
  int versionCode = 10,
  int uid = 10001,
  bool system = false,
  String source = '应用商店',
  List<String>? certs = const ['AA:BB'],
  List<String>? pastCerts,
  List<String>? permissions = const ['android.permission.INTERNET'],
  List<String>? granted = const ['android.permission.INTERNET'],
}) => {
  'package': package,
  'label': label,
  'version': version,
  'versionCode': versionCode,
  'uid': uid,
  'system': system,
  'source': source,
  if (certs != null) 'certs': certs,
  if (pastCerts != null) 'pastCerts': pastCerts,
  if (permissions != null) 'permissions': permissions,
  if (granted != null) 'granted': granted,
};

Map<String, dynamic> _preview({
  Map<String, dynamic>? installed,
  String token = 'tok-1',
  String signature = '签名一致',
  String compatibility = '兼容当前系统',
  bool signatureValid = true,
  bool signatureCompatible = true,
  bool compatible = true,
  bool rootAvailable = true,
  int minSdk = 26,
  List<String> abis = const ['arm64-v8a'],
  int size = 1024,
  List<String>? pastCerts,
}) => {
  ..._app(version: '2.0.0', versionCode: 20, pastCerts: pastCerts),
  'token': token,
  'installed': installed,
  'signature': signature,
  'compatibility': compatibility,
  'signatureValid': signatureValid,
  'signatureCompatible': signatureCompatible,
  'compatible': compatible,
  'rootAvailable': rootAvailable,
  'minSdk': minSdk,
  'abis': abis,
  'size': size,
};

Map<String, dynamic> _progress({
  String id = 'import-1',
  bool pick = true,
  int bytes = 1024,
  int total = -1,
  String stage = 'copy',
}) => {
  'id': id,
  'pick': pick,
  'bytes': bytes,
  'total': total,
  'stage': stage,
};

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('parses app summaries and previews without JSON', () {
    final summary = ManagedApp.fromMap(_app(certs: null, permissions: null, granted: null));
    expect(summary.package, 'com.example.demo');
    expect(summary.title, '示例应用');
    expect(summary.versionText, '1.0.0 (10)');
    expect(summary.certs, isEmpty);
    expect(summary.pastCerts, isEmpty);
    expect(summary.permissions, isEmpty);
    expect(summary.granted, isEmpty);

    final rotated = ManagedApp.fromMap(
      _app(certs: ['AA:BB'], pastCerts: ['00:11']),
    );
    expect(rotated.certs, ['AA:BB']);
    expect(rotated.pastCerts, ['00:11']);

    final preview = ApkPreview.fromMap(
      _preview(
        pastCerts: ['11:22'],
        installed: _app(
          version: '0.9.0',
          versionCode: 9,
          pastCerts: ['00:11'],
        ),
      ),
    );
    expect(preview.token, 'tok-1');
    expect(preview.app.pastCerts, ['11:22']);
    expect(preview.installed?.versionCode, 9);
    expect(preview.installed?.pastCerts, ['00:11']);
    expect(preview.signature, '签名一致');
    expect(preview.compatibility, '兼容当前系统');
    expect(preview.signatureValid, isTrue);
    expect(preview.signatureCompatible, isTrue);
    expect(preview.compatible, isTrue);
    expect(preview.rootAvailable, isTrue);
    expect(preview.minSdk, 26);
    expect(preview.abis, ['arm64-v8a']);
    expect(preview.size, 1024);

    final fresh = ApkPreview.fromMap(_preview(installed: null));
    expect(fresh.installed, isNull);

    final flagged = ApkPreview.fromMap(
      _preview(
        signatureValid: false,
        signatureCompatible: false,
        compatible: false,
      ),
    );
    expect(flagged.signatureValid, isFalse);
    expect(flagged.signatureCompatible, isFalse);
    expect(flagged.compatible, isFalse);

    final absent = ApkPreview.fromMap({
      ..._preview(),
    }..removeWhere(
        (key, _) =>
            key == 'signatureValid' ||
            key == 'signatureCompatible' ||
            key == 'compatible',
      ));
    expect(absent.signatureValid, isNull);
    expect(absent.signatureCompatible, isNull);
    expect(absent.compatible, isNull);
  });

  test('rejects malformed app and preview payloads', () {
    expect(() => ManagedApp.fromMap(null), throwsFormatException);
    expect(
      () => ManagedApp.fromMap({..._app(), 'versionCode': '10'}),
      throwsFormatException,
    );
    expect(
      () => ManagedApp.fromMap({..._app(), 'uid': -1}),
      throwsFormatException,
    );
    expect(
      () => ManagedApp.fromMap({..._app(), 'system': 'false'}),
      throwsFormatException,
    );
    expect(
      () => ManagedApp.fromMap({..._app(), 'permissions': ['ok', 3]}),
      throwsFormatException,
    );
    expect(
      () => ManagedApp.fromMap({..._app(), 'pastCerts': 'AA:BB'}),
      throwsFormatException,
    );
    expect(
      () => ManagedApp.fromMap({
        ..._app(),
        'pastCerts': ['AA:BB', 1],
      }),
      throwsFormatException,
    );
    expect(
      () => ApkPreview.fromMap({..._preview(), 'token': ''}),
      throwsFormatException,
    );
    expect(
      () => ApkPreview.fromMap({..._preview(), 'size': -1}),
      throwsFormatException,
    );
    expect(
      () => ApkPreview.fromMap({..._preview(), 'rootAvailable': null}),
      throwsFormatException,
    );
    expect(
      () => ApkPreview.fromMap({..._preview(), 'installed': {'package': 'x'}}),
      throwsFormatException,
    );
    expect(
      () => ApkPreview.fromMap({..._preview(), 'signatureValid': 'true'}),
      throwsFormatException,
    );
    expect(
      () => ApkPreview.fromMap({..._preview(), 'signatureCompatible': 1}),
      throwsFormatException,
    );
    expect(
      ApkPreview.fromMap({..._preview(), 'compatible': null}).compatible,
      isNull,
    );
  });

  test('parses and rejects malformed APK import progress', () {
    final progress = ApkImportProgress.fromMap(
      _progress(pick: false, bytes: 2 * 1024 * 1024, total: 4 * 1024 * 1024),
    );
    expect(progress.id, 'import-1');
    expect(progress.pick, isFalse);
    expect(progress.bytes, 2 * 1024 * 1024);
    expect(progress.total, 4 * 1024 * 1024);
    expect(progress.stage, ApkImportStage.copy);
    expect(
      ApkImportProgress.fromMap(_progress(stage: 'confirm')).stage,
      ApkImportStage.confirm,
    );

    expect(() => ApkImportProgress.fromMap(null), throwsFormatException);
    expect(
      () => ApkImportProgress.fromMap({..._progress(), 'id': ''}),
      throwsFormatException,
    );
    expect(
      () => ApkImportProgress.fromMap({..._progress(), 'pick': 'yes'}),
      throwsFormatException,
    );
    expect(
      () => ApkImportProgress.fromMap(_progress(bytes: -1)),
      throwsFormatException,
    );
    expect(
      () => ApkImportProgress.fromMap(_progress(total: -2)),
      throwsFormatException,
    );
    expect(
      () => ApkImportProgress.fromMap(_progress(stage: 'install')),
      throwsFormatException,
    );
  });

  test('computes version relation and permission changes in Dart', () {
    final incoming = ManagedApp.fromMap(
      _app(version: '2.0.0', versionCode: 20),
    );
    expect(compareVersions(null, incoming).label, '新装');
    expect(
      compareVersions(
        ManagedApp.fromMap(_app(versionCode: 10)),
        incoming,
      ).label,
      '升级',
    );
    expect(
      compareVersions(
        ManagedApp.fromMap(_app(versionCode: 20)),
        incoming,
      ).label,
      '同版',
    );
    expect(
      compareVersions(
        ManagedApp.fromMap(_app(versionCode: 30)),
        incoming,
      ).label,
      '降级',
    );

    final before = ManagedApp.fromMap(
      _app(permissions: ['b', 'a', 'old']),
    );
    final after = ManagedApp.fromMap(
      _app(permissions: ['b', 'c', 'a']),
    );
    final changed = comparePermissions(before, after);
    expect(changed.isNew, isFalse);
    expect(changed.added, ['c']);
    expect(changed.removed, ['old']);
    expect(changed.declared, ['a', 'b', 'c']);

    final fresh = comparePermissions(null, after);
    expect(fresh.isNew, isTrue);
    expect(fresh.added, isEmpty);
    expect(fresh.removed, isEmpty);
    expect(fresh.declared, ['a', 'b', 'c']);

    final same = comparePermissions(after, after);
    expect(same.unchanged, isTrue);
  });

  test('maps operation results and error codes', () {
    final result = AppOperationResult.fromMap({
      'ok': false,
      'message': '启用了签名轮换。',
      'code': 'APPS_NOT_INSTALLED',
    });
    expect(result.ok, isFalse);
    expect(result.message, '启用了签名轮换。');
    expect(result.code, 'APPS_NOT_INSTALLED');
    expect(isCancelledResult(result), isFalse);

    expect(
      isCancelledResult(
        const AppOperationResult(
          ok: false,
          message: '',
          code: 'USER_CANCELED',
        ),
      ),
      isTrue,
    );
    expect(isCancelledCode('CANCELLED'), isTrue);
    expect(isCancelledCode('USER_CANCELED'), isTrue);
    expect(isTokenRejectedCode('TOKEN_EXPIRED'), isTrue);
    expect(isTokenRejectedCode('TOKEN_UNKNOWN'), isTrue);
    expect(isTokenRejectedCode('APPS_TOKEN_EXPIRED'), isTrue);
    expect(isTokenRejectedCode('APPS_STALE_SNAPSHOT'), isTrue);
    expect(isTokenRejectedCode('APPS_TOKEN_INVALID'), isTrue);
    expect(isTokenRejectedCode('APPS_INSTALL_FAILED'), isFalse);
    expect(isTokenRejectedCode('INVALID_APK'), isFalse);

    final error = PlatformException(
      code: 'APPS_URI_PERMISSION',
      message: '无法读取所选 APK，请重新选择。',
    );
    expect(appManagerError(error), '无法读取所选 APK，请重新选择。');
    expect(
      appManagerError(PlatformException(code: 'APPS_TOKEN_EXPIRED')),
      'APK 预览已过期，请重新选择 APK。',
    );
    expect(
      appManagerError(PlatformException(code: 'TOKEN_EXPIRED')),
      'APK 预览已过期，请重新选择 APK。',
    );
    expect(
      appManagerError(PlatformException(code: 'PERMISSION_DENIED')),
      '权限不足或未获授权，请重新选择 APK 后重试。',
    );
    expect(appManagerError(MissingPluginException()), '当前版本不支持应用管理。');
    expect(AppOperationResult.fromError(error).code, 'APPS_URI_PERMISSION');
    expect(AppOperationResult.fromError(error).message, '无法读取所选 APK，请重新选择。');
  });

  test('formats sizes', () {
    expect(formatAppSize(0), '0 B');
    expect(formatAppSize(1023), '1023 B');
    expect(formatAppSize(1024), '1.0 KB');
    expect(formatAppSize(1572864), '1.5 MB');
    expect(formatAppSize(1073741824), '1.0 GB');
  });

  test('channel calls use exact methods and maps', () async {
    final calls = <MethodCall>[];
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(appsChannel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'list':
          return [_app()];
        case 'detail':
          return _app(label: '详情应用');
        case 'pick':
          return _preview();
        case 'pending':
          return null;
        case 'importProgress':
          return _progress(stage: 'check');
        case 'cancelImport':
          return true;
        case 'continueImport':
          return false;
        case 'install':
          return {'ok': true, 'message': '安装完成。', 'code': 'OK'};
        case 'uninstall':
          return {'ok': false, 'message': '用户已取消。', 'code': 'CANCELED'};
        case 'discard':
          return null;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(appsChannel, null),
    );

    const api = AppManagerApi();
    expect((await api.list()).single.label, '示例应用');
    expect((await api.detail('com.example.demo')).label, '详情应用');
    expect((await api.pick())?.token, 'tok-1');
    expect(await api.pending(), isNull);
    expect((await api.importProgress())?.stage, ApkImportStage.check);
    expect(await api.cancelImport('import-1'), isTrue);
    expect(await api.continueImport('import-1'), isFalse);
    expect((await api.install('tok-1', root: true)).ok, isTrue);
    final uninstall = await api.uninstall('com.example.demo');
    expect(uninstall.code, 'CANCELED');
    await api.discard('tok-1');

    expect(calls.map((call) => call.method), [
      'list',
      'detail',
      'pick',
      'pending',
      'importProgress',
      'cancelImport',
      'continueImport',
      'install',
      'uninstall',
      'discard',
    ]);
    expect(calls[1].arguments, {'package': 'com.example.demo'});
    expect(calls[4].arguments, null);
    expect(calls[5].arguments, {'id': 'import-1'});
    expect(calls[6].arguments, {'id': 'import-1'});
    expect(calls[7].arguments, {'token': 'tok-1', 'root': true});
    expect(calls[8].arguments, {'package': 'com.example.demo'});
    expect(calls[9].arguments, {'token': 'tok-1'});
  });
}
