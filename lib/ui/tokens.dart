/// Design tokens: one spacing scale, one radius scale, one type scale and
/// the shared icon tile, used by every screen so FA (RTL) and EN (LTR), light
/// and dark all line up the same way.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 4-pt spacing scale.
abstract final class Space {
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32;

  /// Horizontal page gutter.
  static const double gutter = 16;
}

/// Corner radii: small controls, cards, sheets / large surfaces, pills.
abstract final class Radii {
  static const double sm = 12, md = 16, lg = 20, xl = 28, pill = 999;
  static final BorderRadius card = BorderRadius.circular(lg);
  static final BorderRadius control = BorderRadius.circular(md);
}

/// Type scale (Vazirmatn for both languages; its Latin is Roboto-based).
abstract final class TypeScale {
  static const double caption = 12.5, label = 13.5, body = 15.5, title = 16.5, headline = 24;
  static const double bodyHeight = 1.65;
}

/// The one icon style used for row leaders, chips and card headers: a soft
/// tinted rounded square with the icon in the accent colour.
class IconTile extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color? color;
  final Color? background;
  const IconTile(this.icon, {super.key, this.size = 36, this.color, this.background});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background ?? pal.accentSoft, borderRadius: BorderRadius.circular(size * .32)),
      child: Icon(icon, size: size * .55, color: color ?? pal.accent),
    );
  }
}

/// Neon Agent's mark: a glowing neon ring with a four-point spark. [t] (0..1)
/// draws the ring in (used by the launch animation); [glow] scales the halo.
class NeonMark extends StatelessWidget {
  final double size;
  final double t;
  final double glow;
  const NeonMark({super.key, this.size = 72, this.t = 1, this.glow = 1});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: NeonMarkPainter(accent: pal.accent, dark: pal.dark, t: t, glow: glow)),
    );
  }
}

class NeonMarkPainter extends CustomPainter {
  final Color accent;
  final bool dark;
  final double t, glow;
  NeonMarkPainter({required this.accent, required this.dark, this.t = 1, this.glow = 1});

  static const cyan = Color(0xFF22D3EE), violet = Color(0xFF8B5CF6), teal = Color(0xFF0B6E80);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * .36;
    final stroke = size.shortestSide * .085;
    final rect = Rect.fromCircle(center: c, radius: r);
    final sweep = 2 * math.pi * t.clamp(0, 1);
    final shader = SweepGradient(
      colors: dark ? const [cyan, violet, cyan] : const [teal, violet, teal],
      transform: const GradientRotation(-math.pi / 2),
    ).createShader(rect);
    if (glow > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..shader = shader
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 2.2
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: .35 * glow.clamp(0, 1))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, stroke * 1.4),
      );
    }
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..shader = shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
    // Four-point spark in the middle, growing in with the ring.
    final s = r * .55 * Curves.easeOutBack.transform(((t - .35) / .65).clamp(0, 1).toDouble());
    if (s <= 0) return;
    final w = s * .28;
    final spark = Path()
      ..moveTo(c.dx, c.dy - s)
      ..quadraticBezierTo(c.dx + w * .35, c.dy - w * .35, c.dx + s, c.dy)
      ..quadraticBezierTo(c.dx + w * .35, c.dy + w * .35, c.dx, c.dy + s)
      ..quadraticBezierTo(c.dx - w * .35, c.dy + w * .35, c.dx - s, c.dy)
      ..quadraticBezierTo(c.dx - w * .35, c.dy - w * .35, c.dx, c.dy - s)
      ..close();
    canvas.drawPath(spark, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(NeonMarkPainter o) => o.t != t || o.glow != glow || o.accent != accent || o.dark != dark;
}
