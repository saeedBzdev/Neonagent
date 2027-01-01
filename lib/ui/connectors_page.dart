import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_state.dart';
import '../core/connectors_catalog.dart';
import '../core/mcp.dart';
import '../core/mcp_oauth.dart';
import '../l10n/app_localizations.dart';
import 'chat_page.dart' show confirm;
import 'mcp_page.dart' show editMcpServer, McpServerTile, mcpStatusText;
import 'motion.dart';
import 'settings/settings_widgets.dart' show SectionTitle, SettingsGroup;
import 'theme.dart';
import 'tokens.dart';

/// Icon-key → Material glyph. One rounded `IconTile` style for every card;
/// unknown keys fall back to the category icon, then to the generic one.
const kConnectorIcons = <String, IconData>{
  // categories
  'featured': Icons.star_rounded,
  'work': Icons.work_outline,
  'dev': Icons.terminal,
  'data': Icons.storage,
  'finance': Icons.payments,
  'media': Icons.search,
  'maps': Icons.map,
  'comm': Icons.chat_bubble_outline,
  'util': Icons.handyman,
  // per-connector keys
  'wiki': Icons.book, 'bug_report': Icons.bug_report, 'checklist': Icons.checklist,
  'assignment': Icons.assignment, 'task_alt': Icons.task_alt, 'view_kanban': Icons.view_kanban,
  'table_chart': Icons.table_chart, 'groups': Icons.groups, 'folder': Icons.folder,
  'folder_shared': Icons.folder_shared, 'event': Icons.event, 'event_available': Icons.event_available,
  'mic': Icons.mic, 'edit_note': Icons.edit_note, 'business_center': Icons.business_center,
  'support_agent': Icons.support_agent, 'draw': Icons.draw, 'schema': Icons.schema,
  'gesture': Icons.gesture, 'palette': Icons.palette, 'web': Icons.web, 'language': Icons.language,
  'podcasts': Icons.podcasts, 'code': Icons.code, 'merge_type': Icons.merge_type, 'build': Icons.build,
  'api': Icons.api, 'restart_alt': Icons.restart_alt, 'description': Icons.description,
  'menu_book': Icons.menu_book, 'cloud': Icons.cloud, 'dns': Icons.dns,
  'travel_explore': Icons.travel_explore, 'filter_drama': Icons.filter_drama, 'school': Icons.school,
  'phone_android': Icons.phone_android, 'storage': Icons.storage, 'train': Icons.train,
  'rocket_launch': Icons.rocket_launch, 'report': Icons.report, 'security': Icons.security,
  'memory': Icons.memory, 'table_rows': Icons.table_rows, 'query_stats': Icons.query_stats,
  'insights': Icons.insights, 'monitor_heart': Icons.monitor_heart, 'bubble_chart': Icons.bubble_chart,
  'analytics': Icons.analytics, 'notification_important': Icons.notification_important,
  'notifications_active': Icons.notifications_active, 'emergency': Icons.emergency,
  'fact_check': Icons.fact_check, 'biotech': Icons.biotech, 'smart_toy': Icons.smart_toy,
  'copyright': Icons.copyright, 'verified': Icons.verified, 'payment': Icons.payment,
  'paid': Icons.paid, 'storefront': Icons.storefront, 'currency_exchange': Icons.currency_exchange,
  'candlestick_chart': Icons.candlestick_chart, 'account_balance_wallet': Icons.account_balance_wallet,
  'receipt_long': Icons.receipt_long, 'local_police': Icons.local_police, 'gavel': Icons.gavel,
  'show_chart': Icons.show_chart, 'search': Icons.search, 'local_fire_department': Icons.local_fire_department,
  'precision_manufacturing': Icons.precision_manufacturing, 'phishing': Icons.phishing,
  'visibility': Icons.visibility, 'anchor': Icons.anchor, 'rss_feed': Icons.rss_feed,
  'ads_click': Icons.ads_click, 'health_and_safety': Icons.health_and_safety,
  'insert_chart': Icons.insert_chart, 'leaderboard': Icons.leaderboard, 'speed': Icons.speed,
  'trending_up': Icons.trending_up, 'domain': Icons.domain, 'help_center': Icons.help_center,
  'public': Icons.public, 'flight': Icons.flight, 'hotel': Icons.hotel, 'location_on': Icons.location_on,
  'local_shipping': Icons.local_shipping, 'directions_car': Icons.directions_car, 'map': Icons.map,
  'forum': Icons.forum, 'mail': Icons.mail, 'mark_email_read': Icons.mark_email_read,
  'videocam': Icons.videocam, 'festival': Icons.festival, 'quiz': Icons.quiz,
  'diversity_3': Icons.diversity_3, 'grade': Icons.grade, 'list_alt': Icons.list_alt,
  'category': Icons.category, 'tune': Icons.tune, 'auto_awesome': Icons.auto_awesome,
  'translate': Icons.translate, 'hub': Icons.hub,
};

