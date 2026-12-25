/// Settings → Memory: the long-term memory items (add, edit, delete one,
/// delete all).
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/memory_store.dart';
import '../../l10n/app_localizations.dart';
import '../chat/dialogs.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';

class MemoryPage extends StatelessWidget {
  final AppState state;
  const MemoryPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final items = state.memory.items;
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
                child: Text(l.memoryIntro, style: TextStyle(color: pal.muted, height: 1.5)),
              ),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Center(
                    child: Text(l.memoryEmpty, style: TextStyle(color: pal.muted)),
                  ),
                ),
              for (final m in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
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
                  ),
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
      final added = await state.addMemory(r);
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
    final ok = await confirm(context, l.memoryDeleteAllBody(state.memory.items.length), l.memoryDeleteAll);
    if (ok) await state.clearMemory();
  }
}
