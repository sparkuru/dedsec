import 'package:ctos/app_manager/api.dart';
import 'package:ctos/app_manager/page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _status({
  String state = 'unknown',
  bool? candidate,
  bool? canInstall,
  String? label,
}) => {
  'state': state,
  'candidate': candidate,
  'canInstall': canInstall,
  'label': label,
};

void _mockHandler(Future<Object?> Function(MethodCall call) handler) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(appsChannel, handler);
  addTearDown(() => messenger.setMockMethodCallHandler(appsChannel, null));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'parses APK handler state and invokes no-argument settings methods',
    () async {
      final calls = <MethodCall>[];
      _mockHandler((call) async {
        calls.add(call);
        if (call.method == 'apkHandlerStatus') {
          return _status(
            state: 'other',
            candidate: true,
            canInstall: false,
            label: '文件管理',
          );
        }
        if (call.method == 'openApkHandlerSettings') return true;
        if (call.method == 'openInstallPermissionSettings') return true;
        return null;
      });

      const api = AppManagerApi();
      final status = await api.apkHandlerStatus();
      expect(status.state, ApkHandlerState.other);
      expect(status.candidate, isTrue);
      expect(status.canInstall, isFalse);
      expect(status.label, '文件管理');
      expect(await api.openApkHandlerSettings(), isTrue);
      expect(await api.openInstallPermissionSettings(), isTrue);
      expect(calls.map((call) => call.method), [
        'apkHandlerStatus',
        'openApkHandlerSettings',
        'openInstallPermissionSettings',
      ]);
      expect(calls.every((call) => call.arguments == null), isTrue);

      _mockHandler((call) async => null);
      await expectLater(
        api.openInstallPermissionSettings(),
        throwsFormatException,
      );

      expect(
        () => ApkHandlerStatus.fromMap(_status(state: 'proxy')),
        throwsFormatException,
      );
      expect(
        () => ApkHandlerStatus.fromMap(_status()..['candidate'] = 'yes'),
        throwsFormatException,
      );
    },
  );

  testWidgets('shows handler details and refreshes after returning from settings', (
    tester,
  ) async {
    var current = _status(
      state: 'other',
      candidate: true,
      canInstall: false,
      label: '文件管理',
    );
    var statusCalls = 0;
    var settingsCalls = 0;
    _mockHandler((call) async {
      switch (call.method) {
        case 'list':
          return [];
        case 'apkHandlerStatus':
          statusCalls++;
          return Map<String, Object?>.from(current);
        case 'openApkHandlerSettings':
          settingsCalls++;
          return true;
      }
      return null;
    });

    await tester.pumpWidget(const MaterialApp(home: AppManagerPage()));
    await tester.pumpAndSettle();
    expect(statusCalls, 1);
    await tester.tap(find.byKey(const Key('apk-handler-entry')));
    await tester.pumpAndSettle();
    expect(find.text('文件管理'), findsOneWidget);
    expect(find.text('ctOS 是此 APK 请求的候选应用。'), findsOneWidget);
    expect(find.text('未允许安装未知来源应用。'), findsOneWidget);
    expect(find.textContaining('清除 文件管理 的默认打开设置'), findsOneWidget);

    current = _status(state: 'chooser', candidate: true, canInstall: null);
    await tester.tap(find.byKey(const Key('apk-handler-refresh')));
    await tester.pumpAndSettle();
    expect(statusCalls, 2);
    expect(find.text('系统选择器'), findsOneWidget);
    expect(find.text('系统未提供安装未知来源应用的授权状态。'), findsOneWidget);

    await tester.tap(find.byKey(const Key('apk-handler-settings')));
    await tester.pumpAndSettle();
    expect(settingsCalls, 1);
    current = _status(state: 'self', candidate: true, canInstall: true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(statusCalls, 3);
    expect(find.text('ctOS'), findsOneWidget);
    expect(find.text('已允许安装未知来源应用。'), findsOneWidget);
  });

  testWidgets('keeps candidacy separate and guides non-candidates', (
    tester,
  ) async {
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') {
        return _status(
          state: 'other',
          candidate: false,
          canInstall: true,
          label: '文件管理',
        );
      }
      return null;
    });

    await tester.pumpWidget(const MaterialApp(home: AppManagerPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apk-handler-entry')));
    await tester.pumpAndSettle();
    expect(find.text('文件管理'), findsOneWidget);
    expect(find.text('ctOS 当前不是此 APK 请求的候选应用。'), findsOneWidget);
    expect(find.text('已允许安装未知来源应用。'), findsOneWidget);
    expect(find.textContaining('当前 ROM 可能不提供此候选项'), findsOneWidget);
  });

  testWidgets('reports unknown handler data as unknown without guessing', (
    tester,
  ) async {
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') return _status();
      return null;
    });

    await tester.pumpWidget(const MaterialApp(home: AppManagerPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apk-handler-entry')));
    await tester.pumpAndSettle();
    expect(find.text('无法确认'), findsOneWidget);
    expect(find.text('系统未提供 ctOS 候选资格信息。'), findsOneWidget);
    expect(find.text('系统未提供安装未知来源应用的授权状态。'), findsOneWidget);
    expect(find.textContaining('部分 ROM 不提供该查询或选择入口'), findsOneWidget);
  });

  testWidgets('handler entry and panel fit narrow large-text screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') {
        return _status(state: 'chooser', candidate: true, canInstall: false);
      }
      return null;
    });

    await tester.pumpWidget(const MaterialApp(home: AppManagerPage()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final entry = find.byKey(const Key('apk-handler-entry'));
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('apk-handler-guide')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
