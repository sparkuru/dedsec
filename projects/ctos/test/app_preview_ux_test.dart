import 'package:ctos/app_manager/api.dart';
import 'package:ctos/app_manager/preview_page.dart';
import 'package:ctos/ui/ctos_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _appMap({
  String label = '示例应用',
  String version = '1.2.3',
  int versionCode = 10,
  List<String> certs = const ['OLD'],
  List<String> pastCerts = const [],
  List<String> permissions = const ['p.old', 'p.keep'],
}) => {
  'package': 'com.example.demo',
  'label': label,
  'version': version,
  'versionCode': versionCode,
  'uid': 10001,
  'system': false,
  'source': '应用商店',
  'certs': certs,
  'pastCerts': pastCerts,
  'permissions': permissions,
  'granted': ['p.keep'],
};

Map<String, dynamic> _previewMap({
  String token = 'tok-ux',
  String label = '示例应用',
  Map<String, dynamic>? installed,
  String version = '2.0.0',
  int versionCode = 20,
  String signature = '签名一致',
  String compatibility = '与当前系统兼容',
  bool? signatureValid,
  bool? signatureCompatible,
  bool? compatible,
  bool rootAvailable = true,
  List<String> certs = const ['OLD'],
  List<String> permissions = const ['p.new', 'p.keep'],
}) => {
  ..._appMap(
    label: label,
    version: version,
    versionCode: versionCode,
    certs: certs,
  ),
  'token': token,
  'installed': installed,
  'signature': signature,
  'compatibility': compatibility,
  if (signatureValid != null) 'signatureValid': signatureValid,
  if (signatureCompatible != null)
    'signatureCompatible': signatureCompatible,
  if (compatible != null) 'compatible': compatible,
  'rootAvailable': rootAvailable,
  'minSdk': 26,
  'abis': ['arm64-v8a'],
  'size': 1572864,
  'permissions': permissions,
  'granted': [],
};

ApkPreview _preview(Map<String, dynamic> map) => ApkPreview.fromMap(map);

Widget _app(Widget home) =>
    MaterialApp(theme: CtosTheme.dark(), home: home);

