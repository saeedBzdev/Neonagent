/// Empty-chat greeting and suggestion chips.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../settings/providers_page.dart';
import '../theme.dart';
import 'model_picker.dart';
import 'persona_picker.dart';
import '../tokens.dart';

// --------------------------------------------------------------------------- welcome

/// Empty chat: a quiet centred greeting and a few suggestion chips (or, before
/// any provider exists, one clear way to add one).
class ChatWelcome extends StatelessWidget {
  final AppState state;
  final void Function(String) onPick;
  const ChatWelcome({super.key, required this.state, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final noProvider = state.providers.where((p) => p.enabled).isEmpty;
    final ideas = [
      (Icons.newspaper_outlined, l.idea1),
      (Icons.edit_note_rounded, l.idea2),
      (Icons.dns_outlined, l.idea3),
      (Icons.schedule_rounded, l.idea4),
    ];
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 40),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const NeonMark(size: 64, glow: .55),
                    const SizedBox(height: Space.lg),
                    Text(
                      l.welcomeTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: TypeScale.headline, fontWeight: FontWeight.w500, color: pal.text, height: 1.4),
                    ),
                    const SizedBox(height: Space.sm),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: Text(
                        l.welcomeBody,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: pal.muted, fontSize: 14, height: 1.7),
                      ),
                    ),
                    const SizedBox(height: Space.lg),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: [
                        if (!noProvider) ModelChip(state: state),
                        if (state.personas.length > 1) PersonaChip(state: state),
                      ],
                    ),
                    const SizedBox(height: Space.xxl),
                    if (noProvider)
                      Material(
                        color: pal.surface,
                        borderRadius: Radii.card,
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          contentPadding: const EdgeInsetsDirectional.only(start: Space.lg, end: Space.md),
                          leading: const IconTile(Icons.key_rounded),
                          title: Text(l.noProviderTitle),
                          subtitle: Text(l.noProviderBody),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProvidersPage(state: state))),
                        ),
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (icon, t) in ideas)
                            Padding(
                              padding: const EdgeInsets.only(bottom: Space.sm),
                              child: _SuggestionChip(icon: icon, label: t, onTap: () => onPick(t)),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SuggestionChip({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Material(
      color: pal.surface,
      borderRadius: BorderRadius.circular(Radii.md + 2),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Haptics.tap();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(Space.md, Space.sm + 2, Space.md, Space.sm + 2),
            child: Row(
              children: [
                IconTile(icon, size: 32),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(label, style: TextStyle(color: pal.text, fontSize: 14.5, height: 1.5)),
                ),
                const SizedBox(width: Space.sm),
                Icon(Directionality.of(context) == TextDirection.rtl ? Icons.north_east_rounded : Icons.north_west_rounded, size: 16, color: pal.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
