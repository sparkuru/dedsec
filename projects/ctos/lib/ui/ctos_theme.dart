import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

/// Legacy Dark palette constants.
///
/// Existing pages may still reference these static colors. New and migrated
/// widgets read the active Light/Dark palette with [CtosColors.of] so one call
/// site follows the selected theme.
abstract final class CtosColors {
  static const background = Color(0xff0c1115);
  static const surface = Color(0xff151d23);
  static const surfaceRaised = Color(0xff1d2830);
  static const primary = Color(0xff65efb4);
  static const secondary = Color(0xff75bdff);
  static const text = Color(0xffe8f0f3);
  static const textSecondary = Color(0xffa2afb8);
  static const warning = Color(0xffffc078);
  static const error = Color(0xffff9292);
  static const border = Color(0xff35434d);
  static const controlBorder = Color(0xff647480);

  static CtosPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<CtosPalette>() ??
        (theme.brightness == Brightness.dark
            ? CtosPalette.dark
            : CtosPalette.light);
  }
}

/// Active semantic colors for the current Light or Dark theme.
@immutable
class CtosPalette extends ThemeExtension<CtosPalette> {
  const CtosPalette({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.primary,
    required this.secondary,
    required this.text,
    required this.textSecondary,
    required this.warning,
    required this.error,
    required this.border,
    required this.controlBorder,
  });

  static const dark = CtosPalette(
    brightness: Brightness.dark,
    background: CtosColors.background,
    surface: CtosColors.surface,
    surfaceRaised: CtosColors.surfaceRaised,
    primary: CtosColors.primary,
    secondary: CtosColors.secondary,
    text: CtosColors.text,
    textSecondary: CtosColors.textSecondary,
    warning: CtosColors.warning,
    error: CtosColors.error,
    border: CtosColors.border,
    controlBorder: CtosColors.controlBorder,
  );

  static const light = CtosPalette(
    brightness: Brightness.light,
    background: Color(0xfffffbf8),
    surface: Color(0xfff5ebe6),
    surfaceRaised: Color(0xffeaddd6),
    primary: Color(0xff873f12),
    secondary: Color(0xff245b86),
    text: Color(0xff261b16),
    textSecondary: Color(0xff65544b),
    warning: Color(0xff794600),
    error: Color(0xffa52a24),
    border: Color(0xffd8c8be),
    controlBorder: Color(0xff8a7669),
  );

  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color primary;
  final Color secondary;
  final Color text;
  final Color textSecondary;
  final Color warning;
  final Color error;
  final Color border;
  final Color controlBorder;

  bool get isDark => brightness == Brightness.dark;

  @override
  CtosPalette copyWith({
    Brightness? brightness,
    Color? background,
    Color? surface,
    Color? surfaceRaised,
    Color? primary,
    Color? secondary,
    Color? text,
    Color? textSecondary,
    Color? warning,
    Color? error,
    Color? border,
    Color? controlBorder,
  }) => CtosPalette(
    brightness: brightness ?? this.brightness,
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceRaised: surfaceRaised ?? this.surfaceRaised,
    primary: primary ?? this.primary,
    secondary: secondary ?? this.secondary,
    text: text ?? this.text,
    textSecondary: textSecondary ?? this.textSecondary,
    warning: warning ?? this.warning,
    error: error ?? this.error,
    border: border ?? this.border,
    controlBorder: controlBorder ?? this.controlBorder,
  );

  @override
  CtosPalette lerp(covariant CtosPalette? other, double t) {
    if (other == null) return this;
    return CtosPalette(
      brightness: t < .5 ? brightness : other.brightness,
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      text: Color.lerp(text, other.text, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      border: Color.lerp(border, other.border, t)!,
      controlBorder: Color.lerp(controlBorder, other.controlBorder, t)!,
    );
  }
}

/// Shared Material 3 corner sizes.
abstract final class CtosShapes {
  static const double group = 20;
  static const double control = 12;
  static const double field = 12;
  static const double menu = 12;
  static const double pill = 999;

  static const BorderRadius groupRadius = BorderRadius.all(
    Radius.circular(group),
  );
  static const BorderRadius controlRadius = BorderRadius.all(
    Radius.circular(control),
  );
  static const BorderRadius fieldRadius = BorderRadius.all(
    Radius.circular(field),
  );
  static const BorderRadius menuRadius = BorderRadius.all(
    Radius.circular(menu),
  );
  static const BorderRadius pillRadius = BorderRadius.all(
    Radius.circular(pill),
  );
}

abstract final class CtosTheme {
  static ThemeData dark() => _theme(CtosPalette.dark);

  static ThemeData light() => _theme(CtosPalette.light);

