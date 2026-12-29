import 'package:ctos/app_manager/api.dart';
import 'package:ctos/app_manager/detail_page.dart';
import 'package:ctos/app_manager/page.dart';
import 'package:ctos/app_manager/permissions_page.dart';
import 'package:ctos/ui/ctos_theme.dart';
import 'package:ctos/workbench/controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _permissionRow({
  String package = 'com.example.notes',
  String label = '便签',
  String permission = 'android.permission.CAMERA',
  String title = '相机',
  String kind = 'runtime',
  bool? granted = true,
  String? blockedReason,
  bool system = false,
  int uid = 10123,
  int userId = 0,
  int versionCode = 12,
  int lastUpdateTime = 1766959200000,
}) => {
  'package': package,
  'label': label,
  'permission': permission,
  'title': title,
  'kind': kind,
  'granted': granted,
  if (blockedReason != null) 'blockedReason': blockedReason,
  'system': system,
  'uid': uid,
  'userId': userId,
  'versionCode': versionCode,
  'lastUpdateTime': lastUpdateTime,
};

Map<String, Object?> _appMap({
  String package = 'com.example.notes',
  String label = '便签',
  bool system = false,
  List<String> permissions = const ['android.permission.CAMERA'],
  List<String> granted = const ['android.permission.CAMERA'],
}) => {
  'package': package,
  'label': label,
  'version': '1.2.0',
  'versionCode': 12,
  'uid': 10123,
  'system': system,
  'source': '应用商店',
  'permissions': permissions,
  'granted': granted,
};

Widget _app(Widget home) => MaterialApp(theme: CtosTheme.dark(), home: home);

void _mockApps(Future<Object?> Function(MethodCall call) handler) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(appsChannel, (call) async {
    if (call.method == 'apkHandlerStatus') {
      return {
        'state': 'unknown',
        'candidate': null,
        'canInstall': null,
        'label': null,
      };
    }
    if (call.method == 'openApkHandlerSettings') return true;
    return handler(call);
  });
  addTearDown(() => messenger.setMockMethodCallHandler(appsChannel, null));
}

