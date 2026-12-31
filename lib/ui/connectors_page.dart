import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../core/connectors_catalog.dart';
import '../core/mcp.dart';
import '../l10n/app_localizations.dart';
import 'mcp_page.dart' show editMcpServer, McpServerTile;
import 'motion.dart';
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
/// category chips and one-tap add into the existing server editor. The
/// catalog is always available offline (bundled JSON, refreshed weekly).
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
              padding: EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 96 + MediaQuery.paddingOf(context).bottom),
              children: [
                Row(
                  children: [
                    Expanded(child: Text(l.connectors, style: TextStyle(fontSize: TypeScale.largeTitle, fontWeight: FontWeight.w600, color: pal.text))),
                    IconButton(
                      tooltip: l.connectorsAddCustom,
                      onPressed: () => editMcpServer(context, widget.state, null),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: Space.md),
                TextField(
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
                const SizedBox(height: Space.md),
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    // The chips row starts at the reading edge in both directions.
                    padding: EdgeInsetsDirectional.only(end: Space.sm),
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
                // Spring-size on insert/remove: adding or deleting a server
                // grows or shrinks the group on the shared spring (instant
                // when reduced motion is on).
                AnimatedSize(
                  duration: Motion.of(context).base,
                  curve: Motion.of(context).spring,
                  alignment: AlignmentDirectional.topCenter,
                  child: servers.isEmpty
                      ? const SizedBox(width: double.infinity)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: Space.lg),
                            Text(l.connectorsYourServers, style: TextStyle(color: pal.muted, fontSize: 13.5)),
                            const SizedBox(height: Space.sm),
                            Container(
                              decoration: BoxDecoration(color: pal.surface, borderRadius: Radii.card),
                              clipBehavior: Clip.antiAlias,
                              child: Material(
                                type: MaterialType.transparency,
                                child: Column(children: [for (final s in servers) McpServerTile(state: widget.state, server: s)]),
                              ),
                            ),
                          ],
                        ),
                ),
                const SizedBox(height: Space.lg),
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.xl),
                    child: Text(l.connectorsEmpty, textAlign: TextAlign.center, style: TextStyle(color: pal.muted, fontSize: 14)),
                  )
                else
                  for (final c in items) _ConnectorCard(state: widget.state, connector: c),
                const SizedBox(height: Space.md),
                // Power users: any https URL, any header name.
                ListTile(
                  tileColor: pal.surface,
                  shape: RoundedRectangleBorder(borderRadius: Radii.control, side: BorderSide(color: pal.line)),
                  leading: IconTile(Icons.tune),
                  title: Text(l.connectorsAddCustom, style: TextStyle(fontSize: 14.5, color: pal.text)),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => editMcpServer(context, widget.state, null),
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

class _ConnectorCard extends StatelessWidget {
  final AppState state;
  final CatalogConnector connector;
  const _ConnectorCard({required this.state, required this.connector});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final fa = l.localeName.startsWith('fa');
    final added = state.mcpServers.where((s) => s.url.trim() == connector.url.trim()).toList();
    final existing = added.isNotEmpty ? added.first : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: ListTile(
        tileColor: pal.surface,
        shape: RoundedRectangleBorder(borderRadius: Radii.control),
        leading: IconTile(kConnectorIcons[connector.iconKey] ?? kConnectorIcons[connector.categoryId] ?? Icons.extension_outlined),
          title: Text(connector.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            fa ? connector.descFa : connector.descEn,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: pal.muted, fontSize: 13),
          ),
          // The action sits at the reading edge (left in LTR, right in RTL).
          trailing: IconButton(
            tooltip: existing == null ? l.mcpAdd : l.mcpEdit,
            onPressed: () {
              Haptics.tap();
              if (existing != null) {
                editMcpServer(context, state, existing);
              } else {
                editMcpServer(
                  context,
                  state,
                  McpServerConfig(
                    name: connector.name,
                    url: connector.url,
                    headerName: connector.headerName,
                    presetId: 'conn:${connector.id}',
                  ),
                  isNew: true,
                );
              }
            },
            icon: existing == null ? const Icon(Icons.add) : Icon(Icons.check, color: pal.success),
          ),
          onTap: () {
            Haptics.tap();
            editMcpServer(
              context,
              state,
              existing ??
                  McpServerConfig(
                    name: connector.name,
                    url: connector.url,
                    headerName: connector.headerName,
                    presetId: 'conn:${connector.id}',
                  ),
              isNew: existing == null,
            );
          },
      ),
    );
  }
}