/// Settings → Connectors: the store of public MCP servers, with search,
/// category chips and a real setup flow per connector: the address and key
/// are collected first, the connector's own site opens for the user to sign
/// in / get the key, then the connection is verified with a real request —
/// the green check only appears once that succeeded. The catalog is always
/// available offline (bundled JSON, refreshed weekly).
class ConnectorsPage extends StatefulWidget {
  final AppState state;
  const ConnectorsPage({super.key, required this.state});

  @override
  State<ConnectorsPage> createState() => _ConnectorsPageState();
}

class _ConnectorsPageState extends State<ConnectorsPage> {
  final _search = TextEditingController();
  String _category = 'featured';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final catalog = widget.state.connectors.catalog;
    final cats = catalog?.categories ?? const <CatalogCategory>[];
    final fa = l.localeName.startsWith('fa');
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final items = catalog?.filter(categoryId: _category, query: _search.text) ?? const <CatalogConnector>[];
        final servers = widget.state.mcpServers;
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(0, Space.lg, 0, 96 + MediaQuery.paddingOf(context).bottom),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: Row(
                    children: [
                      Expanded(child: Text(l.connectors, style: TextStyle(fontSize: TypeScale.largeTitle, fontWeight: FontWeight.w600, color: pal.text))),
                      IconButton(
                        tooltip: l.connectorsAddCustom,
                        onPressed: () => editMcpServer(context, widget.state, null),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                _search.clear();
                                setState(() {});
                              },
                            ),
                      hintText: l.connectorsSearch,
                    ),
                  ),
                ),
                const SizedBox(height: Space.md),
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    // The chips row starts at the reading edge in both directions.
                    padding: EdgeInsetsDirectional.only(start: Space.gutter, end: Space.sm),
                    separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
                    itemCount: cats.length,
                    itemBuilder: (context, i) {
                      final c = cats[i];
                      final selected = _category == c.id;
                      return _CatalogChip(
                        label: fa ? c.nameFa : c.nameEn,
                        selected: selected,
                        onTap: () {
                          Haptics.tap();
                          setState(() => _category = c.id);
                        },
                      );
                    },
                  ),
                ),
                if (servers.isNotEmpty) ...[
                  SectionTitle(l.connectorsYourServers),
                  // Spring-size on insert/remove: adding or deleting a server
                  // grows or shrinks the group on the shared spring (instant
                  // when reduced motion is on).
                  AnimatedSize(
                    duration: Motion.of(context).base,
                    curve: Motion.of(context).spring,
                    alignment: AlignmentDirectional.topCenter,
                    child: SettingsGroup(children: [for (final s in servers) McpServerTile(state: widget.state, server: s)]),
                  ),
                ],
                SectionTitle(l.connectorsStore),
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.xl, horizontal: Space.gutter),
                    child: Text(l.connectorsEmpty, textAlign: TextAlign.center, style: TextStyle(color: pal.muted, fontSize: 14)),
                  )
                else
                  SettingsGroup(children: [for (final c in items) _ConnectorTile(state: widget.state, connector: c)]),
                const SizedBox(height: Space.md),
                // Power users: any https URL, any header name. Same group-card
                // style as every other row on the page.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: SettingsGroup(
                    children: [
                      ListTile(
                        leading: IconTile(Icons.tune),
                        title: Text(l.connectorsAddCustom, style: TextStyle(fontSize: 14.5, color: pal.text)),
                        trailing: const Icon(Icons.chevron_right, size: 20),
                        onTap: () => editMcpServer(context, widget.state, null),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CatalogChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _CatalogChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.control,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? pal.accentSoft : pal.surface,
            borderRadius: Radii.control,
            border: Border.all(color: selected ? pal.accent.withValues(alpha: .5) : pal.line),
          ),
          child: Text(label, style: TextStyle(fontSize: 13.5, color: selected ? pal.accent : pal.muted, fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
        ),
      ),
    );
  }
}

