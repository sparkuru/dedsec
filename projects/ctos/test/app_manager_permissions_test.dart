import 'dart:async';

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

Key _permissionSelectKey(Map<String, Object?> row) => Key(
  'permission-select-${row['userId']}-${row['package']}-${row['uid']}-'
  '${row['versionCode']}-${row['lastUpdateTime']}-${row['permission']}',
);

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
        'enabled': true,
        'enhancementSupported': false,
        'enhancementCleanupOnly': false,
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

Future<void> _beginPermissionSelection(WidgetTester tester) async {
  const key = Key('permission-multiselect-toggle');
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _expandPermissionRow(
  WidgetTester tester,
  Map<String, Object?> row, {
  AxisDirection direction = AxisDirection.down,
  bool byApplication = true,
}) async {
  final rowKey = byApplication
      ? Key(
          'permission-by-app-${row['userId']}-${row['package']}-${row['permission']}',
        )
      : Key('permission-by-permission-${row['userId']}-${row['package']}');
  final groupKey = byApplication
      ? Key('permission-group-app-${row['userId']}-${row['package']}')
      : Key('permission-group-permission-${row['permission']}');
  if (find.byKey(rowKey).evaluate().isNotEmpty) return;
  await _scrollTo(
    tester,
    find.byKey(groupKey),
    'app-permissions-scroll',
    direction: direction,
  );
  await tester.tap(find.byKey(groupKey));
  await tester.pumpAndSettle();
  await _scrollTo(
    tester,
    find.byKey(rowKey),
    'app-permissions-scroll',
    direction: direction,
  );
}

Future<void> _openPermissionDetails(
  WidgetTester tester,
  Map<String, Object?> row, {
  AxisDirection direction = AxisDirection.down,
  bool byApplication = true,
}) async {
  await _expandPermissionRow(
    tester,
    row,
    direction: direction,
    byApplication: byApplication,
  );
  final rowKey = byApplication
      ? Key(
          'permission-by-app-${row['userId']}-${row['package']}-${row['permission']}',
        )
      : Key('permission-by-permission-${row['userId']}-${row['package']}');
  await tester.tap(find.byKey(rowKey));
  await tester.pumpAndSettle();
}

Future<void> _selectPermissionRow(
  WidgetTester tester,
  Map<String, Object?> row, {
  AxisDirection direction = AxisDirection.down,
  bool byApplication = true,
}) async {
  final key = _permissionSelectKey(row);
  await _expandPermissionRow(
    tester,
    row,
    direction: direction,
    byApplication: byApplication,
  );
  await _scrollTo(tester, find.byKey(key), 'app-permissions-scroll', direction: direction);
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _confirmPermissionBatch(
  WidgetTester tester, {
  required bool grant,
  AxisDirection direction = AxisDirection.down,
}) async {
  final key = Key(grant ? 'permission-batch-grant' : 'permission-batch-revoke');
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('permission-batch-confirm')), findsOneWidget);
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

  test('common permission identifiers have Chinese display names', () {
    expect(
      AppPermissionRow.fromMap(_permissionRow(title: '')).permissionTitle,
      '相机',
    );
    expect(
      AppPermissionRow.fromMap(_permissionRow(title: 'Camera')).permissionTitle,
      '相机',
    );
    expect(
      permissionDisplayName('android.permission.RECORD_AUDIO'),
      '麦克风',
    );
    expect(
      permissionDisplayName('example.permission.CUSTOM'),
      'example.permission.CUSTOM',
    );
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
    'permission management entry supports both views at narrow large text',
    (tester) async {
      _useSmallLargeView(tester);
      _mockApps((call) async {
        if (call.method == 'list') return const [];
        if (call.method == 'permissionRows') {
          return [
            _permissionRow(),
            _permissionRow(title: '重复相机标签'),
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
              system: true,
              uid: 10422,
            ),
          ];
        }
        return null;
      });

      await tester.pumpWidget(_app(const AppManagerPage()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-manager-permissions')), findsNothing);
      final entry = find.byKey(
        const Key('app-manager-permission-management-entry'),
      );
      await _scrollTo(tester, entry, 'app-manager-scroll');
      expect(tester.getSize(entry).height, greaterThanOrEqualTo(48));
      expect(entry.hitTestable(), findsOneWidget);
      expect(find.text('查看权限并调整支持的运行时授权'), findsOneWidget);
      await tester.tap(entry);
      await tester.pumpAndSettle();

      await _scrollTo(tester, find.text('便签'), 'app-permissions-scroll');
      expect(find.text('便签'), findsOneWidget);
      expect(
        find.byKey(
          const Key('permission-by-app-0-com.example.notes-android.permission.CAMERA'),
        ),
        findsNothing,
      );
      expect(find.text('android.permission.CAMERA'), findsNothing);
      await _expandPermissionRow(tester, _permissionRow());
      expect(find.text('重复相机标签'), findsNothing);
      final cameraRow = find.byKey(
        const Key(
          'permission-by-app-0-com.example.notes-android.permission.CAMERA',
        ),
      );
      await _scrollTo(tester, cameraRow, 'app-permissions-scroll');
      expect(find.text('相机'), findsOneWidget);
      await tester.tap(cameraRow);
      await tester.pumpAndSettle();
      expect(find.text('权限标识'), findsOneWidget);
      expect(find.text('android.permission.CAMERA'), findsOneWidget);
      await tester.tap(find.byKey(const Key('permission-detail-close')));
      await tester.pumpAndSettle();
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
      await _expandPermissionRow(
        tester,
        _permissionRow(
          permission: 'android.permission.INTERNET',
          title: '网络访问',
          kind: 'other',
          granted: false,
        ),
        direction: AxisDirection.up,
      );
      expect(find.text('网络访问'), findsOneWidget);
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
        find.text('显示 2 条权限记录'),
        'app-permissions-scroll',
      );
      expect(find.text('显示 2 条权限记录'), findsOneWidget);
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
        find.byKey(const Key('permission-app-filter-system')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.tap(find.byKey(const Key('permission-app-filter-system')));
      await tester.pumpAndSettle();
      await _scrollTo(
        tester,
        find.byKey(const Key('app-permissions-search')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await _expandPermissionRow(
        tester,
        _permissionRow(
          permission: 'android.permission.INTERNET',
          title: '网络访问',
          kind: 'other',
          granted: false,
        ),
        byApplication: false,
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
      await _openPermissionDetails(
        tester,
        _permissionRow(
          package: 'com.example.backup',
          label: '备份应用',
          permission: 'android.permission.MANAGE_EXTERNAL_STORAGE',
          title: '所有文件访问',
          kind: 'special',
          granted: null,
          system: true,
          uid: 10422,
        ),
        direction: AxisDirection.up,
        byApplication: false,
      );
      await tester.tap(find.byKey(const Key('permission-detail-close')));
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
        find.byKey(const Key('app-permissions-search')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      expect(
        tester.widget<TextField>(find.byKey(const Key('app-permissions-search')))
            .controller
            ?.text,
        '',
      );
      await _scrollTo(
        tester,
        find.byKey(const Key('permission-app-filter-all')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.tap(find.byKey(const Key('permission-app-filter-all')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('permission-app-filter-third-party')),
      );
      await tester.pumpAndSettle();
      expect(find.text('请选择应用分类，或调整搜索和状态筛选。'), findsOneWidget);
      await tester.tap(find.byKey(const Key('permission-app-filter-all')));
      await tester.pumpAndSettle();
      await _scrollTo(
        tester,
        find.text('所有文件访问'),
        'app-permissions-scroll',
      );
      expect(find.text('所有文件访问'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('permission management does not duplicate APK install access', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(appsChannel, (call) async {
      calls.add(call);
      if (call.method == 'permissionRows') return const [];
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
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(appsChannel, null));

    await tester.pumpWidget(_app(const AppPermissionsPage()));
    await tester.pumpAndSettle();

    expect(calls.map((call) => call.method), ['permissionRows']);
    expect(find.text('安装未知来源应用'), findsNothing);
    expect(find.byKey(const Key('install-permission-settings')), findsNothing);
  });

  testWidgets(
    'long permission identifiers stay in scrollable details at large text',
    (tester) async {
      _useSmallLargeView(tester);
      final suffix = List.filled(40, 'LONG_IDENTIFIER').join('_');
      final permission = 'example.permission.$suffix';
      const applicationName = '这是一个用于验证详情标题截断的超长应用名称';
      final row = _permissionRow(
        package: 'com.example.longlabel',
        label: applicationName,
        permission: permission,
        title: permission,
      );
      _mockApps((call) async {
        if (call.method == 'permissionRows') return [row];
        return null;
      });

      await tester.pumpWidget(_app(const AppPermissionsPage()));
      await tester.pumpAndSettle();
      await _openPermissionDetails(tester, row);

      final title = tester.widget<Text>(
        find.byKey(const Key('permission-detail-title')),
      );
      expect(title.data, '权限详情');
      expect(title.maxLines, 2);
      expect(title.overflow, TextOverflow.ellipsis);
      final application = tester.widget<Text>(
        find.byKey(const Key('permission-detail-application')),
      );
      expect(application.maxLines, 1);
      expect(application.overflow, TextOverflow.ellipsis);

      final detailScroll = find.byKey(
        const PageStorageKey('permission-detail-scroll'),
      );
      expect(
        find.descendant(of: detailScroll, matching: find.text(permission)),
        findsOneWidget,
      );
      await _scrollTo(
        tester,
        find.descendant(
          of: detailScroll,
          matching: find.text(applicationName),
        ),
        'permission-detail-scroll',
      );
      expect(
        find.descendant(
          of: detailScroll,
          matching: find.text(applicationName),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      final action = find.byKey(
        Key('permission-change-0-com.example.longlabel-$permission'),
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('撤销此权限？'), findsOneWidget);
      expect(find.textContaining('权限：$permission'), findsOneWidget);
      expect(
        find.textContaining('权限：$permission（$permission）'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'application summaries distinguish same names and mark system apps read only',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      _mockApps((call) async {
        if (call.method != 'permissionRows') return null;
        return [
          _permissionRow(
            package: 'com.example.alpha',
            label: '同名应用',
            uid: 10201,
          ),
          _permissionRow(
            package: 'com.example.beta',
            label: '同名应用',
            system: true,
            uid: 1000,
          ),
        ];
      });

      await tester.pumpWidget(_app(const AppPermissionsPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('permission-app-filter-system')));
      await tester.pumpAndSettle();

      expect(find.text('同名应用'), findsNWidgets(2));
      expect(find.text('com.example.alpha'), findsOneWidget);
      expect(find.text('com.example.beta'), findsOneWidget);
      expect(find.textContaining('系统应用 · 只读'), findsOneWidget);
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
      if (call.method == 'detail') {
        return _appMap(
          package: 'com.android.settings',
          label: '系统设置',
          system: true,
        );
      }
      if (call.method == 'permissionRows') {
        return [
          _permissionRow(
            package: 'com.android.settings',
            label: '系统设置',
            system: true,
            uid: 1000,
          ),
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

    await tester.pumpWidget(
      _app(const AppDetailPage(package: 'com.android.settings')),
    );
    await tester.pumpAndSettle();
    final entry = find.byKey(const Key('app-detail-permissions-open'));
    await _scrollTo(tester, entry, 'app-detail-scroll');
    expect(tester.getSize(entry).height, greaterThanOrEqualTo(48));
    await tester.tap(entry);
    await tester.pumpAndSettle();

    expect(find.text('权限管理'), findsOneWidget);
    await _scrollTo(
      tester,
      find.text('显示 1 条权限记录'),
      'app-permissions-scroll',
    );
    expect(find.text('显示 1 条权限记录'), findsOneWidget);
    await _scrollTo(tester, find.text('系统设置'), 'app-permissions-scroll');
    expect(find.text('系统设置'), findsOneWidget);
    expect(find.text('其他应用'), findsNothing);
    expect(
      tester.widget<FilterChip>(
        find.byKey(const Key('permission-app-filter-system')),
      ).selected,
      isTrue,
    );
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
        'com.android.settings',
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
      final row = _permissionRow(granted: true);
      _mockApps((call) async {
        if (call.method == 'permissionRows') {
          permissionReads++;
          return [{...row, 'granted': granted}];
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
      await _openPermissionDetails(tester, row);
      expect(find.byKey(actionKey), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(actionKey)).onPressed,
        isNotNull,
      );
      expect(find.byKey(actionKey).hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(actionKey));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('permission-detail-close')), findsNothing);
      expect(find.byKey(const Key('permission-change-confirm')), findsOneWidget);
      expect(find.text('撤销此权限？'), findsOneWidget);
      expect(
        find.textContaining('目标：便签（com.example.notes）'),
        findsOneWidget,
      );
      expect(find.textContaining('撤销可能导致应用进程结束或重启。'), findsOneWidget);
      expect(changes, isEmpty);

      await tester.tap(find.byKey(const Key('permission-change-cancel')));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);

      await _openPermissionDetails(tester, row);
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
      await _openPermissionDetails(tester, row, byApplication: false);
      expect(find.text('授权权限'), findsOneWidget);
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
    final rows = [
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
      _permissionRow(
        package: 'com.example.special',
        kind: 'special',
        granted: null,
        uid: 10203,
      ),
    ];
    _mockApps((call) async {
      if (call.method != 'permissionRows') return null;
      return rows;
    });

    await tester.pumpWidget(_app(const AppPermissionsPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('permission-app-filter-all')));
    await tester.pumpAndSettle();

    final changeableRow = rows.first;
    await _openPermissionDetails(tester, changeableRow);
    expect(find.text('UID'), findsOneWidget);
    expect(
      find.byKey(
        const Key(
          'permission-change-0-com.example.notes-android.permission.CAMERA',
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('permission-detail-close')));
    await tester.pumpAndSettle();
    final readOnlyRows = rows.skip(1).toList()
      ..sort(
        (left, right) => (left['package'] as String).compareTo(
          right['package'] as String,
        ),
      );
    for (final row in readOnlyRows) {
      await _openPermissionDetails(tester, row);
      expect(
        find.byKey(
          Key(
            'permission-change-${row['userId']}-${row['package']}-${row['permission']}',
          ),
        ),
        findsNothing,
      );
      if (row['blockedReason'] is String) {
        expect(
          find.text(row['blockedReason'] as String),
          findsOneWidget,
        );
      } else if (row['system'] == true) {
        expect(find.text('系统应用权限只读。'), findsOneWidget);
      } else if (row['kind'] == 'special') {
        expect(find.text('特殊访问状态未知'), findsOneWidget);
        expect(find.text('仅支持调整运行时权限。'), findsOneWidget);
      } else if (row['granted'] == null) {
        expect(find.text('授权状态未知，无法调整。'), findsOneWidget);
      } else if (row['kind'] == 'appop') {
        expect(find.text('仅支持调整运行时权限。'), findsOneWidget);
      }
      await tester.tap(find.byKey(const Key('permission-detail-close')));
      await tester.pumpAndSettle();
    }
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
    final row = _permissionRow();
    const actionKey = Key(
      'permission-change-0-com.example.notes-android.permission.CAMERA',
    );
    await _openPermissionDetails(tester, row);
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

  testWidgets(
    'batch preview includes mixed skips and selection survives both views',
    (tester) async {
      _useSmallLargeView(tester);
      final executable = _permissionRow(
        package: 'com.example.camera',
        label: '相机应用',
        granted: false,
        uid: 10201,
      );
      final alreadyGranted = _permissionRow(
        package: 'com.example.already',
        label: '已授权应用',
        granted: true,
        uid: 10202,
      );
      final readOnly = _permissionRow(
        package: 'com.example.system',
        label: '系统应用',
        granted: false,
        system: true,
        uid: 1000,
      );
      var currentRows = [executable, alreadyGranted, readOnly];
      final changes = <MethodCall>[];
      _mockApps((call) async {
        if (call.method == 'permissionRows') {
          return currentRows.map((row) => Map<String, Object?>.of(row)).toList();
        }
        if (call.method == 'changePermission') {
          changes.add(call);
          final args = call.arguments as Map;
          final package = args['package'] as String;
          final grant = args['grant'] as bool;
          currentRows = currentRows
              .map(
                (row) => row['package'] == package
                    ? {...row, 'granted': grant}
                    : row,
              )
              .toList();
          return {
            'ok': true,
            'code': 'OK',
            'message': '',
            'granted': grant,
          };
        }
        return null;
      });

      await tester.pumpWidget(_app(const AppPermissionsPage()));
      await tester.pumpAndSettle();
      await _beginPermissionSelection(tester);
      await _selectPermissionRow(tester, alreadyGranted);
      await _selectPermissionRow(tester, executable);

      await _scrollTo(
        tester,
        find.text('按权限'),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.tap(find.text('按权限'));
      await tester.pumpAndSettle();
      await _scrollTo(
        tester,
        find.byKey(const Key('permission-app-filter-system')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      await tester.tap(
        find.byKey(const Key('permission-app-filter-system')),
      );
      await tester.pumpAndSettle();
      await _selectPermissionRow(tester, readOnly, byApplication: false);
      await _confirmPermissionBatch(
        tester,
        grant: true,
        direction: AxisDirection.up,
      );

      expect(
        find.text('共 3 项：1 项将执行，2 项跳过。每项按顺序单独复核。'),
        findsOneWidget,
      );
      final previewList = find.byKey(
        const Key('permission-batch-preview-list'),
      );
      final systemReason = find.descendant(
        of: previewList,
        matching: find.textContaining('系统应用权限只读'),
      );
      await tester.scrollUntilVisible(
        systemReason,
        120,
        scrollable: find
            .descendant(of: previewList, matching: find.byType(Scrollable))
            .first,
      );
      expect(
        systemReason,
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('permission-batch-confirm')));
      await tester.pumpAndSettle();

      expect(changes, hasLength(1));
      expect((changes.single.arguments as Map)['package'], executable['package']);
      await _scrollTo(
        tester,
        find.byKey(const Key('app-permissions-batch-summary')),
        'app-permissions-scroll',
        direction: AxisDirection.up,
      );
      expect(
        find.textContaining('成功 1 项，失败 0 项，跳过 2 项，未知 0 项'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('batch records partial failure and retries only failed rows', (
    tester,
  ) async {
    final first = _permissionRow(
      package: 'com.example.success',
      label: '成功目标',
      granted: false,
      uid: 10211,
    );
    final second = _permissionRow(
      package: 'com.example.retry',
      label: '重试目标',
      granted: false,
      uid: 10212,
    );
    var currentRows = [first, second];
    var secondAttempts = 0;
    final changes = <MethodCall>[];
    _mockApps((call) async {
      if (call.method == 'permissionRows') {
        return currentRows.map((row) => Map<String, Object?>.of(row)).toList();
      }
      if (call.method == 'changePermission') {
        changes.add(call);
        final args = call.arguments as Map;
        final package = args['package'] as String;
        final grant = args['grant'] as bool;
        if (package == second['package'] && secondAttempts++ == 0) {
          return {
            'ok': false,
            'code': 'ROOT_FAILED',
            'message': '第二项操作失败。',
            'granted': false,
          };
        }
        currentRows = currentRows
            .map(
              (row) => row['package'] == package
                  ? {...row, 'granted': grant}
                  : row,
            )
            .toList();
        return {
          'ok': true,
          'code': 'OK',
          'message': '',
          'granted': grant,
        };
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppPermissionsPage()));
    await tester.pumpAndSettle();
    await _beginPermissionSelection(tester);
    await _selectPermissionRow(tester, first);
    await _selectPermissionRow(tester, second);
    await _confirmPermissionBatch(tester, grant: true);
    await tester.tap(find.byKey(const Key('permission-batch-confirm')));
    await tester.pumpAndSettle();

    expect(changes, hasLength(2));
    await _scrollTo(
      tester,
      find.byKey(const Key('app-permissions-batch-summary')),
      'app-permissions-scroll',
      direction: AxisDirection.up,
    );
    expect(
      find.textContaining('成功 1 项，失败 1 项，跳过 0 项，未知 0 项'),
      findsOneWidget,
    );
    final retryKey = const Key('permission-batch-retry-failed');
    await _scrollTo(tester, find.byKey(retryKey), 'app-permissions-scroll');
    await tester.tap(find.byKey(retryKey));
    await tester.pumpAndSettle();
    final previewList = find.byKey(const Key('permission-batch-preview-list'));
    expect(
      find.descendant(
        of: previewList,
        matching: find.textContaining('com.example.retry'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: previewList,
        matching: find.textContaining('com.example.success'),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('permission-batch-confirm')));
    await tester.pumpAndSettle();

    expect(changes, hasLength(3));
    expect(
      (changes[0].arguments as Map)['package'],
      'com.example.success',
    );
    expect(
      (changes[1].arguments as Map)['package'],
      'com.example.retry',
    );
    expect(
      (changes[2].arguments as Map)['package'],
      'com.example.retry',
    );
    await _scrollTo(
      tester,
      find.byKey(const Key('app-permissions-batch-summary')),
      'app-permissions-scroll',
      direction: AxisDirection.up,
    );
    expect(
      find.textContaining('成功 2 项，失败 0 项，跳过 0 项，未知 0 项'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('backgrounding stops the next batch permission change', (
    tester,
  ) async {
    final first = _permissionRow(
      package: 'com.example.first',
      label: '第一项',
      granted: false,
      uid: 10221,
    );
    final second = _permissionRow(
      package: 'com.example.second',
      label: '第二项',
      granted: false,
      uid: 10222,
    );
    final firstChange = Completer<Object?>();
    final changes = <MethodCall>[];
    var currentRows = [first, second];
    var permissionReads = 0;
    _mockApps((call) async {
      if (call.method == 'permissionRows') {
        permissionReads++;
        return currentRows;
      }
      if (call.method == 'changePermission') {
        changes.add(call);
        if ((call.arguments as Map)['package'] == first['package']) {
          return firstChange.future;
        }
        return {
          'ok': true,
          'code': 'OK',
          'message': '',
          'granted': true,
        };
      }
      return null;
    });

    await tester.pumpWidget(_app(const AppPermissionsPage()));
    await tester.pumpAndSettle();
    await _beginPermissionSelection(tester);
    await _selectPermissionRow(tester, first);
    await _selectPermissionRow(tester, second);
    await _confirmPermissionBatch(tester, grant: true);
    await tester.tap(find.byKey(const Key('permission-batch-confirm')));
    await tester.pump();

    expect(changes, hasLength(1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    currentRows = currentRows
        .map(
          (row) => row['package'] == first['package']
              ? {...row, 'granted': true}
              : row,
        )
        .toList();
    firstChange.complete({
      'ok': true,
      'code': 'OK',
      'message': '',
      'granted': true,
    });
    await tester.pumpAndSettle();

    expect(changes, hasLength(1));
    await _scrollTo(
      tester,
      find.byKey(const Key('app-permissions-batch-summary')),
      'app-permissions-scroll',
      direction: AxisDirection.up,
    );
    expect(
      find.textContaining('成功 1 项，失败 0 项，跳过 1 项，未知 0 项'),
      findsOneWidget,
    );
    final backgroundReason = find.textContaining(
      '应用已退到后台，后续项目未执行。',
    );
    await _scrollTo(tester, backgroundReason, 'app-permissions-scroll');
    expect(backgroundReason, findsOneWidget);
    expect(permissionReads, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(permissionReads, 2);
    expect(changes, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'cancelled preview can reopen and route exit stops after delayed first item',
    (tester) async {
      final first = _permissionRow(
        package: 'com.example.delayed',
        label: '延迟项目',
        granted: false,
        uid: 10231,
      );
      final second = _permissionRow(
        package: 'com.example.after',
        label: '后续项目',
        granted: false,
        uid: 10232,
      );
      final firstChange = Completer<Object?>();
      final changes = <MethodCall>[];
      var permissionReads = 0;
      _mockApps((call) async {
        if (call.method == 'permissionRows') {
          permissionReads++;
          return [first, second];
        }
        if (call.method == 'changePermission') {
          changes.add(call);
          return firstChange.future;
        }
        return null;
      });

      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          theme: CtosTheme.dark(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open-permission-page'),
                  onPressed: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const AppPermissionsPage(),
                      ),
                    );
                  },
                  child: const Text('打开权限页'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open-permission-page')));
      await tester.pumpAndSettle();
      await _beginPermissionSelection(tester);
      await _selectPermissionRow(tester, first);
      await _selectPermissionRow(tester, second);

      await _confirmPermissionBatch(tester, grant: true);
      await tester.tap(find.byKey(const Key('permission-batch-cancel')));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      expect(
        find.byKey(const Key('permission-batch-confirm')),
        findsNothing,
      );

      await _confirmPermissionBatch(tester, grant: true);
      await tester.tap(find.byKey(const Key('permission-batch-confirm')));
      await tester.pumpAndSettle();
      expect(changes, hasLength(1));

      navigatorKey.currentState!.pop();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(AppPermissionsPage), findsOneWidget);
      firstChange.complete({
        'ok': true,
        'code': 'OK',
        'message': '',
        'granted': true,
      });
      await tester.pump();

      expect(changes, hasLength(1));
      expect(permissionReads, 1);
      await tester.pumpAndSettle();
      expect(find.byType(AppPermissionsPage), findsNothing);
      expect(changes, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );
}
