/// Animated launch: continues the Android splash (same background and the
/// same orb at the same size and place, so there is no jump), lets the app
/// initialise underneath, then fades into the main screen.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'tokens.dart';

/// Logical size of the orb; matches the Android splash (`splash_orb`: 152 dp
/// orb centred in the 240 dp splash icon box, see tool/icons/make_orb_icons.py).
const kLaunchOrbSize = 152.0;

/// The orb picture bundled for the intro.
const kOrbAsset = 'assets/brand/orb.webp';

/// Display font of the wordmark (Orbitron, OFL - assets/fonts/Orbitron-OFL.txt).
const kBrandFont = 'Orbitron';

/// Flutter part of the launch (the Android splash before it takes ~0.4 s).
const kLaunchIntroDuration = Duration(milliseconds: 3000);

/// Decodes the orb before the first frame so the intro starts with exactly
/// the picture the Android splash shows (see `main`).
Future<ui.Image?> loadOrbImage([AssetBundle? bundle]) async {
  try {
    final data = await (bundle ?? rootBundle).load(kOrbAsset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  } catch (e) {
    debugPrint('orb image: $e');
    return null; // the intro falls back to a drawn orb
  }
}

/// With reduced motion: no movement, just a short hold and fade.
const kLaunchReducedHold = Duration(milliseconds: 450);

/// Shows [LaunchIntro] over the app while [init] runs, then removes it.
/// The app is built (under the intro) as soon as [init] completes.
class LaunchGate<T> extends StatefulWidget {
  final Future<T> Function() init;
  final Widget Function(BuildContext context, T value) builder;

  /// `system` | `light` | `dark` once known (the saved theme setting).
  final String Function(T value)? themeOf;
  final Duration introDuration;

  /// The decoded orb ([loadOrbImage]); null draws a stand-in.
  final ui.Image? orb;
  const LaunchGate({
    super.key,
    required this.init,
    required this.builder,
    this.themeOf,
    this.introDuration = kLaunchIntroDuration,
    this.orb,
  });

  @override
  State<LaunchGate<T>> createState() => _LaunchGateState<T>();
}

class _LaunchGateState<T> extends State<LaunchGate<T>> with TickerProviderStateMixin {
  T? _value;
  bool _ready = false;
  Object? _error;
  bool _introDone = false;
  bool _gone = false;
  late final AnimationController _intro = AnimationController(vsync: this, duration: widget.introDuration);
  /// Swirl / breathing / glow loop: one full core turn per 12 s, four breaths.
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 12));
  late final AnimationController _exit = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  bool? _reduced;

  @override
  void initState() {
    super.initState();
    _exit.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        _pulse.stop();
        setState(() => _gone = true);
      }
    });
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final v = await widget.init();
      if (!mounted) return;
      setState(() {
        _value = v;
        _ready = true;
      });
      _maybeExit();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduced != null) return;
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_reduced!) {
      _intro.duration = kLaunchReducedHold;
      _exit.duration = const Duration(milliseconds: 220);
    }
    if (!_reduced!) unawaited(_pulse.repeat());
    _intro.forward().whenComplete(() {
      if (!mounted) return;
      _introDone = true;
      _maybeExit();
    });
  }

  void _maybeExit() {
    if (_ready && _introDone && _exit.isDismissed) {
      unawaited(_exit.forward());
    }
  }

  /// Tap to skip, once the app is ready.
  void _skip() {
    if (!_ready || !_exit.isDismissed) return;
    _intro.stop();
    _introDone = true;
    _maybeExit();
  }

  @override
  void dispose() {
    _intro.dispose();
    _pulse.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _value;
    final setting = v != null && widget.themeOf != null ? widget.themeOf!(v) : 'system';
    final platform = MediaQuery.maybePlatformBrightnessOf(context) ?? Brightness.light;
    final b = setting == 'dark' ? Brightness.dark : (setting == 'light' ? Brightness.light : platform);
    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: [
        if (_ready && v != null) widget.builder(context, v),
        if (!_gone)
          Theme(
            data: buildTheme(b),
            // Above MaterialApp: no inherited direction yet (the intro is language-neutral).
            child: FadeTransition(
              opacity: ReverseAnimation(CurvedAnimation(parent: _exit, curve: Curves.easeInCubic)),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _skip,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: LaunchIntro(
                    intro: _intro,
                    pulse: _pulse,
                    exit: _exit,
                    reduced: _reduced ?? false,
                    orb: widget.orb,
                    error: _error == null ? null : '$_error',
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The intro picture. Frame 0 is the Android splash (orb only, same size and
/// place). Then the orb lifts a little, its inner swirl turns, it breathes
/// (0.96 ↔ 1.0) with a soft pulsing neon glow, and "Neon Agent" appears letter
/// by letter under it with a shimmer sweeping across.
class LaunchIntro extends StatelessWidget {
  final Animation<double> intro, pulse, exit;
  final bool reduced;
  final String? error;
  final ui.Image? orb;
  const LaunchIntro({
    super.key,
    required this.intro,
    required this.pulse,
    required this.exit,
    this.reduced = false,
    this.error,
    this.orb,
  });

  static double _seg(double t, double a, double b, [Curve c = Curves.easeOutCubic]) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ColoredBox(
      color: pal.bg,
      child: AnimatedBuilder(
        animation: Listenable.merge([intro, pulse, exit]),
        builder: (context, _) {
          final t = reduced ? 1.0 : intro.value;
          final p = reduced ? 0.0 : pulse.value;
          // 0 at frame 0 (= the Android splash), then four slow waves per loop.
          final wave = .5 - .5 * math.cos(2 * math.pi * 4 * p);
          final glowIn = reduced ? .5 : _seg(t, .05, .4);
          final glow = glowIn * (.55 + .45 * wave);
          final lift = reduced ? 1.0 : _seg(t, .12, .45);
          final breathe = 1 - .04 * wave;
          final grow = reduced ? 1.0 : 1 + .05 * Curves.easeInCubic.transform(exit.value);
          final dots = reduced ? 0.0 : _seg(t, .9, 1);
          return Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(
                offset: Offset(0, -34 * lift),
                child: Transform.scale(
                  scale: breathe * grow,
                  child: OrbView(image: orb, size: kLaunchOrbSize, swirl: 2 * math.pi * p, glow: glow, dark: pal.dark),
                ),
              ),
              Transform.translate(
                offset: Offset(0, kLaunchOrbSize / 2 + 34 * (1 - lift) + 8),
                child: NeonWordmark(text: 'Neon Agent', t: reduced ? 1 : t, shimmer: reduced ? -1 : _shimmerAt(t, p), dark: pal.dark),
              ),
              if (error != null)
                Positioned(
                  left: Space.xl,
                  right: Space.xl,
                  bottom: Space.xxl * 2,
                  child: Text(
                    error!,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: pal.error, fontSize: TypeScale.label, fontFamily: 'Vazirmatn'),
                  ),
                )
              else if (dots > 0)
                Positioned(
                  bottom: Space.xxl * 2.5,
                  child: Opacity(opacity: dots, child: _Dots(t: (p * 8) % 1, color: pal.accent)),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Shimmer band position (0..1 across the word, <0 = off): one sweep once
  /// the letters are in, then one every 3 s while the app is still loading.
  static double _shimmerAt(double t, double p) {
    if (t < .55) return -1;
    if (t < 1) return _seg(t, .55, .95, Curves.easeInOut) * 1.6 - .3;
    final c = (p * 4) % 1; // 3 s cycle
    return c < .45 ? (c / .45) * 1.6 - .3 : -1;
  }
}

/// The glass orb: static shell, an inner swirl that turns ([swirl] radians)
/// and a neon glow behind it ([glow] 0..1). Without an [image] (tests) a
/// gradient disc stands in.
class OrbView extends StatelessWidget {
  final ui.Image? image;
  final double size, swirl, glow;
  final bool dark;
  const OrbView({super.key, required this.image, required this.size, this.swirl = 0, this.glow = 0, this.dark = true});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _OrbPainter(image, swirl, glow, dark)),
  );
}

class _OrbPainter extends CustomPainter {
  final ui.Image? image;
  final double swirl, glow;
  final bool dark;
  _OrbPainter(this.image, this.swirl, this.glow, this.dark);

  static const cyan = Color(0xFF22D3EE), magenta = Color(0xFFEC4899), violet = Color(0xFF8B5CF6);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    if (glow > 0) {
      final a = (dark ? .7 : .32) * glow;
      // Two offset blooms (cyan / magenta) read as a neon halo.
      for (final (col, off) in [(cyan, const Offset(-.08, -.06)), (magenta, const Offset(.08, .07)), (violet, Offset.zero)]) {
        canvas.drawCircle(
          c + off * r,
          r * (1.0 + .12 * glow),
          Paint()
            ..color = col.withValues(alpha: a * (col == violet ? .6 : 1))
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .38),
        );
      }
    }
    final img = image;
    final rect = Rect.fromCircle(center: c, radius: r);
    if (img == null) {
      canvas.drawCircle(
        c,
        r,
        Paint()..shader = SweepGradient(colors: const [cyan, violet, magenta, cyan], transform: GradientRotation(swirl)).createShader(rect),
      );
      return;
    }
    final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..isAntiAlias = true;
    canvas.drawImageRect(img, src, rect, paint); // shell + highlights stay put
    if (swirl == 0) return;
    // The core (inside ~0.7 r) turns; a soft radial mask blends it into the shell.
    canvas.saveLayer(rect, Paint());
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(swirl);
    canvas.translate(-c.dx, -c.dy);
    canvas.drawImageRect(img, src, rect, paint);
    canvas.restore();
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = RadialGradient(
          colors: const [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
          stops: const [0, .5, .72],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OrbPainter o) => o.image != image || o.swirl != swirl || o.glow != glow || o.dark != dark;
}

/// "Neon Agent" in the bundled display font: letters fade in one by one
/// ([t] 0..1 of the intro), a gradient fills them and a bright band
/// ([shimmer] 0..1 across, <0 = none) sweeps over. Dark: glowing neon
/// gradient; light: deeper gradient that reads on white.
class NeonWordmark extends StatelessWidget {
  final String text;
  final double t, shimmer;
  final bool dark;
  const NeonWordmark({super.key, required this.text, this.t = 1, this.shimmer = -1, required this.dark});

  static const darkColors = [Color(0xFF22D3EE), Color(0xFFA78BFA), Color(0xFFF472B6)];
  static const lightColors = [Color(0xFF0E7490), Color(0xFF6D28D9), Color(0xFFBE185D)];

  /// Opacity of letter [i] of [n] at intro time [t] (staggered reveal).
  static double letterAt(int i, int n, double t) {
    final a = .3 + .3 * i / math.max(1, n - 1);
    return Curves.easeOut.transform(((t - a) / .12).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final chars = text.characters.toList();
    final base = TextStyle(
      fontFamily: kBrandFont,
      fontVariations: const [FontVariation('wght', 640)],
      fontSize: 28,
      letterSpacing: 3.2,
      height: 1.2,
      color: Colors.white,
    );
    // Glow under each letter, faded with it (the mask tints it with the gradient).
    List<Shadow> glowOf(double a) => dark
        ? [Shadow(color: Colors.white.withValues(alpha: .8 * a), blurRadius: 14), Shadow(color: Colors.white.withValues(alpha: .6 * a), blurRadius: 4)]
        : [Shadow(color: Colors.white.withValues(alpha: .2 * a), blurRadius: 6)];
    final cols = dark ? darkColors : lightColors;
    final band = dark ? const Color(0xFFFFFFFF) : const Color(0xFF22D3EE);
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) {
        final s = shimmer;
        if (s < -.25 || s > 1.25) return LinearGradient(colors: cols).createShader(r);
        // Base gradient with a narrow bright band at [s].
        return LinearGradient(
          colors: [cols[0], cols[1], band, cols[1], cols[2]],
          stops: [0, (s - .12).clamp(0.0, 1.0), s.clamp(0.0, 1.0), (s + .12).clamp(0.0, 1.0), 1],
        ).createShader(r);
      },
      child: Text.rich(
        TextSpan(
          children: [
            for (var i = 0; i < chars.length; i++)
              TextSpan(
                text: chars[i],
                style: base.copyWith(
                  color: Colors.white.withValues(alpha: letterAt(i, chars.length, t)),
                  shadows: glowOf(letterAt(i, chars.length, t)),
                ),
              ),
          ],
        ),
        textDirection: TextDirection.ltr,
        semanticsLabel: text,
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  final double t;
  final Color color;
  const _Dots({required this.t, required this.color});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 3; i++)
        Container(
          width: 6,
          height: 6,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .35 + .65 * (1 - ((t * 3 - i).abs() % 3).clamp(0.0, 1.0))),
            shape: BoxShape.circle,
          ),
        ),
    ],
  );
}
