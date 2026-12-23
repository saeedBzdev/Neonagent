import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../core/llm.dart';
import '../core/models.dart';
import '../core/secrets.dart';
import '../l10n/app_localizations.dart';
import 'chat_page.dart' show confirm, toolIcon;
import 'motion.dart';
import 'theme.dart';

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
    child: Text(
      text,
      style: TextStyle(color: context.pal.accent, fontWeight: FontWeight.w700, fontSize: 13),
    ),
  );
}

/// Inset grouped list: related rows share one rounded card, separated by
/// hairlines that start after the leading icon.
class SettingsGroup extends StatelessWidget {
  final List<Widget> children;
  const SettingsGroup({super.key, required this.children});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) Divider(height: 1, indent: 56, color: pal.line), children[i]],
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  final AppState state;
  const SettingsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final st = state.settings;
        void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
        return Scaffold(
          appBar: AppBar(title: Text(l.settings)),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              SectionTitle(l.language),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: PillSwitch<String>(
                  options: [('system', l.langSystem), ('fa', 'فارسی'), ('en', 'English')],
                  value: st.language,
                  onChanged: (v) {
                    st.language = v;
                    state.saveSettings();
                  },
                ),
              ),
              SectionTitle(l.theme),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: PillSwitch<String>(
                  options: [('neon', l.themeNeon), ('amoled', l.themeAmoled), ('light', l.themeLight)],
                  value: st.theme,
                  onChanged: (v) {
                    st.theme = v;
                    state.saveSettings();
                  },
                ),
              ),
              SectionTitle(l.agent),
              SettingsGroup(
                children: [
                  ListTile(
                    leading: const Icon(Icons.hub_outlined),
                    title: Text(l.providers),
                    subtitle: Text(l.providersSubtitle(state.providers.where((p) => p.enabled).length)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(ProvidersPage(state: state)),
                  ),
                  ListTile(
                    leading: const Icon(Icons.shield_outlined),
                    title: Text(l.toolPermissions),
                    subtitle: Text(l.toolPermissionsSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(PermissionsPage(state: state)),
                  ),
                  ListTile(
                    leading: const Icon(Icons.image_outlined),
                    title: Text(l.imageGen),
                    subtitle: Text(
                      state.imageGenConfig() == null
                          ? l.imageGenOff
                          : '${state.imageGenConfig()!.provider.name} · ${state.imageGenConfig()!.model}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(ImageGenPage(state: state)),
                  ),
                  ListTile(
                    leading: const Icon(Icons.notes),
                    title: Text(l.systemPrompt),
                    subtitle: Text(
                      st.systemPrompt.trim().isEmpty ? l.systemPromptDefault : st.systemPrompt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () => _editPrompt(context),
                  ),
                  ListTile(
                    leading: const Icon(Icons.repeat),
                    title: Text(l.maxSteps),
                    subtitle: Slider(
                      value: st.maxSteps.toDouble(),
                      min: 1,
                      max: 30,
                      divisions: 29,
                      label: '${st.maxSteps}',
                      onChanged: (v) {
                        st.maxSteps = v.round();
                        state.saveSettings();
                      },
                    ),
                    trailing: Text(
                      '${st.maxSteps}',
                      style: TextStyle(color: pal.text, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              SectionTitle(l.connections),
              SettingsGroup(
                children: [
                  ListTile(
                    leading: const Icon(Icons.dns_outlined),
                    title: Text(l.sshHosts),
                    subtitle: Text(l.sshHostsSubtitle(state.sshHosts.length)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(SshHostsPage(state: state)),
                  ),
                  ListTile(
                    leading: const Icon(Icons.phone_android),
                    title: Text(l.phoneControl),
                    subtitle: Text(l.phoneControlSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(PhoneControlPage(state: state)),
                  ),
                ],
              ),
              SectionTitle(l.about),
              SettingsGroup(
                children: [
                  ListTile(leading: const Icon(Icons.privacy_tip_outlined), title: Text(l.privacyTitle), subtitle: Text(l.privacyBody)),
                  ListTile(leading: const Icon(Icons.info_outline), title: const Text('Neon Agent'), subtitle: Text(l.version('0.1.3'))),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editPrompt(BuildContext context) async {
    final l = L.of(context);
    final st = state.settings;
    final c = TextEditingController(text: st.systemPrompt.trim().isEmpty ? l.defaultSystemPrompt : st.systemPrompt);
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.systemPrompt),
        content: SizedBox(width: 520, child: TextField(controller: c, minLines: 6, maxLines: 14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(l.resetDefault)),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l.save)),
        ],
      ),
    );
    if (r == null) return;
    // Storing the unchanged default as "custom" would pin it to one language.
    st.systemPrompt = r.trim() == l.defaultSystemPrompt.trim() ? '' : r;
    await state.saveSettings();
  }
}

// --------------------------------------------------------------------------- image generation

/// Picks which configured provider (and image model) the generate_image tool
/// uses. The API key is that provider's key.
class ImageGenPage extends StatefulWidget {
  final AppState state;
  const ImageGenPage({super.key, required this.state});
  @override
  State<ImageGenPage> createState() => _ImageGenPageState();
}

class _ImageGenPageState extends State<ImageGenPage> {
  late final TextEditingController _model = TextEditingController(text: widget.state.settings.imageModel);

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  void _setModel(String v) {
    widget.state.settings.imageModel = v.trim();
    widget.state.saveSettings();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final st = state.settings;
        final selected = state.providers.any((p) => p.id == st.imageProviderId) ? st.imageProviderId : null;
        Widget option(String? id, String title, String? subtitle) {
          final on = selected == id;
          return ListTile(
            selected: on,
            leading: Icon(on ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: on ? pal.accent : pal.muted),
            title: Text(title),
            subtitle: subtitle == null
                ? null
                : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr),
            onTap: () {
              Haptics.tap();
              st.imageProviderId = id;
              state.saveSettings();
            },
          );
        }

        return Scaffold(
          appBar: AppBar(title: Text(l.imageGen)),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text(l.imageGenHint, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6)),
              ),
              SectionTitle(l.imageGenProvider),
              SettingsGroup(
                children: [option(null, l.imageGenOff, null), for (final pc in state.providers) option(pc.id, pc.name, pc.baseUrl)],
              ),
              SectionTitle(l.imageGenModel),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _model,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: l.imageGenModel, helperText: l.imageGenModelHelp),
                  onChanged: _setModel,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final m in const ['gpt-image-1', 'dall-e-3', 'flux-schnell'])
                      ActionChip(
                        label: Text(m, textDirection: TextDirection.ltr),
                        onPressed: () {
                          _model.text = m;
                          _setModel(m);
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// --------------------------------------------------------------------------- providers

class ProvidersPage extends StatelessWidget {
  final AppState state;
  const ProvidersPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        return Scaffold(
          appBar: AppBar(title: Text(l.providers)),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _add(context),
            icon: const Icon(Icons.add),
            label: Text(l.addProvider),
          ),
          body: state.providers.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      l.providersEmpty,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: pal.muted, height: 1.7),
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  header: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 4, 6, 10),
                    child: Text(l.poolHint, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6)),
                  ),
                  itemCount: state.providers.length,
                  onReorderStart: (_) => Haptics.threshold(),
                  onReorderEnd: (_) => Haptics.tap(),
                  proxyDecorator: (child, index, anim) => AnimatedBuilder(
                    animation: anim,
                    builder: (context, child) {
                      final t = Curves.easeOutCubic.transform(anim.value);
                      return Transform.scale(
                        scale: 1 + .03 * t,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: Neon.cyan.withValues(alpha: .25 * t),
                                blurRadius: 24 * t,
                              ),
                            ],
                          ),
                          child: child,
                        ),
                      );
                    },
                    child: Material(type: MaterialType.transparency, child: child),
                  ),
                  onReorderItem: (a, b) {
                    final p = state.providers.removeAt(a);
                    state.providers.insert(b, p);
                    state.saveProviders();
                  },
                  itemBuilder: (context, i) {
                    final p = state.providers[i];
                    return Padding(
                      key: ValueKey(p.id),
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ProviderTile(state: state, provider: p, index: i),
                    );
                  },
                ),
        );
      },
    );
  }

  Future<void> _add(BuildContext context) async {
    final l = L.of(context);
    final choice = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(l.presetsTitle, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            for (final pr in kPresets)
              ListTile(
                leading: const Icon(Icons.bolt),
                title: Text(pr.name),
                subtitle: Text(pr.model, textDirection: TextDirection.ltr, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(ctx, pr),
              ),
            ListTile(
              leading: const Icon(Icons.add_link),
              title: Text(l.customProvider),
              subtitle: Text(l.customProviderSubtitle),
              onTap: () => Navigator.pop(ctx, 'custom'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    final p = choice is ProviderPreset
        ? ProviderConfig(name: choice.name, baseUrl: choice.baseUrl, model: choice.model, presetId: choice.id)
        : ProviderConfig(name: '', baseUrl: 'https://', model: '');
    await editProvider(context, state, p, isNew: true);
  }
}

class ProviderTile extends StatelessWidget {
  final AppState state;
  final ProviderConfig provider;
  final int index;
  const ProviderTile({super.key, required this.state, required this.provider, required this.index});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final s = state.pool.statusOf(provider.id);
    final cooling = s.cooldownUntil != null && s.cooldownUntil!.isAfter(DateTime.now());
    final (color, label) = switch (s.health) {
      ProviderHealth.ok => (Neon.green, l.statusOk),
      ProviderHealth.rateLimited => (Neon.orange, l.statusRateLimited),
      ProviderHealth.error => (Neon.red, l.statusError),
      ProviderHealth.unknown => (pal.muted, l.statusUnknown),
    };
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => editProvider(context, state, provider),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 4, 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: pal.accent.withValues(alpha: .15),
                child: Text(
                  '${index + 1}',
                  style: TextStyle(color: pal.accent, fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      provider.name.isEmpty ? provider.baseUrl : provider.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: pal.text, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      provider.model,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(color: pal.muted, fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(label, maxLines: 2, style: TextStyle(color: color, fontSize: 12)),
                        ),
                      ],
                    ),
                    if (cooling)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 14, top: 2),
                        child: Text(l.coolingDown, maxLines: 2, style: TextStyle(color: color.withValues(alpha: .8), fontSize: 11.5)),
                      ),
                    if (s.lastError != null && s.health != ProviderHealth.ok)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          s.lastError!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: pal.muted, fontSize: 11),
                        ),
                      ),
                  ],
                ),
              ),
              Switch(
                value: provider.enabled,
                onChanged: (v) {
                  provider.enabled = v;
                  state.saveProviders();
                },
              ),
              ReorderableDragStartListener(
                index: index,
                child: Icon(Icons.drag_handle, color: pal.muted),
              ),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> editProvider(BuildContext context, AppState state, ProviderConfig p, {bool isNew = false}) async {
  final l = L.of(context);
  final name = TextEditingController(text: p.name);
  final base = TextEditingController(text: p.baseUrl);
  final model = TextEditingController(text: p.model);
  final key = TextEditingController();
  final hasKey = (await state.secrets.read(apiKeyId(p.id)))?.isNotEmpty ?? false;
  final preset = kPresets.where((e) => e.id == p.presetId).firstOrNull;
  if (!context.mounted) return;
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) {
      var testing = false;
      String? testMsg;
      return StatefulBuilder(
        builder: (ctx, setD) {
          Future<void> test() async {
            setD(() {
              testing = true;
              testMsg = null;
            });
            if (key.text.isNotEmpty) await state.secrets.write(apiKeyId(p.id), key.text.trim());
            final tmp = ProviderConfig(id: p.id, name: name.text, baseUrl: base.text, model: model.text);
            final err = await state.testProvider(tmp);
            setD(() {
              testing = false;
              testMsg = err == null ? l.testOk : '${l.testFailed}: $err';
            });
          }

          return AlertDialog(
            title: Text(isNew ? l.addProvider : l.editProvider),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: name,
                      decoration: InputDecoration(labelText: l.providerName),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: base,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(labelText: l.baseUrl, helperText: l.baseUrlHelp),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: model,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(labelText: l.modelId),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: key,
                      obscureText: true,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: l.apiKey,
                        helperText: hasKey ? l.apiKeySaved : (preset?.keyOptional == true ? l.apiKeyOptional : l.apiKeyHelp),
                        helperMaxLines: 2,
                      ),
                    ),
                    if (preset != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: SelectableText(l.getKeyAt(preset.docs), style: TextStyle(color: context.pal.muted, fontSize: 12)),
                      ),
                    if (testing) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
                    if (testMsg != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(testMsg!, style: TextStyle(color: testMsg == l.testOk ? Neon.green : Neon.red, fontSize: 13)),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              if (!isNew)
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'delete'),
                  child: Text(l.delete, style: const TextStyle(color: Neon.red)),
                ),
              TextButton(onPressed: testing ? null : test, child: Text(l.test)),
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
              FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text(l.save)),
            ],
          );
        },
      );
    },
  );
  if (r == 'delete') {
    if (context.mounted && await confirm(context, l.deleteProviderQ, l.delete)) await state.deleteProvider(p);
    return;
  }
  if (r != 'save') {
    if (isNew) await state.secrets.delete(apiKeyId(p.id)); // a key typed for "test" only
    return;
  }
  p
    ..name = name.text.trim()
    ..baseUrl = base.text.trim()
    ..model = model.text.trim();
  if (key.text.trim().isNotEmpty) await state.secrets.write(apiKeyId(p.id), key.text.trim());
  if (isNew) state.providers.add(p);
  await state.saveProviders();
}

