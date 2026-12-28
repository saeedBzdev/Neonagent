/// Design tokens: one spacing scale, one radius scale, one type scale and
/// the shared icon tile, used by every screen so FA (RTL) and EN (LTR), light
/// and dark all line up the same way.
library;

import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 4-pt spacing scale (every gap in the app is one of these).
abstract final class Space {
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32, xxxl = 48;

  /// Horizontal page gutter.
  static const double gutter = 16;
}

/// Corner radii: small controls, cards, sheets / large surfaces, pills.
abstract final class Radii {
  static const double sm = 12, md = 16, lg = 20, xl = 28, pill = 999;
  static final BorderRadius card = BorderRadius.circular(lg);
  static final BorderRadius control = BorderRadius.circular(md);
}

/// Type sizes (Vazirmatn for both languages; its Latin is Roboto-based).
/// The full roles, with leading, weight and tracking, are [TypeRole].
abstract final class TypeScale {
  static const double caption = 12.5, label = 14, body = 16, title = 17, headline = 24, largeTitle = 28;
  static const double bodyHeight = 1.6;
}

/// Material thickness of translucent chrome (Apple-style materials, on the
/// Material 3 skeleton): a backdrop blur under [Palette.chrome].
abstract final class Materials {
  /// Blur radius of the top bar and the floating composer.
  static const double blur = 24;
}

/// A translucent "glass" layer: content behind it is blurred and tinted with
/// [Palette.chrome]. With high contrast on (the closest Android signal to
/// "reduce transparency") it turns solid. On the black theme a hairline keeps
/// its edge visible on the black canvas.
class Glass extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;

  /// Draw the hairline edge (top edge only when [edgeTopOnly]).
  final bool edge;
  final bool edgeTopOnly;

  /// Fill override (defaults to [Palette.chrome]).
  final Color? color;
  const Glass({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.edge = true,
    this.edgeTopOnly = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final solid = MediaQuery.maybeHighContrastOf(context) ?? false;
    final fill = solid ? (pal.dark ? pal.surface : pal.bg) : (color ?? pal.chrome);
    final side = BorderSide(color: pal.dark ? pal.line : pal.line.withValues(alpha: .7), width: .5);
    final border = !edge && !solid
        ? null
        : (edgeTopOnly ? Border(top: side) : Border.fromBorderSide(solid ? BorderSide(color: pal.line) : side));
    final box = DecoratedBox(
      decoration: BoxDecoration(color: fill, borderRadius: borderRadius, border: border),
      child: child,
    );
    if (solid) return box;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: Materials.blur, sigmaY: Materials.blur),
        child: box,
      ),
    );
  }
}

/// Scroll-edge effect: instead of a hard divider where content meets
/// floating chrome, the content fades out over [extent] at that edge.
class ScrollEdgeFade extends StatelessWidget {
  final Widget child;
  final double top, bottom;
  final double extent;
  const ScrollEdgeFade({super.key, required this.child, this.top = 0, this.bottom = 0, this.extent = 16});

  @override
  Widget build(BuildContext context) {
    if (top <= 0 && bottom <= 0) return child;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) {
        final h = r.height <= 0 ? 1.0 : r.height;
        final t0 = (top / h).clamp(0.0, .5);
        final t1 = ((top + extent) / h).clamp(0.0, .5);
        final b1 = (1 - (bottom + extent) / h).clamp(.5, 1.0);
        final b0 = (1 - bottom / h).clamp(.5, 1.0);
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            if (top > 0) ...[const Color(0x00000000), const Color(0x00000000)],
            const Color(0xFF000000),
            const Color(0xFF000000),
            if (bottom > 0) ...[const Color(0x00000000), const Color(0x00000000)],
          ],
          stops: [
            if (top > 0) ...[0, t0],
            top > 0 ? t1 : 0,
            bottom > 0 ? b1 : 1,
            if (bottom > 0) ...[b0, 1],
          ],
        ).createShader(r);
      },
      child: child,
    );
  }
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

/// Neon Agent's mark: a ring with a four-point spark, in the accent colour
/// only (1.0: no gradient, no glow). [t] (0..1) draws the ring in; [glow] is
/// accepted for older call sites and ignored.
class NeonMark extends StatelessWidget {
  final double size;
  final double t;
  final double glow;
  const NeonMark({super.key, this.size = 72, this.t = 1, this.glow = 0});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: NeonMarkPainter(accent: pal.accent, dark: pal.dark, t: t)),
    );
  }
}

class NeonMarkPainter extends CustomPainter {
  final Color accent;
  final bool dark;
  final double t;
  NeonMarkPainter({required this.accent, required this.dark, this.t = 1});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * .36;
    final stroke = size.shortestSide * .075;
    final rect = Rect.fromCircle(center: c, radius: r);
    final sweep = 2 * math.pi * t.clamp(0, 1);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
    // Four-point spark in the middle, growing in with the ring (no overshoot).
    final s = r * .55 * Curves.easeOutCubic.transform(((t - .35) / .65).clamp(0, 1).toDouble());
    if (s <= 0) return;
    final w = s * .28;
    final spark = Path()
      ..moveTo(c.dx, c.dy - s)
      ..quadraticBezierTo(c.dx + w * .35, c.dy - w * .35, c.dx + s, c.dy)
      ..quadraticBezierTo(c.dx + w * .35, c.dy + w * .35, c.dx, c.dy + s)
      ..quadraticBezierTo(c.dx - w * .35, c.dy + w * .35, c.dx - s, c.dy)
      ..quadraticBezierTo(c.dx - w * .35, c.dy - w * .35, c.dx, c.dy - s)
      ..close();
    canvas.drawPath(spark, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(NeonMarkPainter o) => o.t != t || o.accent != accent || o.dark != dark;
}
