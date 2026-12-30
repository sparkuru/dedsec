import 'dart:async';
import 'dart:convert';

import 'package:ctos/app_manager/api.dart';
import 'package:ctos/app_manager/detail_page.dart';
import 'package:ctos/app_manager/page.dart';
import 'package:ctos/app_manager/preview_page.dart';
import 'package:ctos/main.dart';
import 'package:ctos/ui/ctos_theme.dart';
import 'package:ctos/workbench/controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/root_navigation.dart';

Map<String, dynamic> _appMap({
  String package = 'com.example.demo',
  String label = '示例应用',
  String version = '1.0.0',
  int versionCode = 10,
  int uid = 10001,
  bool system = false,
  String source = '应用商店',
  List<String> certs = const ['AA:BB:CC'],
  List<String> permissions = const ['android.permission.INTERNET'],
  List<String> granted = const ['android.permission.INTERNET'],
}) => {
  'package': package,
  'label': label,
  'version': version,
  'versionCode': versionCode,
  'uid': uid,
  'system': system,
  'source': source,
  'certs': certs,
  'permissions': permissions,
  'granted': granted,
};

Map<String, dynamic> _summaryApp(Map<String, dynamic> app) =>
    Map<String, dynamic>.from(app)
      ..remove('certs')
      ..remove('permissions')
      ..remove('granted');

Map<String, dynamic> _previewMap({
  String package = 'com.example.demo',
  String label = '示例应用',
  String version = '2.0.0',
  int versionCode = 20,
  int uid = 10001,
  bool system = false,
  String source = '文件选择',
  List<String> certs = const ['AA:BB:CC'],
  List<String> permissions = const [
    'android.permission.INTERNET',
    'android.permission.CAMERA',
  ],
  List<String> granted = const [],
  Map<String, dynamic>? installed,
  String token = 'tok-1',
  String signature = '签名一致',
  String compatibility = '与当前系统兼容',
  bool rootAvailable = true,
  int minSdk = 26,
  List<String> abis = const ['arm64-v8a', 'armeabi-v7a'],
  int size = 1572864,
}) => {
  ..._appMap(
    package: package,
    label: label,
    version: version,
    versionCode: versionCode,
    uid: uid,
    system: system,
    source: source,
    certs: certs,
    permissions: permissions,
    granted: granted,
  ),
  'token': token,
  'installed': installed,
  'signature': signature,
  'compatibility': compatibility,
  'rootAvailable': rootAvailable,
  'minSdk': minSdk,
  'abis': abis,
  'size': size,
};

ApkPreview _preview({
  String package = 'com.example.demo',
  String label = '示例应用',
  String version = '2.0.0',
  int versionCode = 20,
  Map<String, dynamic>? installed,
  String token = 'tok-1',
  String signature = '签名一致',
  String compatibility = '与当前系统兼容',
  bool rootAvailable = true,
  int minSdk = 26,
  List<String> abis = const ['arm64-v8a', 'armeabi-v7a'],
  int size = 1572864,
  List<String> permissions = const [
    'android.permission.INTERNET',
    'android.permission.CAMERA',
  ],
}) => ApkPreview.fromMap(
  _previewMap(
    package: package,
    label: label,
    version: version,
    versionCode: versionCode,
    installed: installed,
    token: token,
    signature: signature,
    compatibility: compatibility,
    rootAvailable: rootAvailable,
    minSdk: minSdk,
    abis: abis,
    size: size,
    permissions: permissions,
  ),
);

Widget _app(Widget home) =>
    MaterialApp(theme: CtosTheme.dark(), home: home);

void _useTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _mockShell() async {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('ctos/terminal'),
    (_) async => null,
  );
  messenger.setMockMethodCallHandler(native, (call) async {
    switch (call.method) {
      case 'rootAuto':
        return jsonEncode({'root': false, 'attempted': false});
      case 'snapshot':
        return jsonEncode({
          'root': false,
          'networks': [],
          'kernel': {
            'source': 'test',
            'elapsed': 1000,
            'interfaces': [],
            'routes': '',
          },
        });
      case 'deviceSnapshot':
        return jsonEncode({});
      case 'pythonCatalog':
        return jsonEncode({'scripts': []});
    }
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(native, null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('ctos/terminal'),
      null,
    );
  });
}

void _mockApps(
  Future<Object?> Function(MethodCall call) handler, {
  List<MethodCall>? calls,
}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(appsChannel, (call) async {
    if (call.method == 'apkHandlerStatus') {
      return {
        'state': 'unknown',
        'candidate': null,
        'canInstall': null,
        'label': null,
        'enabled': true,
        'enhancementSupported': false,
        'enhancementCleanupOnly': false,
      };
    }
    if (call.method == 'openApkHandlerSettings') return true;
    calls?.add(call);
    return handler(call);
  });
  addTearDown(() => messenger.setMockMethodCallHandler(appsChannel, null));
}

