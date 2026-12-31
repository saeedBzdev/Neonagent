import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../core/mcp.dart';
import '../core/net_guard.dart';
import '../l10n/app_localizations.dart';
import 'chat_page.dart' show confirm;
import 'motion.dart';
import 'settings_page.dart' show SectionTitle, SettingsGroup;
import 'theme.dart';
import 'tokens.dart';

/// Settings → MCP servers: remote tool servers the agent can use.
class McpServersPage extends StatelessWidget {
  final AppState state;
  const McpServersPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final presets = kMcpPresets.where((p) => !state.mcpServers.any((s) => s.presetId == p.id)).toList();
        return Scaffold(
          appBar: AppBar(title: Text(l.mcpServers)),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => editMcpServer(context, state, null),
            icon: const Icon(Icons.add),
            label: Text(l.mcpAdd),
          ),
          body: ListView(
            padding: EdgeInsets.only(bottom: 96 + MediaQuery.paddingOf(context).bottom),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(32, 4, 24, 4),
                child: Text(l.mcpHint, style: TextStyle(color: pal.muted, fontSize: 13.5, height: 1.7)),
              ),
              if (state.mcpServers.isEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(32, 20, 24, 0),
                  child: Text(l.mcpEmpty, style: TextStyle(color: pal.muted, fontSize: 14)),
                )
              else ...[
                const SizedBox(height: 12),
                SettingsGroup(children: [for (final s in state.mcpServers) McpServerTile(state: state, server: s)]),
              ],
              if (presets.isNotEmpty) ...[
                SectionTitle(l.mcpQuickAdd),
                SettingsGroup(
                  children: [
                    for (final p in presets)
                      ListTile(
                        leading: const IconTile(Icons.bolt_rounded),
                        title: Text(p.name),
                        subtitle: Text(p.id == 'keenable' ? l.mcpKeenableHint : p.url),
                        trailing: const Icon(Icons.add),
                        onTap: () => editMcpServer(
                          context,
                          state,
                          McpServerConfig(name: p.name, url: p.url, headerName: p.headerName, presetId: p.id),
                          isNew: true,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

String mcpStatusText(L l, McpStatus st, int offered) => switch (st.state) {
  McpState.connected => l.mcpConnected(offered),
  McpState.connecting => l.mcpConnecting,
  McpState.error => '${l.statusError}: ${st.error ?? ''}',
  McpState.off => l.mcpNotConnected,
};

class McpServerTile extends StatelessWidget {
  final AppState state;
  final McpServerConfig server;
  const McpServerTile({super.key, required this.state, required this.server});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final st = state.mcp.statusOf(server.id);
    final color = switch (st.state) {
      McpState.connected => pal.success,
      McpState.error => pal.error,
      _ => pal.muted,
    };
    return ListTile(
      leading: IconTile(Icons.extension_outlined, color: server.enabled ? null : pal.muted),
      title: Text(server.name),
      subtitle: Row(
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: server.enabled ? color : pal.line)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              server.enabled
                  ? [
                      mcpStatusText(l, st, state.mcp.offeredCount(server, builtIn: state.builtInToolNames)),
                      if (state.mcp.changedTools(server.id).isNotEmpty) l.mcpToolsChanged(state.mcp.changedTools(server.id).length),
                    ].join(' · ')
                  : l.mcpDisabled,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      trailing: Switch(
        value: server.enabled,
        onChanged: (v) {
          Haptics.tap();
          server.enabled = v;
          state.saveMcpServers();
          if (v) {
            state.mcp.connect(server);
          } else {
            state.mcp.disconnect(server.id);
          }
        },
      ),
      onTap: () => editMcpServer(context, state, server),
    );
  }
}

/// Add / edit sheet: name, URL, auth header + token (secure storage), Test.
Future<void> editMcpServer(BuildContext context, AppState state, McpServerConfig? server, {bool isNew = false}) async {
  final creating = server == null || isNew;
  final s = server ?? McpServerConfig(name: '', url: '');
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _McpEditor(state: state, server: s, creating: creating),
  );
}

class _McpEditor extends StatefulWidget {
  final AppState state;
  final McpServerConfig server;
  final bool creating;
  const _McpEditor({required this.state, required this.server, required this.creating});
  @override
  State<_McpEditor> createState() => _McpEditorState();
}

class _McpEditorState extends State<_McpEditor> {
  late final _name = TextEditingController(text: widget.server.name);
  late final _url = TextEditingController(text: widget.server.url);
  late final _header = TextEditingController(text: widget.server.headerName);
  final _token = TextEditingController();
  bool _hasToken = false;
  bool _testing = false;
  String? _result;
  bool _ok = false;

  @override
  void initState() {
    super.initState();
    widget.state.secrets.read(mcpSecretId(widget.server.id)).then((v) {
      if (mounted) setState(() => _hasToken = (v ?? '').isNotEmpty);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _header.dispose();
    _token.dispose();
    super.dispose();
  }

  bool get _valid {
    final u = Uri.tryParse(_url.text.trim());
    return _name.text.trim().isNotEmpty && u != null && u.host.isNotEmpty && insecureEndpointReason(u) == null;
  }

  /// Plain http to a non-local host: refused (the token would travel in clear text).
  bool get _insecure {
    final u = Uri.tryParse(_url.text.trim());
    return u != null && u.scheme == 'http' && u.host.isNotEmpty && insecureEndpointReason(u) != null;
  }

  Future<void> _apply() async {
    final s = widget.server
      ..name = _name.text.trim()
      ..url = _url.text.trim()
      ..headerName = _header.text.trim().isEmpty ? 'Authorization' : _header.text.trim();
    if (_token.text.trim().isNotEmpty) {
      await widget.state.secrets.write(mcpSecretId(s.id), _token.text.trim());
      if (mounted) setState(() => _hasToken = true);
    }
    if (!widget.state.mcpServers.contains(s)) widget.state.mcpServers.add(s);
    widget.state.mcp.disconnect(s.id);
    await widget.state.saveMcpServers();
  }

  Future<void> _test() async {
    if (!_valid) return;
    setState(() {
      _testing = true;
      _result = null;
    });
    await _apply();
    final err = await widget.state.mcp.connect(widget.server);
    if (!mounted) return;
    final l = L.of(context);
    setState(() {
      _testing = false;
      _ok = err == null;
      _result = err == null
          ? l.mcpConnected(widget.state.mcp.offeredCount(widget.server, builtIn: widget.state.builtInToolNames))
          : '${l.testFailed}: $err';
    });
    Haptics.tap();
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final st = widget.state.mcp.statusOf(widget.server.id);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.creating ? l.mcpAdd : l.mcpEdit, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: pal.text)),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: l.providerName),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: l.mcpUrl,
                helperText: l.mcpUrlHelp,
                helperMaxLines: 2,
                errorText: _insecure ? l.httpsRequired : null,
                errorMaxLines: 3,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _header,
              autocorrect: false,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l.mcpHeader, helperText: l.mcpHeaderHelp, helperMaxLines: 2),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _token,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l.mcpToken, helperText: _hasToken ? l.apiKeySaved : l.apiKeyHelp, helperMaxLines: 2),
            ),
            if (_hasToken)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () async {
                    await widget.state.secrets.delete(mcpSecretId(widget.server.id));
                    if (mounted) setState(() => _hasToken = false);
                  },
                  child: Text(l.removeKey, style: TextStyle(color: pal.error)),
                ),
              ),
            if (widget.state.mcp.changedTools(widget.server.id).isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                key: const ValueKey('mcp-changed'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: pal.warning.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l.mcpChangedHint, style: TextStyle(color: pal.text, fontSize: 13.5, height: 1.6)),
                    const SizedBox(height: 6),
                    SelectableText(
                      widget.state.mcp.changedTools(widget.server.id).join(', '),
                      textDirection: TextDirection.ltr,
                      style: TextStyle(color: pal.muted, fontFamily: 'monospace', fontSize: 12.5),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: () async {
                          Haptics.tap();
                          await widget.state.mcp.trustChanges(widget.server);
                          if (mounted) setState(() {});
                        },
                        child: Text(l.mcpTrustChanges),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_result != null) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(_ok ? Icons.check_circle_outline : Icons.error_outline, size: 18, color: _ok ? pal.success : pal.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_result!, style: TextStyle(color: pal.text, fontSize: 13.5))),
                ],
              ),
              if (_ok && st.tools.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 26, top: 6),
                  child: Text(
                    st.tools.map((t) => t.name).join(', '),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: pal.muted, fontSize: 12.5, fontFamily: 'monospace'),
                  ),
                ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                if (!widget.creating)
                  TextButton(
                    onPressed: () async {
                      final ok = await confirm(context, l.mcpDeleteQ, l.delete);
                      if (!ok) return;
                      await widget.state.deleteMcpServer(widget.server);
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: Text(l.delete, style: TextStyle(color: pal.error)),
                  ),
                const Spacer(),
                OutlinedButton(
                  onPressed: _valid && !_testing ? _test : null,
                  child: _testing
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l.test),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _valid
                      ? () async {
                          await _apply();
                          widget.state.mcp.connect(widget.server);
                          if (context.mounted) Navigator.pop(context);
                        }
                      : null,
                  child: Text(l.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
