import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:ctos/main.dart';
import 'package:ctos/ssh/api.dart';
import 'package:ctos/ssh/password_connect_page.dart';
import 'package:ctos/ui/ctos_theme.dart';
import 'package:ctos/ui/theme_preference.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/root_navigation.dart';

/// Opt-in visual review:
///
///     flutter test test/ui_polish_render_test.dart \
///       --dart-define=UI_RENDER=true
///
/// Fonts are read from `UI_FONT_DIR` (default `/app/build/ui-fonts`) and PNGs
/// are written to `UI_REVIEW_DIR` (default `build/ui-review`). Without
/// `UI_RENDER` this runs as an ordinary layout test and needs no fonts.
const _render = bool.fromEnvironment('UI_RENDER');
const _captureRatio = 2.0;

final _reviewDirectory =
    Platform.environment['UI_REVIEW_DIR'] ?? 'build/ui-review';

const _themes = [
  _ThemeCase('light', Brightness.light),
  _ThemeCase('dark', Brightness.dark),
];

const _viewports = [
  _Viewport('390x844', Size(390, 844), 1),
  _Viewport('960x540', Size(960, 540), 1),
  _Viewport('320x700-2x', Size(320, 700), 2),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!_render) return;
    await _loadReviewFonts();
    Directory(_reviewDirectory).createSync(recursive: true);
  });

  for (final theme in _themes) {
    for (final viewport in _viewports) {
      testWidgets(
        'Observatory surfaces render for ${theme.id} at ${viewport.id}',
        (tester) async {
          _configureViewport(tester, viewport);
          final boundary = GlobalKey();
          await _withAppHost(tester, () async {
            await _pump(tester, theme, const Observatory(), boundary);
            await _capture(
              tester,
              boundary,
              'overview_${theme.id}_${viewport.id}.png',
            );

            await _openTab(tester, '工作台');
            await _capture(
              tester,
              boundary,
              'workbench_${theme.id}_${viewport.id}.png',
            );

            await _openTab(tester, '终端');
            expect(find.text('选择终端会话'), findsOneWidget);
            await _capture(
              tester,
              boundary,
              'terminal_picker_${theme.id}_${viewport.id}.png',
            );

            await _openTab(tester, '设置');
            final systemChoice = tester.widget<SwitchListTile>(
              find.byKey(const Key('theme-follow-system')),
            );
            final darkChoice = tester.widget<SwitchListTile>(
              find.byKey(const Key('theme-dark-mode')),
            );
            expect(systemChoice.onChanged, isNotNull);
            expect(darkChoice.onChanged, isNotNull);
            expect(systemChoice.value, isFalse);
            expect(darkChoice.value, theme.brightness == Brightness.dark);
            await _capture(
              tester,
              boundary,
              'settings_${theme.id}_${viewport.id}.png',
            );
            tester.platformDispatcher.platformBrightnessTestValue =
                theme.brightness;
            addTearDown(
              tester.platformDispatcher.clearPlatformBrightnessTestValue,
            );
            final follow = find.byKey(const Key('theme-follow-system'));
            final darkMode = find.byKey(const Key('theme-dark-mode'));
            final followTop = tester.getTopLeft(follow);
            final darkModeTop = tester.getTopLeft(darkMode);
            await tester.tap(follow);
            await tester.pumpAndSettle();
            final followingDark = tester.widget<SwitchListTile>(darkMode);
            expect(
              tester.widget<SwitchListTile>(follow).value,
              isTrue,
            );
            expect(
              followingDark.value,
              theme.brightness == Brightness.dark,
            );
            expect(followingDark.onChanged, isNull);
            expect(tester.getTopLeft(follow), followTop);
            expect(tester.getTopLeft(darkMode), darkModeTop);
            await _capture(
              tester,
              boundary,
              'settings_follow_${theme.id}_${viewport.id}.png',
            );
            await tester.tap(follow);
            await tester.pumpAndSettle();
            final app = tester.widget<MaterialApp>(
              find.byType(MaterialApp).first,
            );
            expect(
              app.themeMode,
              theme.brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
            );
            // At 320 dp with doubled text the data rows are outside the lazy
            // first screen, so find them only after the appearance capture.
            final settingsScroll = find
                .descendant(
                  of: find.byKey(const PageStorageKey('settings-scroll')),
                  matching: find.byType(Scrollable),
                )
                .first;
            await tester.scrollUntilVisible(
              find.text('数据导出'),
              160,
              scrollable: settingsScroll,
            );
            await tester.pumpAndSettle();
            final exportTile = find.widgetWithText(ListTile, '数据导出');
            expect(exportTile, findsOneWidget);
            expect(exportTile.hitTestable(), findsOneWidget);
          });
        },
      );

      testWidgets(
        'SSH connect form renders for ${theme.id} at ${viewport.id}',
        (tester) async {
          _configureViewport(tester, viewport);
          final boundary = GlobalKey();
          await _withAppHost(tester, () async {
            await _pump(
              tester,
              theme,
              SshPasswordConnectPage(
                api: SshPasswordApi(requestIdFactory: () => 'render_request'),
                initialAuthentication: SshInitialAuthentication.password,
              ),
              boundary,
            );

            final hostField = tester.widget<TextFormField>(
              find.byKey(const Key('ssh-host')),
            );
            expect(hostField.controller?.text, 'demo.invalid');
            expect(
              tester
                  .widget<TextFormField>(find.byKey(const Key('ssh-port')))
                  .controller
                  ?.text,
              '2222',
            );

            final scroll = find
                .descendant(
                  of: find.byType(SshPasswordConnectPage),
                  matching: find.byType(Scrollable),
                )
                .first;
            final password = find.byKey(const Key('ssh-password'));
            await tester.scrollUntilVisible(password, 200, scrollable: scroll);
            await tester.enterText(password, 'synthetic-password');
            await tester.pump();
            // Return to the page head so the review image shows the whole form
            // context rather than only the password row.
            await tester.drag(scroll, const Offset(0, 4000));
            await tester.pumpAndSettle();

            await _capture(
              tester,
              boundary,
              'ssh_connect_${theme.id}_${viewport.id}.png',
            );
          });
        },
      );
    }
  }
}