Finder _scrollableOf(String key) => find
    .descendant(
      of: find.byKey(PageStorageKey(key)),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _scrollTo(
  WidgetTester tester,
  Finder target,
  String key,
) async {
  await tester.scrollUntilVisible(target, 200, scrollable: _scrollableOf(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('lists user apps, filters and opens full app detail', (
    tester,
  ) async {
    _useTallView(tester);
    final calls = <MethodCall>[];
    final detail = _appMap(
      package: 'com.example.notes',
      label: '便签',
      version: '1.2.3',
      versionCode: 123,
      uid: 10123,
      source: '应用商店',
      certs: ['AA:BB'],
      permissions: ['android.permission.CAMERA', 'android.permission.INTERNET'],
      granted: ['android.permission.INTERNET'],
    );
    final system = _appMap(
      package: 'com.android.settings',
      label: '系统设置',
      version: '16',
      versionCode: 16000,
      uid: 1000,
      system: true,
      source: '',
      certs: [],
      permissions: [],
      granted: [],
    );
    _mockApps((call) async {
      if (call.method == 'list') return [_summaryApp(detail), _summaryApp(system)];
      if (call.method == 'detail') return detail;
      return null;
    }, calls: calls);

    await tester.pumpWidget(_app(const AppManagerPage()));
    await tester.pumpAndSettle();
    expect(find.text('便签'), findsOneWidget);
    expect(find.text('系统设置'), findsNothing);
    expect(find.text('系统'), findsNothing);
    expect(find.textContaining('版本 1.2.3 (123) · UID 10123'), findsOneWidget);
    expect(find.textContaining('来源 应用商店'), findsNothing);
    expect(find.text('显示 1 / 2 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-filter-system')));
    await tester.pump();
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('系统'), findsOneWidget);
    expect(find.text('共 2 个应用'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('app-search')), 'settings');
    await tester.pump();
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('便签'), findsNothing);
    expect(find.textContaining('显示 1 / 2 个应用'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('app-search')), '无此应用');
    await tester.pump();
    expect(find.text('没有匹配的应用。'), findsOneWidget);

    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pump();
    expect(find.text('便签'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-com.example.notes')));
    await tester.pumpAndSettle();
    expect(find.text('应用详情'), findsOneWidget);
    expect(find.textContaining('1.2.3 (123)'), findsOneWidget);
    expect(find.textContaining('10123'), findsOneWidget);
    expect(find.text('应用商店'), findsOneWidget);
    expect(calls.last.method, 'detail');
    expect(calls.last.arguments, {'package': 'com.example.notes'});

    await _scrollTo(tester, find.textContaining('AA:BB'), 'app-detail-scroll');
    expect(find.textContaining('AA:BB'), findsOneWidget);
    await _scrollTo(
      tester,
      find.textContaining('android.permission.CAMERA'),
      'app-detail-scroll',
    );
    expect(find.textContaining('android.permission.CAMERA'), findsOneWidget);
    expect(find.text('已授权'), findsOneWidget);
    expect(find.text('未授权'), findsOneWidget);
    await _scrollTo(
      tester,
      find.byKey(const Key('app-uninstall')),
      'app-detail-scroll',
    );
    expect(
      tester.widget<OutlinedButton>(find.byKey(const Key('app-uninstall'))).onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('list categories default third-party and multi-select all', (
    tester,
  ) async {
    _useTallView(tester);
    _mockApps((call) async {
      if (call.method == 'list') {
        return [
          _summaryApp(_appMap(package: 'com.example.alpha', label: '阿尔法')),
          _summaryApp(_appMap(package: 'com.example.beta', label: '贝塔')),
          _summaryApp(
            _appMap(
              package: 'com.android.settings',
              label: '系统设置',
              system: true,
              source: '',
              certs: [],
              permissions: [],
              granted: [],
            ),
          ),
        ];
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppManagerPage()));
    await tester.pumpAndSettle();
    bool selected(String key) =>
        tester.widget<FilterChip>(find.byKey(Key(key))).selected;
    expect(selected('app-filter-all'), isFalse);
    expect(selected('app-filter-third-party'), isTrue);
    expect(selected('app-filter-system'), isFalse);
    expect(find.text('阿尔法'), findsOneWidget);
    expect(find.text('贝塔'), findsOneWidget);
    expect(find.text('系统设置'), findsNothing);
    expect(find.text('显示 2 / 3 个应用'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('app-filter-all')),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('app-filter-third-party')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('app-filter-system')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('app-filter-system')));
    await tester.pump();
    expect(selected('app-filter-all'), isTrue);
    expect(selected('app-filter-third-party'), isTrue);
    expect(selected('app-filter-system'), isTrue);
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('共 3 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-filter-third-party')));
    await tester.pump();
    expect(selected('app-filter-all'), isFalse);
    expect(selected('app-filter-third-party'), isFalse);
    expect(selected('app-filter-system'), isTrue);
    expect(find.text('阿尔法'), findsNothing);
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('显示 1 / 3 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-filter-system')));
    await tester.pump();
    expect(selected('app-filter-all'), isFalse);
    expect(selected('app-filter-third-party'), isFalse);
    expect(selected('app-filter-system'), isFalse);
    expect(find.text('阿尔法'), findsNothing);
    expect(find.text('系统设置'), findsNothing);
    expect(find.text('显示 0 / 3 个应用'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('app-search')))
          .decoration!
          .hintText,
      '搜索应用名称、包名或版本',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('app-empty-filtered')),
        matching: find.text('请选择应用分类'),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('pick-apk'))).onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('app-filter-all')));
    await tester.pump();
    expect(selected('app-filter-all'), isTrue);
    expect(selected('app-filter-third-party'), isTrue);
    expect(selected('app-filter-system'), isTrue);
    expect(find.text('阿尔法'), findsOneWidget);
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('共 3 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-filter-all')));
    await tester.pump();
    expect(selected('app-filter-all'), isFalse);
    expect(selected('app-filter-third-party'), isFalse);
    expect(selected('app-filter-system'), isFalse);
    expect(find.text('阿尔法'), findsNothing);
    expect(find.text('系统设置'), findsNothing);

    await tester.tap(find.byKey(const Key('app-filter-system')));
    await tester.pump();
    expect(selected('app-filter-third-party'), isFalse);
    expect(selected('app-filter-system'), isTrue);
    expect(find.text('系统设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('list shows category and search empty states with counts', (
    tester,
  ) async {
    _useTallView(tester);
    var onlySystem = true;
    _mockApps((call) async {
      if (call.method == 'list') {
        return [
          if (onlySystem)
            _summaryApp(
              _appMap(
                package: 'com.android.settings',
                label: '系统设置',
                system: true,
                source: '',
                certs: [],
                permissions: [],
                granted: [],
              ),
            )
          else
            _summaryApp(_appMap(package: 'com.example.alpha', label: '阿尔法')),
        ];
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppManagerPage()));
    await tester.pumpAndSettle();
    expect(find.text('系统设置'), findsNothing);
    expect(find.text('没有第三方应用。'), findsOneWidget);
    expect(find.text('显示 0 / 1 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-filter-all')));
    await tester.pump();
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('共 1 个应用'), findsOneWidget);
    expect(find.text('没有第三方应用。'), findsNothing);

    await tester.tap(find.byKey(const Key('app-filter-third-party')));
    await tester.pump();
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('显示 1 / 1 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-filter-system')));
    await tester.pump();
    bool selected(String key) =>
        tester.widget<FilterChip>(find.byKey(Key(key))).selected;
    expect(selected('app-filter-all'), isFalse);
    expect(selected('app-filter-third-party'), isFalse);
    expect(selected('app-filter-system'), isFalse);
    expect(find.text('系统设置'), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('app-search')))
          .decoration!
          .hintText,
      '搜索应用名称、包名或版本',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('app-empty-filtered')),
        matching: find.text('请选择应用分类'),
      ),
      findsOneWidget,
    );
    expect(find.text('显示 0 / 1 个应用'), findsOneWidget);

    onlySystem = false;
    await tester.tap(find.byKey(const Key('app-manager-refresh')));
    await tester.pumpAndSettle();
    expect(selected('app-filter-system'), isFalse);
    expect(
      find.descendant(
        of: find.byKey(const Key('app-empty-filtered')),
        matching: find.text('请选择应用分类'),
      ),
      findsOneWidget,
    );
    expect(find.text('阿尔法'), findsNothing);
    expect(find.text('显示 0 / 1 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-filter-third-party')));
    await tester.pump();
    expect(find.text('阿尔法'), findsOneWidget);
    expect(find.text('显示 1 / 1 个应用'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('app-search')), '无此应用');
    await tester.pump();
    expect(find.text('没有匹配的应用。'), findsOneWidget);
    expect(find.text('显示 0 / 1 个应用'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('list combines search and category and keeps them on refresh', (
    tester,
  ) async {
    _useTallView(tester);
    var loads = 0;
    _mockApps((call) async {
      if (call.method == 'list') {
        loads++;
        if (loads == 1) {
          return [
            _summaryApp(_appMap(package: 'com.example.alpha', label: '阿尔法')),
            _summaryApp(
              _appMap(
                package: 'com.android.settings',
                label: '系统设置',
                system: true,
                source: '',
                certs: [],
                permissions: [],
                granted: [],
              ),
            ),
          ];
        }
        return [
          _summaryApp(_appMap(package: 'com.example.alpha', label: '阿尔法')),
          _summaryApp(
            _appMap(
              package: 'com.android.settings',
              label: '系统设置',
              system: true,
              source: '',
              certs: [],
              permissions: [],
              granted: [],
            ),
          ),
          _summaryApp(
            _appMap(
              package: 'com.android.camera',
              label: '系统相机',
              system: true,
              source: '',
              certs: [],
              permissions: [],
              granted: [],
            ),
          ),
        ];
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppManagerPage()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('app-search')), 'settings');
    await tester.pump();
    expect(find.text('没有匹配的应用。'), findsOneWidget);
    expect(find.text('显示 0 / 2 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-filter-system')));
    await tester.pump();
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('显示 1 / 2 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-filter-third-party')));
    await tester.pump();
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('显示 1 / 2 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-manager-refresh')));
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(
      tester.widget<TextField>(find.byKey(const Key('app-search'))).controller!.text,
      'settings',
    );
    expect(
      tester
          .widget<FilterChip>(find.byKey(const Key('app-filter-system')))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<FilterChip>(find.byKey(const Key('app-filter-third-party')))
          .selected,
      isFalse,
    );
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('系统相机'), findsNothing);
    expect(find.text('显示 1 / 3 个应用'), findsOneWidget);

    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pump();
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('系统相机'), findsOneWidget);
    expect(find.text('阿尔法'), findsNothing);
    expect(find.text('显示 2 / 3 个应用'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('list row keeps long package ends and fits narrow keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const packageName =
        'com.example.very.long.application.package.name.with.identity.finaltail';
    _mockApps((call) async {
      if (call.method == 'list') {
        return [
          _summaryApp(
            _appMap(
              package: packageName,
              label: '长包名应用',
              version: '3.2.1',
              versionCode: 321,
              uid: 10234,
            ),
          ),
        ];
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppManagerPage()));
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const Key('app-$packageName')),
      'app-manager-scroll',
    );
    final packageText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('app-package-$packageName')),
        matching: find.byType(Text),
      ),
    );
    expect(packageText.data, contains('…'));
    expect(packageText.data, startsWith('com'));
    expect(packageText.data, endsWith('tail'));
    expect(packageText.data!.length, lessThan(packageName.length));
    expect(packageText.semanticsLabel, packageName);
    expect(find.textContaining('来源'), findsNothing);

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const Key('app-search')),
      'app-manager-scroll',
    );
    expect(find.byKey(const Key('app-search')).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
  });

  testWidgets('list clears category, keeps filters and restores empty on all', (
    tester,
  ) async {
    _useTallView(tester);
    var loads = 0;
    _mockApps((call) async {
      if (call.method == 'list') {
        loads++;
        return [
          _summaryApp(_appMap(package: 'com.example.alpha', label: '阿尔法')),
          _summaryApp(
            _appMap(
              package: 'com.android.settings',
              label: '系统设置',
              system: true,
              source: '',
              certs: [],
              permissions: [],
              granted: [],
            ),
          ),
        ];
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppManagerPage()));
    await tester.pumpAndSettle();
    bool selected(String key) =>
        tester.widget<FilterChip>(find.byKey(Key(key))).selected;
    String hint() =>
        tester.widget<TextField>(find.byKey(const Key('app-search')))
            .decoration!
            .hintText!;
    expect(find.text('安装本地 APK'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('pick-apk')),
        matching: find.byIcon(Icons.install_mobile_outlined),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('app-filter-third-party')));
    await tester.pump();
    expect(selected('app-filter-all'), isFalse);
    expect(selected('app-filter-third-party'), isFalse);
    expect(selected('app-filter-system'), isFalse);
    expect(find.text('阿尔法'), findsNothing);
    expect(find.text('系统设置'), findsNothing);
    expect(find.text('显示 0 / 2 个应用'), findsOneWidget);
    expect(hint(), '搜索应用名称、包名或版本');
    expect(
      find.descendant(
        of: find.byKey(const Key('app-empty-filtered')),
        matching: find.text('请选择应用分类'),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('pick-apk'))).onPressed,
      isNotNull,
    );

    await tester.enterText(find.byKey(const Key('app-search')), 'settings');
    await tester.pump();
    expect(find.text('系统设置'), findsNothing);
    expect(find.byKey(const Key('app-search-all-categories')), findsNothing);

    await tester.tap(find.byKey(const Key('app-manager-refresh')));
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('app-search')))
          .controller!
          .text,
      'settings',
    );
    expect(selected('app-filter-third-party'), isFalse);
    expect(selected('app-filter-system'), isFalse);
    expect(find.text('系统设置'), findsNothing);
    expect(hint(), '搜索应用名称、包名或版本');
    expect(
      find.descendant(
        of: find.byKey(const Key('app-empty-filtered')),
        matching: find.text('请选择应用分类'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('app-filter-all')));
    await tester.pump();
    expect(selected('app-filter-all'), isTrue);
    expect(selected('app-filter-third-party'), isTrue);
    expect(selected('app-filter-system'), isTrue);
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('阿尔法'), findsNothing);
    expect(find.text('显示 1 / 2 个应用'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-filter-all')));
    await tester.pump();
    expect(selected('app-filter-all'), isFalse);
    expect(selected('app-filter-third-party'), isFalse);
    expect(selected('app-filter-system'), isFalse);
    expect(find.text('系统设置'), findsNothing);
    expect(hint(), '搜索应用名称、包名或版本');

    await tester.tap(find.byKey(const Key('app-filter-system')));
    await tester.pump();
    expect(selected('app-filter-all'), isFalse);
    expect(selected('app-filter-third-party'), isFalse);
    expect(selected('app-filter-system'), isTrue);
    expect(find.text('系统设置'), findsOneWidget);
    expect(hint(), '在 1 个系统预装应用中搜索');

    await tester.tap(find.byKey(const Key('app-filter-all')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('app-filter-all')));
    await tester.pump();
    expect(selected('app-filter-all'), isFalse);
    expect(selected('app-filter-third-party'), isFalse);
    expect(selected('app-filter-system'), isTrue);
    expect(find.text('系统设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('list search hint follows scope and offers global matches', (
    tester,
  ) async {
    _useTallView(tester);
    _mockApps((call) async {
      if (call.method == 'list') {
        return [
          _summaryApp(_appMap(package: 'com.example.alpha', label: '阿尔法')),
          _summaryApp(
            _appMap(
              package: 'com.android.settings',
              label: '系统设置',
              system: true,
              source: '',
              certs: [],
              permissions: [],
              granted: [],
            ),
          ),
        ];
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppManagerPage()));
    await tester.pumpAndSettle();
    String hint() =>
        tester.widget<TextField>(find.byKey(const Key('app-search')))
            .decoration!
            .hintText!;
    expect(hint(), '在 1 个第三方应用中搜索');

    await tester.enterText(find.byKey(const Key('app-search')), 'settings');
    await tester.pump();
    expect(find.text('系统设置'), findsNothing);
    expect(find.text('没有匹配的应用。'), findsOneWidget);
    expect(
      find.byKey(const Key('app-search-all-categories')),
      findsOneWidget,
    );
    expect(find.text('在全部应用中搜索（1 个匹配）'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-search-all-categories')));
    await tester.pump();
    expect(find.text('系统设置'), findsOneWidget);
    expect(hint(), '在 2 个应用中搜索');

    await tester.tap(find.byKey(const Key('app-filter-all')));
    await tester.pump();
    expect(hint(), '在 1 个第三方应用中搜索');
    expect(find.text('系统设置'), findsNothing);
    expect(
      find.byKey(const Key('app-search-all-categories')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('app-filter-system')));
    await tester.pump();
    expect(hint(), '在 2 个应用中搜索');
    await tester.tap(find.byKey(const Key('app-filter-third-party')));
    await tester.pump();
    expect(hint(), '在 1 个系统预装应用中搜索');
    expect(find.text('系统设置'), findsOneWidget);
    expect(
      find.byKey(const Key('app-search-all-categories')),
      findsNothing,
    );

    await tester.enterText(find.byKey(const Key('app-search')), '无此应用');
    await tester.pump();
    expect(find.text('没有匹配的应用。'), findsOneWidget);
    expect(find.byKey(const Key('app-search-all-categories')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('list chips keep size and pair three-digit counts on 400dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    _mockApps((call) async {
      if (call.method == 'list') {
        return [
          for (var index = 0; index < 168; index++)
            _summaryApp(
              _appMap(
                package: 'com.example.p$index',
                label: '应用$index',
              ),
            ),
          for (var index = 0; index < 394; index++)
            _summaryApp(
              _appMap(
                package: 'com.android.s$index',
                label: '系统$index',
                system: true,
                source: '',
                certs: [],
                permissions: [],
                granted: [],
              ),
            ),
        ];
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppManagerPage()));
    await tester.pumpAndSettle();
    const chips = [
      ('app-filter-all', '全部', '562'),
      ('app-filter-third-party', '第三方应用', '168'),
      ('app-filter-system', '系统预装应用', '394'),
    ];
    FilterChip chipOf(String key) =>
        tester.widget<FilterChip>(find.byKey(Key(key)));
    final colors = Theme.of(
      tester.element(find.byKey(const Key('app-filter-all'))),
    ).colorScheme;
    for (final (key, label, count) in chips) {
      final chipFinder = find.byKey(Key(key));
      final chipRect = tester.getRect(chipFinder);
      final labelRect = tester.getRect(
        find.descendant(of: chipFinder, matching: find.text(label)),
      );
      final countRect = tester.getRect(
        find.descendant(of: chipFinder, matching: find.text(count)),
      );
      expect(countRect.left, greaterThan(labelRect.right));
      expect(
        countRect.center.dy,
        moreOrLessEquals(labelRect.center.dy, epsilon: 2),
      );
      expect(
        labelRect.left - chipRect.left,
        moreOrLessEquals(chipRect.right - countRect.right, epsilon: 2),
      );
      final chip = chipOf(key);
      expect(chip.avatar, isNull);
      expect(chip.avatarBoxConstraints, isNull);
      expect(chip.showCheckmark, isFalse);
      expect(chip.backgroundColor, isNotNull);
      expect(chip.selectedColor, chip.backgroundColor);
    }
    final sizes = {
      for (final (key, _, _) in chips)
        key: tester.getSize(find.byKey(Key(key))),
    };
    expect(chipOf('app-filter-third-party').side!.width, 2);
    expect(chipOf('app-filter-third-party').side!.color, colors.primary);
    expect(chipOf('app-filter-all').side!.width, 1);
    expect(chipOf('app-filter-all').side!.color, colors.outlineVariant);
    expect(find.byIcon(Icons.check), findsNothing);
    final pickTopLeft = tester.getTopLeft(find.byKey(const Key('pick-apk')));

    await tester.tap(find.byKey(const Key('app-filter-system')));
    await tester.pumpAndSettle();
    for (final (key, _, _) in chips) {
      expect(tester.getSize(find.byKey(Key(key))), sizes[key]);
      expect(chipOf(key).side!.width, 2);
    }
    expect(tester.getTopLeft(find.byKey(const Key('pick-apk'))), pickTopLeft);
    expect(find.byIcon(Icons.check), findsNothing);

    await tester.tap(find.byKey(const Key('app-filter-all')));
    await tester.pumpAndSettle();
    for (final (key, _, _) in chips) {
      expect(tester.getSize(find.byKey(Key(key))), sizes[key]);
    }
    expect(tester.getTopLeft(find.byKey(const Key('pick-apk'))), pickTopLeft);
    expect(chipOf('app-filter-third-party').side!.width, 2);
    expect(chipOf('app-filter-all').side!.width, 1);
    expect(chipOf('app-filter-system').side!.width, 1);

    tester.view.physicalSize = const Size(320, 1400);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    final narrowSizes = {
      for (final (key, _, _) in chips)
        key: tester.getSize(find.byKey(Key(key))),
    };
    final narrowPickTopLeft = tester.getTopLeft(
      find.byKey(const Key('pick-apk')),
    );
    await tester.tap(find.byKey(const Key('app-filter-all')));
    await tester.pumpAndSettle();
    for (final (key, _, _) in chips) {
      expect(tester.getSize(find.byKey(Key(key))), narrowSizes[key]);
      expect(chipOf(key).side!.width, 2);
    }
    expect(
      tester.getTopLeft(find.byKey(const Key('pick-apk'))),
      narrowPickTopLeft,
    );
    expect(find.byIcon(Icons.check), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('list shows loading, error and retry recovery', (tester) async {
    final completer = Completer<Object?>();
    var attempts = 0;
    _mockApps((call) async {
      if (call.method == 'list') {
        attempts++;
        if (attempts == 1) return completer.future;
        return <Map<String, dynamic>>[];
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppManagerPage()));
    await tester.pump();
    expect(find.text('正在读取应用…'), findsOneWidget);

    completer.completeError(
      PlatformException(code: 'APPS_UNAVAILABLE', message: '无法读取应用列表。'),
    );
    await tester.pumpAndSettle();
    expect(find.text('无法读取应用列表。'), findsOneWidget);
    expect(find.byKey(const Key('app-manager-retry')), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-manager-retry')));
    await tester.pumpAndSettle();
    expect(find.text('未找到当前用户应用。'), findsOneWidget);
    expect(attempts, 2);
  });

  testWidgets('pick cancel and error recover, preview discards on close', (
    tester,
  ) async {
    _useTallView(tester);
    final calls = <MethodCall>[];
    var mode = 'cancel';
    _mockApps((call) async {
      if (call.method == 'list') return [_appMap()];
      if (call.method == 'pick') {
        if (mode == 'cancel') return null;
        if (mode == 'error') {
          throw PlatformException(
            code: 'APPS_PARSE_ERROR',
            message: '所选文件损坏或不是有效的 APK。',
          );
        }
        return _previewMap(token: 'pick-token');
      }
      return null;
    }, calls: calls);

    await tester.pumpWidget(_app(const AppManagerPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pick-apk')));
    await tester.pumpAndSettle();
    expect(find.text('已取消选择 APK。'), findsOneWidget);
    expect(find.text('APK 预览'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    mode = 'error';
    await tester.tap(find.byKey(const Key('pick-apk')));
    await tester.pumpAndSettle();
    expect(find.text('所选文件损坏或不是有效的 APK。'), findsOneWidget);
    expect(find.text('APK 预览'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    mode = 'preview';
    await tester.tap(find.byKey(const Key('pick-apk')));
    await tester.pumpAndSettle();
    expect(find.text('APK 预览'), findsOneWidget);
    expect(calls.where((call) => call.method == 'install'), isEmpty);
    expect(calls.where((call) => call.method == 'discard'), isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('APK 预览'), findsNothing);
    expect(calls.where((call) => call.method == 'discard').single.arguments, {
      'token': 'pick-token',
    });
    expect(calls.where((call) => call.method == 'list').length, 2);
  });

  testWidgets('preview shows new install checks and system install result', (
    tester,
  ) async {
    _useTallView(tester);
    final calls = <MethodCall>[];
    _mockApps((call) async {
      if (call.method == 'install') {
        return {'ok': true, 'message': '系统安装完成。', 'code': 'OK'};
      }
      return null;
    }, calls: calls);

    await tester.pumpWidget(
      _app(ApkPreviewPage(preview: _preview())),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('新装 · 2.0.0 (20)'), findsOneWidget);
    expect(find.text('26'), findsOneWidget);
    expect(find.text('arm64-v8a, armeabi-v7a'), findsOneWidget);
    expect(find.text('1.5 MB'), findsOneWidget);
    expect(find.text('新安装将声明 2 项权限。'), findsOneWidget);
    expect(find.textContaining('android.permission.CAMERA'), findsOneWidget);
    expect(find.byKey(const Key('apk-install-root')), findsOneWidget);
    expect(calls.where((call) => call.method == 'install'), isEmpty);

    await _scrollTo(tester, find.text('检查详情'), 'apk-preview-scroll');
    await tester.tap(find.text('检查详情'));
    await tester.pumpAndSettle();
    expect(find.text('签名一致'), findsOneWidget);
    expect(find.text('与当前系统兼容'), findsOneWidget);

    await _scrollTo(
      tester,
      find.byKey(const Key('apk-install-system')),
      'apk-preview-scroll',
    );
    await tester.tap(find.byKey(const Key('apk-install-system')));
    await tester.pump();
    await tester.pumpAndSettle();
    final install = calls.where((call) => call.method == 'install').single;
    expect(install.arguments, {'token': 'tok-1', 'root': false});
    expect(find.text('系统安装完成。'), findsOneWidget);
    expect(find.byKey(const Key('apk-finish')), findsOneWidget);
    expect(find.byKey(const Key('apk-install-system')), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'discard').single.arguments, {
      'token': 'tok-1',
    });
  });

  testWidgets('preview computes upgrade and permission changes', (
    tester,
  ) async {
    _useTallView(tester);
    _mockApps((call) async => null);
    final installed = _appMap(
      package: 'com.example.demo',
      label: '示例应用',
      version: '1.2.3',
      versionCode: 10,
      uid: 10001,
      source: '应用商店',
      certs: ['OLD'],
      permissions: ['p.old', 'p.keep'],
      granted: ['p.keep'],
    );
    final preview = _preview(
      installed: installed,
      package: 'com.example.demo',
      version: '2.0.0',
      versionCode: 20,
      signature: '签名轮换已核实',
      compatibility: '允许升级，部分权限变化',
      permissions: ['p.new', 'p.keep'],
      abis: const ['arm64-v8a'],
      size: 2048,
    );

    await tester.pumpWidget(_app(ApkPreviewPage(preview: preview)));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('升级 · 1.2.3 (10) → 2.0.0 (20)'),
      findsOneWidget,
    );
    await _scrollTo(tester, find.text('检查详情'), 'apk-preview-scroll');
    await tester.tap(find.text('检查详情'));
    await tester.pumpAndSettle();
    expect(find.text('签名轮换已核实'), findsOneWidget);
    expect(find.text('允许升级，部分权限变化'), findsOneWidget);
    expect(find.textContaining('当前已安装'), findsOneWidget);
    expect(find.textContaining('1.2.3 (10)'), findsWidgets);
    await _scrollTo(tester, find.text('新增权限'), 'apk-preview-scroll');
    expect(find.textContaining('p.new'), findsOneWidget);
    expect(find.textContaining('p.old'), findsOneWidget);
    expect(find.text('新增 1 项，移除 1 项。'), findsOneWidget);
  });

  testWidgets('preview labels new, upgrade, same and downgrade versions', (
    tester,
  ) async {
    _mockApps((call) async => null);
    for (final entry in [
      (null, '新装'),
      (10, '升级'),
      (20, '同版'),
      (30, '降级'),
    ]) {
      final installed = entry.$1 == null
          ? null
          : _appMap(versionCode: entry.$1!);
      await tester.pumpWidget(
        _app(ApkPreviewPage(preview: _preview(installed: installed))),
      );
      await tester.pump();
      expect(find.textContaining('${entry.$2} ·'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    }
  });

  testWidgets('root install needs explicit confirmation and failures recover', (
    tester,
  ) async {
    _useTallView(tester);
    final calls = <MethodCall>[];
    _mockApps((call) async {
      if (call.method == 'install') {
        final root = (call.arguments as Map)['root'] == true;
        return root
            ? {
                'ok': false,
                'code': 'APPS_ROOT_FAILED',
                'message': 'Root 安装失败，请改用系统安装。',
              }
            : {'ok': true, 'message': '系统安装完成。', 'code': 'OK'};
      }
      return null;
    }, calls: calls);

    await tester.pumpWidget(
      _app(ApkPreviewPage(preview: _preview(token: 'tok-root'))),
    );
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const Key('apk-install-root')),
      'apk-preview-scroll',
    );
    await tester.tap(find.byKey(const Key('apk-install-root')));
    await tester.pumpAndSettle();
    expect(find.text('使用 Root 安装？'), findsOneWidget);
    expect(calls.where((call) => call.method == 'install'), isEmpty);
    await tester.tap(find.byKey(const Key('root-install-cancel')));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'install'), isEmpty);

    await tester.tap(find.byKey(const Key('apk-install-root')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('root-install-confirm')));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'install').single.arguments, {
      'token': 'tok-root',
      'root': true,
    });
    expect(find.text('Root 安装失败，请改用系统安装。'), findsOneWidget);

    await _scrollTo(
      tester,
      find.byKey(const Key('apk-install-system')),
      'apk-preview-scroll',
    );
    await tester.tap(find.byKey(const Key('apk-install-system')));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'install').length, 2);
    expect(calls.where((call) => call.method == 'install').last.arguments, {
      'token': 'tok-root',
      'root': false,
    });
    expect(find.byKey(const Key('apk-finish')), findsOneWidget);
  });

  testWidgets('unavailable root hides root install action', (tester) async {
    _mockApps((call) async => null);
    await tester.pumpWidget(
      _app(
        ApkPreviewPage(
          preview: _preview(rootAvailable: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('apk-install-root')), findsNothing);
    await _scrollTo(
      tester,
      find.text('未检测到已授权的 Root，仅可使用系统安装。'),
      'apk-preview-scroll',
    );
    expect(find.text('未检测到已授权的 Root，仅可使用系统安装。'), findsOneWidget);
  });

  testWidgets('install cancel, failure and expired token keep recovery paths', (
    tester,
  ) async {
    _useTallView(tester);
    final calls = <MethodCall>[];
    final responses = <Object>[
      {'ok': false, 'code': 'CANCELLED', 'message': '已取消安装。'},
      PlatformException(
        code: 'FAILED',
        message: '系统安装失败，请稍后重试。',
      ),
      {
        'ok': false,
        'code': 'TOKEN_EXPIRED',
        'message': 'APK 预览已过期，请重新选择 APK。',
      },
    ];
    var installIndex = 0;
    _mockApps((call) async {
      if (call.method == 'install') {
        final response = responses[installIndex++];
        if (response is PlatformException) throw response;
        return response;
      }
      if (call.method == 'pick') {
        return _previewMap(
          token: 'tok-new',
          version: '3.0.0',
          versionCode: 30,
        );
      }
      return null;
    }, calls: calls);

    await tester.pumpWidget(
      _app(ApkPreviewPage(preview: _preview(token: 'tok-old'))),
    );
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const Key('apk-install-system')),
      'apk-preview-scroll',
    );
    await tester.tap(find.byKey(const Key('apk-install-system')));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'install').length, 1);
    expect(find.text('已取消安装。'), findsOneWidget);
    expect(
      tester
          .widget<WorkbenchNotice>(
            find.byKey(const Key('apk-operation-result')),
          )
          .error,
      isFalse,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('apk-install-system')))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('apk-install-system')));
    await tester.pumpAndSettle();
    expect(find.text('系统安装失败，请稍后重试。'), findsOneWidget);
    expect(
      tester
          .widget<WorkbenchNotice>(
            find.byKey(const Key('apk-operation-result')),
          )
          .error,
      isTrue,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('apk-install-system')))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('apk-install-system')));
    await tester.pumpAndSettle();
    expect(find.text('APK 预览已过期，请重新选择 APK。'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('apk-install-system')))
          .onPressed,
      isNull,
    );

    await _scrollTo(
      tester,
      find.byKey(const Key('apk-pick-another')),
      'apk-preview-scroll',
    );
    await tester.tap(find.byKey(const Key('apk-pick-another')));
    await tester.pumpAndSettle();
    expect(find.textContaining('新装 · 3.0.0 (30)'), findsOneWidget);
    expect(calls.where((call) => call.method == 'discard').single.arguments, {
      'token': 'tok-old',
    });
  });

  testWidgets('detail failure retries and uninstall has confirm and recovery', (
    tester,
  ) async {
    _useTallView(tester);
    final calls = <MethodCall>[];
    final detail = _appMap(
      package: 'com.example.demo',
      label: '示例应用',
      version: '1.2.3',
      versionCode: 123,
      uid: 10123,
      permissions: ['android.permission.CAMERA'],
      granted: [],
    );
    var detailAttempts = 0;
    final uninstallResponses = <Object>[
      {'ok': false, 'code': 'CANCELLED', 'message': '已取消卸载。'},
      PlatformException(
        code: 'FAILED',
        message: '卸载失败，请重试。',
      ),
      {'ok': true, 'message': '应用已卸载。', 'code': 'OK'},
    ];
    var uninstallIndex = 0;
    _mockApps((call) async {
      if (call.method == 'detail') {
        detailAttempts++;
        if (detailAttempts == 1) {
          throw PlatformException(
            code: 'APPS_NOT_FOUND',
            message: '未找到此应用。',
          );
        }
        return detail;
      }
      if (call.method == 'uninstall') {
        final response = uninstallResponses[uninstallIndex++];
        if (response is PlatformException) throw response;
        return response;
      }
      return null;
    }, calls: calls);

    await tester.pumpWidget(
      _app(const AppDetailPage(package: 'com.example.demo')),
    );
    await tester.pumpAndSettle();
    expect(find.text('未找到此应用。'), findsOneWidget);
    await tester.tap(find.byKey(const Key('app-detail-retry')));
    await tester.pumpAndSettle();
    expect(find.text('应用详情'), findsOneWidget);
    expect(find.textContaining('1.2.3 (123)'), findsOneWidget);
    expect(
      tester.widget<OutlinedButton>(find.byKey(const Key('app-uninstall'))).onPressed,
      isNotNull,
    );

    await _scrollTo(
      tester,
      find.byKey(const Key('app-uninstall')),
      'app-detail-scroll',
    );
    await tester.tap(find.byKey(const Key('app-uninstall')));
    await tester.pumpAndSettle();
    expect(find.text('卸载应用？'), findsOneWidget);
    await tester.tap(find.byKey(const Key('uninstall-cancel')));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'uninstall'), isEmpty);

    await tester.tap(find.byKey(const Key('app-uninstall')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('uninstall-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('已取消卸载。'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('app-uninstall')))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('app-uninstall')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('uninstall-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('卸载失败，请重试。'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('app-uninstall')))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('app-uninstall')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('uninstall-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('应用已卸载。'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('app-uninstall')))
          .onPressed,
      isNull,
    );
    expect(find.text('已卸载'), findsOneWidget);
    expect(
      calls.where((call) => call.method == 'uninstall').every(
        (call) => (call.arguments as Map)['package'] == 'com.example.demo',
      ),
      isTrue,
    );
  });

  testWidgets('system app detail hides uninstall and missing details', (
    tester,
  ) async {
    _useTallView(tester);
    _mockApps((call) async {
      if (call.method == 'detail') {
        return _appMap(
          package: 'com.android.settings',
          label: '系统设置',
          system: true,
          certs: [],
          permissions: [],
          granted: [],
        );
      }
      return null;
    });
    await tester.pumpWidget(
      _app(const AppDetailPage(package: 'com.android.settings')),
    );
    await tester.pumpAndSettle();
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('系统应用'), findsOneWidget);
    expect(find.text('无签名证书信息。'), findsOneWidget);
    expect(find.text('无权限信息。'), findsOneWidget);
    await _scrollTo(
      tester,
      find.text('系统应用不可卸载。'),
      'app-detail-scroll',
    );
    expect(find.text('系统应用不可卸载。'), findsOneWidget);
    expect(find.byKey(const Key('app-uninstall')), findsNothing);
  });

  testWidgets('workbench entry opens app manager at narrow large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _mockShell();
    _mockApps((call) async {
      if (call.method == 'list') return [_appMap()];
      return null;
    });

    await tester.pumpWidget(
      const CtosApp(initialThemeMode: ThemeMode.dark),
    );
    await tester.pumpAndSettle();
    await tester.tap(rootDestination('工作台'));
    await tester.pumpAndSettle();
    final entry = find.byKey(const Key('workbench-app-manager'));
    final workbenchScroll = find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      entry,
      160,
      scrollable: workbenchScroll,
    );
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    expect(tester.getSize(entry).height, greaterThanOrEqualTo(48));
    expect(entry.hitTestable(), findsOneWidget);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('安装本地 APK'), findsOneWidget);
    final appTitle = find.text('示例应用');
    await _scrollTo(tester, appTitle, 'app-manager-scroll');
    expect(appTitle, findsOneWidget);
    expect(appTitle.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('preview remains usable at narrow width and large text', (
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
          preview: _preview(rootAvailable: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const Key('apk-install-system')),
      'apk-preview-scroll',
    );
    expect(
      find.byKey(const Key('apk-install-system')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('cold start opens pending external APK without auto install', (
    tester,
  ) async {
    await _mockShell();
    final calls = <MethodCall>[];
    _mockApps((call) async {
      if (call.method == 'pending') {
        return _previewMap(token: 'cold-token');
      }
      return null;
    }, calls: calls);

    await tester.pumpWidget(
      const CtosApp(initialThemeMode: ThemeMode.dark),
    );
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'pending').length, 1);
    expect(find.text('APK 预览'), findsOneWidget);
    expect(find.textContaining('新装 · 2.0.0 (20)'), findsOneWidget);
    expect(calls.where((call) => call.method == 'install'), isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('APK 预览'), findsNothing);
    expect(calls.where((call) => call.method == 'discard').single.arguments, {
      'token': 'cold-token',
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('warm incoming asks pending again and opens one preview', (
    tester,
  ) async {
    await _mockShell();
    final calls = <MethodCall>[];
    Object? pending;
    _mockApps((call) async {
      if (call.method == 'pending') return pending;
      return null;
    }, calls: calls);

    await tester.pumpWidget(
      const CtosApp(initialThemeMode: ThemeMode.dark),
    );
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'pending').length, 1);
    expect(find.text('APK 预览'), findsNothing);

    pending = _previewMap(
      token: 'warm-token',
      label: '温启动应用',
      version: '3.0.0',
      versionCode: 30,
    );
    await binding.defaultBinaryMessenger.handlePlatformMessage(
      'ctos/apps',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('incoming'),
      ),
      (_) {},
    );
    await tester.pump();
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'pending').length, 2);
    expect(find.text('APK 预览'), findsOneWidget);
    expect(find.text('温启动应用'), findsOneWidget);
    expect(calls.where((call) => call.method == 'install'), isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('APK 预览'), findsNothing);
    expect(calls.where((call) => call.method == 'discard').single.arguments, {
      'token': 'warm-token',
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('incoming during pending request retries and is not lost', (
    tester,
  ) async {
    await _mockShell();
    final first = Completer<Object?>();
    final calls = <MethodCall>[];
    var pendingCount = 0;
    _mockApps((call) async {
      if (call.method == 'pending') {
        pendingCount++;
        if (pendingCount == 1) return first.future;
        return _previewMap(token: 'queued-token');
      }
      return null;
    }, calls: calls);

    await tester.pumpWidget(
      const CtosApp(initialThemeMode: ThemeMode.dark),
    );
    await tester.pump();
    expect(pendingCount, 1);

    await binding.defaultBinaryMessenger.handlePlatformMessage(
      'ctos/apps',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('incoming'),
      ),
      (_) {},
    );
    await tester.pump();
    expect(pendingCount, 1);

    first.complete(null);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(pendingCount, 2);
    expect(find.text('APK 预览'), findsOneWidget);
    expect(calls.where((call) => call.method == 'install'), isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(calls.where((call) => call.method == 'discard').single.arguments, {
      'token': 'queued-token',
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('pending failure shows readable message and later recovers', (
    tester,
  ) async {
    await _mockShell();
    var fail = true;
    final calls = <MethodCall>[];
    _mockApps((call) async {
      if (call.method == 'pending') {
        if (fail) {
          throw PlatformException(
            code: 'APPS_URI_PERMISSION',
            message: '无法读取外部 APK，请重新选择。',
          );
        }
        return _previewMap(token: 'recover-token');
      }
      return null;
    }, calls: calls);

    await tester.pumpWidget(
      const CtosApp(initialThemeMode: ThemeMode.dark),
    );
    await tester.pumpAndSettle();
    expect(find.text('无法读取外部 APK，请重新选择。'), findsOneWidget);
    expect(find.text('APK 预览'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    fail = false;
    await binding.defaultBinaryMessenger.handlePlatformMessage(
      'ctos/apps',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('incoming'),
      ),
      (_) {},
    );
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('APK 预览'), findsOneWidget);
    expect(calls.where((call) => call.method == 'install'), isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