Future<void> _scrollTo(
  WidgetTester tester,
  Finder target,
  String key, {
  AxisDirection direction = AxisDirection.down,
}) async {
  final scrollable = find
      .descendant(
        of: find.byKey(PageStorageKey(key)),
        matching: find.byType(Scrollable),
      )
      .first;
  final double delta = direction == AxisDirection.up ? -160 : 160;
  try {
    await tester.scrollUntilVisible(
      target,
      delta,
      scrollable: scrollable,
    );
  } on StateError {
    final bounds = tester.getRect(scrollable);
    final start = Offset(bounds.left + 1, bounds.center.dy);
    for (var attempt = 0; attempt < 50; attempt++) {
      if (target.evaluate().isNotEmpty) break;
      await tester.dragFrom(
        start,
        Offset(0, -delta),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

void _useSmallLargeView(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 700);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('parses permission rows and calls permissionRows without arguments', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(appsChannel, (call) async {
      calls.add(call);
      return [_permissionRow(granted: null, kind: 'special')];
    });
    addTearDown(() => messenger.setMockMethodCallHandler(appsChannel, null));

    final rows = await const AppManagerApi().permissionRows();

    expect(calls.single.method, 'permissionRows');
    expect(calls.single.arguments, isNull);
    expect(rows, hasLength(1));
    expect(rows.single.permissionTitle, '相机');
    expect(rows.single.kindLabel, '特殊访问');
    expect(rows.single.granted, isNull);
    expect(rows.single.grantLabel, '授权状态未知');
    expect(rows.single.effectiveStateNote, '特殊访问状态未知');
  });

  test('rejects malformed permission rows', () {
    expect(() => AppPermissionRow.fromMap(null), throwsFormatException);
    expect(
      () => AppPermissionRow.fromMap({..._permissionRow(), 'granted': 'true'}),
      throwsFormatException,
    );
    expect(
      () => AppPermissionRow.fromMap({..._permissionRow(), 'userId': -1}),
      throwsFormatException,
    );
    expect(
      () => AppPermissionRow.fromMap({..._permissionRow(), 'kind': 'policy'}),
      throwsFormatException,
    );
    expect(
      () => AppPermissionRow.fromMap({
        ..._permissionRow(),
        'blockedReason': true,
      }),
      throwsFormatException,
    );
  });

  test('permission change eligibility preserves read-only reasons', () {
    final changeable = AppPermissionRow.fromMap(_permissionRow());
    expect(changeable.blockedReason, isNull);
    expect(changeable.canChangeRuntimePermission, isTrue);

    final blocked = AppPermissionRow.fromMap(
      _permissionRow(blockedReason: '由系统策略固定，只读。'),
    );
    expect(blocked.canChangeRuntimePermission, isFalse);
    expect(blocked.readOnlyReason, '由系统策略固定，只读。');

    final system = AppPermissionRow.fromMap(_permissionRow(system: true));
    expect(system.canChangeRuntimePermission, isFalse);
    expect(system.readOnlyReason, '系统应用权限只读。');

    final unknown = AppPermissionRow.fromMap(_permissionRow(granted: null));
    expect(unknown.canChangeRuntimePermission, isFalse);
    expect(unknown.readOnlyReason, '授权状态未知，无法调整。');

    final appOp = AppPermissionRow.fromMap(
      _permissionRow(kind: 'appop', granted: false),
    );
    expect(appOp.canChangeRuntimePermission, isFalse);
    expect(appOp.readOnlyReason, '仅支持调整运行时权限。');
  });

  test(
    'changePermission sends the exact identity snapshot and parses readback',
    () async {
      final calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(appsChannel, (call) async {
        calls.add(call);
        return {
          'ok': true,
          'code': 'OK',
          'message': '',
          'granted': false,
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(appsChannel, null));

      final row = AppPermissionRow.fromMap(_permissionRow());
      final result = await const AppManagerApi().changePermission(
        row,
        grant: false,
      );

      expect(calls, hasLength(1));
      expect(calls.single.method, 'changePermission');
      expect(calls.single.arguments, {
        'package': 'com.example.notes',
        'permission': 'android.permission.CAMERA',
        'uid': 10123,
        'userId': 0,
        'versionCode': 12,
        'lastUpdateTime': 1766959200000,
        'expectedGranted': true,
        'grant': false,
      });
      expect(result.ok, isTrue);
      expect(result.code, 'OK');
      expect(result.granted, isFalse);
      expect(
        () => AppPermissionChangeResult.fromMap({
          'ok': 'true',
          'code': 'OK',
          'message': '',
          'granted': false,
        }),
        throwsFormatException,
      );
    },
  );

  testWidgets(
    'permission toolbar supports both views, search and status at narrow large text',
    (tester) async {
      _useSmallLargeView(tester);
      _mockApps((call) async {
        if (call.method == 'list') return const [];
        if (call.method == 'permissionRows') {
          return [
            _permissionRow(),
            _permissionRow(
              permission: 'android.permission.INTERNET',
              title: '网络访问',
              kind: 'other',
              granted: false,
            ),
            _permissionRow(
              package: 'com.example.backup',
              label: '备份应用',
              permission: 'android.permission.MANAGE_EXTERNAL_STORAGE',
              title: '所有文件访问',
              kind: 'special',
              granted: null,
              uid: 10422,
            ),
          ];
        }
        return null;
      });

      await tester.pumpWidget(_app(const AppManagerPage()));
      await tester.pumpAndSettle();
      final entry = find.byKey(const Key('app-manager-permissions'));
      expect(tester.getSize(entry).height, greaterThanOrEqualTo(48));
      expect(entry.hitTestable(), findsOneWidget);
      await tester.tap(entry);
      await tester.pumpAndSettle();

      await _scrollTo(tester, find.text('便签'), 'app-permissions-scroll');
      expect(find.text('便签'), findsOneWidget);
      final cameraRow = find.byKey(
        const Key(
          'permission-by-app-0-com.example.notes-android.permission.CAMERA',
        ),
      );
      await _scrollTo(tester, cameraRow, 'app-permissions-scroll');
      expect(find.text('相机'), findsOneWidget);
      await _scrollTo(
        tester,
        find.byKey(const Key('permission-filter-not-granted')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.tap(find.byKey(const Key('permission-filter-not-granted')));
      await tester.pumpAndSettle();
      await _scrollTo(
        tester,
        find.text('显示 1 条权限记录'),
        'app-permissions-scroll',
      );
      expect(find.text('显示 1 条权限记录'), findsOneWidget);
      await _scrollTo(
        tester,
        find.text('android.permission.INTERNET'),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      expect(find.text('android.permission.INTERNET'), findsOneWidget);
      expect(find.text('相机'), findsNothing);

      await _scrollTo(
        tester,
        find.byKey(const Key('permission-filter-all')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.tap(find.byKey(const Key('permission-filter-all')));
      await tester.pumpAndSettle();
      await _scrollTo(
        tester,
        find.byKey(const Key('app-permissions-search')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.enterText(
        find.byKey(const Key('app-permissions-search')),
        '相机',
      );
      await tester.pumpAndSettle();
      await _scrollTo(
        tester,
        find.text('显示 1 条权限记录'),
        'app-permissions-scroll',
      );
      expect(find.text('显示 1 条权限记录'), findsOneWidget);
      await _scrollTo(tester, cameraRow, 'app-permissions-scroll');
      expect(
        cameraRow,
        findsOneWidget,
      );
      expect(find.text('android.permission.INTERNET'), findsNothing);

      await _scrollTo(
        tester,
        find.byKey(const Key('app-permissions-search-clear')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.tap(find.byKey(const Key('app-permissions-search-clear')));
      await tester.pumpAndSettle();
      await _scrollTo(
        tester,
        find.text('显示 3 条权限记录'),
        'app-permissions-scroll',
      );
      expect(find.text('显示 3 条权限记录'), findsOneWidget);
      await _scrollTo(
        tester,
        find.text('按权限'),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.tap(find.text('按权限'));
      await tester.pumpAndSettle();
      final browseMode = tester.widget(
        find.byWidgetPredicate((widget) => widget is SegmentedButton),
      ) as SegmentedButton;
      final selectedBrowseMode = browseMode.segments.singleWhere(
        (segment) => browseMode.selected.contains(segment.value),
      ).label as Text;
      expect(selectedBrowseMode.data, '按权限');
      await _scrollTo(
        tester,
        find.byKey(const Key('app-permissions-search')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await _scrollTo(
        tester,
        find.text('android.permission.INTERNET'),
        'app-permissions-scroll',
      );
      expect(find.text('网络访问'), findsOneWidget);
      await _scrollTo(
        tester,
        find.text('所有文件访问'),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      expect(find.text('所有文件访问'), findsOneWidget);

      await _scrollTo(
        tester,
        find.byKey(const Key('permission-filter-unknown')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.tap(find.byKey(const Key('permission-filter-unknown')));
      await tester.pumpAndSettle();
      await _scrollTo(
        tester,
        find.text('特殊访问状态未知'),
        'app-permissions-scroll',
      );
      expect(find.text('特殊访问状态未知'), findsOneWidget);
      final backupRow = find.byKey(
        const Key('permission-by-permission-0-com.example.backup'),
      );
      await _scrollTo(tester, backupRow, 'app-permissions-scroll');
      await tester.tap(backupRow);
      await tester.pumpAndSettle();
      await _scrollTo(
        tester,
        find.text('按应用'),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      expect(find.text('按应用'), findsOneWidget);
      await _scrollTo(
        tester,
        find.text('备份应用'),
        'app-permissions-scroll',
      );
      expect(find.text('备份应用'), findsOneWidget);
      await _scrollTo(
        tester,
        find.text('显示 1 条权限记录'),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      expect(find.text('显示 1 条权限记录'), findsOneWidget);
      await _scrollTo(
        tester,
        find.byKey(const Key('app-permissions-search')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      expect(
        tester.widget<TextField>(find.byKey(const Key('app-permissions-search')))
            .controller
            ?.text,
        'com.example.backup',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('app detail opens permissions filtered to its package', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    _mockApps((call) async {
      if (call.method == 'detail') return _appMap();
      if (call.method == 'permissionRows') {
        return [
          _permissionRow(),
          _permissionRow(
            package: 'com.example.other',
            label: '其他应用',
            permission: 'android.permission.INTERNET',
            title: '网络访问',
            kind: 'other',
            granted: false,
            uid: 10400,
          ),
        ];
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppDetailPage(package: 'com.example.notes')));
    await tester.pumpAndSettle();
    final entry = find.byKey(const Key('app-detail-permissions-open'));
    await _scrollTo(tester, entry, 'app-detail-scroll');
    expect(tester.getSize(entry).height, greaterThanOrEqualTo(48));
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.text('权限查看'), findsOneWidget);
    await _scrollTo(
      tester,
      find.text('显示 1 条权限记录'),
      'app-permissions-scroll',
    );
    expect(find.text('显示 1 条权限记录'), findsOneWidget);
    await _scrollTo(
      tester,
      find.text('便签'),
      'app-permissions-scroll',
    );
    expect(find.text('便签'), findsOneWidget);
    expect(find.text('其他应用'), findsNothing);
    await _scrollTo(
      tester,
      find.byKey(const Key('app-permissions-search')),
      'app-permissions-scroll',
      direction: AxisDirection.up,
    );
    expect(
      tester.widget<TextField>(find.byKey(const Key('app-permissions-search')))
          .controller
          ?.text,
      'com.example.notes',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'runtime permission changes require confirmation and refresh in both views',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var granted = true;
      var permissionReads = 0;
      final changes = <MethodCall>[];
      _mockApps((call) async {
        if (call.method == 'permissionRows') {
          permissionReads++;
          return [_permissionRow(granted: granted)];
        }
        if (call.method == 'changePermission') {
          changes.add(call);
          granted = (call.arguments as Map)['grant'] as bool;
          return {
            'ok': true,
            'code': 'OK',
            'message': '',
            'granted': granted,
          };
        }
        return null;
      });

      await tester.pumpWidget(_app(const AppPermissionsPage()));
      await tester.pumpAndSettle();
      const actionKey = Key(
        'permission-change-0-com.example.notes-android.permission.CAMERA',
      );
      await _scrollTo(tester, find.byKey(actionKey), 'app-permissions-scroll');

      await tester.tap(find.byKey(actionKey));
      await tester.pumpAndSettle();
      expect(find.text('撤销此权限？'), findsOneWidget);
      expect(
        find.textContaining('目标：便签（com.example.notes）'),
        findsOneWidget,
      );
      expect(find.textContaining('撤销可能导致应用进程结束或重启。'), findsOneWidget);
      expect(tester.widget<TextButton>(find.byKey(actionKey)).onPressed, isNull);
      expect(changes, isEmpty);

      await tester.tap(find.byKey(const Key('permission-change-cancel')));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);

      await tester.tap(find.byKey(actionKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('permission-change-confirm')));
      await tester.pumpAndSettle();
      expect(permissionReads, 2);
      expect(find.text('权限已撤销。'), findsOneWidget);
      expect(changes, hasLength(1));
      expect(changes.single.arguments, {
        'package': 'com.example.notes',
        'permission': 'android.permission.CAMERA',
        'uid': 10123,
        'userId': 0,
        'versionCode': 12,
        'lastUpdateTime': 1766959200000,
        'expectedGranted': true,
        'grant': false,
      });

      await _scrollTo(
        tester,
        find.text('按权限'),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.tap(find.text('按权限'));
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.byKey(actionKey), 'app-permissions-scroll');
      expect(
        find.descendant(
          of: find.byKey(actionKey),
          matching: find.text('授权'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(actionKey));
      await tester.pumpAndSettle();
      expect(find.text('授权此权限？'), findsOneWidget);
      await tester.tap(find.byKey(const Key('permission-change-confirm')));
      await tester.pumpAndSettle();
      expect(permissionReads, 3);
      expect(changes, hasLength(2));
      expect(changes.last.arguments, {
        'package': 'com.example.notes',
        'permission': 'android.permission.CAMERA',
        'uid': 10123,
        'userId': 0,
        'versionCode': 12,
        'lastUpdateTime': 1766959200000,
        'expectedGranted': false,
        'grant': true,
      });
      expect(find.text('权限已授权。'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('read-only permission rows do not offer change actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    _mockApps((call) async {
      if (call.method != 'permissionRows') return null;
      return [
        _permissionRow(),
        _permissionRow(
          package: 'com.example.system',
          system: true,
          uid: 1000,
        ),
        _permissionRow(
          package: 'com.example.fixed',
          blockedReason: '由系统策略固定，只读。',
          uid: 10200,
        ),
        _permissionRow(
          package: 'com.example.appop',
          kind: 'appop',
          uid: 10201,
        ),
        _permissionRow(
          package: 'com.example.unknown',
          granted: null,
          uid: 10202,
        ),
      ];
    });

    await tester.pumpWidget(_app(const AppPermissionsPage()));
    await tester.pumpAndSettle();

    expect(
      find.byKey(
        const Key(
          'permission-change-0-com.example.notes-android.permission.CAMERA',
        ),
      ),
      findsOneWidget,
    );
    for (final package in [
      'com.example.system',
      'com.example.fixed',
      'com.example.appop',
      'com.example.unknown',
    ]) {
      expect(
        find.byKey(
          Key('permission-change-0-$package-android.permission.CAMERA'),
        ),
        findsNothing,
      );
    }
    expect(find.text('由系统策略固定，只读。'), findsOneWidget);
    expect(find.text('授权状态未知，无法调整。'), findsOneWidget);
  });

  testWidgets('permission change errors are shown and state is refreshed once', (
    tester,
  ) async {
    var permissionReads = 0;
    var changes = 0;
    _mockApps((call) async {
      if (call.method == 'permissionRows') {
        permissionReads++;
        return [_permissionRow(granted: true)];
      }
      if (call.method == 'changePermission') {
        changes++;
        return {
          'ok': false,
          'code': 'ROOT_DENIED',
          'message': 'Root 授权不可用。',
          'granted': true,
        };
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppPermissionsPage()));
    await tester.pumpAndSettle();
    const actionKey = Key(
      'permission-change-0-com.example.notes-android.permission.CAMERA',
    );
    await _scrollTo(tester, find.byKey(actionKey), 'app-permissions-scroll');
    await tester.tap(find.byKey(actionKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('permission-change-confirm')));
    await tester.pumpAndSettle();

    expect(changes, 1);
    expect(permissionReads, 2);
    expect(find.text('Root 授权不可用。'), findsOneWidget);
    expect(
      tester.widget<WorkbenchNotice>(
        find.byKey(const Key('app-permissions-change-result')),
      ).error,
      isTrue,
    );
  });

  testWidgets('empty permission response has a dedicated state', (tester) async {
    _mockApps((call) async => const []);
    await tester.pumpWidget(_app(const AppPermissionsPage()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('app-permissions-empty')), findsOneWidget);
    expect(find.text('当前用户没有可显示的权限信息。'), findsOneWidget);
  });

  testWidgets('unavailable and failed reads can be retried', (tester) async {
    var attempts = 0;
    _mockApps((call) async {
      if (call.method != 'permissionRows') return null;
      attempts++;
      if (attempts == 1) throw MissingPluginException();
      if (attempts == 2) {
        throw PlatformException(
          code: 'PERMISSION_QUERY_FAILED',
          message: '权限读取失败。',
        );
      }
      return const [];
    });

    await tester.pumpWidget(_app(const AppPermissionsPage()));
    await tester.pumpAndSettle();
    expect(find.text('当前版本不支持读取权限列表。'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-permissions-retry')));
    await tester.pumpAndSettle();
    expect(find.text('权限读取失败。'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-permissions-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app-permissions-empty')), findsOneWidget);
  });
}