  static ThemeData _theme(CtosPalette palette) {
    final dark = palette.isDark;
    final base = ThemeData(brightness: palette.brightness, useMaterial3: true);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: palette.primary,
          brightness: palette.brightness,
        ).copyWith(
          primary: palette.primary,
          onPrimary: dark ? const Color(0xff002114) : Colors.white,
          secondary: palette.secondary,
          onSecondary: dark ? const Color(0xff001d33) : Colors.white,
          error: palette.error,
          onError: dark ? const Color(0xff3b0000) : Colors.white,
          surface: palette.surface,
          onSurface: palette.text,
          onSurfaceVariant: palette.textSecondary,
          outline: palette.controlBorder,
          outlineVariant: palette.border,
          surfaceTint: Colors.transparent,
          surfaceContainerLowest: palette.background,
          surfaceContainerLow: palette.surface,
          surfaceContainer: palette.surface,
          surfaceContainerHigh: palette.surfaceRaised,
          surfaceContainerHighest: palette.surfaceRaised,
        );
    final text = base.textTheme
        .copyWith(
          headlineLarge: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w700,
            height: 1.18,
            letterSpacing: -.8,
          ),
          headlineMedium: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            height: 1.2,
            letterSpacing: -.5,
          ),
          headlineSmall: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            height: 1.25,
          ),
          titleLarge: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
          titleMedium: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
          bodyLarge: const TextStyle(fontSize: 16, height: 1.5),
          bodyMedium: const TextStyle(fontSize: 14, height: 1.5),
          bodySmall: const TextStyle(fontSize: 13, height: 1.45),
          labelLarge: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          labelMedium: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          labelSmall: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        )
        .apply(bodyColor: palette.text, displayColor: palette.text)
        .copyWith(
          bodySmall: TextStyle(
            fontSize: 13,
            height: 1.45,
            color: palette.textSecondary,
          ),
        );
    final groupShape = RoundedRectangleBorder(
      borderRadius: CtosShapes.groupRadius,
    );
    final controlShape = RoundedRectangleBorder(
      borderRadius: CtosShapes.controlRadius,
    );
    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: palette.background,
      textTheme: text,
      iconTheme: IconThemeData(color: palette.textSecondary),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: palette.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle:
            (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                .copyWith(
                  statusBarColor: Colors.transparent,
                  systemNavigationBarColor: palette.background,
                  systemNavigationBarIconBrightness: dark
                      ? Brightness.light
                      : Brightness.dark,
                ),
      ),
      cardTheme: CardThemeData(
        color: palette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 16),
        shape: groupShape,
      ),
      dividerTheme: DividerThemeData(
        color: palette.border,
        thickness: .5,
        space: 24,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surfaceRaised,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        hintStyle: TextStyle(color: palette.textSecondary, fontSize: 14),
        labelStyle: TextStyle(color: palette.textSecondary),
        floatingLabelStyle: TextStyle(color: palette.primary),
        border: OutlineInputBorder(
          borderRadius: CtosShapes.fieldRadius,
          borderSide: BorderSide(color: palette.controlBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: CtosShapes.fieldRadius,
          borderSide: BorderSide(color: palette.controlBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: CtosShapes.fieldRadius,
          borderSide: BorderSide(color: palette.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: CtosShapes.fieldRadius,
          borderSide: BorderSide(color: palette.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: CtosShapes.fieldRadius,
          borderSide: BorderSide(color: palette.error, width: 1.5),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: CtosShapes.fieldRadius,
          borderSide: BorderSide(color: palette.border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          foregroundColor: scheme.onPrimary,
          backgroundColor: scheme.primary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: controlShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: controlShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          shape: controlShape,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: palette.textSecondary,
          minimumSize: const Size(48, 48),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(controlShape),
          side: WidgetStatePropertyAll(
            BorderSide(color: palette.controlBorder),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? palette.primary.withValues(alpha: dark ? .22 : .12)
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? palette.primary
                : palette.text,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 80,
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: palette.primary.withValues(alpha: dark ? .22 : .14),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 28,
            color: states.contains(WidgetState.selected)
                ? palette.primary
                : palette.textSecondary,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? palette.primary : palette.textSecondary,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: palette.surface,
        indicatorColor: palette.primary.withValues(alpha: dark ? .22 : .14),
        selectedIconTheme: IconThemeData(color: palette.primary),
        selectedLabelTextStyle: TextStyle(color: palette.primary, fontSize: 13),
        unselectedIconTheme: IconThemeData(color: palette.textSecondary),
        unselectedLabelTextStyle: TextStyle(
          color: palette.textSecondary,
          fontSize: 13,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.surfaceRaised,
        contentTextStyle: text.bodyMedium?.copyWith(color: palette.text),
        actionTextColor: palette.primary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: CtosShapes.controlRadius),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: groupShape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surface,
        modalBackgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(CtosShapes.group),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: palette.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: CtosShapes.menuRadius),
        textStyle: text.bodyMedium,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(palette.surfaceRaised),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: CtosShapes.menuRadius),
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: palette.surfaceRaised,
          borderRadius: CtosShapes.controlRadius,
        ),
        textStyle: text.bodySmall?.copyWith(color: palette.text),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: palette.surfaceRaised,
        selectedColor: palette.primary.withValues(alpha: dark ? .22 : .14),
        side: BorderSide(color: palette.border),
        shape: const RoundedRectangleBorder(
          borderRadius: CtosShapes.pillRadius,
        ),
        labelStyle: TextStyle(color: palette.text, fontSize: 13),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.primary,
        linearTrackColor: palette.border,
        circularTrackColor: palette.border,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: palette.primary,
        selectionColor: palette.primary.withValues(alpha: .28),
        selectionHandleColor: palette.primary,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        iconColor: palette.textSecondary,
        textColor: palette.text,
      ),
      extensions: [palette],
    );
  }

  static ThemeData withMotion(BuildContext context) {
    final theme = Theme.of(context);
    final motion = duration(context);
    return theme.copyWith(
      expansionTileTheme: theme.expansionTileTheme.copyWith(
        expansionAnimationStyle: AnimationStyle(
          duration: motion,
          reverseDuration: motion,
        ),
      ),
      pageTransitionsTheme: MediaQuery.disableAnimationsOf(context)
          ? PageTransitionsTheme(
              builders: {
                for (final platform in TargetPlatform.values)
                  platform: const _InstantPageTransitions(),
              },
            )
          : theme.pageTransitionsTheme,
      filledButtonTheme: FilledButtonThemeData(
        style: theme.filledButtonTheme.style?.copyWith(
          animationDuration: motion,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: theme.outlinedButtonTheme.style?.copyWith(
          animationDuration: motion,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: theme.textButtonTheme.style?.copyWith(animationDuration: motion),
      ),
    );
  }

  /// Legacy Dark terminal theme.
  static final terminal = TerminalTheme(
    cursor: CtosColors.primary,
    selection: const Color(0x5565efb4),
    foreground: CtosColors.text,
    background: CtosColors.background,
    black: TerminalThemes.defaultTheme.black,
    red: TerminalThemes.defaultTheme.red,
    green: TerminalThemes.defaultTheme.green,
    yellow: TerminalThemes.defaultTheme.yellow,
    blue: TerminalThemes.defaultTheme.blue,
    magenta: TerminalThemes.defaultTheme.magenta,
    cyan: TerminalThemes.defaultTheme.cyan,
    white: TerminalThemes.defaultTheme.white,
    brightBlack: TerminalThemes.defaultTheme.brightBlack,
    brightRed: TerminalThemes.defaultTheme.brightRed,
    brightGreen: TerminalThemes.defaultTheme.brightGreen,
    brightYellow: TerminalThemes.defaultTheme.brightYellow,
    brightBlue: TerminalThemes.defaultTheme.brightBlue,
    brightMagenta: TerminalThemes.defaultTheme.brightMagenta,
    brightCyan: TerminalThemes.defaultTheme.brightCyan,
    brightWhite: TerminalThemes.defaultTheme.brightWhite,
    searchHitBackground: TerminalThemes.defaultTheme.searchHitBackground,
    searchHitBackgroundCurrent:
        TerminalThemes.defaultTheme.searchHitBackgroundCurrent,
    searchHitForeground: TerminalThemes.defaultTheme.searchHitForeground,
  );

  static final _lightTerminal = TerminalTheme(
    cursor: CtosPalette.light.primary,
    selection: const Color(0x33873f12),
    foreground: CtosPalette.light.text,
    background: CtosPalette.light.background,
    black: const Color(0xff1f1a17),
    red: const Color(0xffa52a24),
    green: const Color(0xff1e6b3a),
    yellow: const Color(0xff794600),
    blue: const Color(0xff245b86),
    magenta: const Color(0xff7a2e6e),
    cyan: const Color(0xff0b5f63),
    white: const Color(0xff65544b),
    brightBlack: const Color(0xff65544b),
    brightRed: const Color(0xff8c1d18),
    brightGreen: const Color(0xff14512b),
    brightYellow: const Color(0xff5c3500),
    brightBlue: const Color(0xff1b4666),
    brightMagenta: const Color(0xff5e2155),
    brightCyan: const Color(0xff084a4d),
    brightWhite: const Color(0xff261b16),
    searchHitBackground: const Color(0xffffe08a),
    searchHitBackgroundCurrent: const Color(0xffffc107),
    searchHitForeground: const Color(0xff261b16),
  );

  /// Terminal colors matching the active Light or Dark theme.
  static TerminalTheme terminalFor(BuildContext context) =>
      CtosColors.of(context).isDark ? terminal : _lightTerminal;

  static const numeric = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );
  static Duration duration(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 200);
}

class _InstantPageTransitions extends PageTransitionsBuilder {
  const _InstantPageTransitions();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
