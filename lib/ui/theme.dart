import 'package:material_ui/material_ui.dart';

/// Neon palette shared with NeonDL / NeonDialer.
class Neon {
  static const navy = Color(0xFF0A0F1F);
  static const navy2 = Color(0xFF0F1630);
  static const card = Color(0xFF131B36);
  static const line = Color(0xFF1E2848);
  static const text = Color(0xFFE6ECFF);
  static const muted = Color(0xFF8B97B8);
  static const cyan = Color(0xFF22D3EE);
  static const purple = Color(0xFFA78BFA);
  static const green = Color(0xFF4ADE80);
  static const orange = Color(0xFFFB923C);
  static const pink = Color(0xFFF472B6);
  static const red = Color(0xFFF87171);
  static const yellow = Color(0xFFFACC15);
}

class Palette extends ThemeExtension<Palette> {
  final Color bg, surface, card, line, text, muted, accent, onAccent, userBubble;
  final bool dark;
  const Palette({
    required this.bg,
    required this.surface,
    required this.card,
    required this.line,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.userBubble,
    required this.dark,
  });

  static const neon = Palette(
    bg: Neon.navy,
    surface: Neon.navy2,
    card: Neon.card,
    line: Neon.line,
    text: Neon.text,
    muted: Neon.muted,
    accent: Neon.cyan,
    onAccent: Color(0xFF041018),
    userBubble: Color(0xFF16324A),
    dark: true,
  );
  static const amoled = Palette(
    bg: Colors.black,
    surface: Color(0xFF0B0B0F),
    card: Color(0xFF121218),
    line: Color(0xFF23232C),
    text: Neon.text,
    muted: Neon.muted,
    accent: Neon.cyan,
    onAccent: Color(0xFF041018),
    userBubble: Color(0xFF102A3A),
    dark: true,
  );
  static const light = Palette(
    bg: Color(0xFFF3F6FD),
    surface: Colors.white,
    card: Colors.white,
    line: Color(0xFFDDE3F2),
    text: Color(0xFF0F172A),
    muted: Color(0xFF5B6785),
    accent: Color(0xFF0891B2),
    onAccent: Colors.white,
    userBubble: Color(0xFFD9F3FA),
    dark: false,
  );

  static Palette byId(String id) => switch (id) {
    'amoled' => amoled,
    'light' => light,
    _ => neon,
  };

  @override
  Palette copyWith() => this;
  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) => t < .5 ? this : (other as Palette? ?? this);
}

extension Pal on BuildContext {
  Palette get pal => Theme.of(this).extension<Palette>() ?? Palette.neon;
}

ThemeData buildTheme(String id) {
  final p = Palette.byId(id);
  final scheme = ColorScheme.fromSeed(
    seedColor: p.accent,
    brightness: p.dark ? Brightness.dark : Brightness.light,
  ).copyWith(primary: p.accent, onPrimary: p.onAccent, surface: p.surface, onSurface: p.text, secondary: Neon.purple);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Vazirmatn', scaffoldBackgroundColor: p.bg);
  return base.copyWith(
    extensions: [p],
    appBarTheme: AppBarTheme(backgroundColor: p.bg, foregroundColor: p.text, elevation: 0, scrolledUnderElevation: 0, centerTitle: false),
    drawerTheme: DrawerThemeData(backgroundColor: p.surface),
    cardTheme: CardThemeData(
      color: p.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.line),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.card,
      hintStyle: TextStyle(color: p.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: p.accent, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    listTileTheme: ListTileThemeData(iconColor: p.muted, textColor: p.text),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: const StadiumBorder(),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.dark ? const Color(0xFF1B2444) : const Color(0xFF1F2937),
      contentTextStyle: const TextStyle(color: Colors.white, fontFamily: 'Vazirmatn'),
      actionTextColor: Neon.cyan,
    ),
    textTheme: base.textTheme.apply(bodyColor: p.text, displayColor: p.text, fontFamily: 'Vazirmatn'),
  );
}
