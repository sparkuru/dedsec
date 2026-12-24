import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Small Android preference bridge for the global Light/Dark choice.
///
/// Only the two explicit modes are stored; there is no system mode. A missing
/// value, an unknown value or an unavailable host bridge keeps the documented
/// Dark default.
abstract final class ThemePreference {
  static const channel = MethodChannel('ctos/preferences');
  static const light = 'light';
  static const dark = 'dark';

  static ThemeMode parse(Object? value) =>
      value == light ? ThemeMode.light : ThemeMode.dark;

  static String encode(ThemeMode mode) =>
      mode == ThemeMode.light ? light : dark;

  static Future<ThemeMode> load() async {
    try {
      return parse(await channel.invokeMethod<String>('getThemeMode'));
    } on PlatformException {
      return ThemeMode.dark;
    } on MissingPluginException {
      return ThemeMode.dark;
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
  CtosThemeController({ThemeMode initialMode = ThemeMode.dark})
    : _mode = initialMode;

  ThemeMode _mode;
  bool _disposed = false;
  bool _userSelected = false;

  ThemeMode get mode => _mode;
  bool get isDark => _mode != ThemeMode.light;

  Future<void> load() async {
    final stored = await ThemePreference.load();
    if (_disposed || _userSelected || stored == _mode) return;
    _mode = stored;
    notifyListeners();
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_disposed || mode == ThemeMode.system) return;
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
