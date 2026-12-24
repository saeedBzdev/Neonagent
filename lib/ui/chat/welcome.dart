/// Empty-chat greeting and suggestion chips.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../settings/providers_page.dart';
import '../theme.dart';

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
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: pal.accentSoft),
                      child: Icon(Icons.auto_awesome, size: 24, color: pal.accent),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      l.welcomeTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w500, color: pal.text, height: 1.4),
                    ),
                    const SizedBox(height: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: Text(
                        l.welcomeBody,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: pal.muted, fontSize: 14, height: 1.7),
                      ),
                    ),
                    const SizedBox(height: 32),
                    if (noProvider)
                      Material(
                        color: pal.surface,
                        borderRadius: BorderRadius.circular(20),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 12),
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: pal.accentSoft),
                            child: Icon(Icons.key_rounded, color: pal.accent, size: 20),
                          ),
                          title: Text(l.noProviderTitle),
                          subtitle: Text(l.noProviderBody),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProvidersPage(state: state))),
                        ),
                      )
                    else
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [for (final (icon, t) in ideas) _SuggestionChip(icon: icon, label: t, onTap: () => onPick(t))],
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
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Haptics.tap();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 16, 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: pal.accent),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(label, style: TextStyle(color: pal.text, fontSize: 14, height: 1.5)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
