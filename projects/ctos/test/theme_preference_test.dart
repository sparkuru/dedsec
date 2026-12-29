import 'dart:async';
import 'dart:convert';

import 'package:ctos/main.dart';
import 'package:ctos/settings_page.dart';
import 'package:ctos/ui/ctos_theme.dart';
import 'package:ctos/ui/theme_preference.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xterm/xterm.dart';
import 'helpers/root_navigation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'theme preference defaults to system and preserves explicit choices',
    () {
      expect(ThemePreference.parse(null), ThemeMode.system);
      expect(ThemePreference.parse('invalid'), ThemeMode.system);
      expect(ThemePreference.encode(ThemeMode.system), 'system');
      expect(ThemePreference.parse('system'), ThemeMode.system);
      expect(ThemePreference.parse('dark'), ThemeMode.dark);
      expect(ThemePreference.parse('light'), ThemeMode.light);
      expect(ThemePreference.encode(ThemeMode.light), 'light');
      expect(ThemePreference.encode(ThemeMode.dark), 'dark');
    },
  );

  test('Light and Dark theme data expose their palettes', () {
    final light = CtosTheme.light();
    final dark = CtosTheme.dark();
    expect(light.brightness, Brightness.light);
    expect(light.colorScheme.brightness, Brightness.light);
    expect(light.scaffoldBackgroundColor, CtosPalette.light.background);
    expect(light.cardTheme.color, CtosPalette.light.surface);
    expect(light.extension<CtosPalette>(), same(CtosPalette.light));
    expect(dark.brightness, Brightness.dark);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(dark.scaffoldBackgroundColor, CtosPalette.dark.background);
    expect(dark.cardTheme.color, CtosPalette.dark.surface);
    expect(dark.extension<CtosPalette>(), same(CtosPalette.dark));
  });

  test('Light and Dark semantic foregrounds keep readable contrast', () {
    for (final palette in [CtosPalette.dark, CtosPalette.light]) {
      for (final background in [
        palette.background,
        palette.surface,
        palette.surfaceRaised,
      ]) {
        for (final foreground in [
          palette.text,
          palette.textSecondary,
          palette.primary,
          palette.secondary,
          palette.warning,
          palette.error,
        ]) {
          expect(
            _contrast(foreground, background),
            greaterThanOrEqualTo(4.5),
            reason: '${palette.brightness}: $foreground on $background',
          );
        }
      }
      for (final surface in [palette.surface, palette.surfaceRaised]) {
        expect(
          _contrast(palette.controlBorder, surface),
          greaterThanOrEqualTo(3),
          reason: '${palette.brightness}: control outline on $surface',
        );
      }
    }
  });

  test(
    'actual text roles and navigation labels keep explicit readable colors',
    () {
      for (final theme in [CtosTheme.light(), CtosTheme.dark()]) {
        final palette = theme.extension<CtosPalette>()!;
        final roles = <String, TextStyle?>{
          'displayLarge': theme.textTheme.displayLarge,
          'displayMedium': theme.textTheme.displayMedium,
          'displaySmall': theme.textTheme.displaySmall,
          'headlineLarge': theme.textTheme.headlineLarge,
          'headlineMedium': theme.textTheme.headlineMedium,
          'headlineSmall': theme.textTheme.headlineSmall,
          'titleLarge': theme.textTheme.titleLarge,
          'titleMedium': theme.textTheme.titleMedium,
          'titleSmall': theme.textTheme.titleSmall,
          'bodyLarge': theme.textTheme.bodyLarge,
          'bodyMedium': theme.textTheme.bodyMedium,
          'bodySmall': theme.textTheme.bodySmall,
          'labelLarge': theme.textTheme.labelLarge,
          'labelMedium': theme.textTheme.labelMedium,
          'labelSmall': theme.textTheme.labelSmall,
        };
        for (final entry in roles.entries) {
          final color = entry.value?.color;
          expect(
            color,
            isNotNull,
            reason: '${palette.brightness} ${entry.key}',
          );
          for (final background in [
            palette.background,
            palette.surface,
            palette.surfaceRaised,
          ]) {
            expect(
              _contrast(color!, background),
              greaterThanOrEqualTo(4.5),
              reason: '${palette.brightness} ${entry.key} on $background',
            );
          }
        }

        final navigation = theme.navigationBarTheme;
        final selectedLabel = navigation.labelTextStyle!.resolve({
          WidgetState.selected,
        })!;
        final idleLabel = navigation.labelTextStyle!.resolve({})!;
        expect(selectedLabel.color, palette.primary);
        expect(idleLabel.color, palette.textSecondary);
        expect(
          _contrast(selectedLabel.color!, palette.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(idleLabel.color!, palette.surface),
          greaterThanOrEqualTo(4.5),
        );

        final filled = theme.filledButtonTheme.style!;
        expect(
          _contrast(
            filled.foregroundColor!.resolve({})!,
            filled.backgroundColor!.resolve({})!,
          ),
          greaterThanOrEqualTo(4.5),
        );
        for (final style in [
          theme.outlinedButtonTheme.style!,
          theme.textButtonTheme.style!,
        ]) {
          expect(
            _contrast(style.foregroundColor!.resolve({})!, palette.background),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
    },
  );

  testWidgets('CtosColors.of follows the theme while old constants stay Dark', (
    tester,
  ) async {
    late CtosPalette palette;
    late TerminalTheme terminal;
    await tester.pumpWidget(
      MaterialApp(
        theme: CtosTheme.light(),
        home: Builder(
          builder: (context) {
            palette = CtosColors.of(context);
            terminal = CtosTheme.terminalFor(context);
            return const Scaffold(body: SizedBox());
          },
        ),
      ),
    );
    expect(palette.brightness, Brightness.light);
    expect(palette.background, CtosPalette.light.background);
    expect(CtosColors.background, CtosPalette.dark.background);
    expect(terminal.background, CtosPalette.light.background);
    for (final color in _ansi(terminal)) {
      expect(
        _contrast(color, terminal.background),
        greaterThanOrEqualTo(4.5),
        reason: 'Light terminal $color on ${terminal.background}',
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: CtosTheme.dark(),
        home: Builder(
          builder: (context) {
            terminal = CtosTheme.terminalFor(context);
            return const Scaffold(body: SizedBox());
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(terminal.background, CtosPalette.dark.background);
    expect(terminal, same(CtosTheme.terminal));
  });

  testWidgets('controller persists only changed theme modes', (tester) async {
    final saved = <String>[];
    mockHost(savedModes: saved);
    final controller = CtosThemeController();
    addTearDown(controller.dispose);
    await controller.setMode(ThemeMode.system);
    await controller.setMode(ThemeMode.dark);
    await controller.setMode(ThemeMode.light);
    await controller.setMode(ThemeMode.light);
    expect(controller.mode, ThemeMode.light);
    await controller.setMode(ThemeMode.system);
    expect(saved, ['dark', 'light', 'system']);
  });

  testWidgets('late preference read does not overwrite a user choice', (
    tester,
  ) async {
    final pending = Completer<String?>();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      ThemePreference.channel,
      (call) async => call.method == 'getThemeMode' ? pending.future : null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(ThemePreference.channel, null),
    );
    final controller = CtosThemeController();
    addTearDown(controller.dispose);
    final loading = controller.load();
    await controller.setMode(ThemeMode.light);
    pending.complete('dark');
    await loading;
    expect(controller.mode, ThemeMode.light);
  });

  testWidgets('CtosApp restores the remembered Light theme', (tester) async {
    mockHost(storedMode: 'light');
    await tester.pumpWidget(const CtosApp());
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp).first);
    expect(app.themeMode, ThemeMode.light);
    expect(app.theme!.brightness, Brightness.light);
    expect(app.darkTheme!.brightness, Brightness.dark);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('CtosApp honors a preloaded initial theme', (tester) async {
    mockHost();
    await tester.pumpWidget(const CtosApp(initialThemeMode: ThemeMode.light));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp).first).themeMode,
      ThemeMode.light,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('CtosApp follows system when no preference is stored', (
    tester,
  ) async {
    mockHost();
    await tester.pumpWidget(const CtosApp());
    await tester.pumpAndSettle();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp).first).themeMode,
      ThemeMode.system,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('CtosApp follows system when the preference bridge fails', (
    tester,
  ) async {
    mockHost(preferenceFails: true);
    await tester.pumpWidget(const CtosApp());
    await tester.pumpAndSettle();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp).first).themeMode,
      ThemeMode.system,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('settings theme choices stay reachable at 320 dp and 2x text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = CtosThemeController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      CtosThemeScope(
        controller: controller,
        child: MaterialApp(
          theme: CtosTheme.dark(),
          home: Scaffold(body: SettingsPage(onExport: () {})),
        ),
      ),
    );
    await tester.tap(find.text('跟随系统'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('深色模式'));
    expect(find.text('深色模式').hitTestable(), findsOneWidget);
    expect(find.text('跟随系统'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('system tracks brightness until a manual mode is selected', (
    tester,
  ) async {
    final saved = <String>[];
    mockHost(savedModes: saved, storedMode: 'system');
    final dispatcher = tester.platformDispatcher;
    dispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(const CtosApp());
    await tester.pumpAndSettle();
    await tester.tap(rootDestination('设置'));
    await tester.pumpAndSettle();

    Brightness brightness() =>
        Theme.of(tester.element(find.text('跟随系统'))).brightness;
    SwitchListTile followRow() =>
        tester.widget(find.byKey(const Key('theme-follow-system')));
    SwitchListTile darkRow() =>
        tester.widget(find.byKey(const Key('theme-dark-mode')));
    Rect rowRect(String key) => tester.getRect(find.byKey(Key(key)));
    final followRect = rowRect('theme-follow-system');
    final darkRect = rowRect('theme-dark-mode');
    void expectRowsStayPut() {
      expect(rowRect('theme-follow-system'), followRect);
      expect(rowRect('theme-dark-mode'), darkRect);
    }

    expect(brightness(), Brightness.light);
    expect(followRow().value, isTrue);
    expect(darkRow().value, isFalse);
    expect(darkRow().onChanged, isNull);
    expect(find.text('深色模式'), findsOneWidget);
    dispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    expect(darkRow().value, isTrue);
    expect(darkRow().onChanged, isNull);
    expect(saved, isEmpty);
    expectRowsStayPut();

    await tester.tap(find.text('跟随系统'));
    await tester.pumpAndSettle();
    expect(followRow().value, isFalse);
    expect(darkRow().value, isTrue);
    expect(darkRow().onChanged, isNotNull);
    expect(saved, ['dark']);
    expectRowsStayPut();
    dispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    expect(darkRow().value, isTrue);
    expect(darkRow().onChanged, isNotNull);
    expectRowsStayPut();

    await tester.tap(find.text('深色模式'));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    expect(darkRow().value, isFalse);
    expectRowsStayPut();
    await tester.tap(find.text('深色模式'));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.dark);
    expect(darkRow().value, isTrue);
    expectRowsStayPut();
    await tester.tap(find.text('跟随系统'));
    await tester.pumpAndSettle();
    expect(brightness(), Brightness.light);
    expect(followRow().value, isTrue);
    expect(darkRow().value, isFalse);
    expect(darkRow().onChanged, isNull);
    expect(saved, ['dark', 'light', 'dark', 'system']);
    expectRowsStayPut();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  final lighter = a > b ? a : b;
  final darker = a > b ? b : a;
  return (lighter + .05) / (darker + .05);
}

List<Color> _ansi(TerminalTheme theme) => [
  theme.black,
  theme.red,
  theme.green,
  theme.yellow,
  theme.blue,
  theme.magenta,
  theme.cyan,
  theme.white,
  theme.brightBlack,
  theme.brightRed,
  theme.brightGreen,
  theme.brightYellow,
  theme.brightBlue,
  theme.brightMagenta,
  theme.brightCyan,
  theme.brightWhite,
];

void mockHost({
  String? storedMode,
  List<String>? savedModes,
  bool preferenceFails = false,
}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('ctos/terminal'),
    (_) async => null,
  );
  messenger.setMockMethodCallHandler(ThemePreference.channel, (call) async {
    if (preferenceFails) {
      throw PlatformException(code: 'UNAVAILABLE');
    }
    switch (call.method) {
      case 'getThemeMode':
        return storedMode;
      case 'setThemeMode':
        savedModes?.add(call.arguments as String);
        return null;
    }
    return null;
  });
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
      case 'connections':
        return jsonEncode({'output': '', 'partial': false});
      case 'pythonCatalog':
        return jsonEncode({'scripts': []});
    }
    return null;
  });
  addTearDown(() {
    messenger.setMockMethodCallHandler(native, null);
    messenger.setMockMethodCallHandler(ThemePreference.channel, null);
    messenger.setMockMethodCallHandler(
      const MethodChannel('ctos/terminal'),
      null,
    );
  });
}
