import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// ---------------------------------------------------------------------------
/// 时迹 Trace · Design System
/// ---------------------------------------------------------------------------
/// A warm, paper-like canvas with a clay accent. Hairline borders instead of
/// heavy shadows, generous whitespace, and a calm type scale.
/// ---------------------------------------------------------------------------

@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.canvas,
    required this.canvasAlt,
    required this.surface,
    required this.surfaceSunken,
    required this.surfaceElevated,
    required this.ink,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.line,
    required this.lineStrong,
    required this.accent,
    required this.accentSoft,
    required this.accentInk,
    required this.sage,
    required this.sageSoft,
    required this.indigo,
    required this.indigoSoft,
    required this.gold,
    required this.goldSoft,
    required this.danger,
    required this.dangerSoft,
    required this.shadow,
    required this.subjectBg,
    required this.subjectFg,
  });

  final Color canvas;
  final Color canvasAlt;
  final Color surface;
  final Color surfaceSunken;
  final Color surfaceElevated;
  final Color ink;
  final Color inkSecondary;
  final Color inkTertiary;
  final Color line;
  final Color lineStrong;
  final Color accent;
  final Color accentSoft;
  final Color accentInk;
  final Color sage;
  final Color sageSoft;
  final Color indigo;
  final Color indigoSoft;
  final Color gold;
  final Color goldSoft;
  final Color danger;
  final Color dangerSoft;
  final Color shadow;
  final List<Color> subjectBg;
  final List<Color> subjectFg;

  Color subjectBackground(int index) => subjectBg[index % subjectBg.length];
  Color subjectForeground(int index) => subjectFg[index % subjectFg.length];

  static const AppColors light = AppColors(
    canvas: Color(0xFFF6F2EB),
    canvasAlt: Color(0xFFFAF8F4),
    surface: Color(0xFFFFFFFF),
    surfaceSunken: Color(0xFFEDE8E0),
    surfaceElevated: Color(0xFFFFFFFF),
    ink: Color(0xFF29221F),
    inkSecondary: Color(0xFF6B6560),
    inkTertiary: Color(0xFF837569),
    line: Color(0xFFE8DFD4),
    lineStrong: Color(0xFFD8D0C4),
    accent: Color(0xFFA74C2B),
    accentSoft: Color(0xFFF4E5DC),
    accentInk: Color(0xFFFFFFFF),
    sage: Color(0xFF6C8370),
    sageSoft: Color(0xFFE7EDE6),
    indigo: Color(0xFF57688A),
    indigoSoft: Color(0xFFE6EAF2),
    gold: Color(0xFF9E7639),
    goldSoft: Color(0xFFF4EAD9),
    danger: Color(0xFFB0453C),
    dangerSoft: Color(0xFFF7E7E4),
    shadow: Color(0x14000000),
    subjectBg: [
      Color(0xFFE9EEF7),
      Color(0xFFF7E9E4),
      Color(0xFFE7EEE7),
      Color(0xFFF2EEE0),
      Color(0xFFEFE8F2),
      Color(0xFFE6F0F2),
      Color(0xFFF6ECEC),
      Color(0xFFEDEDE6),
    ],
    subjectFg: [
      Color(0xFF3C5480),
      Color(0xFF96472F),
      Color(0xFF466B50),
      Color(0xFF806636),
      Color(0xFF6A4E7C),
      Color(0xFF33636B),
      Color(0xFF8E4747),
      Color(0xFF5F6047),
    ],
  );

  static const AppColors dark = AppColors(
    canvas: Color(0xFF171514),
    canvasAlt: Color(0xFF171614),
    surface: Color(0xFF24211F),
    surfaceSunken: Color(0xFF242220),
    surfaceElevated: Color(0xFF242220),
    ink: Color(0xFFF3EEE6),
    inkSecondary: Color(0xFFA8A199),
    inkTertiary: Color(0xFFA79C91),
    line: Color(0xFF2F2C29),
    lineStrong: Color(0xFF403B36),
    accent: Color(0xFFF4AB81),
    accentSoft: Color(0xFF3A2A22),
    accentInk: Color(0xFF20150F),
    sage: Color(0xFF9BB19E),
    sageSoft: Color(0xFF22302A),
    indigo: Color(0xFF9DAECB),
    indigoSoft: Color(0xFF232C3D),
    gold: Color(0xFFCFAE79),
    goldSoft: Color(0xFF332B1E),
    danger: Color(0xFFD98178),
    dangerSoft: Color(0xFF3B2320),
    shadow: Color(0x66000000),
    subjectBg: [
      Color(0xFF20293A),
      Color(0xFF33231F),
      Color(0xFF1F2B22),
      Color(0xFF2E2A1E),
      Color(0xFF2A2333),
      Color(0xFF1C2D31),
      Color(0xFF322323),
      Color(0xFF26261F),
    ],
    subjectFg: [
      Color(0xFFA9BEE0),
      Color(0xFFE0A48C),
      Color(0xFFA6C7AE),
      Color(0xFFD1B784),
      Color(0xFFC3A9D6),
      Color(0xFF95C3CC),
      Color(0xFFDCA6A6),
      Color(0xFFC3C4A2),
    ],
  );

  @override
  AppColors copyWith({
    Color? canvas,
    Color? canvasAlt,
    Color? surface,
    Color? surfaceSunken,
    Color? surfaceElevated,
    Color? ink,
    Color? inkSecondary,
    Color? inkTertiary,
    Color? line,
    Color? lineStrong,
    Color? accent,
    Color? accentSoft,
    Color? accentInk,
    Color? sage,
    Color? sageSoft,
    Color? indigo,
    Color? indigoSoft,
    Color? gold,
    Color? goldSoft,
    Color? danger,
    Color? dangerSoft,
    Color? shadow,
    List<Color>? subjectBg,
    List<Color>? subjectFg,
  }) {
    return AppColors(
      canvas: canvas ?? this.canvas,
      canvasAlt: canvasAlt ?? this.canvasAlt,
      surface: surface ?? this.surface,
      surfaceSunken: surfaceSunken ?? this.surfaceSunken,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      ink: ink ?? this.ink,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkTertiary: inkTertiary ?? this.inkTertiary,
      line: line ?? this.line,
      lineStrong: lineStrong ?? this.lineStrong,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      accentInk: accentInk ?? this.accentInk,
      sage: sage ?? this.sage,
      sageSoft: sageSoft ?? this.sageSoft,
      indigo: indigo ?? this.indigo,
      indigoSoft: indigoSoft ?? this.indigoSoft,
      gold: gold ?? this.gold,
      goldSoft: goldSoft ?? this.goldSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      shadow: shadow ?? this.shadow,
      subjectBg: subjectBg ?? this.subjectBg,
      subjectFg: subjectFg ?? this.subjectFg,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      canvasAlt: Color.lerp(canvasAlt, other.canvasAlt, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSunken: Color.lerp(surfaceSunken, other.surfaceSunken, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      inkTertiary: Color.lerp(inkTertiary, other.inkTertiary, t)!,
      line: Color.lerp(line, other.line, t)!,
      lineStrong: Color.lerp(lineStrong, other.lineStrong, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      accentInk: Color.lerp(accentInk, other.accentInk, t)!,
      sage: Color.lerp(sage, other.sage, t)!,
      sageSoft: Color.lerp(sageSoft, other.sageSoft, t)!,
      indigo: Color.lerp(indigo, other.indigo, t)!,
      indigoSoft: Color.lerp(indigoSoft, other.indigoSoft, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      goldSoft: Color.lerp(goldSoft, other.goldSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      subjectBg: subjectBg,
      subjectFg: subjectFg,
    );
  }
}

/// Spacing scale (logical pixels).
class Gap {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x7 = 28;
  static const double x8 = 32;
  static const double x10 = 40;
  static const double x12 = 48;
  static const double x16 = 64;
}

class Radii {
  static const double chip = 999;
  static const double input = 14;
  static const double card = 22;
  static const double sheet = 28;
  static const double hero = 28;
}

class Motion {
  static const Duration instant = Duration(milliseconds: 120);
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration base = Duration(milliseconds: 230);
  static const Duration slow = Duration(milliseconds: 320);
  static const Curve standard = Curves.easeOutCubic;
  static const Curve expressive = Curves.easeOutQuint;
  static const Curve gentle = Curves.easeOutQuart;
}

class AppTheme {
  static const String fontFamily = 'PingFang SC';
  static const List<String> fontFallback = <String>[
    'PingFang SC',
    'Hiragino Sans GB',
    'Noto Sans SC',
    'Source Han Sans SC',
    'Microsoft YaHei',
  ];

  static TextTheme _textTheme(Color ink, Color inkSecondary) {
    const family = 'PingFang SC';
    const fallback = <String>[
      'PingFang SC',
      'Hiragino Sans GB',
      'Noto Sans SC',
      'Source Han Sans SC',
      'Microsoft YaHei',
    ];
    TextStyle s(
      double size,
      double height,
      FontWeight weight, {
      double tracking = 0,
      Color? color,
    }) {
      return TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallback,
        fontSize: size,
        height: height / size,
        fontWeight: weight,
        letterSpacing: tracking,
        color: color ?? ink,
      );
    }

    return TextTheme(
      displayLarge: s(40, 46, FontWeight.w600, tracking: -1.2),
      displayMedium: s(34, 40, FontWeight.w600, tracking: -1.0),
      displaySmall: s(28, 34, FontWeight.w600, tracking: -0.8),
      headlineLarge: s(24, 31, FontWeight.w600, tracking: -0.6),
      headlineMedium: s(21, 28, FontWeight.w600, tracking: -0.4),
      headlineSmall: s(18, 25, FontWeight.w600, tracking: -0.2),
      titleLarge: s(17, 24, FontWeight.w600),
      titleMedium: s(15, 22, FontWeight.w600),
      titleSmall: s(14, 20, FontWeight.w600),
      bodyLarge: s(16, 26, FontWeight.w400),
      bodyMedium: s(15, 24, FontWeight.w400),
      bodySmall: s(13, 20, FontWeight.w400, color: inkSecondary),
      labelLarge: s(14, 19, FontWeight.w600, tracking: 0.1),
      labelMedium: s(12, 16, FontWeight.w500, tracking: 0.3, color: inkSecondary),
      labelSmall: s(11, 14, FontWeight.w600, tracking: 0.9, color: inkSecondary),
    );
  }

  static ThemeData _build(AppColors c, Brightness brightness) {
    final textTheme = _textTheme(c.ink, c.inkSecondary);
    final scheme = ColorScheme(
      brightness: brightness,
      primary: c.accent,
      onPrimary: c.accentInk,
      secondary: c.sage,
      onSecondary: Colors.white,
      tertiary: c.gold,
      onTertiary: Colors.white,
      error: c.danger,
      onError: Colors.white,
      surface: c.surface,
      onSurface: c.ink,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.canvas,
      canvasColor: c.canvas,
      dividerColor: c.line,
      splashFactory: NoSplash.splashFactory,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFallback,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[c],
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.headlineSmall,
        iconTheme: IconThemeData(color: c.ink, size: 22),
        systemOverlayStyle: brightness == Brightness.light
            ? SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: c.canvas,
                systemNavigationBarIconBrightness: Brightness.dark,
              )
            : SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: c.canvas,
                systemNavigationBarIconBrightness: Brightness.light,
              ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalBarrierColor: Color(0x66111010),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.ink.withValues(alpha:.95),
        contentTextStyle: textTheme.bodySmall?.copyWith(color: c.canvas, fontWeight:FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(21)),
        insetPadding: const EdgeInsets.all(Gap.x4),
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        hintStyle: textTheme.bodyMedium?.copyWith(color: c.inkTertiary),
        contentPadding: const EdgeInsets.symmetric(horizontal: Gap.x4, vertical: Gap.x4),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.input),
          borderSide: BorderSide(color: c.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.input),
          borderSide: BorderSide(color: c.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.input),
          borderSide: BorderSide(color: c.lineStrong, width: 1.25),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.accent,
        selectionColor: c.accent.withValues(alpha: 0.18),
        selectionHandleColor: c.accent,
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.ink,
        side: BorderSide(color: c.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.chip)),
        labelStyle: textTheme.labelLarge!,
        padding: const EdgeInsets.symmetric(horizontal: Gap.x3, vertical: Gap.x2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.accentInk;
          return c.inkTertiary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.accent;
          return c.surfaceSunken;
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      iconTheme: IconThemeData(color: c.ink, size: 22),
      dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.accent,
        inactiveTrackColor: c.surfaceSunken,
        thumbColor: c.surface,
        overlayColor: c.accent.withValues(alpha: 0.12),
      ),
    );
  }

  static ThemeData get light => _build(AppColors.light, Brightness.light);
  static ThemeData get dark => _build(AppColors.dark, Brightness.dark);
}

extension AppThemeX on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  bool get isCompact => MediaQuery.sizeOf(this).width < 720;
  bool get isDesktop => MediaQuery.sizeOf(this).width >= 960;
}

/// Soft card decoration used across the app.
BoxDecoration cardDecoration(
  AppColors c, {
  double radius = Radii.card,
  bool elevated = false,
  Color? color,
  Border? border,
}) {
  return BoxDecoration(
    color: color ?? c.surface,
    borderRadius: BorderRadius.circular(radius),
    border: border ?? Border.all(color: c.line.withValues(alpha:.72),width:.8),
    boxShadow: elevated
        ? <BoxShadow>[
            BoxShadow(color: c.shadow, blurRadius: 28, offset: const Offset(0, 10)),
          ]
        : [BoxShadow(color:c.shadow.withValues(alpha:.045), blurRadius:9, offset:const Offset(0,3))],
  );
}
