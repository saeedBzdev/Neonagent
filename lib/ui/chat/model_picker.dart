/// The chat screen's model picker: Neon Free (built in, keyless), the
/// user's own providers, and "Custom" to add their own API.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/llm/neon_free.dart' show kNeonFreePresetId;
import '../../core/models.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../settings/providers_page.dart';
import '../theme.dart';
import '../tokens.dart';

/// A provider's name for people.
String providerLabel(ProviderConfig p) => p.name.trim().isNotEmpty ? p.name : p.baseUrl;

/// The model picker sheet. Picking a provider makes it answer from the next
/// message; "Custom" opens the providers page with a short guide.
Future<void> showModelSheet(BuildContext context, AppState s) async {
  final l = L.of(context);
  final picked = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final pal = ctx.pal;
      final active = s.activeChatProvider;
      final free = s.neonFreeEntry;
      final freeOn = active != null && active.isNeonFree;
      final others = s.providers.where((p) => !p.isNeonFree).toList();
      Widget check(bool on) => on ? Icon(Icons.check_rounded, color: pal.accent) : const SizedBox(width: 24);
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .75),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 8),
                child: Text(l.modelPickerTitle, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: pal.text)),
              ),
              ListTile(
                key: const ValueKey('model-neon-free'),
                leading: const IconTile(Icons.bolt_rounded),
                title: const Text('Neon Free'),
                subtitle: Text(l.neonFreeSubtitle, maxLines: 2),
                selected: freeOn,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: const ValueKey('model-neon-free-info'),
                      tooltip: l.neonFreeAbout,
                      icon: const Icon(Icons.info_outline_rounded, size: 20),
                      onPressed: () => showNeonFreeInfo(ctx),
                    ),
                    check(freeOn),
                  ],
                ),
                onTap: () => Navigator.pop(ctx, free?.id ?? kNeonFreePresetId),
              ),
              for (final p in others)
                ListTile(
                  key: ValueKey('model-${p.id}'),
                  leading: const IconTile(Icons.key_rounded),
                  title: Text(providerLabel(p), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    p.enabled ? p.model : '${p.model} · ${l.modelOff}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                  ),
                  selected: active?.id == p.id,
                  trailing: check(active?.id == p.id),
                  onTap: () => Navigator.pop(ctx, p.id),
                ),
              const Divider(height: 16),
              ListTile(
                key: const ValueKey('model-custom'),
                leading: const IconTile(Icons.add_link_rounded),
                title: Text(l.modelCustom),
                subtitle: Text(l.modelCustomSubtitle, maxLines: 2),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(ctx, '__custom'),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (picked == null || !context.mounted) return;
  Haptics.tap();
  if (picked == '__custom') {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProvidersPage(state: s, showGuide: true)));
    return;
  }
  await s.selectChatProvider(picked);
}

/// What Neon Free is and what it gets (shown from the picker).
Future<void> showNeonFreeInfo(BuildContext context) {
  final l = L.of(context);
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Neon Free'),
      content: SingleChildScrollView(child: Text(l.neonFreeInfo, style: const TextStyle(height: 1.6))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.ok))],
    ),
  );
}

/// The chat header's model button.
class ModelButton extends StatelessWidget {
  final AppState state;
  const ModelButton({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = state.activeChatProvider;
    return IconButton(
      key: const ValueKey('model-button'),
      tooltip: '${l.modelPickerTitle}: ${p == null ? l.noProviderTitle : providerLabel(p)}',
      icon: Icon(p != null && p.isNeonFree ? Icons.bolt_rounded : Icons.auto_awesome_outlined),
      onPressed: () => showModelSheet(context, state),
    );
  }
}

/// The model chip on the empty (new) chat screen.
class ModelChip extends StatelessWidget {
  final AppState state;
  const ModelChip({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = state.activeChatProvider;
    return ActionChip(
      key: const ValueKey('model-chip'),
      avatar: Icon(p != null && p.isNeonFree ? Icons.bolt_rounded : Icons.auto_awesome_outlined, size: 18),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(p == null ? l.modelPickerTitle : providerLabel(p), maxLines: 1, overflow: TextOverflow.ellipsis)),
          const Icon(Icons.arrow_drop_down_rounded, size: 18),
        ],
      ),
      onPressed: () => showModelSheet(context, state),
    );
  }
}