/// One store row. The trailing badge reflects the *real* connection state:
/// a green check only when the server is added, its key (if required) is
/// stored and its MCP endpoint verified; `needsKey`, a spinner, an error
/// icon or the plain add button otherwise.
class _ConnectorTile extends StatefulWidget {
  final AppState state;
  final CatalogConnector connector;
  const _ConnectorTile({required this.state, required this.connector});

  @override
  State<_ConnectorTile> createState() => _ConnectorTileState();
}

class _ConnectorTileState extends State<_ConnectorTile> {
  bool _hasToken = false;

  @override
  void initState() {
    super.initState();
    _readToken();
  }

  void _readToken() {
    final server = _server;
    if (server == null) {
      _hasToken = false;
      return;
    }
    widget.state.secrets.read(mcpSecretId(server.id)).then((v) {
      if (mounted) setState(() => _hasToken = (v ?? '').isNotEmpty);
    }).catchError((_) {});
  }

  /// The added server for this catalog entry (matched by URL), if any.
  McpServerConfig? get _server {
    final url = widget.connector.url.trim();
    for (final s in widget.state.mcpServers) {
      if (s.url.trim() == url) return s;
    }
    return null;
  }

  ConnectorLink _link() {
    final s = _server;
    return connectorLink(
      added: s != null,
      state: s == null ? McpState.off : widget.state.mcp.statusOf(s.id).state,
      keyRequired: widget.connector.keyRequired,
      hasToken: _hasToken,
    );
  }

  void _openSetup() {
    Haptics.tap();
    showSpringSheet<void>(
      context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _ConnectorSignIn(
        state: widget.state,
        connector: widget.connector,
        existing: _server,
        onDone: _readToken,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final fa = l.localeName.startsWith('fa');
    final link = _link();
    final st = _server == null ? null : widget.state.mcp.statusOf(_server!.id);
    return ListTile(
      leading: IconTile(kConnectorIcons[widget.connector.iconKey] ?? kConnectorIcons[widget.connector.categoryId] ?? Icons.extension_outlined),
      title: Text(widget.connector.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        switch (link) {
          ConnectorLink.connected => mcpStatusText(l, st!, widget.state.mcp.offeredCount(_server!, builtIn: widget.state.builtInToolNames)),
          ConnectorLink.connecting => l.mcpConnecting,
          ConnectorLink.error => '${l.connectorsVerifyFailed}: ${st?.error ?? ''}',
          ConnectorLink.needsKey => l.connectorsNeedsKey,
          _ => fa ? widget.connector.descFa : widget.connector.descEn,
        },
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: link == ConnectorLink.error ? pal.error : pal.muted,
          fontSize: 13,
        ),
      ),
      // The action sits at the reading edge (left in LTR, right in RTL).
      trailing: switch (link) {
        ConnectorLink.connected => Icon(Icons.check_circle_rounded, key: const ValueKey('connector-connected'), color: pal.success),
        ConnectorLink.needsKey => Icon(Icons.key_rounded, key: const ValueKey('connector-needs-key'), color: pal.warning),
        ConnectorLink.connecting => const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        ConnectorLink.error => Icon(Icons.error_outline_rounded, key: const ValueKey('connector-error'), color: pal.error),
        _ => const Icon(Icons.add, key: ValueKey('connector-add')),
      },
      onTap: _openSetup,
    );
  }
}

enum _SignInPhase { checking, waiting, verified, manual }

/// The '+' flow, like "Sign in with …" on the web: the connector's MCP
/// endpoint is probed for OAuth authorization-server metadata; when it
/// advertises one, a real OAuth 2.1 Authorization Code + PKCE flow runs —
/// dynamic client registration (RFC 7591) if needed, the authorization page
/// opens in the external browser, the redirect returns via the app's
/// `neonagent://oauth/callback` app link, the code is exchanged and the
/// tokens are stored with the other secrets. The green "verified" popup
/// appears only after a real MCP handshake with the new token succeeded.
/// A server without OAuth metadata falls back to the documented site plus
/// the compact manual endpoint+key step ([_ConnectorSetup]) — visually
/// secondary, never the default experience.
class _ConnectorSignIn extends StatefulWidget {
  final AppState state;
  final CatalogConnector connector;
  final McpServerConfig? existing;
  final VoidCallback onDone;
  const _ConnectorSignIn({required this.state, required this.connector, required this.existing, required this.onDone});

