/// Settings → Providers: list, reorder, editor and model picker.
library;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_state.dart';
import '../../core/llm.dart';
import '../../core/models.dart';
import '../../core/secrets.dart';
import '../../l10n/app_localizations.dart';
import '../chat/dialogs.dart';
import '../error_text.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'neon_auto_page.dart';

class ProvidersPage extends StatelessWidget {
  final AppState state;

  /// Opened from "Custom" in the chat's model picker: shows how to add your own API.
  final bool showGuide;
  const ProvidersPage({super.key, required this.state, this.showGuide = false});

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
              ? // Setup flow: with nothing configured yet, the suggestions lead.
                ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  children: [
                    if (showGuide) _OwnApiGuide(onAdd: () => _add(context)),
                    _SuggestedSection(
                      state: state,
                      onAdd: (preset) => editProvider(
                        context,
                        state,
                        ProviderConfig(name: preset.name, baseUrl: preset.baseUrl, model: preset.model, presetId: preset.id),
                        isNew: true,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 16),
                      child: Text(l.poolHint, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6)),
                    ),
                  ],
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  header: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (showGuide) _OwnApiGuide(onAdd: () => _add(context)),
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 16),
                        child: Text(l.poolHint, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6)),
                      ),
                    ],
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
                          // Lifted by a hairline edge and a small scale, not a heavy shadow.
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: pal.line.withValues(alpha: t), width: 1),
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
    final choice = await showSpringSheet<Object>(
      context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(l.presetsTitle, style: Theme.of(ctx).textTheme.titleLarge),
            ),
            if (state.neonAutoEntry == null)
              ListTile(
                key: const ValueKey('preset-neonauto'),
                leading: const IconTile(Icons.alt_route_rounded),
                title: Text(l.neonAutoName),
                subtitle: Text(l.neonAutoSubtitle, maxLines: 2),
                onTap: () => Navigator.pop(ctx, 'neonauto'),
              ),
            // Neon Free (Pollinations) is already part of Neon Auto's chain:
            // it is offered on its own only once Neon Auto is in the list.
            if (state.neonFreeEntry == null && state.neonAutoEntry != null)
              ListTile(
                key: const ValueKey('preset-neonfree'),
                leading: const IconTile(Icons.bolt_rounded),
                title: Text(kNeonFreePreset.name),
                subtitle: Text(l.neonFreeSubtitle, maxLines: 2),
                onTap: () => Navigator.pop(ctx, kNeonFreePreset),
              ),
            for (final pr in kPresets)
              ListTile(
                key: ValueKey('preset-${pr.id}'),
                leading: const IconTile(Icons.bolt),
                title: Text(pr.name),
                subtitle: Text(pr.model, textDirection: TextDirection.ltr, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(ctx, pr),
              ),
            ListTile(
              leading: const IconTile(Icons.add_link),
              title: Text(l.customProvider),
              subtitle: Text(l.customProviderSubtitle),
              onTap: () => Navigator.pop(ctx, 'custom'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'neonauto') {
      // Keyless router: nothing to fill in.
      await state.selectChatProvider(kNeonAutoPresetId);
      return;
    }
    if (choice == kNeonFreePreset) {
      // Keyless: nothing to fill in.
      await state.selectChatProvider(kNeonFreePresetId);
      return;
    }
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
      ProviderHealth.ok => (pal.success, l.statusOk),
      ProviderHealth.rateLimited => (pal.warning, l.statusRateLimited),
      ProviderHealth.error => (pal.error, l.statusError),
      ProviderHealth.unknown => (pal.muted, l.statusUnknown),
    };
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => provider.isNeonAuto
            ? Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NeonAutoPage(state: state)))
            : editProvider(context, state, provider),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 6, 14),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: pal.bg),
                child: Text(
                  '${index + 1}',
                  style: TextStyle(color: pal.muted, fontWeight: FontWeight.w500, fontSize: 13),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      provider.isNeonAuto ? l.neonAutoName : (provider.name.isEmpty ? provider.baseUrl : provider.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: pal.text, fontWeight: FontWeight.w500, fontSize: 15.5),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      provider.isNeonAuto ? l.neonAutoSubtitle : provider.model,
                      maxLines: provider.isNeonAuto ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: provider.isNeonAuto ? null : TextDirection.ltr,
                      style: TextStyle(color: pal.muted, fontSize: 12.5),
                    ),
                    if (!provider.isNeonAuto) const SizedBox(height: 8),
                    if (!provider.isNeonAuto)
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 2,
                            style: TextStyle(color: s.health == ProviderHealth.unknown ? pal.muted : pal.text, fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                    if (cooling)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 14, top: 2),
                        child: Text(l.coolingDown, maxLines: 2, style: TextStyle(color: pal.muted, fontSize: 12)),
                      ),
                    if (s.lastError != null && s.health != ProviderHealth.ok)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: ErrorDetailText(s.lastError!, key: ValueKey(s.lastError)),
                      ),
                  ],
                ),
              ),
              Switch(
                value: provider.enabled,
                onChanged: (v) {
                  Haptics.tap();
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
      var fetching = false;
      String? testMsg;
      var testOk = false;
      String? fetchMsg;
      List<String>? fetched;
      return StatefulBuilder(
        builder: (ctx, setD) {
          ProviderConfig draft() => ProviderConfig(id: p.id, name: name.text, baseUrl: base.text, model: model.text)..sanitize();
          final gemini = draft().isGemini;
          final suggestions = preset?.models.isNotEmpty == true ? preset!.models : (gemini ? kGeminiPreset.models : const <String>[]);
          final nonChat = looksLikeNonChatModel(cleanConfigText(model.text));

          Future<void> test() async {
            setD(() {
              testing = true;
              testMsg = null;
            });
            final k = cleanConfigText(key.text);
            if (k.isNotEmpty) await state.secrets.write(apiKeyId(p.id), k);
            final err = await state.testProvider(draft());
            setD(() {
              testing = false;
              testOk = err == null;
              testMsg = err == null ? l.testOk : '${l.testFailed}: $err';
            });
          }

          Future<void> fetch() async {
            setD(() {
              fetching = true;
              fetchMsg = null;
            });
            final k = cleanConfigText(key.text);
            if (k.isNotEmpty) await state.secrets.write(apiKeyId(p.id), k);
            try {
              final list = await state.fetchModels(draft());
              setD(() {
                fetching = false;
                fetched = list;
                fetchMsg = list.isEmpty ? l.noModelsFound : null;
              });
              if (list.isNotEmpty && ctx.mounted) {
                final picked = await pickModelSheet(ctx, list, current: cleanConfigText(model.text));
                if (picked != null) setD(() => model.text = picked);
              }
            } catch (e) {
              setD(() {
                fetching = false;
                fetchMsg = l.fetchModelsFailed(e.toString());
              });
            }
          }

          return AlertDialog(
            title: Text(isNew ? l.addProvider : l.editProvider),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      autocorrect: false,
                      onChanged: (_) => setD(() {}),
                      decoration: InputDecoration(labelText: l.baseUrl, helperText: l.baseUrlHelp),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: model,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      enableSuggestions: false,
                      onChanged: (_) => setD(() {}),
                      decoration: InputDecoration(
                        labelText: l.modelId,
                        errorText: nonChat ? l.nonChatModelWarning : null,
                        errorMaxLines: 4,
                      ),
                    ),
                    if (suggestions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final m in suggestions)
                              ChoiceChip(
                                label: Text(m, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12.5)),
                                selected: cleanConfigText(model.text) == m,
                                onSelected: (_) {
                                  Haptics.tap();
                                  setD(() => model.text = m);
                                },
                              ),
                          ],
                        ),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: fetching
                            ? null
                            : () async {
                                if (fetched != null && fetched!.isNotEmpty) {
                                  final picked = await pickModelSheet(ctx, fetched!, current: cleanConfigText(model.text));
                                  if (picked != null) setD(() => model.text = picked);
                                } else {
                                  await fetch();
                                }
                              },
                        icon: fetching
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.list_alt_rounded, size: 18),
                        label: Text(l.fetchModels),
                      ),
                    ),
                    if (fetchMsg != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: ErrorDetailText(fetchMsg!, key: ValueKey(fetchMsg)),
                      ),
                    if (gemini)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(l.geminiImageHint, style: TextStyle(color: context.pal.muted, fontSize: 12, height: 1.5)),
                      ),
                    const SizedBox(height: 4),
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
                        child: testOk
                            ? Text(testMsg!, style: TextStyle(color: context.pal.success, fontSize: 13))
                            : ErrorDetailText(
                                testMsg!,
                                key: ValueKey(testMsg),
                                collapsedLines: 6,
                                style: TextStyle(color: context.pal.error, fontSize: 13, height: 1.5),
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
                  child: Text(l.delete, style: TextStyle(color: context.pal.error)),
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
    ..name = name.text
    ..baseUrl = base.text
    ..model = model.text
    ..sanitize();
  final k = cleanConfigText(key.text);
  if (k.isNotEmpty) await state.secrets.write(apiKeyId(p.id), k);
  if (isNew) state.providers.add(p);
  // Edited (maybe a new key): Neon Auto may use it again right away.
  state.autoRouter.reset(p.id);
  await state.saveProviders();
}

