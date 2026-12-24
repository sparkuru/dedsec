import 'dart:async';
import 'dart:convert';

import 'package:ctos/app_version.dart';
import 'package:ctos/main.dart';
import 'package:ctos/ui/ctos_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/overview_navigation.dart';
import 'helpers/root_navigation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var online = false;
  String? rootError;
  Completer<String>? auto;
  Completer<String>? manual;
  final calls = <String>[];

  setUp(() {
    online = false;
    rootError = null;
    auto = null;
    manual = null;
    calls.clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('ctos/terminal'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(native, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'app.version' => {'name': '0.1.0', 'code': 1},
        'root' => manual!.future,
        'rootAuto' =>
          auto?.future ??
              jsonEncode({
                'root': online,
                'attempted': true,
                'output': online ? 'uid=0 (active)' : 'permission denied',
              }),
        'snapshot' => jsonEncode({
          'root': online,
          if (rootError != null) 'rootError': rootError,
          'networks': [],
          'kernel': {
            'source': online ? 'root / procfs' : 'app / procfs',
            'elapsed': 1000,
            'interfaces': [],
            'routes': '',
          },
        }),
        'deviceSnapshot' => jsonEncode({}),
        'connections' => jsonEncode({'output': '', 'apps': {}}),
        'pythonCatalog' => jsonEncode({'scripts': []}),
        _ => null,
      };
    });
  });
  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(native, null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('ctos/terminal'),
      null,
    );
  });

  testWidgets(
    'App information shows version and Root state without requesting access',
    (tester) async {
      online = true;
      await tester.pumpWidget(const CtosApp());
      await tester.pumpAndSettle();
      final info = find.byKey(const Key('root-status-info'));
      expect(find.byTooltip('ROOT 在线'), findsOneWidget);
      expect(
        tester.widget<IconButton>(info).color,
        Theme.of(tester.element(info)).colorScheme.primary,
      );
      expect(tester.getSize(info).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(info).height, greaterThanOrEqualTo(48));
      final title = tester.getRect(find.text('ctOS'));
      final bar = tester.getRect(find.byType(AppBar));
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
        Theme.of(tester.element(info)).navigationBarTheme.backgroundColor,
      );
      expect(tester.getRect(info).left, greaterThan(title.right));
      expect(bar.right - tester.getRect(info).right, lessThanOrEqualTo(16));
      expect(find.textContaining('APP 可用'), findsNothing);
      expect(find.text('● ROOT 在线'), findsNothing);
      await tester.tap(info);
      await tester.pumpAndSettle();
      expect(find.text('ROOT 在线'), findsOneWidget);
      expect(find.text('ctOS 0.1.0 (1)'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(AppVersionLabel),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('root / procfs'), findsNothing);
      expect(find.textContaining('uid=0 (active)'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '已授权'))
            .onPressed,
        isNull,
      );
      expect(calls.where((method) => method == 'root'), isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('再按一次返回键退出'), findsNothing);
      online = false;
      rootError = 'Root session ended; authorize Root again';
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byTooltip('ROOT 未连接'), findsOneWidget);
      expect(
        tester.widget<IconButton>(info).color,
        CtosColors.of(tester.element(info)).warning,
      );
      await tester.tap(info);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining(rootError!), findsNothing);
      expect(find.textContaining('手动重新授权'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '授权 Root'))
            .onPressed,
        isNotNull,
      );
      expect(calls.where((method) => method == 'root'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'pending Root action is disabled and denial does not expose host output',
    (tester) async {
      auto = Completer<String>();
      await tester.pumpWidget(const CtosApp());
      await tester.pump();
      final info = find.byKey(const Key('root-status-info'));
      expect(find.byTooltip('ROOT 授权中'), findsOneWidget);
      expect(
        tester.widget<IconButton>(info).color,
        CtosColors.of(tester.element(info)).warning,
      );
      await tester.tap(info);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('ROOT 授权中'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '授权中…'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byType(CloseButton));
      await tester.pump(const Duration(milliseconds: 400));
      auto!.complete(
        jsonEncode({
          'root': false,
          'attempted': true,
          'output': 'permission denied',
        }),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('ROOT 未连接'), findsOneWidget);
      await tester.tap(info);
      await tester.pumpAndSettle();
      expect(find.textContaining('permission denied'), findsNothing);
      expect(find.widgetWithText(FilledButton, '授权 Root'), findsOneWidget);
      expect(calls.where((method) => method == 'rootAuto'), hasLength(1));
      expect(calls.where((method) => method == 'root'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('manual Root request is explicit, single-flight and retryable', (
    tester,
  ) async {
    manual = Completer<String>();
    await tester.pumpWidget(const CtosApp());
    await tester.pumpAndSettle();
    final info = find.byKey(const Key('root-status-info'));
    await tester.tap(info);
    await tester.pumpAndSettle();
    final action = find.widgetWithText(FilledButton, '授权 Root');
    final request = tester.widget<FilledButton>(action).onPressed!;
    expect(calls.where((method) => method == 'root'), isEmpty);
    await tester.tap(action);
    request(); // A second tap before the dialog rebuilds.
    await tester.pumpAndSettle();
    expect(calls.where((method) => method == 'root'), hasLength(1));
    expect(action, findsNothing);
    expect(find.text('ROOT 授权中'), findsOneWidget);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.tap(info);
    await tester.pumpAndSettle();
    expect(action, findsNothing);
    manual!.complete(jsonEncode({'root': false, 'output': 'denied manually'}));
    await tester.pumpAndSettle();
    expect(find.text('ROOT 未连接'), findsOneWidget);
    expect(find.textContaining('denied manually'), findsNothing);
    expect(find.text('Root 授权未完成，可稍后手动重试。'), findsOneWidget);
    manual = Completer<String>();
    await tester.tap(action);
    await tester.pump();
    online = true;
    manual!.complete(jsonEncode({'root': true, 'output': 'uid=0'}));
    await tester.pumpAndSettle();
    expect(find.text('ROOT 在线'), findsOneWidget);
    expect(find.text('ctOS 0.1.0 (1)'), findsOneWidget);
    expect(action, findsNothing);
    request();
    await tester.pump();
    expect(calls.where((method) => method == 'root'), hasLength(2));
    await tester.pumpWidget(const SizedBox());
  });

  for (final size in [
    const Size(320, 700),
    const Size(375, 812),
    const Size(800, 500),
    const Size(1200, 900),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'overview selector fills content and centers equal categories at $size / $scale',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.pumpWidget(const CtosApp());
          await tester.pumpAndSettle();
          await selectOverviewCategory(tester, '设备');
          final selector = find.byKey(const Key('overview-category-selector'));
          final bounds = tester.getRect(selector);
          final list = tester.widget<ListView>(find.byType(ListView).first);
          final listBounds = tester.getRect(find.byType(ListView).first);
          final padding = list.padding! as EdgeInsets;
          expect(bounds.left, closeTo(listBounds.left + padding.left, .01));
          expect(bounds.right, closeTo(listBounds.right - padding.right, .01));
          expect(bounds.height, greaterThanOrEqualTo(48));
          final labels = ['设备', '网络', '接口', '连接'];
          for (var i = 0; i < labels.length; i++) {
            final text = find.descendant(
              of: selector,
              matching: find.text(labels[i]),
            );
            expect(
              tester.getCenter(text).dx,
              closeTo(bounds.left + bounds.width * (i + .5) / 4, 1),
            );
            expect(text.hitTestable(), findsOneWidget);
          }
          for (final label in labels.skip(1)) {
            await selectOverviewCategory(tester, label);
            expect(
              tester.takeException(),
              isNull,
              reason: '$label at $size / $scale',
            );
          }
          await tester.tap(rootDestination('终端'));
          await tester.pumpAndSettle();
          expect(find.text('TERMINAL / 交互'), findsNothing);
          expect(find.text('选择终端会话'), findsOneWidget);
          expect(find.text('打开本机 Shell 或连接 SSH 主机'), findsNothing);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
