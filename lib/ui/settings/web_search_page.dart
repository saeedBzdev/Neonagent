/// Settings → Web search (API keys, Neon proxy).
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../l10n/app_localizations.dart';
import '../../tools/web/web_common.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'settings_widgets.dart';

/// Which search API keys are saved, read from secure storage.
Future<List<String>> savedSearchKeys(AppState state) async => [
  for (final (id, name) in const [(kKeenableKeyId, 'Keenable'), (kBraveSearchKeyId, 'Brave'), (kTavilyKeyId, 'Tavily')])
    if (((await state.secrets.read(id)) ?? '').trim().isNotEmpty) name,
];

class WebSearchRow extends StatelessWidget {
  final AppState state;
  final VoidCallback onTap;
  const WebSearchRow({super.key, required this.state, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return FutureBuilder<List<String>>(
      future: savedSearchKeys(state),
      builder: (context, snap) {
        final keys = snap.data ?? const <String>[];
        return ListTile(
          leading: const IconTile(Icons.travel_explore),
          title: Text(l.webSearch),
          subtitle: Text(keys.contains('Keenable') ? l.webSearchKeenableOwn : l.webSearchKeenable),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        );
      },
    );
  }
}

/// Optional Brave Search / Tavily API keys for web_search, kept in secure
/// storage. With a key the tool asks that API first, then the free engines.
class WebSearchPage extends StatefulWidget {
  final AppState state;
  const WebSearchPage({super.key, required this.state});
  @override
  State<WebSearchPage> createState() => _WebSearchPageState();
}

class _WebSearchPageState extends State<WebSearchPage> {
  List<String> _saved = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final v = await savedSearchKeys(widget.state);
    if (mounted) setState(() => _saved = v);
  }

  Future<void> _edit(String id, String name, String docs) async {
    final l = L.of(context);
    final has = _saved.contains(name);
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(switch (name) {
          'Keenable' => l.searchKeyKeenable,
          'Brave' => l.searchKeyBrave,
          _ => l.searchKeyTavily,
        }),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: c,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: l.apiKey, helperText: has ? l.apiKeySaved : l.apiKeyHelp, helperMaxLines: 2),
              ),
              const SizedBox(height: 12),
              SelectableText(l.getKeyAt(docs), style: TextStyle(color: context.pal.muted, fontSize: 12.5)),
            ],
          ),
        ),
        actions: [
          if (has)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'remove'),
              child: Text(l.removeKey, style: TextStyle(color: context.pal.error)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text(l.save)),
        ],
      ),
    );
    // Not disposed here: the dialog's exit animation still shows the field.
    final v = c.text.trim();
    if (r == 'remove') {
      await widget.state.secrets.delete(id);
    } else if (r == 'save' && v.isNotEmpty) {
      await widget.state.secrets.write(id, v);
    } else {
      return;
    }
    await _load();
    widget.state.saveSettings(); // refreshes the Settings row
  }

  Future<void> _editProxy() async {
    final l = L.of(context);
    final st = widget.state.settings;
    final c = TextEditingController(text: st.searchProxyUrl);
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.searchProxy),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: c,
            autocorrect: false,
            keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(hintText: kKeenableProxyUrl, helperText: l.searchProxyHelp, helperMaxLines: 3),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(l.resetDefault)),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l.save)),
        ],
      ),
    );
    if (r == null) return;
    final v = r.trim();
    if (v.isNotEmpty && !(Uri.tryParse(v)?.isScheme('https') ?? false) && !(Uri.tryParse(v)?.isScheme('http') ?? false)) return;
    st.searchProxyUrl = v == kKeenableProxyUrl ? '' : v;
    await widget.state.saveSettings();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    Widget row(String id, String name, String title, String docs, {Widget? badge}) => ListTile(
      leading: const IconTile(Icons.key_rounded),
      title: Row(
        children: [
          Flexible(child: Text(title)),
          if (badge != null) ...[const SizedBox(width: 8), badge],
        ],
      ),
      subtitle: Text(_saved.contains(name) ? l.keySet : l.keyNotSet),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _edit(id, name, docs),
    );
    final proxy = widget.state.settings.searchProxyUrl;
    return Scaffold(
      appBar: AppBar(title: Text(l.webSearch)),
      body: ListView(
        padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(32, 4, 24, 4),
            child: Text(l.webSearchHint, style: TextStyle(color: pal.muted, fontSize: 13.5, height: 1.7)),
          ),
          SectionTitle(l.searchEngineKeenable),
          SettingsGroup(
            children: [
              row(
                kKeenableKeyId,
                'Keenable',
                l.searchKeyKeenable,
                'https://keenable.ai',
                badge: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: pal.accentSoft, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    l.recommended,
                    style: TextStyle(color: pal.accent, fontSize: 11.5, fontWeight: FontWeight.w500),
                  ),
                ),
              ),
            ],
          ),
          SectionTitle(l.otherSearchKeys),
          SettingsGroup(
            children: [
              row(kBraveSearchKeyId, 'Brave', l.searchKeyBrave, 'https://api-dashboard.search.brave.com'),
              row(kTavilyKeyId, 'Tavily', l.searchKeyTavily, 'https://app.tavily.com'),
            ],
          ),
          SectionTitle(l.advanced),
          SettingsGroup(
            children: [
              ListTile(
                leading: const IconTile(Icons.alt_route_rounded),
                title: Text(l.searchProxy),
                subtitle: Text(
                  proxy.isEmpty ? l.searchProxyDefault : proxy,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: proxy.isEmpty ? null : TextDirection.ltr,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _editProxy,
              ),
              SwitchListTile(
                key: const ValueKey('use-search-proxy'),
                secondary: const Icon(Icons.shield_outlined),
                title: Text(l.useSearchProxy),
                subtitle: Text(l.useSearchProxyHint, style: const TextStyle(height: 1.6)),
                isThreeLine: true,
                value: widget.state.settings.useSearchProxy,
                onChanged: (v) async {
                  Haptics.tap();
                  setState(() => widget.state.settings.useSearchProxy = v);
                  await widget.state.saveSettings();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
