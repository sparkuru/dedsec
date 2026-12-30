import 'dart:async';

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
  bool? enabled = true,
  Map<String, Object?>? installRequest,
  bool? enhancementSupported = false,
  bool? enhancementCleanupOnly = false,
}) => {
  'state': state,
  'candidate': candidate,
  'canInstall': canInstall,
  'label': label,
  'enabled': enabled,
  if (installRequest != null) 'installRequest': installRequest,
  'enhancementSupported': enhancementSupported,
  'enhancementCleanupOnly': enhancementCleanupOnly,
};

void _mockHandler(Future<Object?> Function(MethodCall call) handler) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(appsChannel, handler);
  addTearDown(() => messenger.setMockMethodCallHandler(appsChannel, null));
}

Future<void> _tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openHandler(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: AppManagerPage()));
  await tester.pumpAndSettle();
  await _tapVisible(tester, find.byKey(const Key('apk-handler-entry')));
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
      expect(status.enabled, isTrue);
      expect(status.enhancementSupported, isFalse);
      expect(status.enhancementCleanupOnly, isFalse);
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
      expect(
        () => ApkHandlerStatus.fromMap(_status()..['enabled'] = 'yes'),
        throwsFormatException,
      );
      expect(
        () => ApkHandlerStatus.fromMap(
          _status()..['enhancementSupported'] = 'yes',
        ),
        throwsFormatException,
      );
      expect(
        () => ApkHandlerStatus.fromMap(
          _status()..['enhancementCleanupOnly'] = 'yes',
        ),
        throwsFormatException,
      );
      final legacy = _status()
        ..remove('enabled')
        ..remove('enhancementSupported')
        ..remove('enhancementCleanupOnly');
      expect(ApkHandlerStatus.fromMap(legacy).enabled, isNull);
      expect(ApkHandlerStatus.fromMap(legacy).enhancementSupported, isNull);
      expect(ApkHandlerStatus.fromMap(legacy).enhancementCleanupOnly, isNull);
      final cleanup = ApkHandlerStatus.fromMap(
        _status(enhancementSupported: false, enhancementCleanupOnly: true),
      );
      expect(cleanup.enhancementSupported, isFalse);
      expect(cleanup.enhancementCleanupOnly, isTrue);
    },
  );

  test('install request never inherits VIEW or install permission', () {
    final raw = _status(state: 'self', candidate: true, canInstall: true);
    final legacy = ApkHandlerStatus.fromMap(raw);
    expect(legacy.installRequest.state, ApkHandlerState.unknown);
    expect(legacy.installRequest.candidate, isNull);
    raw['installRequest'] = {'state': 'chooser', 'candidate': false};
    final parsed = ApkHandlerStatus.fromMap(raw);
    expect(parsed.installRequest.state, ApkHandlerState.chooser);
    expect(parsed.installRequest.candidate, isFalse);
    expect(parsed.canInstall, isTrue);
    raw['installRequest'] = {'state': 'self', 'candidate': 'yes'};
    expect(() => ApkHandlerStatus.fromMap(raw), throwsFormatException);
  });

  testWidgets('entry distinguishes different targets and matching results', (
    tester,
  ) async {
    var current = _status(
      state: 'self',
      candidate: true,
      installRequest: {'state': 'other', 'label': '安装器', 'candidate': true},
    );
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') return current;
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: AppManagerPage()));
    await tester.pumpAndSettle();
    expect(find.text('打开：ctOS · 安装请求：安装器'), findsOneWidget);
    await _tapVisible(tester, find.byKey(const Key('apk-handler-entry')));
    current = _status(
      state: 'self',
      candidate: true,
      installRequest: {'state': 'self', 'candidate': true},
    );
    await _tapVisible(tester, find.byKey(const Key('apk-handler-close')));
    expect(find.text('打开和安装请求均由 ctOS 处理'), findsOneWidget);
  });

  test('receiver controls validate channel results and exact payloads', () async {
    final calls = <MethodCall>[];
    var result = 'absent';
    _mockHandler((call) async {
      calls.add(call);
      if (call.method == 'setApkReceiverEnabled') return false;
      if (call.method == 'apkEnhancement') return result;
      return null;
    });
    const api = AppManagerApi();
    expect(await api.setApkReceiverEnabled(false), isFalse);
    expect(calls.last.arguments, {'enabled': false});
    for (final state in ApkEnhancementState.values) {
      result = state.name;
      expect(await api.apkEnhancement(ApkEnhancementOperation.inspect), state);
      expect(calls.last.arguments, {'operation': 'inspect'});
    }
    await api.apkEnhancement(ApkEnhancementOperation.enable);
    expect(calls.last.arguments, {'operation': 'enable'});
    await api.apkEnhancement(ApkEnhancementOperation.restore);
    expect(calls.last.arguments, {'operation': 'restore'});

    result = 'unexpected';
    await expectLater(
      api.apkEnhancement(ApkEnhancementOperation.inspect),
      throwsFormatException,
    );
    _mockHandler((call) async => null);
    await expectLater(api.setApkReceiverEnabled(true), throwsFormatException);
  });

  testWidgets('entry switch uses readback and rejects repeated operations', (
    tester,
  ) async {
    var current = _status(state: 'self', candidate: true, enabled: true);
    final pending = Completer<bool>();
    final calls = <MethodCall>[];
    _mockHandler((call) async {
      calls.add(call);
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') return current;
      if (call.method == 'setApkReceiverEnabled') return pending.future;
      return null;
    });

    await _openHandler(tester);
    final switchFinder = find.byKey(const Key('apk-receiver-switch'));
    final onChanged = tester.widget<SwitchListTile>(switchFinder).onChanged!;
    onChanged(false);
    onChanged(false);
    await tester.pump();
    expect(calls.where((call) => call.method == 'setApkReceiverEnabled').length, 1);
    expect(tester.widget<SwitchListTile>(switchFinder).onChanged, isNull);
    expect(
      tester.widget<IconButton>(find.byKey(const Key('apk-handler-close')))
          .onPressed,
      isNull,
    );
    current = _status(state: 'other', candidate: false, enabled: false);
    pending.complete(false);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(switchFinder).value, isFalse);
    expect(find.textContaining('外部 APK 入口已关闭'), findsOneWidget);
    expect(calls.where((call) => call.method == 'apkEnhancement'), isEmpty);
  });

  testWidgets('duplicate refreshes share the one pending status request', (
    tester,
  ) async {
    final pending = Completer<Object?>();
    var statusCalls = 0;
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') {
        statusCalls++;
        return statusCalls == 1 ? _status() : pending.future;
      }
      return null;
    });
    await _openHandler(tester);
    final refresh = find.byKey(const Key('apk-handler-refresh'));
    final onPressed = tester.widget<OutlinedButton>(refresh).onPressed!;
    onPressed();
    onPressed();
    await tester.pump();
    expect(statusCalls, 2);
    pending.complete(_status(state: 'chooser', candidate: true));
    await tester.pumpAndSettle();
    expect(statusCalls, 2);
    expect(find.text('系统选择器 · ctOS 可选'), findsOneWidget);
  });

  testWidgets('late parent status cannot overwrite the completed switch', (
    tester,
  ) async {
    final oldStatus = Completer<Object?>();
    var statusCalls = 0;
    var enabled = true;
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') {
        statusCalls++;
        if (statusCalls == 1) return oldStatus.future;
        return _status(
          state: enabled ? 'self' : 'other',
          candidate: enabled,
          enabled: enabled,
        );
      }
      if (call.method == 'setApkReceiverEnabled') {
        enabled = (call.arguments as Map)['enabled'] as bool;
        return enabled;
      }
      return null;
    });

    await tester.pumpWidget(const MaterialApp(home: AppManagerPage()));
    await tester.pump();
    await _tapVisible(tester, find.byKey(const Key('apk-handler-entry')));
    await _tapVisible(tester, find.byKey(const Key('apk-receiver-switch')));
    expect(enabled, isFalse);
    await _tapVisible(tester, find.byKey(const Key('apk-handler-close')));
    expect(find.text('已关闭外部 APK 接收'), findsOneWidget);
    oldStatus.complete(_status(state: 'self', candidate: true, enabled: true));
    await tester.pumpAndSettle();
    expect(find.text('已关闭外部 APK 接收'), findsOneWidget);
  });

  testWidgets('failed switch with failed readback stays unknown until retried', (
    tester,
  ) async {
    var statusCalls = 0;
    var canRead = false;
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') {
        statusCalls++;
        if (statusCalls == 1) return _status(enabled: true);
        if (canRead) return _status(enabled: false);
        throw PlatformException(code: 'READ_FAILED');
      }
      if (call.method == 'setApkReceiverEnabled') {
        throw PlatformException(code: 'WRITE_FAILED');
      }
      return null;
    });
    await _openHandler(tester);
    await _tapVisible(tester, find.byKey(const Key('apk-receiver-switch')));
    final switchFinder = find.byKey(const Key('apk-receiver-switch'));
    expect(tester.widget<SwitchListTile>(switchFinder).onChanged, isNull);
    expect(find.text('系统未提供入口开关状态。'), findsOneWidget);
    expect(find.byKey(const Key('apk-handler-refresh-error')), findsOneWidget);

    canRead = true;
    await _tapVisible(tester, find.byKey(const Key('apk-handler-refresh')));
    expect(tester.widget<SwitchListTile>(switchFinder).value, isFalse);
    expect(tester.widget<SwitchListTile>(switchFinder).onChanged, isNotNull);
  });

  testWidgets('enhancement requires inspection and confirms each disk change', (
    tester,
  ) async {
    final operations = <String>[];
    var disk = 'absent';
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') {
        return _status(
          state: 'other',
          candidate: true,
          enhancementSupported: true,
        );
      }
      if (call.method == 'apkEnhancement') {
        final operation = (call.arguments as Map)['operation'] as String;
        operations.add(operation);
        if (operation == 'enable') disk = 'owned';
        if (operation == 'restore') disk = 'absent';
        return disk;
      }
      return null;
    });

    await _openHandler(tester);
    expect(operations, isEmpty);
    await _tapVisible(
      tester,
      find.byKey(const PageStorageKey('apk-enhancement-section')),
    );
    expect(operations, isEmpty);
    expect(find.textContaining('优先使用 ctOS 打开 APK'), findsOneWidget);
    expect(find.textContaining('影响整台手机'), findsOneWidget);
    expect(find.textContaining('启用或恢复后请手动重启手机'), findsOneWidget);
    expect(find.textContaining('卸载 ctOS 前请先恢复'), findsOneWidget);
    await _tapVisible(tester, find.byKey(const Key('apk-enhancement-inspect')));
    expect(operations, ['inspect']);
    expect(find.text('尚未设置增强。'), findsOneWidget);

    await _tapVisible(tester, find.byKey(const Key('apk-enhancement-enable')));
    expect(find.text('确认启用增强？'), findsOneWidget);
    await _tapVisible(tester, find.text('取消').last);
    expect(operations, ['inspect']);
    await _tapVisible(tester, find.byKey(const Key('apk-enhancement-enable')));
    await _tapVisible(tester, find.byKey(const Key('apk-enhancement-confirm')));
    expect(operations, ['inspect', 'enable']);
    expect(find.textContaining('已检测到增强配置。'), findsOneWidget);
    expect(find.text('其他应用 · ctOS 可选'), findsOneWidget);

    await _tapVisible(tester, find.byKey(const Key('apk-enhancement-restore')));
    expect(find.text('确认恢复增强设置？'), findsOneWidget);
    await _tapVisible(tester, find.text('取消').last);
    expect(operations, ['inspect', 'enable']);
    await _tapVisible(tester, find.byKey(const Key('apk-enhancement-restore')));
    await _tapVisible(tester, find.byKey(const Key('apk-enhancement-confirm')));
    expect(operations, ['inspect', 'enable', 'restore']);
    expect(find.text('尚未设置增强。'), findsOneWidget);
  });

  for (final cleanup in [false, true]) {
    testWidgets('legacy restore targets only inspected version (OTA: $cleanup)', (
      tester,
    ) async {
      final operations = <String>[];
      _mockHandler((call) async {
        if (call.method == 'list') return [];
        if (call.method == 'apkHandlerStatus') {
          return _status(
            enhancementSupported: !cleanup,
            enhancementCleanupOnly: cleanup,
          );
        }
        if (call.method == 'apkEnhancement') {
          final operation = (call.arguments as Map)['operation'] as String;
          operations.add(operation);
          return operation == 'inspect' ? 'legacy' : 'absent';
        }
        return null;
      });
      await _openHandler(tester);
      await _tapVisible(
        tester,
        find.byKey(const PageStorageKey('apk-enhancement-section')),
      );
      await _tapVisible(tester, find.byKey(const Key('apk-enhancement-inspect')));
      expect(operations, ['inspect']);
      expect(
        find.textContaining(cleanup ? '当前系统仅允许恢复' : '请先恢复，再启用增强'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('apk-enhancement-enable')), findsNothing);
      await _tapVisible(tester, find.byKey(const Key('apk-enhancement-restore')));
      expect(find.textContaining('将移除旧版 ctOS'), findsOneWidget);
      expect(operations, ['inspect']);
      await _tapVisible(tester, find.byKey(const Key('apk-enhancement-confirm')));
      expect(operations, ['inspect', 'restoreLegacy']);
      expect(
        find.byKey(const Key('apk-enhancement-enable')),
        cleanup ? findsNothing : findsOneWidget,
      );
    });
  }

  for (final supported in [false, true]) {
    testWidgets('OTA cleanup permits only inspection and restore ($supported)', (
      tester,
    ) async {
      final operations = <String>[];
      var state = 'absent';
      _mockHandler((call) async {
        if (call.method == 'list') return [];
        if (call.method == 'apkHandlerStatus') {
          return _status(
            enhancementSupported: supported,
            enhancementCleanupOnly: true,
          );
        }
        if (call.method == 'apkEnhancement') {
          final operation = (call.arguments as Map)['operation'] as String;
          operations.add(operation);
          if (operation == 'restore') state = 'absent';
          return state;
        }
        return null;
      });

      await _openHandler(tester);
      expect(operations, isEmpty);
      await _tapVisible(
        tester,
        find.byKey(const PageStorageKey('apk-enhancement-section')),
      );
      expect(find.text('系统更新后仅可恢复'), findsOneWidget);
      await _tapVisible(tester, find.byKey(const Key('apk-enhancement-inspect')));
      expect(find.text('尚未设置增强。'), findsOneWidget);
      expect(find.byKey(const Key('apk-enhancement-enable')), findsNothing);
      expect(find.byKey(const Key('apk-enhancement-restore')), findsNothing);

      state = 'owned';
      await _tapVisible(tester, find.byKey(const Key('apk-enhancement-inspect')));
      expect(find.textContaining('已检测到增强配置。'), findsOneWidget);
      expect(find.byKey(const Key('apk-enhancement-enable')), findsNothing);
      await _tapVisible(tester, find.byKey(const Key('apk-enhancement-restore')));
      await _tapVisible(tester, find.text('取消').last);
      expect(operations, ['inspect', 'inspect']);
      await _tapVisible(tester, find.byKey(const Key('apk-enhancement-restore')));
      await _tapVisible(tester, find.byKey(const Key('apk-enhancement-confirm')));
      expect(operations, ['inspect', 'inspect', 'restore']);
      expect(find.text('尚未设置增强。'), findsOneWidget);
      expect(find.byKey(const Key('apk-enhancement-enable')), findsNothing);
    });
  }

  testWidgets('handler sheet retains outside dismissal and drag support', (
    tester,
  ) async {
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') return _status();
      return null;
    });
    await _openHandler(tester);
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).enableDrag, isTrue);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('apk-handler-close')), findsNothing);
    await _tapVisible(tester, find.byKey(const Key('apk-handler-entry')));
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).enableDrag, isTrue);
  });

  testWidgets('reopening during a pending change cannot repeat or show stale state', (
    tester,
  ) async {
    var enabled = true;
    var switchCalls = 0;
    final pending = Completer<bool>();
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') {
        return _status(enabled: enabled, candidate: enabled);
      }
      if (call.method == 'setApkReceiverEnabled') {
        switchCalls++;
        return pending.future;
      }
      return null;
    });
    await _openHandler(tester);
    final receiver = find.byKey(const Key('apk-receiver-switch'));
    tester.widget<SwitchListTile>(receiver).onChanged!(false);
    await tester.pump();
    final sheetContext = tester.element(find.byKey(const Key('apk-handler-close')));
    Navigator.of(sheetContext).pop();
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.byKey(const Key('apk-handler-entry')));
    expect(tester.widget<SwitchListTile>(receiver).onChanged, isNull);
    expect(switchCalls, 1);
    enabled = false;
    pending.complete(false);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(receiver).value, isFalse);
    expect(tester.widget<SwitchListTile>(receiver).onChanged, isNotNull);
    expect(switchCalls, 1);
  });

  testWidgets('enhancement blocks changes for conflict and unknown results', (
    tester,
  ) async {
    var result = 'conflict';
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') {
        return _status(enhancementSupported: true);
      }
      if (call.method == 'apkEnhancement') return result;
      return null;
    });
    await _openHandler(tester);
    await _tapVisible(
      tester,
      find.byKey(const PageStorageKey('apk-enhancement-section')),
    );
    for (final entry in {
      'conflict': '发现其他设置，无法自动修改。',
      'unsupported': '当前设备不支持此操作。',
      'denied': 'Root 授权被拒绝，请重新检查。',
      'error': '操作未完成，状态未知，请重新检查。',
    }.entries) {
      result = entry.key;
      await _tapVisible(tester, find.byKey(const Key('apk-enhancement-inspect')));
      expect(find.text(entry.value), findsOneWidget);
      expect(find.byKey(const Key('apk-enhancement-enable')), findsNothing);
      expect(find.byKey(const Key('apk-enhancement-restore')), findsNothing);
    }
  });

  testWidgets('a pending inspection cannot be duplicated or replaced', (
    tester,
  ) async {
    final pending = Completer<Object?>();
    var rootCalls = 0;
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') {
        return _status(enhancementSupported: true);
      }
      if (call.method == 'apkEnhancement') {
        rootCalls++;
        return pending.future;
      }
      return null;
    });
    await _openHandler(tester);
    await _tapVisible(
      tester,
      find.byKey(const PageStorageKey('apk-enhancement-section')),
    );
    final inspect = find.byKey(const Key('apk-enhancement-inspect'));
    await tester.ensureVisible(inspect);
    await tester.pumpAndSettle();
    final onPressed = tester.widget<OutlinedButton>(inspect).onPressed!;
    onPressed();
    onPressed();
    await tester.pump();
    expect(rootCalls, 1);
    expect(tester.widget<OutlinedButton>(inspect).onPressed, isNull);
    expect(
      tester.widget<IconButton>(find.byKey(const Key('apk-handler-close')))
          .onPressed,
      isNull,
    );
    pending.complete('conflict');
    await tester.pumpAndSettle();
    expect(find.text('发现其他设置，无法自动修改。'), findsOneWidget);
    expect(find.byKey(const Key('apk-enhancement-enable')), findsNothing);
    expect(rootCalls, 1);
  });

  testWidgets('unsupported and legacy status never initiate root work', (
    tester,
  ) async {
    var rootCalls = 0;
    var current = _status()
      ..remove('enabled')
      ..remove('enhancementSupported')
      ..remove('enhancementCleanupOnly');
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') return current;
      if (call.method == 'apkEnhancement') rootCalls++;
      return null;
    });
    await _openHandler(tester);
    expect(
      find.byKey(const PageStorageKey('apk-enhancement-section')),
      findsNothing,
    );
    expect(
      tester.widget<SwitchListTile>(find.byKey(const Key('apk-receiver-switch')))
          .onChanged,
      isNull,
    );
    current = _status(enhancementSupported: false);
    await _tapVisible(tester, find.byKey(const Key('apk-handler-refresh')));
    expect(
      find.byKey(const PageStorageKey('apk-enhancement-section')),
      findsNothing,
    );
    expect(
      tester.widget<SwitchListTile>(find.byKey(const Key('apk-receiver-switch')))
          .onChanged,
      isNotNull,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(rootCalls, 0);
  });

  testWidgets('enhancement confirmation is reachable with narrow large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    _mockHandler((call) async {
      if (call.method == 'list') return [];
      if (call.method == 'apkHandlerStatus') {
        return _status(enhancementSupported: true);
      }
      if (call.method == 'apkEnhancement') return 'absent';
      return null;
    });
    await _openHandler(tester);
    await _tapVisible(
      tester,
      find.byKey(const PageStorageKey('apk-enhancement-section')),
    );
    await _tapVisible(tester, find.byKey(const Key('apk-enhancement-inspect')));
    await _tapVisible(tester, find.byKey(const Key('apk-enhancement-enable')));
    expect(find.byKey(const Key('apk-enhancement-confirm')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _tapVisible(tester, find.text('取消').last);
  });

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
    expect(find.text('文件管理 · ctOS 可选'), findsOneWidget);
    expect(find.text('未允许安装未知来源应用。'), findsOneWidget);
    expect(find.textContaining('清除 文件管理 的默认打开设置'), findsOneWidget);

    current = _status(state: 'chooser', candidate: true, canInstall: null);
    await tester.ensureVisible(find.byKey(const Key('apk-handler-refresh')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apk-handler-refresh')));
    await tester.pumpAndSettle();
    expect(statusCalls, 2);
    expect(find.text('系统选择器 · ctOS 可选'), findsOneWidget);
    expect(find.text('系统未提供安装未知来源应用的授权状态。'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('apk-handler-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apk-handler-settings')));
    await tester.pumpAndSettle();
    expect(settingsCalls, 1);
    current = _status(
      state: 'self',
      candidate: true,
      canInstall: true,
      installRequest: {'state': 'other', 'label': '安装器', 'candidate': false},
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(statusCalls, 3);
    expect(find.text('ctOS · 已列为候选'), findsOneWidget);
    expect(find.text('安装器 · ctOS 不在候选项中'), findsOneWidget);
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
    expect(find.text('文件管理 · ctOS 不在候选项中'), findsOneWidget);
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
    expect(find.text('无法确认 · 候选资格未知'), findsNWidgets(2));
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
