/// Settings → Neon Auto: the chain's order, which entries are on, "prefer
/// my own keys", the privacy filter, and each entry's live state.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/llm/neon_auto.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'providers_page.dart';
import 'settings_widgets.dart';

class NeonAutoPage extends StatelessWidget {
  final AppState state;
  const NeonAutoPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final s = state.settings.neonAuto;
        final users = state.autoUserEntries;
        final chain = state.autoRouter.chain();
        final preferOwn = s.preferOwn ?? users.isNotEmpty;
        return Scaffold(
          appBar: AppBar(
            title: Text(l.neonAutoSettings),
            actions: [
              IconButton(
                key: const ValueKey('neon-auto-info'),
                tooltip: l.neonAutoAbout,
                icon: const Icon(Icons.info_outline_rounded),
                onPressed: () => showNeonAutoInfo(context),
              ),
            ],
          ),
          body: ReorderableListView.builder(
            key: const ValueKey('neon-auto-list'),
            padding: const EdgeInsets.only(bottom: Space.xxl * 2),
            buildDefaultDragHandles: false,
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(Space.xl, Space.md, Space.xl, Space.sm),
                  child: Text(l.neonAutoIntro, style: TextStyle(color: pal.muted, fontSize: TypeScale.label, height: 1.6)),
                ),
                SettingsGroup(
                  children: [
                    SwitchListTile(
                      key: const ValueKey('neon-auto-prefer-own'),
                      secondary: const IconTile(Icons.key_rounded),
                      title: Text(l.neonAutoPreferOwn),
                      subtitle: Text(l.neonAutoPreferOwnSub),
                      value: preferOwn,
                      onChanged: (v) {
                        Haptics.tap();
                        s
                          ..preferOwn = v
                          ..order = [];
                        state.saveNeonAuto();
                      },
                    ),
                    SwitchListTile(
                      key: const ValueKey('neon-auto-private'),
                      secondary: const IconTile(Icons.shield_outlined),
                      title: Text(l.neonAutoPrivateOnly),
                      subtitle: Text(l.neonAutoPrivateOnlySub),
                      value: s.privateOnly,
                      onChanged: (v) {
                        Haptics.tap();
                        s.privateOnly = v;
                        state.saveNeonAuto();
                      },
                    ),
                    ListTile(
                      key: const ValueKey('neon-auto-privacy-info'),
                      leading: const IconTile(Icons.privacy_tip_outlined),
                      title: Text(l.neonAutoTagMayLog),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _privacyInfo(context),
                    ),
                  ],
                ),
                SectionTitle(l.neonAutoOrder),
              ],
            ),
            footer: Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (users.isEmpty)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(Space.sm, 0, Space.sm, Space.md),
                      child: Text(l.neonAutoNoOwn, style: TextStyle(color: pal.muted, fontSize: TypeScale.label, height: 1.6)),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('neon-auto-add-key'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => ProvidersPage(state: state, showGuide: true)),
                    ),
                    icon: const Icon(Icons.add_link_rounded),
                    label: Text(l.neonAutoAddKey),
                  ),
                ],
              ),
            ),
            itemCount: chain.length,
            onReorderStart: (_) => Haptics.threshold(),
            onReorderEnd: (_) => Haptics.tap(),
            onReorderItem: (a, b) {
              final ids = [for (final e in chain) e.id];
              final id = ids.removeAt(a);
              ids.insert(b.clamp(0, ids.length), id);
              s.order = ids;
              state.saveNeonAuto();
            },
            itemBuilder: (context, i) {
              final e = chain[i];
              return Padding(
                key: ValueKey('auto-${e.id}'),
                padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm + 2),
                child: _EntryTile(state: state, entry: e, index: i, privateOnly: s.privateOnly),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _privacyInfo(BuildContext context) {
    final l = L.of(context);
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.neonAutoPrivateOnly),
        content: SingleChildScrollView(child: Text(l.neonAutoPrivacyInfo, style: const TextStyle(height: 1.6))),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.ok))],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  final AppState state;
  final AutoEntry entry;
  final int index;
  final bool privateOnly;
  const _EntryTile({required this.state, required this.entry, required this.index, required this.privateOnly});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final s = state.settings.neonAuto;
    final u = state.autoRouter.usageOf(entry.id);
    final now = DateTime.now();
    final on = !s.off.contains(entry.id);
    final skipped = privateOnly && entry.mayLog;
    final ready = readyAt(entry, u, now);
    final String status;
    final Color dot;
    if (u.keyOff) {
      status = l.neonAutoKeyRefused;
      dot = pal.error;
    } else if (ready != null) {
      status = l.neonAutoResting(MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(ready)));
      dot = pal.warning;
    } else {
      status = l.neonAutoReady;
      dot = pal.success;
    }
    final used = u.usedToday(now);
    final limits = [
      if (entry.rpm > 0) '${entry.rpm}/min',
      if (entry.rph > 0) '${entry.rph}/h',
      if (entry.rpd > 0) '${entry.rpd}/day',
      if (entry.minIntervalSeconds > 0) '1/${entry.minIntervalSeconds}s',
    ].join(' · ');
    Widget tag(IconData icon, String text, {Color? color}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
      decoration: BoxDecoration(color: pal.bg, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color ?? pal.muted),
          const SizedBox(width: Space.xs),
          Flexible(
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color ?? pal.muted, fontSize: 11.5)),
          ),
        ],
      ),
    );
    return Opacity(
      opacity: on && !skipped ? 1 : .6,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(Space.sm, Space.md, Space.xs, Space.md),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.all(Space.sm),
                  child: Icon(Icons.drag_indicator_rounded, color: pal.muted, semanticLabel: l.neonAutoOrder),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.text, fontWeight: FontWeight.w500, fontSize: 15.5)),
                    const SizedBox(height: 2),
                    Text(
                      entry.keyless ? l.neonAutoBuiltIn : '${l.neonAutoYourKey} · ${entry.model}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: pal.muted, fontSize: 12.5),
                    ),
                    const SizedBox(height: Space.sm),
                    Wrap(
                      spacing: Space.xs + 2,
                      runSpacing: Space.xs + 2,
                      children: [
                        entry.tools ? tag(Icons.build_outlined, l.neonAutoTagTools) : tag(Icons.chat_bubble_outline_rounded, l.neonAutoTagChatOnly),
                        if (entry.vision) tag(Icons.image_outlined, l.neonAutoTagVision),
                        if (entry.mayLog) tag(Icons.visibility_outlined, l.neonAutoTagMayLog, color: pal.warning),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    Row(
                      children: [
                        Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                        const SizedBox(width: 6),
                        Flexible(child: Text(status, style: TextStyle(color: pal.text, fontSize: 12.5))),
                      ],
                    ),
                    if (used > 0 || limits.isNotEmpty)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 14, top: 2),
                        child: Text(
                          [if (used > 0) l.neonAutoUsedToday(used), if (limits.isNotEmpty) limits].join(' · '),
                          style: TextStyle(color: pal.muted, fontSize: 12),
                        ),
                      ),
                    if (u.keyOff || (ready != null && u.restReason != null))
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          key: ValueKey('auto-reset-${entry.id}'),
                          onPressed: () {
                            Haptics.tap();
                            state.autoRouter.reset(entry.id);
                            state.saveNeonAuto();
                          },
                          child: Text(l.neonAutoTurnOnAgain),
                        ),
                      ),
                  ],
                ),
              ),
              Switch(
                key: ValueKey('auto-switch-${entry.id}'),
                value: on,
                onChanged: (v) {
                  Haptics.tap();
                  if (v) {
                    s.off.remove(entry.id);
                  } else {
                    s.off.add(entry.id);
                  }
                  state.saveNeonAuto();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What Neon Auto is and what it sends (shown from the picker and its page).
Future<void> showNeonAutoInfo(BuildContext context) {
  final l = L.of(context);
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.neonAutoName),
      content: SingleChildScrollView(child: Text(l.neonAutoInfo, style: const TextStyle(height: 1.6))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.ok))],
    ),
  );
}
