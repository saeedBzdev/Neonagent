/// The persona picker: a sheet listing personas, the header button that
/// opens it, and the switch confirmation for a chat that already has messages.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/persona.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../settings/personas_page.dart';
import '../theme.dart';

/// A persona's name for people (the untouched Default one is translated).
String personaLabel(L l, Persona p) => p.isDefault && (p.name.trim().isEmpty || p.name == 'Default') ? l.personaDefaultName : p.name;

/// Lists the personas; returns the picked id (null = dismissed).
Future<String?> showPersonaSheet(BuildContext context, AppState s, String selectedId) {
  final l = L.of(context);
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final pal = ctx.pal;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .7),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 8),
                child: Text(l.personaPick, style: Theme.of(ctx).textTheme.titleLarge!.copyWith(color: pal.text)),
              ),
              for (final p in s.personas)
                ListTile(
                  key: ValueKey('persona-pick-${p.id}'),
                  leading: Text(p.mark, style: const TextStyle(fontSize: 22)),
                  title: Text(personaLabel(l, p), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: _modelLine(s, p) == null ? null : Text(_modelLine(s, p)!, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: p.id == selectedId ? Icon(Icons.check_rounded, color: pal.accent) : null,
                  selected: p.id == selectedId,
                  onTap: () => Navigator.pop(ctx, p.id),
                ),
              ListTile(
                key: const ValueKey('persona-manage'),
                leading: const Icon(Icons.tune_rounded),
                title: Text(l.personaManage),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonasPage(state: s)));
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

String? _modelLine(AppState s, Persona p) {
  final id = p.providerId;
  if (id == null) return null;
  for (final pc in s.providers) {
    if (pc.id == id) return p.model.isEmpty ? '${pc.name} · ${pc.model}' : '${pc.name} · ${p.model}';
  }
  return null;
}

/// Picks a persona for the open chat (or the next new chat). A chat with
/// messages asks first; the change applies from the next message.
Future<void> pickPersona(BuildContext context, AppState s) async {
  final chat = s.current;
  final cur = s.activePersona.id;
  final picked = await showPersonaSheet(context, s, cur);
  if (picked == null || picked == cur || !context.mounted) return;
  if (chat != null && chat.messages.isNotEmpty) {
    final l = L.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.personaSwitchTitle),
        content: Text(l.personaSwitchBody(personaLabel(l, s.personaById(picked)))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
          FilledButton(key: const ValueKey('persona-switch-ok'), onPressed: () => Navigator.pop(ctx, true), child: Text(l.personaSwitch)),
        ],
      ),
    );
    if (ok != true) return;
  }
  Haptics.tap();
  await s.setChatPersona(chat?.id, picked);
}

/// The chat header's persona button: the persona's emoji.
class PersonaButton extends StatelessWidget {
  final AppState state;
  const PersonaButton({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = state.activePersona;
    return IconButton(
      key: const ValueKey('persona-button'),
      tooltip: '${l.personaPick}: ${personaLabel(l, p)}',
      // The built-in persona is a plain icon; a persona the user made keeps
      // the mark they picked for it.
      icon: p.isDefault && p.emoji.trim() == '🤖'
          ? const Icon(Icons.face_outlined)
          : Text(p.mark, style: const TextStyle(fontSize: 20, height: 1)),
      onPressed: () => pickPersona(context, state),
    );
  }
}

/// The persona chip on the empty (new) chat screen.
class PersonaChip extends StatelessWidget {
  final AppState state;
  const PersonaChip({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = state.activePersona;
    return ActionChip(
      key: const ValueKey('persona-chip'),
      avatar: Text(p.mark),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(personaLabel(l, p), maxLines: 1, overflow: TextOverflow.ellipsis)),
          const Icon(Icons.arrow_drop_down_rounded, size: 18),
        ],
      ),
      onPressed: () => pickPersona(context, state),
    );
  }
}
