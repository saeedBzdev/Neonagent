/// Building blocks shared by the settings pages.
library;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../theme.dart';

/// Small muted label above a group of settings.
class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(32, 28, 24, 10),
    child: Text(
      text,
      style: TextStyle(color: context.pal.muted, fontWeight: FontWeight.w500, fontSize: 13.5),
    ),
  );
}

/// Grouped list: related rows share one soft rounded surface (no border),
/// separated by hairlines that start after the leading icon.
class SettingsGroup extends StatelessWidget {
  final List<Widget> children;
  const SettingsGroup({super.key, required this.children});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: pal.surface,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 1, indent: 56, endIndent: 16, color: pal.dark ? pal.line : pal.bg.withValues(alpha: .9)),
              children[i],
            ],
          ],
        ),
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
  const SettingsChoice({
    super.key,
    required this.icon,
    required this.title,
    required this.options,
    required this.value,
    required this.onChanged,
    this.dense = false,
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
              Icon(icon, color: pal.muted, size: 24),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: pal.text),
                ),
              ),
            ],
          ),
          SizedBox(height: dense ? 10 : 12),
          PillSwitch<T>(options: options, value: value, onChanged: onChanged, dense: dense),
        ],
      ),
    );
  }
}
