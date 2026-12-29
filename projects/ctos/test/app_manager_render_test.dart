import 'dart:io';
import 'dart:ui' as ui;

import 'package:ctos/app_manager/api.dart';
import 'package:ctos/app_manager/page.dart';
import 'package:ctos/app_manager/preview_page.dart';
import 'package:ctos/ui/ctos_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opt-in visual review:
///
///     flutter test test/app_manager_render_test.dart \
///       --dart-define=UI_RENDER=true
///
/// Fonts are read from `UI_FONT_DIR` (default `/app/build/ui-fonts`) and PNGs
/// are written to `UI_REVIEW_DIR` (default `build/ui-review`). Without
/// `UI_RENDER` this runs as an ordinary layout test and needs no fonts.
const _render = bool.fromEnvironment('UI_RENDER');
const _captureRatio = 2.0;
const _sansFamily = 'ctOSCJK';
const _viewport = Size(360, 800);

final _reviewDirectory =
    Platform.environment['UI_REVIEW_DIR'] ?? 'build/ui-review';

const _themes = [
  _ThemeCase('light', Brightness.light, 1.0),
  _ThemeCase('dark', Brightness.dark, 2.0),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!_render) return;
    await _loadReviewFonts();
    Directory(_reviewDirectory).createSync(recursive: true);
  });

  for (final theme in _themes) {
    testWidgets('app list renders for ${theme.id} at 360x800 ${theme.textScale}x', (
      tester,
    ) async {
      _configureViewport(tester, theme);
      final boundary = GlobalKey();
      var listed = false;
      _mockApps((call) async {
        if (call.method == 'list') {
          listed = true;
          return _appList.map(_summary).toList(growable: false);
        }
        return null;
      });

      await _withAppHost(tester, () async {
        await _pump(tester, theme, const AppManagerPage(), boundary);
        expect(listed, isTrue);
        expect(find.byKey(const Key('app-com.example.notes')), findsOneWidget);
        await _capture(
          tester,
          boundary,
          'apps-list-${theme.id}-360x800.png',
        );
      });
    });

    testWidgets(
      'signature conflict preview renders for ${theme.id} at 360x800 ${theme.textScale}x',
      (tester) async {
        _configureViewport(tester, theme);
        final boundary = GlobalKey();
        _mockApps((call) async => null);

        await _withAppHost(tester, () async {
          await _pump(
            tester,
            theme,
            ApkPreviewPage(preview: _conflictPreview),
            boundary,
          );
          expect(
            find.byKey(const Key('apk-preview-verdict')),
            findsOneWidget,
          );
          expect(find.text('不能覆盖安装'), findsOneWidget);
          await _capture(
            tester,
            boundary,
            'apps-signature-conflict-${theme.id}-360x800.png',
          );
        });
      },
    );
  }
}

final class _ThemeCase {
  const _ThemeCase(this.id, this.brightness, this.textScale);

  final String id;
  final Brightness brightness;
  final double textScale;
}

void _configureViewport(WidgetTester tester, _ThemeCase theme) {
  tester.view.physicalSize = _viewport;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = theme.textScale;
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
    chipTheme: theme.chipTheme.copyWith(
      labelStyle: (theme.chipTheme.labelStyle ?? const TextStyle())
          .copyWith(fontFamily: _sansFamily),
      secondaryLabelStyle:
          (theme.chipTheme.secondaryLabelStyle ?? const TextStyle())
              .copyWith(fontFamily: _sansFamily),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  _ThemeCase theme,
  Widget home,
  GlobalKey boundary,
) async {
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _themeFor(theme.brightness),
        builder: (context, child) =>
            Theme(data: CtosTheme.withMotion(context), child: child!),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _withAppHost(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  try {
    await body();
  } finally {
    // Unmount while the apps channel still handles preview discard.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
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

void _mockApps(Future<Object?> Function(MethodCall call) handler) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(appsChannel, (call) async {
    return handler(call);
  });
  addTearDown(() => messenger.setMockMethodCallHandler(appsChannel, null));
}

Map<String, dynamic> _app(
  String package,
  String label, {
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

Map<String, dynamic> _summary(Map<String, dynamic> app) =>
    Map<String, dynamic>.from(app)
      ..remove('certs')
      ..remove('permissions')
      ..remove('granted');

final _appList = [
  _app(
    'com.example.notes',
    '便签',
    version: '1.2.3',
    versionCode: 123,
    uid: 10123,
  ),
  _app(
    'com.example.weather',
    '天气',
    version: '2.4.0',
    versionCode: 240,
    uid: 10124,
  ),
  _app(
    'com.example.reader',
    '阅读',
    version: '3.1.0',
    versionCode: 310,
    uid: 10125,
    source: '本地安装',
  ),
  _app(
    'com.android.settings',
    '系统设置',
    version: '16',
    versionCode: 16000,
    uid: 1000,
    system: true,
    source: '',
  ),
];

final _conflictPreview = ApkPreview.fromMap({
  ..._app(
    'com.example.demo',
    '示例应用',
    version: '2.0.0',
    versionCode: 20,
    source: '文件选择',
    certs: const ['DD:EE:FF'],
    permissions: const [
      'android.permission.INTERNET',
      'android.permission.CAMERA',
    ],
    granted: const [],
  ),
  'token': 'render-token',
  'installed': _app('com.example.demo', '示例应用', version: '1.2.3'),
  'signature': '签名不一致：证书不同且没有有效的签名轮换历史，不能覆盖安装',
  'signatureValid': true,
  'signatureCompatible': false,
  'compatible': true,
  'compatibility': '与当前系统兼容',
  'rootAvailable': true,
  'minSdk': 26,
  'abis': const ['arm64-v8a', 'armeabi-v7a'],
  'size': 1572864,
});
