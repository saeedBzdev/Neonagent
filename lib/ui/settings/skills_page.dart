/// Settings → Skills: import SKILL.md packs (file, .zip or https URL), see
/// them, enable them per persona and delete them.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/skills.dart';
import '../../l10n/app_localizations.dart';
import '../chat/dialogs.dart';
import '../chat/persona_picker.dart';
import '../motion.dart';
import '../theme.dart';
import 'settings_widgets.dart';

String skillErrorText(L l, Object e) => e is SkillImportException ? l.skillImportError(e.kind.name) : l.skillImportError('other');

class SkillsPage extends StatefulWidget {
  final AppState state;

  /// The persona whose enabled skills are shown first (the active one).
  final String personaId;
  const SkillsPage({super.key, required this.state, required this.personaId});

  @override
  State<SkillsPage> createState() => _SkillsPageState();
}

class _SkillsPageState extends State<SkillsPage> {
  late String _personaId = widget.personaId;
  bool _busy = false;

  AppState get s => widget.state;

  Future<void> _run(Future<Skill?> Function() job) async {
    final l = L.of(context);
    setState(() => _busy = true);
    try {
      final sk = await job();
      if (!mounted) return;
      if (sk != null) showToast(context, Icons.check_circle_outline, l.skillImported(sk.name));
    } catch (e) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.skillImportFailed),
          content: Text(skillErrorText(l, e)),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(MaterialLocalizations.of(ctx).okButtonLabel))],
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final l = L.of(context);
    final src = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('skill-from-file'),
              leading: const Icon(Icons.upload_file_outlined),
              title: Text(l.skillFromFile),
              subtitle: Text(l.skillFromFileHint),
              onTap: () => Navigator.of(ctx).pop('file'),
            ),
            ListTile(
              key: const ValueKey('skill-from-url'),
              leading: const Icon(Icons.link_rounded),
              title: Text(l.skillFromUrl),
              onTap: () => Navigator.of(ctx).pop('url'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (src == null || !mounted) return;
    if (src == 'file') {
      await _run(() => s.importSkillFromPhone(_personaId));
      return;
    }
    final url = await _askUrl();
    if (url == null || url.trim().isEmpty || !mounted) return;
    await _run(() => s.importSkillFromUrl(url, personaId: _personaId));
  }

  Future<String?> _askUrl() async {
    final l = L.of(context);
    final c = TextEditingController();
    try {
      return await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.skillFromUrl),
          content: TextField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(hintText: 'https://…/SKILL.md'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
            FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l.skillImport)),
          ],
        ),
      );
    } finally {
      // After the dialog's closing animation, which still reads the field.
      Future<void>.delayed(const Duration(seconds: 1), c.dispose);
    }
  }

  Future<void> _view(Skill sk) async {
    final l = L.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final pal = ctx.pal;
        return AlertDialog(
          title: Text(sk.name, textDirection: TextDirection.ltr),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l.skillUntrustedNote, style: TextStyle(color: pal.warning, fontSize: 12.5, height: 1.5)),
                  const SizedBox(height: 10),
                  SelectableText(sk.description, style: TextStyle(color: pal.text, fontWeight: FontWeight.w500, height: 1.5)),
                  if (sk.source.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(sk.source, textDirection: TextDirection.ltr, style: TextStyle(color: pal.muted, fontSize: 12)),
                  ],
                  const SizedBox(height: 12),
                  SelectableText(
                    sk.body.isEmpty ? '—' : sk.body,
                    style: TextStyle(color: pal.text, fontFamily: 'monospace', fontFamilyFallback: const ['Vazirmatn'], fontSize: 12.5, height: 1.5),
                  ),
                ],
              ),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(MaterialLocalizations.of(ctx).okButtonLabel))],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final persona = s.personaById(_personaId);
        final list = s.skills.items;
        return Scaffold(
          appBar: AppBar(title: Text(l.skillsTitle)),
          floatingActionButton: list.length >= kMaxSkills
              ? null
              : FloatingActionButton.extended(
                  key: const ValueKey('skill-import'),
                  onPressed: _busy ? null : _import,
                  icon: _busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.add),
                  label: Text(l.skillImport),
                ),
          body: ListView(
            padding: EdgeInsets.only(top: 4, bottom: 96 + MediaQuery.paddingOf(context).bottom),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(32, 4, 24, 10),
                child: Text(l.skillsIntro, style: TextStyle(color: pal.muted, fontSize: 13.5, height: 1.7)),
              ),
              SettingsGroup(
                children: [
                  ListTile(
                    key: const ValueKey('skills-persona'),
                    leading: Text(persona.mark, style: const TextStyle(fontSize: 22)),
                    title: Text(l.skillsForPersona),
                    subtitle: Text(personaLabel(l, persona), maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.expand_more_rounded),
                    onTap: () async {
                      final id = await showPersonaSheet(context, s, _personaId);
                      if (id != null && mounted) setState(() => _personaId = id);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(l.skillsEmpty, textAlign: TextAlign.center, style: TextStyle(color: pal.muted)),
                )
              else
                SettingsGroup(
                  children: [
                    for (final sk in list)
                      ListTile(
                        key: ValueKey('skill-${sk.id}'),
                        onTap: () => _view(sk),
                        title: Text(sk.name, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr),
                        subtitle: Text(sk.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.muted, fontSize: 12.5)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Tooltip(
                              message: l.skillEnabled,
                              child: Switch(
                                key: ValueKey('skill-on-${sk.id}'),
                                value: persona.skills.contains(sk.id),
                                onChanged: (on) => s.setSkillEnabled(persona.id, sk.id, on),
                              ),
                            ),
                            IconButton(
                              key: ValueKey('skill-delete-${sk.id}'),
                              tooltip: l.skillDelete,
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                if (await confirm(context, l.skillDeleteQ(sk.name), l.skillDelete)) await s.deleteSkill(sk.id);
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(32, 14, 24, 0),
                child: Text(l.skillsSecurityNote, style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.6)),
              ),
            ],
          ),
        );
      },
    );
  }
}
