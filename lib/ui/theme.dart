import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Neon Agent's colour system: one token set, three renderings.
///
/// * **Light**: a near-white canvas, soft neutral surfaces.
/// * **Dark**: a graphite canvas (#121316) whose surfaces step lighter.
/// * **Black**: true AMOLED black (#000000) with near-black surfaces, for
///   OLED screens; elevation is a lighter step or a hairline, never a glow.
///
/// One blue accent marks the primary action, selection, focus and the user's
/// own messages, and nothing else. Every text/background pair below meets
/// WCAG AA (4.5:1) in all three renderings (checked in test/p19_design_test.dart).
///
/// Roles, not swatches: widgets ask for `bg`, `surface`, `muted`… and the
/// active rendering decides the value.
class Palette extends ThemeExtension<Palette> {
  /// Page canvas.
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

  /// The user's own message bubble and the text on it.
  final Color userBubble, onUserBubble;
  final Color error, warning, success;

  /// Snackbars / toasts: the inverse of the canvas.
  final Color inverse, onInverse;

  /// Translucent chrome (top bar, floating composer): the colour laid over
  /// a backdrop blur. Alpha is the material's thickness.
  final Color chrome;

  /// Dimming layer behind modal sheets and dialogs.
  final Color scrim;
  final bool dark;

  /// The true-black (AMOLED) rendering.
  final bool black;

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
    required this.onUserBubble,
    required this.error,
    required this.warning,
    required this.success,
    required this.inverse,
    required this.onInverse,
    required this.chrome,
    required this.scrim,
    required this.dark,
    this.black = false,
  });

  /// Kept for older call sites: cards are the soft surface.
  Color get card => surface;

  static const light = Palette(
    bg: Color(0xFFFAFAFC),
    surface: Color(0xFFEFF0F4),
    surfaceHigh: Color(0xFFE3E5EB),
    line: Color(0xFFDFE1E7),
    text: Color(0xFF15171C),
    muted: Color(0xFF585D67),
    accent: Color(0xFF0A62CC),
    onAccent: Color(0xFFFFFFFF),
    accentSoft: Color(0xFFE4EDFA),
    userBubble: Color(0xFF0A62CC),
    onUserBubble: Color(0xFFFFFFFF),
    error: Color(0xFFB3261E),
    warning: Color(0xFF8A5300),
    success: Color(0xFF1B7034),
    inverse: Color(0xFF2A2C31),
    onInverse: Color(0xFFF1F2F4),
    chrome: Color(0xC7FAFAFC),
    scrim: Color(0x52000000),
    dark: false,
  );

  static const darkGraphite = Palette(
    bg: Color(0xFF121316),
    surface: Color(0xFF1C1D21),
    surfaceHigh: Color(0xFF2A2C31),
    line: Color(0xFF2E3035),
    text: Color(0xFFECEDF0),
    muted: Color(0xFFA0A5AF),
    accent: Color(0xFF6AABFF),
    onAccent: Color(0xFF04203F),
    accentSoft: Color(0xFF172A45),
    userBubble: Color(0xFF2A6BD1),
    onUserBubble: Color(0xFFFFFFFF),
    error: Color(0xFFF2938B),
    warning: Color(0xFFF0BE6A),
    success: Color(0xFF86CB96),
    inverse: Color(0xFFE9EAED),
    onInverse: Color(0xFF15171C),
    chrome: Color(0xC2121316),
    scrim: Color(0x99000000),
    dark: true,
  );

  static const amoled = Palette(
    bg: Color(0xFF000000),
    surface: Color(0xFF111215),
    surfaceHigh: Color(0xFF1D1E22),
    line: Color(0xFF25272C),
    text: Color(0xFFE9EAED),
    muted: Color(0xFF9A9FA9),
    accent: Color(0xFF6AABFF),
    onAccent: Color(0xFF04203F),
    accentSoft: Color(0xFF0F1D31),
    userBubble: Color(0xFF2A6BD1),
    onUserBubble: Color(0xFFFFFFFF),
    error: Color(0xFFF2938B),
    warning: Color(0xFFF0BE6A),
    success: Color(0xFF86CB96),
    inverse: Color(0xFFE9EAED),
    onInverse: Color(0xFF15171C),
    // Black glass: thick enough that text under it never competes, and a
    // hairline (see Glass) keeps its edge visible on the black canvas.
    chrome: Color(0xD1000000),
    scrim: Color(0xB3000000),
    dark: true,
    black: true,
  );

  /// The pre-1.0 name of the light palette.
  static const white = light;

  static Palette of(Brightness b, {bool black = false}) =>
      b == Brightness.dark ? (black ? amoled : darkGraphite) : light;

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
      onUserBubble: c(onUserBubble, other.onUserBubble),
      error: c(error, other.error),
      warning: c(warning, other.warning),
      success: c(success, other.success),
      inverse: c(inverse, other.inverse),
      onInverse: c(onInverse, other.onInverse),
      chrome: c(chrome, other.chrome),
      scrim: c(scrim, other.scrim),
      dark: t < .5 ? dark : other.dark,
      black: t < .5 ? black : other.black,
    );
  }
}

