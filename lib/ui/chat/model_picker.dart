/// The chat screen's model picker: Neon Auto (built in, keyless router),
/// Neon Free (when the user has it), the user's own providers, and
/// "Custom" to add their own API.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/llm/neon_auto.dart' show kNeonAutoPresetId;
import '../../core/models.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../settings/neon_auto_page.dart';
import '../settings/providers_page.dart';
import '../theme.dart';
import '../tokens.dart';

/// A provider's name for people (Neon Auto in the user's language when [l] is given).
String providerLabel(ProviderConfig p, [L? l]) =>
    p.isNeonAuto && l != null ? l.neonAutoName : (p.name.trim().isNotEmpty ? p.name : p.baseUrl);

/// The icon of a provider in the picker and the chat header.
IconData providerIcon(ProviderConfig? p) => p == null
    ? Icons.auto_awesome_outlined
    : (p.isNeonAuto ? Icons.alt_route_rounded : (p.isNeonFree ? Icons.bolt_rounded : Icons.auto_awesome_outlined));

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
      final autoOn = active != null && active.isNeonAuto;
      final auto = s.neonAutoEntry;
      final others = s.providers.where((p) => !p.isNeonFree && !p.isNeonAuto).toList();
      Widget check(bool on) => on ? Icon(Icons.check_rounded, color: pal.accent) : const SizedBox(width: 24);
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .75),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 12),
                child: Text(l.modelPickerTitle, style: Theme.of(ctx).textTheme.titleLarge!.copyWith(color: pal.text)),
              ),
              ListTile(
                key: const ValueKey('model-neon-auto'),
                leading: const IconTile(Icons.alt_route_rounded),
                title: Row(
                  children: [
                    Flexible(child: Text(l.neonAutoName, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: Space.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 1),
                      decoration: BoxDecoration(color: pal.accentSoft, borderRadius: BorderRadius.circular(Radii.pill)),
                      child: Text(l.neonAutoRecommended, style: TextStyle(color: pal.accent, fontSize: 11.5, height: 1.4)),
                    ),
                  ],
                ),
                subtitle: Text(l.neonAutoSubtitle, maxLines: 2),
                selected: autoOn,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: const ValueKey('model-neon-auto-settings'),
                      tooltip: l.neonAutoSettings,
                      icon: const Icon(Icons.tune_rounded, size: 20),
                      onPressed: () => Navigator.pop(ctx, '__auto_settings'),
                    ),
                    check(autoOn),
                  ],
                ),
                onTap: () => Navigator.pop(ctx, auto?.id ?? kNeonAutoPresetId),
              ),
              if (free != null)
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
                onTap: () => Navigator.pop(ctx, free.id),
              ),
              for (final p in others)
                ListTile(
                  key: ValueKey('model-${p.id}'),
                  leading: const IconTile(Icons.key_rounded),
                  title: Text(providerLabel(p), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    p.enabled ? p.model : '${p.model}, ${l.modelOff}',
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
  if (picked == '__auto_settings') {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NeonAutoPage(state: s)));
    return;
  }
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

/// The chat header's model pill: the answering model's name with a
/// disclosure arrow, on a soft accent wash. Opens the model sheet.
class ModelButton extends StatelessWidget {
  final AppState state;
  const ModelButton({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final p = state.activeChatProvider;
    final name = p == null ? l.modelPickerTitle : providerLabel(p, l);
    return Tooltip(
      message: '${l.modelPickerTitle}: ${p == null ? l.noProviderTitle : providerLabel(p, l)}',
      child: Semantics(
        button: true,
        child: Padding(
          // 36 dp pill inside a 48 dp touch target.
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Material(
            color: pal.accentSoft,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('model-button'),
              onTap: () {
                Haptics.tap();
                showModelSheet(context, state);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36, maxWidth: 200),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(Space.md, 0, Space.sm, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(providerIcon(p), size: 16, color: pal.accent),
                      const SizedBox(width: Space.xs + 2),
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: pal.accent, fontWeight: FontWeight.w500, fontSize: 14.5, height: 1.2),
                        ),
                      ),
                      Icon(Icons.expand_more_rounded, size: 18, color: pal.accent),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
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
      avatar: Icon(providerIcon(p), size: 18),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(p == null ? l.modelPickerTitle : providerLabel(p, l), maxLines: 1, overflow: TextOverflow.ellipsis)),
          const Icon(Icons.arrow_drop_down_rounded, size: 18),
        ],
      ),
      onPressed: () => showModelSheet(context, state),
    );
  }
}