  @override
  State<_ConnectorSignIn> createState() => _ConnectorSignInState();
}

class _ConnectorSignInState extends State<_ConnectorSignIn> {
  _SignInPhase _phase = _SignInPhase.checking;
  String? _error;
  bool _busy = false;
  bool _popupShown = false;
  String? _pendingState;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    final st = _pendingState;
    if (st != null) OAuthRedirect.cancel(st);
    super.dispose();
  }

  McpServerConfig _serverFor() {
    final s = widget.existing ??
        McpServerConfig(name: widget.connector.name, url: widget.connector.url, presetId: 'conn:${widget.connector.id}');
    s
      ..name = widget.connector.name
      ..url = widget.connector.url
      ..headerName = 'Authorization';
    return s;
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _phase = _SignInPhase.checking;
    });
    final client = widget.state.httpClient?.call();
    OAuthMetadata? meta;
    try {
      final u = Uri.tryParse(widget.connector.url.trim());
      if (u == null || !u.isScheme('https')) throw OAuthError('the connector address is not a valid https endpoint');
      meta = await discoverOAuthMetadata(u, client: client);
    } catch (e) {
      meta = null;
      if (e is! OAuthError) _error = e.toString();
    }
    if (!mounted) return;
    if (meta == null) {
      // No OAuth advertised: the secondary manual fallback (documented site).
      setState(() {
        _phase = _SignInPhase.manual;
        _busy = false;
      });
      return;
    }
    await _runOAuth(meta, client);
  }

  Future<void> _runOAuth(OAuthMetadata meta, http.Client? client) async {
    final s = _serverFor();
    final redirect = Uri.parse(kOAuthRedirectUri);
    try {
      setState(() => _busy = true);
      // Reuse a registered client when a previous sign-in stored one.
      final saved = await widget.state.secrets.read(mcpOAuthSecretId(s.id));
      Map<String, dynamic> session = const {};
      try {
        if (saved != null && saved.isNotEmpty) session = Map<String, dynamic>.from(jsonDecode(saved) as Map);
      } catch (_) {}
      var clientId = session['client_id']?.toString() ?? '';
      if (clientId.isEmpty) {
        clientId = await registerClient(meta, kAppTitle, redirect, client: client);
        await widget.state.secrets.write(
          mcpOAuthSecretId(s.id),
          jsonEncode(oauthSessionJson(clientId: clientId, serverUrl: s.url)),
        );
      }
      final verifier = pkceVerifier();
      final state = base64Url.encode(List<int>.generate(16, (_) => Random.secure().nextInt(256))).replaceAll('=', '');
      _pendingState = state;
      final codeFuture = OAuthRedirect.waitFor(state);
      final authUrl = authorizeUrl(meta, clientId: clientId, redirectUri: redirect, verifier: verifier, state: state);
      var opened = false;
      try {
        opened = await launchUrl(authUrl, mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!mounted) return;
      if (!opened) throw OAuthError('could not open the browser for sign-in');
      setState(() {
        _phase = _SignInPhase.waiting;
        _busy = false;
        _error = null;
      });
      final code = await codeFuture;
      if (!mounted) return;
      setState(() {
        _phase = _SignInPhase.checking;
        _busy = true;
      });
      final tokens = await exchangeCode(meta, clientId: clientId, redirectUri: redirect, verifier: verifier, code: code, client: client);
      if (!widget.state.mcpServers.contains(s)) widget.state.mcpServers.add(s);
      await widget.state.saveMcpServers();
      // Tokens live with the other connector keys (same secure store).
      await widget.state.secrets.write(mcpSecretId(s.id), accessTokenOf(tokens));
      await widget.state.secrets.write(
        mcpOAuthSecretId(s.id),
        jsonEncode(oauthSessionJson(clientId: clientId, tokens: tokens, serverUrl: s.url)),
      );
      _pendingState = null;
      // The one real handshake that earns the green check.
      widget.state.mcp.disconnect(s.id);
      final err = await widget.state.mcp.connect(s);
      if (!mounted) return;
      if (err != null) throw OAuthError(err);
      widget.onDone();
      setState(() {
        _phase = _SignInPhase.verified;
        _busy = false;
      });
    } catch (e) {
      _pendingState = null;
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    } finally {
      if (client != null) client.close();
    }
  }

  /// The automatic popup after a real, verified handshake — never before.
  void _showVerified() {
    final l = L.of(context);
    final pal = context.pal;
    Navigator.of(context).pop();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg + 2)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, color: pal.success, size: 56, key: const ValueKey('oauth-verified-check')),
            const SizedBox(height: Space.md),
            Text(l.connectorsVerifiedTitle, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: pal.text), textAlign: TextAlign.center),
            const SizedBox(height: Space.sm),
            Text(
              l.connectorsVerifiedBody(widget.connector.name),
              style: TextStyle(fontSize: 14, color: pal.muted, height: 1.5),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(l.connectorsDone)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    if (_phase == _SignInPhase.verified) {
      // Schedule once after the frame: the sheet pops, then the popup shows.
      if (!_popupShown) {
        _popupShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _showVerified());
      }
    }
    if (_phase == _SignInPhase.manual) {
      return _ConnectorSetup(state: widget.state, connector: widget.connector, existing: widget.existing, onDone: widget.onDone);
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconTile(kConnectorIcons[widget.connector.iconKey] ?? kConnectorIcons[widget.connector.categoryId] ?? Icons.extension_outlined),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(
                    l.connectorsSignInTitle(widget.connector.name),
                    key: const ValueKey('oauth-signin-title'),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: pal.text),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            Text(
              _phase == _SignInPhase.waiting ? l.connectorsOpeningBrowser : l.connectorsCheckingOAuth,
              style: TextStyle(color: pal.muted, fontSize: 13.5, height: 1.6),
            ),
            if (_phase == _SignInPhase.checking && _error == null) ...[
              const SizedBox(height: Space.lg),
              const Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
            ],
            if (_error != null) ...[
              const SizedBox(height: Space.md),
              Container(
                key: const ValueKey('connector-error-box'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: pal.error.withValues(alpha: .08), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline_rounded, size: 18, color: pal.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('${l.connectorsSignInFailed}: $_error', style: TextStyle(color: pal.text, fontSize: 13.5, height: 1.5)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: Space.lg),
            Row(
              children: [
                TextButton(
                  onPressed: () {
                    final st = _pendingState;
                    if (st != null) OAuthRedirect.cancel(st);
                    if (mounted) setState(() => _phase = _SignInPhase.manual);
                  },
                  child: Text(l.connectorsManualToggle, style: TextStyle(color: pal.muted)),
                ),
                const Spacer(),
                if (_error != null)
                  FilledButton(onPressed: _busy ? null : _start, child: Text(l.retry))
                else
                  OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.cancel)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Secondary fallback for servers that advertise no OAuth: the connector's
/// documented site (catalog `docs_url`, never an invented URL) opens for the
/// user to sign in / get their key, then the compact manual endpoint+key
/// step verifies with a real request — the green check only after success.
class _ConnectorSetup extends StatefulWidget {
  final AppState state;
  final CatalogConnector connector;
  final McpServerConfig? existing;
  final VoidCallback onDone;
  const _ConnectorSetup({required this.state, required this.connector, required this.existing, required this.onDone});

  @override
  State<_ConnectorSetup> createState() => _ConnectorSetupState();
}

class _ConnectorSetupState extends State<_ConnectorSetup> {
  late final _url = TextEditingController(text: widget.existing?.url ?? widget.connector.url);
  final _token = TextEditingController();
  bool _hasToken = false;
  bool _verifying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      widget.state.secrets.read(mcpSecretId(widget.existing!.id)).then((v) {
        if (mounted) setState(() => _hasToken = (v ?? '').isNotEmpty);
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  bool get _valid {
    final u = Uri.tryParse(_url.text.trim());
    return u != null && u.host.isNotEmpty && u.scheme == 'https';
  }

  /// The connector's own documented site (from the catalog's docs_url; never
  /// an invented URL) for the user to sign in / get their key.
  Future<void> _openSite() async {
    final raw = widget.connector.docsUrl.trim();
    if (raw.isEmpty) return;
    final url = Uri.tryParse(raw);
    if (url == null || !url.isScheme('HTTPS')) return;
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) setState(() => _error = widget.connector.docsUrl);
    }
  }

  Future<void> _verify() async {
    if (!_valid || _verifying) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final s = widget.existing ?? McpServerConfig(name: widget.connector.name, url: _url.text.trim(), presetId: 'conn:${widget.connector.id}');
      s
        ..name = widget.connector.name
        ..url = _url.text.trim()
        ..headerName = widget.connector.headerName;
      if (_token.text.trim().isNotEmpty) {
        await widget.state.secrets.write(mcpSecretId(s.id), _token.text.trim());
        _hasToken = true;
      }
      if (!widget.state.mcpServers.contains(s)) widget.state.mcpServers.add(s);
      widget.state.mcp.disconnect(s.id);
      await widget.state.saveMcpServers();
      // Real verification: a lightweight MCP handshake against the endpoint
      // with the stored key. Only success counts as connected.
      final err = await widget.state.mcp.connect(s);
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _error = err;
      });
      if (err == null) {
        Haptics.tap();
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _verifying = false;
          _error = e.toString();
        });
      }
    } finally {
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconTile(kConnectorIcons[widget.connector.iconKey] ?? Icons.extension_outlined),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(l.connectorsSetup, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: pal.text)),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            Text(l.connectorsSetupHint, style: TextStyle(color: pal.muted, fontSize: 13.5, height: 1.6)),
            const SizedBox(height: Space.lg),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: l.mcpUrl,
                helperText: l.mcpUrlHelp,
                helperMaxLines: 2,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Space.md),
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
                    final s = widget.existing;
                    if (s != null) {
                      await widget.state.secrets.delete(mcpSecretId(s.id));
                    }
                    if (mounted) setState(() => _hasToken = false);
                  },
                  child: Text(l.removeKey, style: TextStyle(color: pal.error)),
                ),
              ),
            // The connector's own documented site: sign in / get the key there.
            if (widget.connector.docsUrl.trim().isNotEmpty) ...[
              const SizedBox(height: Space.sm),
              OutlinedButton.icon(
                onPressed: _openSite,
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(l.connectorsOpenSite, overflow: TextOverflow.ellipsis),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: Space.md),
              Container(
                key: const ValueKey('connector-error-box'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: pal.error.withValues(alpha: .08), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline_rounded, size: 18, color: pal.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${l.connectorsVerifyFailed}: $_error',
                        style: TextStyle(color: pal.text, fontSize: 13.5, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: Space.lg),
            Row(
              children: [
                if (widget.existing != null)
                  TextButton(
                    onPressed: () async {
                      final ok = await confirm(context, l.mcpDeleteQ, l.delete);
                      if (!ok) return;
                      await widget.state.deleteMcpServer(widget.existing!);
                      widget.onDone();
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: Text(l.delete, style: TextStyle(color: pal.error)),
                  ),
                const Spacer(),
                OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('connector-verify'),
                  onPressed: _valid && !_verifying ? _verify : null,
                  child: _verifying
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l.connectorsVerifyBtn),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