final class _ThemeCase {
  const _ThemeCase(this.id, this.brightness);

  final String id;
  final Brightness brightness;
}

final class _Viewport {
  const _Viewport(this.id, this.size, this.textScale);

  final String id;
  final Size size;
  final double textScale;
}

void _configureViewport(WidgetTester tester, _Viewport viewport) {
  tester.view.physicalSize = viewport.size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = viewport.textScale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

ThemeData _themeFor(Brightness brightness) {
  final theme = brightness == Brightness.light
      ? CtosTheme.light()
      : CtosTheme.dark();
  if (!_render) return theme;
  return theme.copyWith(
    textTheme: theme.textTheme.apply(fontFamily: _sansFamily),
  );
}

Future<void> _pump(
  WidgetTester tester,
  _ThemeCase theme,
  Widget home,
  GlobalKey boundary,
) async {
  final controller = CtosThemeController(
    initialMode: theme.brightness == Brightness.dark
        ? ThemeMode.dark
        : ThemeMode.light,
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: CtosThemeScope(
        controller: controller,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: _themeFor(Brightness.light),
            darkTheme: _themeFor(Brightness.dark),
            themeMode: controller.mode,
            builder: (context, child) =>
                Theme(data: CtosTheme.withMotion(context), child: child!),
            home: home,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  final destination = rootDestination(label);
  expect(destination, findsOneWidget);
  await tester.tap(destination);
  await tester.pumpAndSettle();
}

Future<void> _withAppHost(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final host = _AppHost()..install();
  try {
    await body();
  } finally {
    // Unmount while the mock channels are still installed so pending SSH or
    // terminal cancellation cannot hit a missing handler. This runs inside
    // the test, before the binding tears down.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    host.remove();
  }
}

Future<void> _capture(
  WidgetTester tester,
  GlobalKey boundary,
  String name,
) async {
  final exception = tester.takeException();
  if (_render) {
    await tester.runAsync(() async {
      final object = boundary.currentContext!.findRenderObject()!;
      final image = await (object as RenderRepaintBoundary).toImage(
        pixelRatio: _captureRatio,
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('Unable to encode $name');
      File('$_reviewDirectory/$name').writeAsBytesSync(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    });
  }
  expect(exception, isNull, reason: 'Layout exception while rendering $name');
}

const _sansFamily = 'ctOSCJK';

Future<void> _loadReviewFonts() async {
  final directory =
      Platform.environment['UI_FONT_DIR'] ?? '/app/build/ui-fonts';
  final fonts = <String, String>{
    _sansFamily: '$directory/NotoSansCJK-Regular.ttc',
    'MaterialIcons': '$directory/MaterialIcons-Regular.otf',
    'monospace': '$directory/DejaVuSansMono.ttf',
  };
  for (final font in fonts.entries) {
    final file = File(font.value);
    if (!file.existsSync()) {
      throw StateError(
        'UI_RENDER requires ${font.value}. '
        'Set UI_FONT_DIR to the directory containing the review fonts.',
      );
    }
    final loader = FontLoader(font.key)
      ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    await loader.load();
  }
}

final class _AppHost {
  static const _terminal = MethodChannel('ctos/terminal');
  static const _sshEvents = MethodChannel('ctos/ssh');

  final _messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install() {
    _messenger.setMockMethodCallHandler(_terminal, (_) async => null);
    _messenger.setMockMethodCallHandler(_sshEvents, (_) async => null);
    _messenger.setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        case 'rootAuto':
          return jsonEncode({'root': true, 'attempted': true});
        case 'snapshot':
          return jsonEncode(_snapshot);
        case 'deviceSnapshot':
          return jsonEncode(_deviceSnapshot);
        case 'connections':
          return jsonEncode({'output': '', 'partial': false});
        case 'pythonCatalog':
          return jsonEncode(_catalog);
        case 'terminalStart':
          return 'App · PTY';
        case 'ssh.defaults':
          return {
            'host': 'demo.invalid',
            'port': 2222,
            'username': 'demo',
            'savedPassword': false,
          };
        case 'ssh.notificationStatus':
          return {'enabled': true};
        case 'secrets.status':
          return {
            'state': 'unlocked',
            'exists': true,
            'generation': 1,
            'quickUnlockEnabled': false,
            'quickUnlockAvailable': false,
            'backgroundTimeoutSeconds': 30,
          };
        default:
          return null;
      }
    });
  }

  void remove() {
    _messenger.setMockMethodCallHandler(native, null);
    _messenger.setMockMethodCallHandler(_terminal, null);
    _messenger.setMockMethodCallHandler(_sshEvents, null);
  }
}

const _snapshot = {
  'root': true,
  'device': 'Synthetic device',
  'android': '16',
  'networks': [
    {
      'transport': 'Wi-Fi',
      'interface': 'wlan0',
      'default': true,
      'addresses': ['192.0.2.10/24'],
      'dns': ['192.0.2.1'],
      'routes': ['default via 192.0.2.1 dev wlan0'],
      'validated': true,
      'metered': false,
      'privateDns': false,
    },
    {
      'transport': 'VPN',
      'interface': 'tun0',
      'default': false,
      'addresses': ['198.51.100.7/32'],
      'dns': <String>[],
      'routes': <String>[],
      'validated': false,
      'metered': false,
      'privateDns': true,
    },
  ],
  'kernel': {
    'source': 'render fixture',
    'elapsed': 1000,
    'routes': 'default via 192.0.2.1 dev wlan0',
    'interfaces': [
      {
        'name': 'wlan0',
        'state': 'UP',
        'rx': 102400,
        'tx': 20480,
        'addresses': ['192.0.2.10/24'],
        'rxPackets': 12,
        'txPackets': 8,
        'rxErrors': 0,
        'txErrors': 0,
        'rxDrops': 0,
        'txDrops': 0,
      },
      {
        'name': 'tun0',
        'state': 'UP',
        'rx': 2048,
        'tx': 4096,
        'addresses': ['198.51.100.7/32'],
        'rxPackets': 2,
        'txPackets': 4,
        'rxErrors': 0,
        'txErrors': 0,
        'rxDrops': 0,
        'txDrops': 0,
      },
    ],
  },
};

const _deviceSnapshot = {
  'system': {
    'state': 'available',
    'source': 'Android API fixture',
    'capturedAt': 1000,
    'data': {
      'manufacturer': 'Synthetic',
      'model': 'Render device',
      'android': '16',
      'sdk': 36,
      'kernel': 'render-test',
      'architectures': ['arm64-v8a'],
      'uptimeMs': 60000,
    },
  },
  'memory': {
    'state': 'available',
    'source': 'ActivityManager.MemoryInfo fixture',
    'capturedAt': 1000,
    'data': {
      'totalBytes': 4294967296,
      'availableBytes': 2147483648,
      'low': false,
    },
  },
};

const _catalog = {
  'python': '3.13.9',
  'architecture': 'aarch64',
  'sdk': 1,
  'scripts': [
    {
      'id': 'device.info',
      'title': '设备摘要',
      'description': '读取系统公开信息',
      'category': 'system',
      'parameters': <Object>[],
    },
    {
      'id': 'network.interface_diagnose',
      'title': '接口诊断',
      'description': '检查接口状态与地址',
      'category': 'network',
      'parameters': <Object>[],
    },
  ],
};
