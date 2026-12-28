/// Empty-chat screen: the large title, a short greeting, and a few
/// suggestions (or, before any provider exists, one clear way to add one).
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../settings/providers_page.dart';
import '../theme.dart';
import 'chat_text.dart' show kContentWidth;
import 'dialogs.dart' show kTempChatIcon;
import 'persona_picker.dart';
import '../tokens.dart';

// --------------------------------------------------------------------------- welcome

/// Empty chat: start-aligned, like the conversation it opens: a large title,
/// a one-line greeting, then suggestions to tap. The model is picked from the
/// pill in the top bar.
class ChatWelcome extends StatelessWidget {
  final AppState state;
  final void Function(String) onPick;

  /// The large title (the app's name, or "Temporary chat").
  final String? title;
  final bool temporary;

  /// Notices shown under the title (temporary chat, memory off).
  final List<Widget> banners;

  /// Room for the floating top bar and composer.
  final EdgeInsets padding;
  const ChatWelcome({
    super.key,
    required this.state,
    required this.onPick,
    this.title,
    this.temporary = false,
    this.banners = const [],
    this.padding = EdgeInsets.zero,
  });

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
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, box) {
        final side = ((box.maxWidth - kContentWidth) / 2).clamp(20.0, double.infinity);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(side, padding.top, side, padding.bottom + Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs),
                  child: Semantics(
                    header: true,
                    child: Row(
                      children: [
                        if (temporary) ...[
                          Icon(kTempChatIcon, size: 24, color: pal.accent),
                          const SizedBox(width: Space.sm),
                        ],
                        Expanded(child: Text(title!, style: text.headlineMedium!.copyWith(color: pal.text))),
                      ],
                    ),
                  ),
                ),
              ...banners,
              const SizedBox(height: Space.xl),
              Text(
                l.welcomeTitle,
                style: text.titleLarge!.copyWith(color: pal.text, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: Space.sm),
              Text(l.welcomeBody, style: TextStyle(color: pal.muted, fontSize: 15, height: 1.6)),
              if (state.personas.length > 1) ...[
                const SizedBox(height: Space.lg),
                Align(alignment: AlignmentDirectional.centerStart, child: PersonaChip(state: state)),
              ],
              const SizedBox(height: Space.xl),
              if (noProvider)
                Material(
                  color: pal.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: Radii.card,
                    side: pal.black ? BorderSide(color: pal.line) : BorderSide.none,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsetsDirectional.only(start: Space.lg, end: Space.md),
                    leading: const IconTile(Icons.key_rounded),
                    title: Text(l.noProviderTitle),
                    subtitle: Text(l.noProviderBody),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProvidersPage(state: state))),
                  ),
                )
              else
                // One grouped inset list: suggestions are siblings, not cards.
                Material(
                  color: pal.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: Radii.card,
                    side: pal.black ? BorderSide(color: pal.line) : BorderSide.none,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < ideas.length; i++) ...[
                        if (i > 0) Divider(height: 1, indent: 60, endIndent: Space.lg, color: pal.dark ? pal.line : pal.bg),
                        _Suggestion(icon: ideas[i].$1, label: ideas[i].$2, onTap: () => onPick(ideas[i].$2)),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Suggestion extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Suggestion({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return InkWell(
      onTap: () {
        Haptics.tap();
        onTap();
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(Space.lg, Space.md, Space.lg, Space.md),
          child: Row(
            children: [
              Icon(icon, size: 22, color: pal.muted),
              const SizedBox(width: Space.lg),
              Expanded(
                child: Text(label, style: TextStyle(color: pal.text, fontSize: 15, height: 1.5)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
