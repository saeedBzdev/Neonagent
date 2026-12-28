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
        final last = chain.length - 1;
        return LargeTitlePage(
          title: l.neonAutoSettings,
          scrollKey: const ValueKey('neon-auto-list'),
          actions: [
            IconButton(
              key: const ValueKey('neon-auto-info'),
              tooltip: l.neonAutoAbout,
              icon: const Icon(Icons.info_outline_rounded),
              onPressed: () => showNeonAutoInfo(context),
            ),
          ],
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(Space.xl, 0, Space.xl, Space.lg),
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
                        onTap: () => _privacyInfo(context),
                      ),
                    ],
                  ),
                  SectionTitle(l.neonAutoOrder),
                ],
              ),
            ),
            // The chain as one grouped inset list: each row draws its own
            // slice of the group (rounded ends, hairlines between), and the
            // row being dragged lifts out as a whole rounded card.
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              sliver: SliverReorderableList(
                itemCount: chain.length,
                onReorderStart: (_) => Haptics.threshold(),
                onReorderEnd: (_) => Haptics.tap(),
                proxyDecorator: (child, i, anim) => AnimatedBuilder(
                  animation: anim,
                  builder: (context, c) => Material(
                    color: Colors.transparent,
                    child: Transform.scale(scale: 1 + .02 * Curves.easeOut.transform(anim.value), child: c),
                  ),
                  child: _EntryTile(state: state, entry: chain[i], index: i, privateOnly: s.privateOnly, first: true, last: true, lifted: true),
                ),
                onReorderItem: (a, b) {
                  final ids = [for (final e in chain) e.id];
                  final id = ids.removeAt(a);
                  ids.insert(b.clamp(0, ids.length), id);
                  s.order = ids;
                  state.saveNeonAuto();
                },
                itemBuilder: (context, i) {
                  final e = chain[i];
                  return _EntryTile(
                    key: ValueKey('auto-${e.id}'),
                    state: state,
                    entry: e,
                    index: i,
                    privateOnly: s.privateOnly,
                    first: i == 0,
                    last: i == last,
                  );
                },
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0),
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
            ),
          ],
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

  /// Its place in the group (rounded top / bottom) and whether it is the
  /// lifted copy that follows the finger while reordering.
  final bool first, last, lifted;
  const _EntryTile({
    super.key,
    required this.state,
    required this.entry,
    required this.index,
    required this.privateOnly,
    this.first = false,
    this.last = false,
    this.lifted = false,
  });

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
    final Color tone;
    final IconData statusIcon;
    if (u.keyOff) {
      status = l.neonAutoKeyRefused;
      tone = pal.error;
      statusIcon = Icons.key_off_rounded;
    } else if (ready != null) {
      status = l.neonAutoResting(MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(ready)));
      tone = pal.warning;
      statusIcon = Icons.schedule_rounded;
    } else {
      status = l.neonAutoReady;
      tone = pal.muted;
      statusIcon = Icons.check_circle_outline_rounded;
    }
    final used = u.usedToday(now);
    final limits = [
      if (entry.rpm > 0) '${entry.rpm}/min',
      if (entry.rph > 0) '${entry.rph}/h',
      if (entry.rpd > 0) '${entry.rpd}/day',
      if (entry.minIntervalSeconds > 0) '1/${entry.minIntervalSeconds}s',
    ].join(', ');
    Widget tag(String text, {Color? color}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 1),
      decoration: BoxDecoration(color: pal.dark ? pal.surfaceHigh : pal.bg, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color ?? pal.muted, fontSize: 11.5, height: 1.4)),
    );
    const r = Radius.circular(Radii.lg + 2);
    final radius = BorderRadius.vertical(top: first ? r : Radius.zero, bottom: last ? r : Radius.zero);
    final edge = pal.black ? BorderSide(color: pal.line) : BorderSide.none;
    final row = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(Space.xs, Space.md, Space.sm, Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ReorderableDragStartListener(
            index: index,
            enabled: !lifted,
            child: Padding(
              padding: const EdgeInsets.all(Space.sm + 2),
              child: Icon(Icons.drag_handle_rounded, color: pal.muted, semanticLabel: l.neonAutoOrder),
            ),
          ),
          Expanded(
            child: Opacity(
              opacity: on && !skipped ? 1 : .55,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: Space.xs + 2,
                    runSpacing: Space.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(entry.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.text, fontWeight: FontWeight.w500, fontSize: 15.5, height: 1.35)),
                      entry.tools ? tag(l.neonAutoTagTools) : tag(l.neonAutoTagChatOnly),
                      if (entry.vision) tag(l.neonAutoTagVision),
                      if (entry.mayLog) tag(l.neonAutoTagMayLog, color: pal.warning),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.keyless ? l.neonAutoBuiltIn : '${l.neonAutoYourKey}, ${entry.model}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.45),
                  ),
                  const SizedBox(height: Space.xs + 2),
                  Row(
                    children: [
                      Icon(statusIcon, size: 14, color: tone),
                      const SizedBox(width: Space.xs + 2),
                      Flexible(child: Text(status, style: TextStyle(color: tone == pal.muted ? pal.text : tone, fontSize: 12.5, height: 1.45))),
                    ],
                  ),
                  if (entry.rpd > 0) ...[
                    const SizedBox(height: Space.sm),
                    // Usage meter: today's requests against the daily cap.
                    Semantics(
                      label: l.neonAutoUsedOf(used, entry.rpd),
                      excludeSemantics: true,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 96,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(Radii.pill),
                              child: LinearProgressIndicator(
                                key: ValueKey('auto-meter-${entry.id}'),
                                value: (used / entry.rpd).clamp(0.0, 1.0),
                                minHeight: 4,
                                color: used >= entry.rpd ? pal.warning : pal.accent,
                                backgroundColor: pal.dark ? pal.surfaceHigh : pal.line,
                              ),
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          Flexible(
                            child: Text(
                              l.neonAutoUsedOf(used, entry.rpd),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: pal.muted, fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()]),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (used > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(l.neonAutoUsedToday(used), style: TextStyle(color: pal.muted, fontSize: 12)),
                    ),
                  if (limits.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(limits, textDirection: TextDirection.ltr, style: TextStyle(color: pal.muted, fontSize: 11.5)),
                    ),
                  if (u.keyOff || (ready != null && u.restReason != null))
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        key: ValueKey('auto-reset-${entry.id}'),
                        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: Space.sm)),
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
          ),
          Switch(
            key: ValueKey('auto-switch-${entry.id}'),
            value: on,
            onChanged: lifted
                ? null
                : (v) {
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
    );
    return Material(
      color: pal.surface,
      shape: RoundedRectangleBorder(
        borderRadius: lifted ? const BorderRadius.all(r) : radius,
        side: lifted ? BorderSide(color: pal.line) : edge,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!first && !lifted) Divider(height: 1, indent: 56, endIndent: Space.lg, color: pal.dark ? pal.line : pal.bg),
          row,
        ],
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
