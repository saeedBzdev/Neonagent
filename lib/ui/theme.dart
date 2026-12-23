import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Calm palette: a pure white (light) or pure black (dark) canvas, soft
/// neutral surfaces for the composer, chips and grouped lists, and one quiet
/// teal accent used only for actions, selection and focus.
///
/// Roles, not swatches: widgets ask for `bg`, `surface`, `muted`… and the
/// active brightness decides the value.
class Palette extends ThemeExtension<Palette> {
  /// Page canvas (white / black).
  final Color bg;

  /// Soft filled surfaces: composer, suggestion chips, settings groups, tool cards.
  final Color surface;

  /// One step above [surface]: selected segments, pressed states, code spans.
  final Color surfaceHigh;

  /// Hairlines (dividers, outlines). Used sparingly.
  final Color line;
  final Color text, muted;
  final Color accent, onAccent;

  /// Accent wash behind accent icons and selected rows.
  final Color accentSoft;
  final Color userBubble;
  final Color error, warning, success;

  /// Snackbars / toasts: the inverse of the canvas.
  final Color inverse, onInverse;
  final bool dark;

  const Palette({
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.line,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
    required this.userBubble,
    required this.error,
    required this.warning,
    required this.success,
    required this.inverse,
    required this.onInverse,
    required this.dark,
  });

  /// Kept for older call sites: cards are the soft surface.
  Color get card => surface;

  static const white = Palette(
    bg: Color(0xFFFFFFFF),
    surface: Color(0xFFF0F2F5),
    surfaceHigh: Color(0xFFE4E7EC),
    line: Color(0xFFE3E6EA),
    text: Color(0xFF1F1F1F),
    muted: Color(0xFF5F6368),
    accent: Color(0xFF0B6E80),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFE3F1F4),
    userBubble: Color(0xFFE6F0F3),
    error: Color(0xFFB3261E),
    warning: Color(0xFF9A5B00),
    success: Color(0xFF1E7A3C),
    inverse: Color(0xFF2B2D30),
    onInverse: Color(0xFFF1F3F4),
    dark: false,
  );

  static const black = Palette(
    bg: Color(0xFF000000),
    surface: Color(0xFF16181A),
    surfaceHigh: Color(0xFF222427),
    line: Color(0xFF2A2D31),
    text: Color(0xFFE6E8EB),
    muted: Color(0xFF9AA0A6),
    accent: Color(0xFF7DD3E3),
    onAccent: Color(0xFF00313A),
    accentSoft: Color(0xFF12292E),
    userBubble: Color(0xFF1A2326),
    error: Color(0xFFF2938B),
    warning: Color(0xFFF5C26B),
    success: Color(0xFF8BCF9B),
    inverse: Color(0xFFE6E8EB),
    onInverse: Color(0xFF1F1F1F),
    dark: true,
  );

  static Palette of(Brightness b) => b == Brightness.dark ? black : white;

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) {
    if (other is! Palette) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      bg: c(bg, other.bg),
      surface: c(surface, other.surface),
      surfaceHigh: c(surfaceHigh, other.surfaceHigh),
      line: c(line, other.line),
      text: c(text, other.text),
      muted: c(muted, other.muted),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      accentSoft: c(accentSoft, other.accentSoft),
      userBubble: c(userBubble, other.userBubble),
      error: c(error, other.error),
      warning: c(warning, other.warning),
      success: c(success, other.success),
      inverse: c(inverse, other.inverse),
      onInverse: c(onInverse, other.onInverse),
      dark: t < .5 ? dark : other.dark,
    );
  }
}

extension Pal on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>() ?? Palette.white;
}

/// Theme setting → [ThemeMode]. 'system' (the default) follows the phone.
ThemeMode themeModeOf(String setting) => switch (setting) {
  'light' => ThemeMode.light,
  'dark' => ThemeMode.dark,
  _ => ThemeMode.system,
};

/// System bars: transparent, icons matching the canvas (edge-to-edge).
SystemUiOverlayStyle overlayStyleFor(Palette p) => SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarContrastEnforced: false,
  statusBarIconBrightness: p.dark ? Brightness.light : Brightness.dark,
  statusBarBrightness: p.dark ? Brightness.dark : Brightness.light,
  systemNavigationBarIconBrightness: p.dark ? Brightness.light : Brightness.dark,
);

