import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The saved mode is independent of the current Android brightness.
abstract final class ThemePreference {
  static const channel = MethodChannel('ctos/preferences');

  static ThemeMode parse(Object? value) => switch (value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  static String encode(ThemeMode mode) => mode.name;

  static Future<ThemeMode> load() async {
    try {
      return parse(await channel.invokeMethod<String>('getThemeMode'));
    } on PlatformException {
      return ThemeMode.system;
    } on MissingPluginException {
      return ThemeMode.system;
    }
  }

  static Future<void> save(ThemeMode mode) async {
    try {
      await channel.invokeMethod<void>('setThemeMode', encode(mode));
    } on PlatformException {
      // Keep the choice for this session; the next launch falls back.
    } on MissingPluginException {
      // Desktop and test hosts do not provide the Android preference bridge.
    }
  }
}

/// Owns the one global theme mode shared by the app shell and settings.
class CtosThemeController extends ChangeNotifier {
  CtosThemeController({ThemeMode initialMode = ThemeMode.system})
    : _mode = initialMode;

  ThemeMode _mode;
  bool _disposed = false;
  bool _userSelected = false;

  ThemeMode get mode => _mode;

  Future<void> load() async {
    final stored = await ThemePreference.load();
    if (_disposed || _userSelected || stored == _mode) return;
    _mode = stored;
    notifyListeners();
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_disposed) return;
    _userSelected = true;
    if (mode == _mode) return;
    _mode = mode;
    notifyListeners();
    await ThemePreference.save(mode);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Exposes [CtosThemeController] to routes without threading callbacks through
/// page constructors.
class CtosThemeScope extends InheritedNotifier<CtosThemeController> {
  const CtosThemeScope({
    super.key,
    required CtosThemeController controller,
    required Widget child,
  }) : super(notifier: controller, child: child);

  static CtosThemeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CtosThemeScope>()?.notifier;

  static CtosThemeController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(controller != null, 'CtosThemeScope is missing above this context');
    return controller!;
  }
}
