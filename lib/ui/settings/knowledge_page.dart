/// Settings → Personas → persona → Knowledge: the files pinned to one
/// persona (add from the phone or the workspace, remove, always include)
/// and how much of the limits they use.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/knowledge_base.dart';
import '../../l10n/app_localizations.dart';
import '../chat/dialogs.dart';
import '../motion.dart';
import '../theme.dart';
import 'settings_widgets.dart';

/// "12.3 KB" / "1.2 MB" (always LTR digits; wrapped by the caller).
String kbSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1 << 20) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
}

String kbErrorText(L l, KbAddError e) => l.kbReason(e.name);

class KnowledgePage extends StatelessWidget {
  final AppState state;
  final String personaId;
  const KnowledgePage({super.key, required this.state, required this.personaId});

  Future<void> _report(BuildContext context, List<(String, KbAddError?)> results) async {
    if (!context.mounted || results.isEmpty) return;
    final l = L.of(context);
    final failed = [for (final r in results) if (r.$2 != null) r];
    final added = results.length - failed.length;
    if (failed.isEmpty) {
      showToast(context, Icons.check_circle_outline, l.kbAdded(added));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.kbAdded(added)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final f in failed) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(l.kbAddFailed(f.$1, kbErrorText(l, f.$2!))))],
        ),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(MaterialLocalizations.of(ctx).okButtonLabel))],
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final l = L.of(context);
    final src = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('kb-from-phone'),
              leading: const Icon(Icons.smartphone_outlined),
              title: Text(l.kbFromPhone),
              onTap: () => Navigator.of(ctx).pop('phone'),
            ),
            ListTile(
              key: const ValueKey('kb-from-workspace'),
              leading: const Icon(Icons.folder_outlined),
              title: Text(l.kbFromWorkspace),
              onTap: () => Navigator.of(ctx).pop('workspace'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (src == null || !context.mounted) return;
    if (src == 'phone') {
      final r = await state.pickKbFiles(personaId);
      if (context.mounted) await _report(context, r);
      return;
    }
    final files = await state.kbWorkspaceCandidates();
    if (!context.mounted) return;
    if (files.isEmpty) {
      showToast(context, Icons.info_outline, l.kbWorkspaceEmpty);
      return;
    }
    final rel = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .7),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final f in files)
                ListTile(
                  key: ValueKey('kb-ws-$f'),
                  dense: true,
                  leading: Icon(kbIsPdf(f) ? Icons.picture_as_pdf_outlined : Icons.description_outlined),
                  title: Text(f, textDirection: TextDirection.ltr, maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.of(ctx).pop(f),
                ),
            ],
          ),
        ),
      ),
    );
    if (rel == null || !context.mounted) return;
    final err = await state.addKbFromWorkspace(personaId, rel);
    if (context.mounted) await _report(context, [(rel, err)]);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final files = state.kb.filesFor(personaId);
        final used = state.kb.usage(personaId);
        return Scaffold(
          appBar: AppBar(title: Text(l.kbTitle)),
          floatingActionButton: files.length >= kKbMaxFiles
              ? null
              : FloatingActionButton.extended(
                  key: const ValueKey('kb-add'),
                  onPressed: () => _add(context),
                  icon: const Icon(Icons.add),
                  label: Text(l.kbAdd),
                ),
          body: ListView(
            padding: EdgeInsets.only(top: 4, bottom: 96 + MediaQuery.paddingOf(context).bottom),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(32, 4, 24, 10),
                child: Text(l.kbIntro, style: TextStyle(color: pal.muted, fontSize: 13.5, height: 1.7)),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(32, 0, 24, 6),
                child: Text(
                  l.kbUsage('\u2066${kbSize(used)}\u2069', '\u2066${kbSize(kKbMaxPersonaBytes)}\u2069', files.length, kKbMaxFiles),
                  key: const ValueKey('kb-usage'),
                  style: TextStyle(color: pal.text, fontSize: 13),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 4),
                child: LinearProgressIndicator(value: (used / kKbMaxPersonaBytes).clamp(0.0, 1.0), minHeight: 4, borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(height: 12),
              if (files.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(l.kbEmpty, textAlign: TextAlign.center, style: TextStyle(color: pal.muted)),
                )
              else
                SettingsGroup(
                  children: [
                    for (final f in files)
                      ListTile(
                        key: ValueKey('kb-file-${f.id}'),
                        leading: Icon(f.missing ? Icons.warning_amber_rounded : (kbIsPdf(f.name) ? Icons.picture_as_pdf_outlined : Icons.description_outlined)),
                        title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr),
                        subtitle: Text(
                          f.missing ? l.kbMissing : (f.canAlwaysInclude ? kbSize(f.bytes) : '${kbSize(f.bytes)} · ${l.kbAlwaysTooBig}'),
                          maxLines: 2,
                          style: TextStyle(color: f.missing ? pal.error : pal.muted, fontSize: 12.5),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Tooltip(
                              message: l.kbAlways,
                              child: Switch(
                                key: ValueKey('kb-always-${f.id}'),
                                value: f.alwaysInclude,
                                onChanged: f.missing || !f.canAlwaysInclude ? null : (on) => state.setKbAlwaysInclude(f.id, on),
                              ),
                            ),
                            IconButton(
                              key: ValueKey('kb-remove-${f.id}'),
                              tooltip: l.kbRemove,
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                if (await confirm(context, l.kbRemoveQ(f.name), l.kbRemove)) await state.removeKbFile(f.id);
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(32, 14, 24, 0),
                child: Text(l.kbAlwaysHint, style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.6)),
              ),
            ],
          ),
        );
      },
    );
  }
}