Finder _scrollable() => find
    .descendant(
      of: find.byKey(const PageStorageKey('apk-preview-scroll')),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(target, 200, scrollable: _scrollable());
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void _mockApps(
  Future<Object?> Function(MethodCall call) handler, {
  List<MethodCall>? calls,
}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(appsChannel, (call) async {
    calls?.add(call);
    return handler(call);
  });
  addTearDown(() => messenger.setMockMethodCallHandler(appsChannel, null));
}

void _useTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('preview surfaces verdict, version and permissions first', (
    tester,
  ) async {
    _useTallView(tester);
    _mockApps((call) async => null);
    const signature = '签名不一致：证书不同且没有有效的签名轮换历史，不能覆盖安装';
    const compatibility = '兼容当前设备（最低 API 26，ABI arm64-v8a）';

    await tester.pumpWidget(
      _app(
        ApkPreviewPage(
          preview: _preview(
            _previewMap(
              installed: _appMap(),
              signature: signature,
              compatibility: compatibility,
              signatureValid: true,
              signatureCompatible: false,
              compatible: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('apk-preview-verdict')), findsOneWidget);
    expect(find.text('不能覆盖安装'), findsOneWidget);
    expect(find.text('请选择与已安装应用同签名的 APK。'), findsOneWidget);
    expect(find.text('未通过'), findsOneWidget);
    expect(find.text(signature), findsNothing);
    expect(
      find.textContaining('升级 · 1.2.3 (10) → 2.0.0 (20)'),
      findsOneWidget,
    );
    expect(find.text('权限变化'), findsOneWidget);
    expect(find.text('新增 1 项，移除 1 项。'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('apk-preview-verdict'))).dy,
      lessThan(tester.getTopLeft(find.text('权限变化')).dy),
    );
    expect(
      tester.getTopLeft(find.text('权限变化')).dy,
      lessThan(tester.getTopLeft(find.text('技术参数')).dy),
    );

    await _scrollTo(tester, find.text('检查详情'));
    await tester.tap(find.text('检查详情'));
    await tester.pumpAndSettle();
    expect(find.text(signature), findsOneWidget);
    expect(find.text(compatibility), findsOneWidget);
    expect(find.text('OLD'), findsNWidgets(2));
    expect(find.byTooltip('复制证书'), findsNWidgets(2));

    await _scrollTo(tester, find.byKey(const Key('apk-install-system')));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('apk-install-system')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('apk-install-root')))
          .onPressed,
      isNull,
    );
    await _scrollTo(tester, find.byKey(const Key('apk-pick-another')));
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('apk-pick-another')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('preview does not guess conflict when check fields are missing', (
    tester,
  ) async {
    _useTallView(tester);
    _mockApps((call) async => null);

    await tester.pumpWidget(
      _app(
        ApkPreviewPage(
          preview: _preview(
            _previewMap(
              installed: _appMap(),
              signature: '签名不一致：证书不同且没有有效的签名轮换历史，不能覆盖安装',
              compatibility: '不兼容：APK 最低需要 Android API 35，当前设备为 API 30',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('部分检查信息未提供'), findsOneWidget);
    expect(find.text('不能覆盖安装'), findsNothing);
    expect(find.text('无法安装'), findsNothing);
    expect(find.textContaining('检查通过'), findsNothing);

    await _scrollTo(tester, find.byKey(const Key('apk-install-system')));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('apk-install-system')))
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('apk-install-root')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('blocked preview keeps reselect and replaces on new pick', (
    tester,
  ) async {
    _useTallView(tester);
    final calls = <MethodCall>[];
    _mockApps((call) async {
      if (call.method == 'pick') {
        return _previewMap(
          token: 'tok-new',
          installed: _appMap(),
          signature: '签名一致（新选择）',
          compatibility: '与当前系统兼容',
          signatureValid: true,
          signatureCompatible: true,
          compatible: true,
        );
      }
      return null;
    }, calls: calls);

    await tester.pumpWidget(
      _app(
        ApkPreviewPage(
          preview: _preview(
            _previewMap(
              installed: _appMap(),
              signatureValid: true,
              signatureCompatible: false,
              compatible: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('不能覆盖安装'), findsOneWidget);

    await _scrollTo(tester, find.byKey(const Key('apk-pick-another')));
    await tester.tap(find.byKey(const Key('apk-pick-another')));
    await tester.pumpAndSettle();

    expect(find.text('可以尝试升级覆盖'), findsOneWidget);
    await _scrollTo(tester, find.text('检查详情'));
    await tester.tap(find.text('检查详情'));
    await tester.pumpAndSettle();
    expect(find.text('签名一致（新选择）'), findsOneWidget);
    expect(calls.where((call) => call.method == 'install'), isEmpty);
    expect(
      calls.where((call) => call.method == 'discard').single.arguments,
      {'token': 'tok-ux'},
    );
  });

  testWidgets('same version conflict hides duplicate permission card and expands details', (
    tester,
  ) async {
    _useTallView(tester);
    _mockApps((call) async => null);
    const signature = '签名不一致：证书不同且没有有效的签名轮换历史，不能覆盖安装';
    const compatibility = '与当前系统兼容';
    const permissions = ['p.old', 'p.keep'];
    final installed = _appMap(
      version: '2.0.0',
      versionCode: 20,
      certs: const ['OLD'],
      pastCerts: const ['PAST'],
      permissions: permissions,
    );

    await tester.pumpWidget(
      _app(
        ApkPreviewPage(
          preview: _preview(
            _previewMap(
              installed: installed,
              version: '2.0.0',
              versionCode: 20,
              certs: const ['NEW'],
              permissions: permissions,
              signature: signature,
              compatibility: compatibility,
              signatureValid: true,
              signatureCompatible: false,
              compatible: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const Key('apk-preview-verdict')),
        matching: find.byType(Card),
      ),
      findsOneWidget,
    );
    expect(find.text('不能覆盖安装'), findsOneWidget);
    expect(find.text('请选择与已安装应用同签名的 APK。'), findsOneWidget);
    expect(find.text('签名不一致'), findsOneWidget);
    expect(find.textContaining('同版 · 2.0.0 (20)'), findsOneWidget);
    expect(find.textContaining('→'), findsNothing);
    expect(find.text('权限变化'), findsNothing);
    expect(find.text('权限声明无变化。'), findsNothing);
    expect(find.text('无变化'), findsOneWidget);
    expect(find.text(signature), findsNothing);
    expect(find.text('OLD'), findsNothing);
    expect(find.text('PAST'), findsNothing);
    expect(find.text('NEW'), findsNothing);

    await _scrollTo(tester, find.text('检查详情'));
    await tester.tap(find.text('检查详情'));
    await tester.pumpAndSettle();
    expect(find.text(signature), findsOneWidget);
    expect(find.text(compatibility), findsOneWidget);
    expect(find.text('已安装历史证书'), findsOneWidget);
    expect(find.text('OLD'), findsOneWidget);
    expect(find.text('PAST'), findsOneWidget);
    expect(find.text('NEW'), findsOneWidget);
    expect(find.byTooltip('复制证书'), findsNWidgets(3));

    await _scrollTo(tester, find.byKey(const Key('apk-install-system')));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('apk-install-system')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('apk-install-root')))
          .onPressed,
      isNull,
    );
    await _scrollTo(tester, find.byKey(const Key('apk-pick-another')));
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('apk-pick-another')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('blocked preview without root does not claim system-only install', (
    tester,
  ) async {
    _useTallView(tester);
    _mockApps((call) async => null);
    await tester.pumpWidget(
      _app(
        ApkPreviewPage(
          preview: _preview(
            _previewMap(
              installed: _appMap(),
              rootAvailable: false,
              signatureValid: true,
              signatureCompatible: false,
              compatible: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('不能覆盖安装'), findsOneWidget);
    expect(find.byKey(const Key('apk-install-root')), findsNothing);
    await _scrollTo(tester, find.byKey(const Key('apk-pick-another')));
    expect(find.text('未检测到已授权的 Root。'), findsOneWidget);
    expect(find.text('未检测到已授权的 Root，仅可使用系统安装。'), findsNothing);
  });

  testWidgets('preview warns downgrade may be rejected without promising', (
    tester,
  ) async {
    _useTallView(tester);
    _mockApps((call) async => null);

    await tester.pumpWidget(
      _app(
        ApkPreviewPage(
          preview: _preview(
            _previewMap(
              installed: _appMap(versionCode: 30),
              signatureValid: true,
              signatureCompatible: true,
              compatible: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('降级可能被拒绝'), findsOneWidget);
    expect(find.textContaining('可以尝试'), findsNothing);
    expect(find.textContaining('降级 ·'), findsOneWidget);
  });

  testWidgets('blocked preview stays usable on narrow dark large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    _mockApps((call) async => null);

    await tester.pumpWidget(
      _app(
        ApkPreviewPage(
          preview: _preview(
            _previewMap(
              installed: _appMap(),
              signatureValid: true,
              signatureCompatible: false,
              compatible: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('apk-preview-verdict')), findsOneWidget);
    expect(find.text('不能覆盖安装'), findsOneWidget);

    await _scrollTo(tester, find.byKey(const Key('apk-install-system')));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('apk-install-system')))
          .onPressed,
      isNull,
    );
    await _scrollTo(tester, find.byKey(const Key('apk-pick-another')));
    expect(
      find.byKey(const Key('apk-pick-another')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'permission grant round trip retries the original token once',
    (tester) async {
      _useTallView(tester);
      final calls = <MethodCall>[];
      var installCalls = 0;
      var statusCalls = 0;
      var settingsCalls = 0;
      _mockApps((call) async {
        calls.add(call);
        switch (call.method) {
          case 'install':
            installCalls++;
            return installCalls == 1
                ? {
                    'ok': false,
                    'message': '需要允许 ctOS 安装未知来源应用。',
                    'code': 'PERMISSION_REQUIRED',
                  }
                : {
                    'ok': true,
                    'message': '系统安装已发起。',
                    'code': 'OK',
                  };
          case 'openInstallPermissionSettings':
            settingsCalls++;
            return true;
          case 'apkHandlerStatus':
            statusCalls++;
            return {
              'state': 'unknown',
              'candidate': null,
              'canInstall': true,
              'label': null,
            };
        }
        return null;
      });

      await tester.pumpWidget(
        _app(ApkPreviewPage(preview: _preview(_previewMap(token: 'original')))),
      );
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.byKey(const Key('apk-install-system')));
      await tester.tap(find.byKey(const Key('apk-install-system')));
      await tester.pumpAndSettle();

      expect(installCalls, 1);
      expect(settingsCalls, 1);
      expect(statusCalls, 0);
      expect(
        find.byKey(const Key('apk-install-permission-required')),
        findsOneWidget,
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(statusCalls, 1);
      expect(installCalls, 2);
      expect(
        calls
            .where((call) => call.method == 'install')
            .map((call) => (call.arguments as Map)['token']),
        ['original', 'original'],
      );
      expect(find.text('系统安装已发起。'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(statusCalls, 1);
      expect(installCalls, 2);
    },
  );

  testWidgets('denying install access keeps a manual settings retry', (
    tester,
  ) async {
    _useTallView(tester);
    var installCalls = 0;
    var statusCalls = 0;
    var settingsCalls = 0;
    _mockApps((call) async {
      switch (call.method) {
        case 'install':
          installCalls++;
          return {
            'ok': false,
            'message': '需要允许 ctOS 安装未知来源应用。',
            'code': 'PERMISSION_REQUIRED',
          };
        case 'openInstallPermissionSettings':
          settingsCalls++;
          return true;
        case 'apkHandlerStatus':
          statusCalls++;
          return {
            'state': 'unknown',
            'candidate': null,
            'canInstall': false,
            'label': null,
          };
      }
      return null;
    });

    await tester.pumpWidget(
      _app(ApkPreviewPage(preview: _preview(_previewMap(token: 'denied')))),
    );
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byKey(const Key('apk-install-system')));
    await tester.tap(find.byKey(const Key('apk-install-system')));
    await tester.pumpAndSettle();
    expect(settingsCalls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(statusCalls, 1);
    expect(installCalls, 1);
    expect(find.text('尚未允许 ctOS 安装未知来源应用，可稍后重试。'), findsOneWidget);

    await tester.tap(
      find.byKey(const Key('apk-open-install-permission-settings')),
    );
    await tester.pumpAndSettle();
    expect(settingsCalls, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(statusCalls, 2);
    expect(installCalls, 1);
  });

  testWidgets(
    'replacing the preview while settings are open drops the old token',
    (tester) async {
      _useTallView(tester);
      final installedTokens = <String>[];
      var statusCalls = 0;
      _mockApps((call) async {
        switch (call.method) {
          case 'install':
            installedTokens.add(
              (call.arguments as Map<Object?, Object?>)['token'] as String,
            );
            return {
              'ok': false,
              'message': '需要允许 ctOS 安装未知来源应用。',
              'code': 'PERMISSION_REQUIRED',
            };
          case 'openInstallPermissionSettings':
            return true;
          case 'apkHandlerStatus':
            statusCalls++;
            return {
              'state': 'unknown',
              'candidate': null,
              'canInstall': true,
              'label': null,
            };
          case 'pick':
            return _previewMap(token: 'replacement', label: '替换应用');
          case 'importProgress':
            return null;
        }
        return null;
      });

      await tester.pumpWidget(
        _app(
          ApkPreviewPage(
            preview: _preview(_previewMap(token: 'original')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.byKey(const Key('apk-install-system')));
      await tester.tap(find.byKey(const Key('apk-install-system')));
      await tester.pumpAndSettle();
      expect(installedTokens, ['original']);

      await _scrollTo(tester, find.byKey(const Key('apk-pick-another')));
      await tester.tap(find.byKey(const Key('apk-pick-another')));
      await tester.pumpAndSettle();
      expect(find.text('替换应用'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.inactive,
      );
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await tester.pumpAndSettle();
      expect(statusCalls, 0);
      expect(installedTokens, ['original']);
    },
  );
}
