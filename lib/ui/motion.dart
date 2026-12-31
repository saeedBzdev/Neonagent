import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// The step response of a damped spring, scaled so it settles at t = 1.
/// [damping] is Apple's damping ratio: 1.0 is critically damped (no
/// overshoot, the default for UI), below 1 overshoots (only for motion a
/// gesture threw). Implicit animations that use it start from the value on
/// screen, so they stay interruptible.
class SpringCurve extends Curve {
  final double damping;
  const SpringCurve([this.damping = 1.0]) : assert(damping > 0 && damping <= 1);

  /// Critically damped: the house curve.
  static const critical = SpringCurve();

  /// A little bounce (0.8), for a drag release or a flick.
  static const momentum = SpringCurve(.8);

  // ω·T so the envelope has decayed to ~0.1% at t = 1.
  double get _k => damping >= 1 ? 9.23 : 6.9 / damping;

  @override
  double transformInternal(double t) {
    final w = _k;
    if (damping >= 1) return 1 - (1 + w * t) * math.exp(-w * t);
    final z = damping;
    final wd = w * math.sqrt(1 - z * z);
    return 1 - math.exp(-z * w * t) * (math.cos(wd * t) + (z * w / wd) * math.sin(wd * t));
  }
}

/// Motion tokens. Every animated widget asks [Motion.of] so the system
/// "remove animations" setting (reduced motion) turns travel and overshoot
/// off and keeps only instant state swaps.
class Motion {
  final bool reduced;
  const Motion._(this.reduced);

  static Motion of(BuildContext context) => Motion._(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  Duration get fast => reduced ? Duration.zero : const Duration(milliseconds: 150);
  Duration get base => reduced ? Duration.zero : const Duration(milliseconds: 240);
  Duration get slow => reduced ? Duration.zero : const Duration(milliseconds: 340);

  /// Critically damped spring (no overshoot); plain when reduced.
  Curve get spring => reduced ? Curves.linear : SpringCurve.critical;
  Curve get settle => reduced ? Curves.linear : SpringCurve.critical;

  /// Vertical travel used by entrances (0 when reduced).
  double get rise => reduced ? 0 : 10;
}

/// Haptics, all light. Centralised so they stay consistent.
class Haptics {
  static void tap() => HapticFeedback.selectionClick();
  static void send() => HapticFeedback.lightImpact();
  static void stop() => HapticFeedback.mediumImpact();
  static void threshold() => HapticFeedback.mediumImpact();
  static void warn() => HapticFeedback.heavyImpact();

  /// A meaningful commit (approve a step, confirm a choice).
  static void confirm() => HapticFeedback.mediumImpact();
}

/// A full-screen push that slides the page in from the trailing edge on a
/// critically damped spring (direction-aware, so it reads as a push in RTL
/// too). Reduced motion: a plain cross-fade, no travel. Interruptible by
/// back-swipe like any page route.
class SpringPageRoute<T> extends PageRouteBuilder<T> {
  SpringPageRoute({required WidgetBuilder builder})
      : super(
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 260),
          pageBuilder: (context, anim, secondary) => builder(context),
          transitionsBuilder: (context, anim, secondary, child) {
            final m = Motion.of(context);
            final curved = CurveTween(curve: Interval(0, 1, curve: m.spring)).animate(anim);
            if (m.reduced) {
              return FadeTransition(opacity: curved, child: child);
            }
            final slide = Tween(begin: const Offset(1, 0), end: Offset.zero).animate(curved);
            // TextDirection-aware: pushes from the trailing edge either way.
            return FadeTransition(
              opacity: CurveTween(curve: Interval(0, .5)).animate(anim),
              child: SlideTransition(
                position: slide,
                textDirection: Directionality.of(context),
                child: child,
              ),
            );
          },
        );

  /// One call for the common case.
  static Future<T?> push<T>(BuildContext context, WidgetBuilder builder) =>
      Navigator.of(context).push<T>(SpringPageRoute<T>(builder: builder));
}