ThemeData buildTheme(Brightness brightness) {
  final p = Palette.of(brightness);
  final scheme = ColorScheme.fromSeed(seedColor: p.accent, brightness: brightness).copyWith(
    primary: p.accent,
    onPrimary: p.onAccent,
    primaryContainer: p.accentSoft,
    onPrimaryContainer: p.text,
    secondaryContainer: p.accentSoft,
    onSecondaryContainer: p.text,
    surface: p.bg,
    onSurface: p.text,
    onSurfaceVariant: p.muted,
    surfaceContainerLowest: p.bg,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.surface,
    surfaceContainerHighest: p.surfaceHigh,
    outline: p.muted,
    outlineVariant: p.line,
    error: p.error,
    inverseSurface: p.inverse,
    onInverseSurface: p.onInverse,
    inversePrimary: p.dark ? Palette.white.accent : Palette.black.accent,
    surfaceTint: Colors.transparent,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Vazirmatn', scaffoldBackgroundColor: p.bg);
  final text = base.textTheme.apply(bodyColor: p.text, displayColor: p.text, fontFamily: 'Vazirmatn');
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
  return base.copyWith(
    extensions: [p],
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: overlayStyleFor(p),
      titleTextStyle: TextStyle(fontFamily: 'Vazirmatn', fontSize: 18, fontWeight: FontWeight.w500, color: p.text),
      iconTheme: IconThemeData(color: p.text, size: 24),
      actionsIconTheme: IconThemeData(color: p.text, size: 24),
    ),
    drawerTheme: DrawerThemeData(
      // On black, the drawer needs its own surface to read as a layer.
      backgroundColor: p.dark ? p.surface : p.bg,
      surfaceTintColor: Colors.transparent,
      scrimColor: Colors.black.withValues(alpha: p.dark ? .6 : .32),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadiusDirectional.horizontal(end: Radius.circular(24))),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: p.dark ? p.surface : p.bg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TextStyle(fontFamily: 'Vazirmatn', fontSize: 20, fontWeight: FontWeight.w500, color: p.text),
      contentTextStyle: TextStyle(fontFamily: 'Vazirmatn', fontSize: 15, height: 1.6, color: p.text),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.dark ? p.surface : p.bg,
      modalBackgroundColor: p.dark ? p.surface : p.bg,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: p.line,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      hintStyle: TextStyle(color: p.muted),
      labelStyle: TextStyle(color: p.muted),
      helperStyle: TextStyle(color: p.muted, fontSize: 12, height: 1.5),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: p.accent, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.muted,
      textColor: p.text,
      selectedColor: p.text,
      selectedTileColor: p.accentSoft,
      contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 12),
      minVerticalPadding: 12,
      horizontalTitleGap: 14,
      titleTextStyle: TextStyle(fontFamily: 'Vazirmatn', fontSize: 15.5, fontWeight: FontWeight.w500, color: p.text, height: 1.4),
      subtitleTextStyle: TextStyle(fontFamily: 'Vazirmatn', fontSize: 13, color: p.muted, height: 1.5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: pill,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        textStyle: const TextStyle(fontFamily: 'Vazirmatn', fontWeight: FontWeight.w500, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: pill,
        minimumSize: const Size(64, 48),
        foregroundColor: p.text,
        side: BorderSide(color: p.line),
        textStyle: const TextStyle(fontFamily: 'Vazirmatn', fontWeight: FontWeight.w500, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: pill,
        minimumSize: const Size(48, 44),
        foregroundColor: p.accent,
        textStyle: const TextStyle(fontFamily: 'Vazirmatn', fontWeight: FontWeight.w500, fontSize: 15),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.surface,
      side: BorderSide.none,
      shape: pill,
      labelStyle: TextStyle(fontFamily: 'Vazirmatn', color: p.text, fontSize: 13.5),
      deleteIconColor: p.muted,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : p.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.surfaceHigh),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.line),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.accent,
      inactiveTrackColor: p.surfaceHigh,
      thumbColor: p.accent,
      activeTickMarkColor: Colors.transparent,
      inactiveTickMarkColor: Colors.transparent,
      overlayColor: p.accent.withValues(alpha: .12),
      valueIndicatorColor: p.inverse,
      valueIndicatorTextStyle: TextStyle(color: p.onInverse, fontFamily: 'Vazirmatn'),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent, linearTrackColor: p.surfaceHigh),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: const StadiumBorder(),
      extendedTextStyle: const TextStyle(fontFamily: 'Vazirmatn', fontWeight: FontWeight.w500, fontSize: 15),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.inverse,
      contentTextStyle: TextStyle(color: p.onInverse, fontFamily: 'Vazirmatn'),
      actionTextColor: p.dark ? Palette.white.accent : Palette.black.accent,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: p.inverse, borderRadius: BorderRadius.circular(8)),
      textStyle: TextStyle(color: p.onInverse, fontFamily: 'Vazirmatn', fontSize: 12),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: .25),
      selectionHandleColor: p.accent,
    ),
  );
}
