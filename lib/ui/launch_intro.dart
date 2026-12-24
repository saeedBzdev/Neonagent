/// Animated launch: continues the Android splash (same background and the
/// same neon mark at the same size and place, so there is no jump), lets the
/// app initialise underneath, then fades into the main screen.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'tokens.dart';

/// Logical size of the mark; matches the Android splash drawables
/// (`splash_icon.xml`: ring radius 34.56 dp ≈ 0.36 × 96).
const kLaunchMarkSize = 96.0;

/// Flutter part of the launch (the Android splash before it takes ~0.4 s).
const kLaunchIntroDuration = Duration(milliseconds: 2600);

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
  const LaunchGate({super.key, required this.init, required this.builder, this.themeOf, this.introDuration = kLaunchIntroDuration});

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
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  late final AnimationController _exit = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  bool? _reduced;

  @override
  void initState() {
    super.initState();
    _exit.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _gone = true);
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
    _intro.forward().whenComplete(() {
      if (!mounted) return;
      _introDone = true;
      if (!_ready && !_reduced!) unawaited(_pulse.repeat(reverse: true));
      _maybeExit();
    });
  }

  void _maybeExit() {
    if (_ready && _introDone && _exit.isDismissed) {
      _pulse.stop();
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

/// The intro picture: the mark (already fully drawn, exactly like the Android
/// splash) blooms, lifts a little and the wordmark fades in under it.
class LaunchIntro extends StatelessWidget {
  final Animation<double> intro, pulse, exit;
  final bool reduced;
  final String? error;
  const LaunchIntro({super.key, required this.intro, required this.pulse, required this.exit, this.reduced = false, this.error});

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
          final glow = reduced ? .6 : _seg(t, 0, .35) * (.75 + .25 * pulse.value);
          final lift = reduced ? 1.0 : _seg(t, .2, .55);
          final word = reduced ? 1.0 : _seg(t, .3, .62);
          final dots = reduced ? 0.0 : _seg(t, .55, .8);
          final grow = reduced ? 1.0 : 1 + .06 * Curves.easeInCubic.transform(exit.value);
          return Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(
                offset: Offset(0, -28 * lift),
                child: Transform.scale(
                  scale: grow,
                  child: NeonMark(size: kLaunchMarkSize, glow: glow),
                ),
              ),
              Transform.translate(
                offset: Offset(0, 58 + 10 * (1 - word)),
                child: Opacity(
                  opacity: word,
                  child: Text(
                    'Neon Agent',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(fontFamily: 'Vazirmatn', fontSize: 22, fontWeight: FontWeight.w500, letterSpacing: .4, color: pal.text),
                  ),
                ),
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
                  child: Opacity(opacity: dots, child: _Dots(t: pulse.value, color: pal.accent)),
                ),
            ],
          );
        },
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
