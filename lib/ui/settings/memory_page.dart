/// Settings → Memory: one persona's long-term memory items (add, edit,
/// delete one, delete all), with a persona switch when there are several.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/memory_store.dart';
import '../../core/persona.dart';
import '../../l10n/app_localizations.dart';
import '../chat/dialogs.dart';
import '../chat/persona_picker.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'settings_widgets.dart' show SettingsGroup;

class MemoryPage extends StatefulWidget {
  final AppState state;
  const MemoryPage({super.key, required this.state});

  @override
  State<MemoryPage> createState() => _MemoryPageState();
}

class _MemoryPageState extends State<MemoryPage> {
  AppState get state => widget.state;
  String _persona = kDefaultPersonaId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final persona = state.personaById(_persona).id; // a deleted one falls back to Default
        final items = state.memory.itemsFor(persona);
        return Scaffold(
          appBar: AppBar(
            title: Text(l.memory),
            actions: [
              if (items.isNotEmpty)
                IconButton(
                  key: const ValueKey('memory-delete-all'),
                  tooltip: l.memoryDeleteAll,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: () => _deleteAll(context),
                ),
              const SizedBox(width: 4),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            key: const ValueKey('memory-add'),
            onPressed: () => _edit(context, null),
            icon: const Icon(Icons.add),
            label: Text(l.memoryAdd),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                child: Text(
                  state.personas.length > 1 ? '${l.memoryIntro} ${l.memoryPersonaHint}' : l.memoryIntro,
                  style: TextStyle(color: pal.muted, height: 1.5),
                ),
              ),
              if (state.personas.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in state.personas)
                        ChoiceChip(
                          key: ValueKey('memory-persona-${p.id}'),
                          avatar: Text(p.mark),
                          label: Text(personaLabel(l, p)),
                          selected: p.id == persona,
                          onSelected: (_) => setState(() => _persona = p.id),
                        ),
                    ],
                  ),
                ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Center(
                    child: Text(l.memoryEmpty, style: TextStyle(color: pal.muted)),
                  ),
                ),
              // One grouped surface with inset separators, like every other
              // settings page (no standalone Cards).
              if (items.isNotEmpty)
                SettingsGroup(
                  children: [
                    for (final m in items)
                      ListTile(
                        key: ValueKey('memory-${m.id}'),
                        leading: const IconTile(Icons.psychology_alt_outlined),
                        title: Text(m.text),
                        onTap: () => _edit(context, m),
                        trailing: IconButton(
                          tooltip: l.delete,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _deleteOne(context, m),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _edit(BuildContext context, MemoryItem? m) async {
    final l = L.of(context);
    final c = TextEditingController(text: m?.text ?? '');
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(m == null ? l.memoryAdd : l.memoryEdit),
        content: SizedBox(
          width: 520,
          child: TextField(
            key: const ValueKey('memory-field'),
            controller: c,
            autofocus: true,
            minLines: 2,
            maxLines: 6,
            maxLength: kMaxMemoryChars,
            decoration: InputDecoration(hintText: l.memoryHint),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l.save)),
        ],
      ),
    );
    c.dispose();
    if (r == null) return;
    if (m == null) {
      final added = await state.addMemory(r, personaId: state.personaById(_persona).id);
      if (added == null && context.mounted) showToast(context, Icons.info_outline, l.memoryNotAdded);
    } else {
      await state.updateMemory(m.id, r);
    }
  }

  Future<void> _deleteOne(BuildContext context, MemoryItem m) async {
    final l = L.of(context);
    Haptics.tap();
    await state.deleteMemory(m.id);
    if (context.mounted) showToast(context, Icons.delete_outline, l.memoryDeleted);
  }

  Future<void> _deleteAll(BuildContext context) async {
    final l = L.of(context);
    final persona = state.personaById(_persona).id;
    final ok = await confirm(context, l.memoryDeleteAllBody(state.memory.itemsFor(persona).length), l.memoryDeleteAll);
    if (ok) await state.clearMemory(personaId: persona);
  }
}