// --------------------------------------------------------------------------- permissions

class PermissionsPage extends StatelessWidget {
  final AppState state;
  const PermissionsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        return Scaffold(
          appBar: AppBar(title: Text(l.toolPermissions)),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(l.permissionsHint, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6)),
              ),
              for (final t in kToolNames)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(toolIcon(t), size: 18, color: pal.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  l.toolLabel(t),
                                  style: TextStyle(color: pal.text, fontWeight: FontWeight.w600),
                                ),
                              ),
                              Text(
                                t,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(color: pal.muted, fontSize: 11, fontFamily: 'monospace'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          PillSwitch<ToolPolicy>(
                            dense: true,
                            options: [(ToolPolicy.allow, l.policyAllow), (ToolPolicy.ask, l.policyAsk), (ToolPolicy.deny, l.policyDeny)],
                            value: state.settings.policyFor(t),
                            onChanged: (v) {
                              state.settings.policies[t] = v;
                              state.saveSettings();
                            },
                          ),
                        ],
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
}

// --------------------------------------------------------------------------- ssh

class SshHostsPage extends StatelessWidget {
  final AppState state;
  const SshHostsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        return Scaffold(
          appBar: AppBar(title: Text(l.sshHosts)),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(context, SshHost(label: '', host: '', user: ''), isNew: true),
            icon: const Icon(Icons.add),
            label: Text(l.addHost),
          ),
          body: state.sshHosts.isEmpty
              ? Center(
                  child: Text(l.sshEmpty, style: TextStyle(color: pal.muted)),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  children: [
                    for (final h in state.sshHosts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            leading: Icon(h.useKey ? Icons.vpn_key_outlined : Icons.password),
                            title: Text(h.label),
                            subtitle: Text('${h.user}@${h.host}:${h.port}', textDirection: TextDirection.ltr),
                            trailing: const Icon(Icons.edit_outlined),
                            onTap: () => _edit(context, h),
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }

  Future<void> _edit(BuildContext context, SshHost h, {bool isNew = false}) async {
    final l = L.of(context);
    final label = TextEditingController(text: h.label);
    final host = TextEditingController(text: h.host);
    final port = TextEditingController(text: '${h.port}');
    final user = TextEditingController(text: h.user);
    final secret = TextEditingController();
    final pass = TextEditingController();
    var useKey = h.useKey;
    final has = (await state.secrets.read(sshSecretId(h.id)))?.isNotEmpty ?? false;
    if (!context.mounted) return;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isNew ? l.addHost : l.editHost),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: label,
                    decoration: InputDecoration(labelText: l.hostLabel),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: host,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: l.hostAddress),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: user,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(labelText: l.username),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: port,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(labelText: l.port),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  PillSwitch<bool>(
                    options: [(false, l.authPassword), (true, l.authKey)],
                    value: useKey,
                    onChanged: (v) => setD(() => useKey = v),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: secret,
                    obscureText: !useKey,
                    minLines: useKey ? 3 : 1,
                    maxLines: useKey ? 6 : 1,
                    textDirection: TextDirection.ltr,
                    style: useKey ? const TextStyle(fontFamily: 'monospace', fontSize: 11) : null,
                    decoration: InputDecoration(labelText: useKey ? l.privateKey : l.password, helperText: has ? l.secretSaved : null),
                  ),
                  if (useKey) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: pass,
                      obscureText: true,
                      decoration: InputDecoration(labelText: l.keyPassphrase),
                    ),
                  ],
                  if (h.hostKeyFingerprint != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${l.hostKey}: ${h.hostKeyFingerprint}',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(color: context.pal.muted, fontSize: 11),
                            ),
                          ),
                          TextButton(onPressed: () => Navigator.pop(ctx, 'forgetkey'), child: Text(l.forget)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            if (!isNew)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'delete'),
                child: Text(l.delete, style: const TextStyle(color: Neon.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text(l.save)),
          ],
        ),
      ),
    );
    if (r == 'delete') {
      await state.deleteSshHost(h);
      return;
    }
    if (r == 'forgetkey') {
      h.hostKeyFingerprint = null;
      await state.saveSshHosts();
      return;
    }
    if (r != 'save') return;
    h
      ..label = label.text.trim().isEmpty ? host.text.trim() : label.text.trim()
      ..host = host.text.trim()
      ..port = int.tryParse(port.text.trim()) ?? 22
      ..user = user.text.trim()
      ..useKey = useKey;
    if (secret.text.isNotEmpty) await state.secrets.write(sshSecretId(h.id), secret.text);
    if (useKey && pass.text.isNotEmpty) await state.secrets.write(sshPassphraseId(h.id), pass.text);
    if (isNew) state.sshHosts.add(h);
    await state.saveSshHosts();
  }
}

