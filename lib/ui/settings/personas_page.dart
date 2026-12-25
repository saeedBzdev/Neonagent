/// Settings → Personas: the list (add, edit, delete) and the persona editor.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../core/persona.dart';
import '../../l10n/app_localizations.dart';
import '../chat/chat_text.dart';
import '../chat/dialogs.dart';
import '../chat/persona_picker.dart';
import '../chat/tool_card.dart';
import '../theme.dart';
import 'knowledge_page.dart';
import 'settings_widgets.dart';

class PersonasPage extends StatelessWidget {
  final AppState state;
  const PersonasPage({super.key, required this.state});

  void _open(BuildContext context, Persona? p) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonaEditPage(state: state, persona: p)));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final all = state.personaToolChoices().length;
        return Scaffold(
          appBar: AppBar(title: Text(l.personas)),
          floatingActionButton: FloatingActionButton.extended(
            key: const ValueKey('persona-add'),
            onPressed: () => _open(context, null),
            icon: const Icon(Icons.add),
            label: Text(l.personaAdd),
          ),
          body: ListView(
            padding: EdgeInsets.only(top: 4, bottom: 96 + MediaQuery.paddingOf(context).bottom),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(32, 4, 24, 18),
                child: Text(l.personasIntro, style: TextStyle(color: pal.muted, fontSize: 13.5, height: 1.7)),
              ),
              SettingsGroup(
                children: [
                  for (final p in state.personas)
                    ListTile(
                      key: ValueKey('persona-${p.id}'),
                      leading: SizedBox(width: 36, child: Center(child: Text(p.mark, style: const TextStyle(fontSize: 22)))),
                      title: Text(personaLabel(l, p), maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        [
                          p.allowedTools == null ? l.personaAllTools : l.personaToolsCount(p.allowedTools!.length, all),
                          l.memorySubtitle(state.memory.itemsFor(p.id).length),
                          if (state.kb.filesFor(p.id).isNotEmpty) l.kbSubtitle(state.kb.filesFor(p.id).length),
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: p.isDefault
                          ? const Icon(Icons.chevron_right)
                          : IconButton(
                              key: ValueKey('persona-delete-${p.id}'),
                              tooltip: l.personaDelete,
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _delete(context, p),
                            ),
                      onTap: () => _open(context, p),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _delete(BuildContext context, Persona p) async {
    final l = L.of(context);
    if (await confirm(context, l.personaDeleteQ(personaLabel(l, p)), l.personaDelete)) {
      await state.deletePersona(p.id);
    }
  }
}

/// Adds ([persona] null) or edits one persona. Saved only with the Save button.
class PersonaEditPage extends StatefulWidget {
  final AppState state;
  final Persona? persona;
  const PersonaEditPage({super.key, required this.state, this.persona});

  @override
  State<PersonaEditPage> createState() => _PersonaEditPageState();
}

class _PersonaEditPageState extends State<PersonaEditPage> {
  late final Persona _p = widget.persona?.copy() ?? Persona(name: '', emoji: '✨');
  late final TextEditingController _name = TextEditingController(text: _p.isDefault && _p.name == 'Default' ? '' : _p.name);
  late final TextEditingController _emoji = TextEditingController(text: _p.emoji);
  late final TextEditingController _model = TextEditingController(text: _p.model);
  late final TextEditingController _prompt = TextEditingController(text: widget.state.personaPrompt(_p));
  late final List<String> _toolChoices = widget.state.personaToolChoices();
  late Set<String> _tools = {..._p.allowedTools ?? _toolChoices};
  late bool _allTools = _p.allowedTools == null;
  bool _nameError = false;

  @override
  void dispose() {
    _name.dispose();
    _emoji.dispose();
    _model.dispose();
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = L.of(context);
    final name = _name.text.trim();
    if (name.isEmpty && !_p.isDefault) {
      setState(() => _nameError = true);
      return;
    }
    _p
      ..name = name.isEmpty ? 'Default' : name
      ..emoji = _emoji.text
      ..model = _p.providerId == null ? '' : _model.text
      // Every tool ticked = all tools, including ones added later.
      ..allowedTools = _allTools || _toolChoices.every(_tools.contains) ? null : {..._tools};
    var prompt = _prompt.text;
    // The Default persona's untouched built-in prompt stays "default" (it follows the language).
    if (_p.isDefault && prompt.trim() == l.defaultSystemPrompt.trim()) prompt = '';
    await widget.state.upsertPersona(_p, prompt: prompt.trim().isEmpty ? '' : prompt);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final s = widget.state;
    final providers = s.providers;
    final provider = providers.any((p) => p.id == _p.providerId) ? _p.providerId : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.persona == null ? l.personaAdd : l.personaEdit),
        actions: [
          TextButton(key: const ValueKey('persona-save'), onPressed: _save, child: Text(l.save)),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 84,
                child: TextField(
                  key: const ValueKey('persona-emoji'),
                  controller: _emoji,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22),
                  decoration: InputDecoration(labelText: l.personaEmoji),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const ValueKey('persona-name'),
                  controller: _name,
                  maxLength: kMaxPersonaNameChars,
                  decoration: InputDecoration(
                    labelText: l.personaName,
                    hintText: _p.isDefault ? l.personaDefaultName : null,
                    errorText: _nameError ? l.personaNameRequired : null,
                  ),
                  onChanged: (_) {
                    if (_nameError) setState(() => _nameError = false);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: const ValueKey('persona-provider'),
            initialValue: provider,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.personaProvider, helperText: l.personaProviderHint, helperMaxLines: 2),
            items: [
              DropdownMenuItem<String?>(value: null, child: Text(l.personaProviderAuto)),
              for (final pc in providers)
                DropdownMenuItem<String?>(value: pc.id, child: Text('${pc.name} · ${pc.model}', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _p.providerId = v),
          ),
          if (provider != null) ...[
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('persona-model'),
              controller: _model,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l.personaModel, hintText: l.personaModelHint),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('persona-prompt'),
            controller: _prompt,
            minLines: 4,
            maxLines: 12,
            maxLength: kMaxPersonaPromptChars,
            decoration: InputDecoration(labelText: l.personaPrompt, hintText: l.personaPromptHint, alignLabelWithHint: true),
          ),
          SwitchListTile(
            key: const ValueKey('persona-temp-switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(l.personaTemperature),
            subtitle: Text(_p.temperature == null ? l.personaTemperatureDefault : _p.temperature!.toStringAsFixed(1)),
            value: _p.temperature != null,
            onChanged: (on) => setState(() => _p.temperature = on ? 0.7 : null),
          ),
          if (_p.temperature != null)
            Slider(
              value: _p.temperature!,
              min: 0,
              max: 2,
              divisions: 20,
              label: _p.temperature!.toStringAsFixed(1),
              onChanged: (v) => setState(() => _p.temperature = v),
            ),
          const SizedBox(height: 4),
          ListTile(
            key: const ValueKey('persona-knowledge'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.menu_book_outlined),
            title: Text(l.kbTitle),
            subtitle: Text(widget.persona == null ? l.kbSaveFirst : l.kbSubtitle(s.kb.filesFor(_p.id).length)),
            trailing: const Icon(Icons.chevron_right),
            enabled: widget.persona != null,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => KnowledgePage(state: s, personaId: _p.id))),
          ),
          const SizedBox(height: 8),
          Text(l.personaTools, style: TextStyle(fontWeight: FontWeight.w600, color: pal.text)),
          const SizedBox(height: 4),
          Text(l.personaToolsHint, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6)),
          SwitchListTile(
            key: const ValueKey('persona-all-tools'),
            contentPadding: EdgeInsets.zero,
            title: Text(l.personaAllTools),
            value: _allTools,
            onChanged: (on) => setState(() {
              _allTools = on;
              if (on) _tools = {..._toolChoices};
            }),
          ),
          if (!_allTools)
            for (final t in _toolChoices)
              CheckboxListTile(
                key: ValueKey('persona-tool-$t'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                secondary: Icon(toolIcon(t), size: 20),
                title: Text(toolTitle(l, t)),
                subtitle: needsFreshConsent(t) ? Text(l.policyAsk, style: TextStyle(color: pal.muted, fontSize: 12)) : null,
                value: _tools.contains(t),
                onChanged: (v) => setState(() => v == true ? _tools.add(t) : _tools.remove(t)),
              ),
        ],
      ),
    );
  }
}