/// A searchable list of model ids from `GET /models`; returns the one tapped.
Future<String?> pickModelSheet(BuildContext context, List<String> models, {String current = ''}) {
  final l = L.of(context);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      var q = '';
      return StatefulBuilder(
        builder: (ctx, setS) {
          final shown = q.isEmpty ? models : models.where((m) => m.toLowerCase().contains(q.toLowerCase())).toList();
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(ctx).height * .7,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: TextField(
                        autofocus: false,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(labelText: l.filterModels, prefixIcon: const Icon(Icons.search)),
                        onChanged: (v) => setS(() => q = v.trim()),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: shown.length,
                        itemBuilder: (ctx, i) {
                          final m = shown[i];
                          return ListTile(
                            dense: true,
                            selected: m == current,
                            title: Text(m, textDirection: TextDirection.ltr),
                            trailing: looksLikeNonChatModel(m) ? Icon(Icons.image_outlined, size: 18, color: ctx.pal.muted) : null,
                            onTap: () => Navigator.pop(ctx, m),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}


/// How to add your own API (from "Custom" in the chat's model picker).
class _OwnApiGuide extends StatelessWidget {
  final VoidCallback onAdd;
  const _OwnApiGuide({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    return Card(
      key: const ValueKey('own-api-guide'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.ownApiGuideTitle, style: TextStyle(color: pal.text, fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 8),
            Text(l.ownApiGuide, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.7)),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: Text(l.addProvider)),
            ),
          ],
        ),
      ),
    );
  }
}

/// One-line benefit per suggested preset, localized (the preset list itself
/// lives in models.dart and must stay const).
String _benefitOf(L l, String presetId) => switch (presetId) {
  'gemini' => l.benefitGemini,
  'groq' => l.benefitGroq,
  'deepseek' => l.benefitDeepseek,
  _ => l.benefitOpenrouter,
};

/// "Suggested models": curated real providers (free tier or very cheap) for
/// users without a key. Each card shows the benefit, a Get key link that
/// opens the provider's key page, and model chips that prefill the editor.
/// BYOK throughout: nothing is proxied or hosted, the key stays on device.
class _SuggestedSection extends StatelessWidget {
  final AppState state;
  final ValueChanged<ProviderPreset> onAdd;
  const _SuggestedSection({required this.state, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    // Hide a suggestion once that provider is already in the pool.
    final added = state.providers.map((p) => p.presetId).toSet();
    final items = kSuggestedPresets.where((p) => !added.contains(p.id)).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.suggestedModels, style: TextStyle(color: pal.text, fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 4),
          Text(l.suggestedHint, style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.6)),
          const SizedBox(height: 10),
          for (final pr in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EnterFade(
                child: Card(
                  key: ValueKey('suggested-${pr.id}'),
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(pr.name, style: TextStyle(color: pal.text, fontWeight: FontWeight.w600, fontSize: 15)),
                                  const SizedBox(height: 2),
                                  Text(_benefitOf(l, pr.id), style: TextStyle(color: pal.muted, fontSize: 12.5)),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () async {
                                Haptics.tap();
                                final url = Uri.tryParse(pr.docs);
                                if (url != null) await launchUrl(url, mode: LaunchMode.externalApplication);
                              },
                              icon: const Icon(Icons.open_in_new, size: 16),
                              label: Text(l.getKey),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 2, bottom: 4),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final model in pr.models)
                                ActionChip(
                                  label: Text(model, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12.5)),
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    Haptics.tap();
                                    onAdd(pr);
                                  },
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          // Nothing after the last suggestion: the list ends quietly.
        ],
      ),
    );
  }
}