// --------------------------------------------------------------------------- phone control

class PhoneControlPage extends StatefulWidget {
  final AppState state;
  const PhoneControlPage({super.key, required this.state});
  @override
  State<PhoneControlPage> createState() => _PhoneControlPageState();
}

class _PhoneControlPageState extends State<PhoneControlPage> with WidgetsBindingObserver {
  bool? enabled;
  final _add = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _add.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    bool v;
    try {
      v = await widget.state.native.a11yEnabled();
    } catch (_) {
      v = false;
    }
    if (mounted) setState(() => enabled = v);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final st = widget.state.settings;
    return Scaffold(
      appBar: AppBar(title: Text(l.phoneControl)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          Card(
            child: ListTile(
              leading: Icon(
                enabled == true ? Icons.check_circle : Icons.accessibility_new,
                color: enabled == true ? Neon.green : Neon.orange,
              ),
              title: Text(enabled == true ? l.a11yOn : l.a11yOff),
              subtitle: Text(l.a11yExplain),
              trailing: TextButton(onPressed: () => widget.state.native.openA11ySettings(), child: Text(l.open)),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(l.phoneSafety, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.7)),
          ),
          SectionTitle(l.denyList),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(l.denyListHint, style: TextStyle(color: pal.muted, fontSize: 12, height: 1.6)),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final d in st.denyList)
                InputChip(
                  label: Text(d, textDirection: TextDirection.ltr),
                  onDeleted: () {
                    setState(() => st.denyList.remove(d));
                    widget.state.saveSettings();
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _add,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(hintText: l.denyAddHint),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: l.add,
                onPressed: () {
                  final v = _add.text.trim();
                  if (v.isEmpty || st.denyList.contains(v)) return;
                  setState(() => st.denyList.add(v));
                  _add.clear();
                  widget.state.saveSettings();
                },
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () {
                setState(() => st.denyList = List.of(kDefaultDenyList));
                widget.state.saveSettings();
              },
              icon: const Icon(Icons.restore),
              label: Text(l.resetDefault),
            ),
          ),
        ],
      ),
    );
  }
}