/// The PageTransitionsTheme builder behind [SpringPageRoute]: one consistent
/// spring push for every MaterialPageRoute in the app. Reduced motion: a
/// plain cross-fade, no travel.
class SpringPageTransition extends PageTransitionsBuilder {
  const SpringPageTransition();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    final m = Motion.of(context);
    final curved = CurveTween(curve: m.spring).animate(animation);
    if (m.reduced) return FadeTransition(opacity: curved, child: child);
    // TextDirection-aware: pushes from the trailing edge either way. The fade
    // completes in the first half so the incoming page never reads as ghosted.
    return FadeTransition(
      opacity: CurveTween(curve: const Interval(0, .5)).animate(animation),
      child: SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(curved),
        textDirection: Directionality.of(context),
        child: child,
      ),
    );
  }
}

/// A modal bottom sheet whose entrance is one orchestrated moment: the scrim
/// fades on the spring while the sheet rises the last stretch of the built-in
/// detent slide (kept small so it never double-animates with drag-to-dismiss).
/// Reduced motion: fade only.
Future<T?> showSpringSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = true,
  bool showDragHandle = false,
  Color? backgroundColor,
}) {
  // Newer Flutter removed showModalBottomSheet's transitionBuilder, so the
  // spring entrance is done by wrapping the content in EnterFade: a one-shot
  // fade + rise that never fights the built-in drag-to-dismiss motion.
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    backgroundColor: backgroundColor,
    builder: (ctx) => EnterFade(child: builder(ctx)),
  );
}

/// Fades in and rises into place once, when first built (new messages).
class EnterFade extends StatefulWidget {
  final Widget child;
  const EnterFade({super.key, required this.child});
  @override
  State<EnterFade> createState() => _EnterFadeState();
}

class _EnterFadeState extends State<EnterFade> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c == null) {
      final m = Motion.of(context);
      _c = AnimationController(vsync: this, duration: m.base, value: m.reduced ? 1 : 0)..forward();
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = Motion.of(context);
    final a = CurvedAnimation(parent: _c!, curve: m.settle);
    return AnimatedBuilder(
      animation: a,
      builder: (_, child) => Opacity(
        opacity: a.value.clamp(0, 1),
        child: Transform.translate(offset: Offset(0, (1 - a.value) * m.rise), child: child),
      ),
      child: widget.child,
    );
  }
}

/// A segmented control: a soft track with a raised segment that slides
/// between options (direction-aware, so it moves the right way in RTL).
class PillSwitch<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool dense;
  const PillSwitch({super.key, required this.options, required this.value, required this.onChanged, this.dense = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final m = Motion.of(context);
    final idx = options.indexWhere((o) => o.$1 == value).clamp(0, options.length - 1);
    final h = dense ? 40.0 : 48.0;
    return Semantics(
      container: true,
      child: Container(
        height: h,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: pal.text.withValues(alpha: pal.dark ? .08 : .055),
          borderRadius: BorderRadius.circular(h / 2),
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth / options.length;
            return Stack(
              children: [
                AnimatedPositionedDirectional(
                  duration: m.base,
                  curve: m.spring,
                  start: idx * w,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: Container(
                    decoration: BoxDecoration(
                      // Elevation by lightness: a lighter step on dark / black,
                      // the canvas with one hairline-weight shadow on light.
                      color: pal.dark ? pal.text.withValues(alpha: pal.black ? .18 : .16) : pal.bg,
                      borderRadius: BorderRadius.circular(h / 2),
                      boxShadow: [
                        if (!pal.dark) BoxShadow(color: pal.text.withValues(alpha: .08), blurRadius: 2, offset: const Offset(0, 1)),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final o in options)
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: o.$1 == value,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(h / 2),
                            onTap: () {
                              if (o.$1 == value) return;
                              Haptics.tap();
                              onChanged(o.$1);
                            },
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: m.fast,
                                style: TextStyle(
                                  fontFamily: 'Vazirmatn',
                                  fontSize: dense ? 13 : 14,
                                  fontWeight: FontWeight.w500,
                                  color: o.$1 == value ? pal.text : pal.muted,
                                ),
                                child: Text(o.$2, maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A compact floating confirmation toast that sits above the composer.
void showToast(BuildContext context, IconData icon, String text) {
  final pal = context.pal;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: pal.inverse,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        duration: const Duration(milliseconds: 1400),
        content: Row(
          children: [
            Icon(icon, size: 18, color: pal.onInverse),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: pal.onInverse, fontFamily: 'Vazirmatn'),
              ),
            ),
          ],
        ),
      ),
    );
}