extension Pal on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>() ?? Palette.light;
}

/// The theme choices offered in Settings → Appearance.
const kThemeChoices = ['system', 'light', 'dark', 'black'];

/// Theme setting → [ThemeMode]. 'system' (the default) follows the phone;
/// 'black' is a dark mode (rendered with the AMOLED palette).
ThemeMode themeModeOf(String setting) => switch (setting) {
  'light' => ThemeMode.light,
  'dark' || 'black' => ThemeMode.dark,
  _ => ThemeMode.system,
};

/// The dark theme for a setting: true black for 'black', graphite otherwise.
ThemeData darkThemeFor(String setting) => buildTheme(Brightness.dark, black: setting == 'black');

/// The theme a setting renders with, given the phone's brightness.
ThemeData themeFor(String setting, Brightness platform) => switch (setting) {
  'light' => buildTheme(Brightness.light),
  'dark' || 'black' => darkThemeFor(setting),
  _ => platform == Brightness.dark ? darkThemeFor(setting) : buildTheme(Brightness.light),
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

/// The one family: Vazirmatn (Persian, with Roboto-derived Latin), weights
/// 400 / 500 / 700 only.
const kFont = 'Vazirmatn';

/// Type scale, as roles. Size, leading and weight move together; tracking is
/// size-specific (tighter as text grows, slightly open when small) and is
/// applied to Latin only: Persian is a connected script, so letter-spacing
/// would break its joins (see [scriptTextTheme]).
abstract final class TypeRole {
  static const largeTitle = TextStyle(fontFamily: kFont, fontSize: 28, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -.5);
  static const title = TextStyle(fontFamily: kFont, fontSize: 20, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -.25);
  static const headline = TextStyle(fontFamily: kFont, fontSize: 17, height: 1.35, fontWeight: FontWeight.w500, letterSpacing: -.1);
  static const body = TextStyle(fontFamily: kFont, fontSize: 16, height: 1.6, fontWeight: FontWeight.w400, letterSpacing: 0);
  static const callout = TextStyle(fontFamily: kFont, fontSize: 15, height: 1.5, fontWeight: FontWeight.w400, letterSpacing: 0);
  static const label = TextStyle(fontFamily: kFont, fontSize: 14, height: 1.4, fontWeight: FontWeight.w500, letterSpacing: .05);
  static const caption = TextStyle(fontFamily: kFont, fontSize: 12.5, height: 1.45, fontWeight: FontWeight.w400, letterSpacing: .15);
}

TextTheme _textTheme(Palette p) {
  TextStyle c(TextStyle s, [Color? color]) => s.copyWith(color: color ?? p.text);
  return TextTheme(
    displayLarge: c(TypeRole.largeTitle.copyWith(fontSize: 40, letterSpacing: -.8)),
    displayMedium: c(TypeRole.largeTitle.copyWith(fontSize: 34, letterSpacing: -.7)),
    displaySmall: c(TypeRole.largeTitle),
    headlineLarge: c(TypeRole.largeTitle),
    headlineMedium: c(TypeRole.largeTitle.copyWith(fontSize: 24, letterSpacing: -.4)),
    headlineSmall: c(TypeRole.title.copyWith(fontSize: 22)),
    titleLarge: c(TypeRole.title),
    titleMedium: c(TypeRole.headline),
    titleSmall: c(TypeRole.label.copyWith(fontSize: 15)),
    bodyLarge: c(TypeRole.body),
    bodyMedium: c(TypeRole.callout),
    bodySmall: c(TypeRole.caption, p.muted),
    labelLarge: c(TypeRole.label),
    labelMedium: c(TypeRole.caption.copyWith(fontWeight: FontWeight.w500)),
    labelSmall: c(TypeRole.caption.copyWith(fontSize: 11.5, fontWeight: FontWeight.w500)),
  );
}

/// The text theme for a writing direction: right-to-left (Persian) drops all
/// letter-spacing so the connected script keeps its joins.
TextTheme scriptTextTheme(TextTheme t, TextDirection dir) {
  if (dir == TextDirection.ltr) return t;
  TextStyle? z(TextStyle? s) => s?.copyWith(letterSpacing: 0);
  return TextTheme(
    displayLarge: z(t.displayLarge),
    displayMedium: z(t.displayMedium),
    displaySmall: z(t.displaySmall),
    headlineLarge: z(t.headlineLarge),
    headlineMedium: z(t.headlineMedium),
    headlineSmall: z(t.headlineSmall),
    titleLarge: z(t.titleLarge),
    titleMedium: z(t.titleMedium),
    titleSmall: z(t.titleSmall),
    bodyLarge: z(t.bodyLarge),
    bodyMedium: z(t.bodyMedium),
    bodySmall: z(t.bodySmall),
    labelLarge: z(t.labelLarge),
    labelMedium: z(t.labelMedium),
    labelSmall: z(t.labelSmall),
  );
}

/// [theme] adjusted for the writing direction (see [scriptTextTheme]).
ThemeData themeForDirection(ThemeData theme, TextDirection dir) {
  if (dir == TextDirection.ltr) return theme;
  return theme.copyWith(
    textTheme: scriptTextTheme(theme.textTheme, dir),
    appBarTheme: theme.appBarTheme.copyWith(titleTextStyle: theme.appBarTheme.titleTextStyle?.copyWith(letterSpacing: 0)),
  );
}

ThemeData buildTheme(Brightness brightness, {bool black = false}) {
  final p = Palette.of(brightness, black: black);
  final scheme = ColorScheme.fromSeed(seedColor: p.accent, brightness: brightness).copyWith(
    primary: p.accent,
    onPrimary: p.onAccent,
    primaryContainer: p.accentSoft,
    onPrimaryContainer: p.text,
    secondary: p.accent,
    onSecondary: p.onAccent,
    secondaryContainer: p.accentSoft,
    onSecondaryContainer: p.text,
    tertiary: p.accent,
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
    inversePrimary: p.dark ? Palette.light.accent : Palette.darkGraphite.accent,
    surfaceTint: Colors.transparent,
    scrim: p.scrim,
    shadow: Colors.transparent,
  );
  final text = _textTheme(p);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: kFont, scaffoldBackgroundColor: p.bg);
  final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
  // Sheets and dialogs: on the black canvas they need their own near-black
  // surface plus a hairline edge to read as a layer.
  final layer = p.dark ? p.surface : p.bg;
  final layerEdge = p.black ? BorderSide(color: p.line) : BorderSide.none;
  const buttonText = TextStyle(fontFamily: kFont, fontWeight: FontWeight.w500, fontSize: 15, height: 1.3);
  return base.copyWith(
    extensions: [p],
    textTheme: text,
    primaryTextTheme: text,
    // One consistent spring push for every MaterialPageRoute: slides from
    // the trailing edge (direction-aware) on a critically damped spring,
    // cross-fade only when reduced motion is on. Lives here so every page
    // route in the app inherits it without bespoke transitions.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: SpringPageTransition(), TargetPlatform.iOS: SpringPageTransition(), TargetPlatform.macOS: SpringPageTransition(), TargetPlatform.linux: SpringPageTransition(), TargetPlatform.windows: SpringPageTransition()}),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: overlayStyleFor(p),
      titleTextStyle: TypeRole.headline.copyWith(color: p.text),
      iconTheme: IconThemeData(color: p.text, size: 24),
      actionsIconTheme: IconThemeData(color: p.text, size: 24),
    ),
    iconTheme: IconThemeData(color: p.text, size: 24),
    drawerTheme: DrawerThemeData(
      backgroundColor: layer,
      surfaceTintColor: Colors.transparent,
      scrimColor: p.scrim,
      shape: RoundedRectangleBorder(
        side: layerEdge,
        borderRadius: const BorderRadiusDirectional.horizontal(end: Radius.circular(28)),
      ),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(side: layerEdge, borderRadius: BorderRadius.circular(20)),
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: layer,
      surfaceTintColor: Colors.transparent,
      barrierColor: p.scrim,
      shape: RoundedRectangleBorder(side: layerEdge, borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TypeRole.title.copyWith(color: p.text),
      contentTextStyle: TypeRole.callout.copyWith(color: p.text, height: 1.6),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: layer,
      modalBackgroundColor: layer,
      modalBarrierColor: p.scrim,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      dragHandleColor: p.dark ? p.surfaceHigh : p.line,
      dragHandleSize: const Size(36, 4),
      showDragHandle: true,
      shape: RoundedRectangleBorder(side: layerEdge, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.dark ? p.surfaceHigh : p.bg,
      surfaceTintColor: Colors.transparent,
      elevation: p.dark ? 0 : 2,
      shadowColor: Colors.black.withValues(alpha: .12),
      shape: RoundedRectangleBorder(side: layerEdge, borderRadius: BorderRadius.circular(16)),
      textStyle: TypeRole.callout.copyWith(color: p.text),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.dark ? p.surfaceHigh : p.bg),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(side: layerEdge, borderRadius: BorderRadius.circular(16))),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      hintStyle: TextStyle(color: p.muted),
      labelStyle: TextStyle(color: p.muted),
      helperStyle: TypeRole.caption.copyWith(color: p.muted, letterSpacing: 0),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: p.black ? BorderSide(color: p.line) : BorderSide.none,
      ),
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
      titleTextStyle: TypeRole.callout.copyWith(fontSize: 15.5, fontWeight: FontWeight.w500, color: p.text, height: 1.4),
      subtitleTextStyle: TypeRole.caption.copyWith(fontSize: 13, color: p.muted, height: 1.5, letterSpacing: 0),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: pill,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: pill,
        minimumSize: const Size(64, 48),
        foregroundColor: p.text,
        side: BorderSide(color: p.dark ? p.surfaceHigh : p.line),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: pill, minimumSize: const Size(48, 44), foregroundColor: p.accent, textStyle: buttonText),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(48, 48))),
    chipTheme: ChipThemeData(
      backgroundColor: p.surface,
      side: p.black ? BorderSide(color: p.line) : BorderSide.none,
      shape: pill,
      labelStyle: TextStyle(fontFamily: kFont, color: p.text, fontSize: 13.5),
      deleteIconColor: p.muted,
      iconTheme: IconThemeData(color: p.muted, size: 18),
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
      valueIndicatorTextStyle: TextStyle(color: p.onInverse, fontFamily: kFont),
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
      extendedTextStyle: buttonText,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.inverse,
      contentTextStyle: TextStyle(color: p.onInverse, fontFamily: kFont, fontSize: 14.5, height: 1.45),
      actionTextColor: p.dark ? Palette.light.accent : Palette.darkGraphite.accent,
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: p.inverse, borderRadius: BorderRadius.circular(8)),
      textStyle: TextStyle(color: p.onInverse, fontFamily: kFont, fontSize: 12),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: .25),
      selectionHandleColor: p.accent,
    ),
  );
}
