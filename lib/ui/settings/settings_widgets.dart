/// Building blocks shared by the settings pages.
library;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';

/// The label above a group of settings: the body face a step smaller,
/// sentence case, muted and untracked (the accent is kept for actions).
class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(Space.xxl, Space.xl, Space.xl, Space.sm),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(color: context.pal.muted, fontWeight: FontWeight.w500, fontSize: TypeScale.label, height: 1.4),
      ),
    ),
  );
}

/// Grouped inset list: related rows share one soft rounded surface,
/// separated by hairlines that start after the leading icon. On the black
/// theme the group gets a hairline edge so it reads on the #000 canvas.
class SettingsGroup extends StatelessWidget {
  final List<Widget> children;
  const SettingsGroup({super.key, required this.children});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final radius = BorderRadius.circular(Radii.lg + 2);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
      child: Material(
        color: pal.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: pal.black ? BorderSide(color: pal.line) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 1, indent: 68, endIndent: Space.lg, color: pal.dark ? pal.line : pal.bg),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// One standalone card with exactly the same surface, radius and edge as a
/// [SettingsGroup] group — for the pages where rows are ordered/reorderable
/// or a guide box stands alone, so every settings-style page stays one
/// consistent white (dark-aware) style with no mixed card shapes.
class SettingsCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? margin;
  const SettingsCard({super.key, required this.child, this.margin});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: Material(
        color: pal.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg + 2),
          side: pal.black ? BorderSide(color: pal.line) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// A settings screen with an Android (Material 3) large top app bar: the
/// title starts large under the bar and collapses into it on scroll. The
/// system back button and predictive back work as on any Android screen.
class LargeTitlePage extends StatelessWidget {
  final String title;
  final List<Widget> actions;

  /// The content, as slivers (wrap boxes in [SliverToBoxAdapter]).
  final List<Widget> slivers;
  final Key? scrollKey;
  const LargeTitlePage({super.key, required this.title, required this.slivers, this.actions = const [], this.scrollKey});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      body: CustomScrollView(
        key: scrollKey,
        slivers: [
          SliverAppBar.large(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [...actions, const SizedBox(width: Space.xs)],
            backgroundColor: pal.bg,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
          ),
          ...slivers,
          SliverToBoxAdapter(child: SizedBox(height: Space.xxl + MediaQuery.paddingOf(context).bottom)),
        ],
      ),
    );
  }
}

/// A labelled segmented choice inside a [SettingsGroup].
class SettingsChoice<T> extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool dense;

  /// A short line under the choice (what the picked option means).
  final String? note;
  const SettingsChoice({
    super.key,
    required this.icon,
    required this.title,
    required this.options,
    required this.value,
    required this.onChanged,
    this.dense = false,
    this.note,
  });
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(icon),
              const SizedBox(width: Space.lg),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: pal.text, height: 1.4),
                ),
              ),
            ],
          ),
          SizedBox(height: dense ? 10 : 12),
          PillSwitch<T>(options: options, value: value, onChanged: onChanged, dense: dense),
          AnimatedSize(
            duration: Motion.of(context).base,
            curve: Motion.of(context).settle,
            alignment: AlignmentDirectional.topStart,
            child: note == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsetsDirectional.only(top: Space.sm, start: Space.xs, end: Space.xs),
                    child: Text(
                      note!,
                      key: const ValueKey('settings-choice-note'),
                      style: TextStyle(color: pal.muted, fontSize: TypeScale.caption, height: 1.5),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
