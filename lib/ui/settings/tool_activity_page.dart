/// Settings → Tool activity: the tool call log, filtered by tool and outcome,
/// with a detail sheet per entry, Markdown export and clear all.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/export/chat_export.dart' show exportFileName;
import '../../core/tool_audit.dart';
import '../../core/usage.dart' show localDigits;
import '../../l10n/app_localizations.dart';
import '../chat/export_sheet.dart' show deliverExportFile;
import '../chat_page.dart' show toolIcon, toolTitle;
import '../theme.dart';
import '../tokens.dart';
import 'settings_widgets.dart';

String auditDecisionLabel(L l, AuditDecision d) => switch (d) {
  AuditDecision.allow => l.auditDecisionAllow,
  AuditDecision.deny => l.auditDecisionDeny,
  AuditDecision.auto => l.auditDecisionAuto,
};

String auditStatusLabel(L l, AuditStatus s) => switch (s) {
  AuditStatus.ok => l.auditStatusOk,
  AuditStatus.error => l.auditStatusError,
  AuditStatus.notRun => l.auditStatusNotRun,
};

AuditLabels auditLabels(L l) => AuditLabels(
  title: l.toolActivity,
  exportedOn: l.exportExportedOn,
  time: l.auditTime,
  tool: l.auditTool,
  decision: l.auditDecision,
  status: l.auditStatus,
  duration: l.auditDuration,
  chat: l.auditChat,
  args: l.auditArgs,
  temporary: l.auditTemporary,
  empty: l.toolActivityEmpty,
  decisionName: (d) => auditDecisionLabel(l, d),
  statusName: (s) => auditStatusLabel(l, s),
  toolName: (t) => toolTitle(l, t),
);

class ToolActivityPage extends StatefulWidget {
  final AppState state;
  const ToolActivityPage({super.key, required this.state});
  @override
  State<ToolActivityPage> createState() => _ToolActivityPageState();
}

class _ToolActivityPageState extends State<ToolActivityPage> {
  String? tool; // null = all
  AuditStatus? status; // null = any

  AppState get s => widget.state;
  bool _fa(BuildContext c) => Localizations.localeOf(c).languageCode == 'fa';
  String _time(BuildContext c, DateTime t) => localDigits(DateFormat('yyyy-MM-dd HH:mm:ss').format(t), fa: _fa(c));

  List<AuditEntry> _filtered() => [
    for (final e in s.audit.entries)
      if ((tool == null || e.tool == tool) && (status == null || e.status == status)) e,
  ];

  Future<void> _clear() async {
    final l = L.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.auditClearQ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
          TextButton(key: const ValueKey('audit-clear-ok'), onPressed: () => Navigator.pop(ctx, true), child: Text(l.auditClear)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await s.audit.clear();
    if (!mounted) return;
    setState(() => tool = null);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l.auditCleared)));
  }

  Future<void> _export() async {
    final l = L.of(context);
    final share = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('audit-export-save'),
              leading: const Icon(Icons.description_outlined),
              title: Text(l.exportSaveMarkdown),
              onTap: () => Navigator.pop(ctx, false),
            ),
            ListTile(
              key: const ValueKey('audit-export-share'),
              leading: const Icon(Icons.share_outlined),
              title: Text(l.exportShareMarkdown),
              onTap: () => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (share == null || !mounted) return;
    final now = DateTime.now();
    final md = auditToMarkdown(_filtered(), auditLabels(l), now: now, secrets: await s.secretValuesForRedaction());
    if (!mounted) return;
    await deliverExportFile(
      context,
      s,
      Uint8List.fromList(utf8.encode(md)),
      name: exportFileName('tool-activity', now, 'md'),
      mime: 'text/markdown',
      share: share,
    );
  }

  void _detail(AuditEntry e) {
    final l = L.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final pal = ctx.pal;
        Widget row(String k, String v, {bool ltr = false, Key? key}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(k, style: TextStyle(color: pal.muted, fontSize: 12.5)),
              const SizedBox(height: 2),
              SelectableText(
                v,
                key: key,
                textDirection: ltr ? TextDirection.ltr : null,
                style: TextStyle(color: pal.text, fontSize: 14, fontFamily: ltr ? 'monospace' : null),
              ),
            ],
          ),
        );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(toolTitle(l, e.tool), style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 8),
                row(l.auditTool, e.tool, ltr: true),
                row(l.auditTime, _time(ctx, e.at)),
                row(l.auditDecision, auditDecisionLabel(l, e.decision)),
                row(l.auditStatus, auditStatusLabel(l, e.status)),
                row(l.auditDuration, l.auditMs(localDigits('${e.durationMs}', fa: _fa(ctx)))),
                row(l.auditChat, e.temporary ? l.auditTemporary : (s.chats[e.chatId]?.title.trim().isNotEmpty == true ? s.chats[e.chatId]!.title : e.chatId)),
                if (e.summary.isNotEmpty) row(l.auditArgs, e.summary, ltr: true, key: const ValueKey('audit-detail-args')),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return ListenableBuilder(
      listenable: s.audit,
      builder: (context, _) {
        final pal = context.pal;
        final all = s.audit.entries;
        final tools = {for (final e in all) e.tool}.toList()..sort();
        if (tool != null && !tools.contains(tool)) tool = null;
        final list = _filtered();
        return Scaffold(
          appBar: AppBar(
            title: Text(l.toolActivity),
            actions: [
              IconButton(
                key: const ValueKey('audit-export'),
                tooltip: l.auditExport,
                icon: const Icon(Icons.ios_share_rounded),
                onPressed: all.isEmpty ? null : _export,
              ),
              IconButton(
                key: const ValueKey('audit-clear'),
                tooltip: l.auditClear,
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: all.isEmpty ? null : _clear,
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: Space.xl),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.xl, Space.sm),
                child: Text(
                  l.toolActivityNote(kAuditCap),
                  style: TextStyle(color: pal.muted, fontSize: TypeScale.caption, height: 1.5),
                ),
              ),
              if (all.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: Wrap(
                    spacing: Space.md,
                    runSpacing: Space.sm,
                    children: [
                      DropdownButton<String?>(
                        key: const ValueKey('audit-filter-tool'),
                        value: tool,
                        onChanged: (v) => setState(() => tool = v),
                        items: [
                          DropdownMenuItem<String?>(child: Text(l.auditAllTools)),
                          for (final t in tools) DropdownMenuItem<String?>(value: t, child: Text(toolTitle(l, t))),
                        ],
                      ),
                      DropdownButton<AuditStatus?>(
                        key: const ValueKey('audit-filter-status'),
                        value: status,
                        onChanged: (v) => setState(() => status = v),
                        items: [
                          DropdownMenuItem<AuditStatus?>(child: Text(l.auditAllStatus)),
                          for (final st in AuditStatus.values) DropdownMenuItem<AuditStatus?>(value: st, child: Text(auditStatusLabel(l, st))),
                        ],
                      ),
                    ],
                  ),
                ),
              if (all.isEmpty || list.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(Space.xxl),
                  child: Text(
                    all.isEmpty ? l.toolActivityEmpty : l.toolActivityNone,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: pal.muted),
                  ),
                )
              else ...[
                const SizedBox(height: Space.sm),
                SettingsGroup(
                  children: [
                    for (final e in list.take(500))
                      ListTile(
                        key: ValueKey('audit-${e.at.microsecondsSinceEpoch}-${e.tool}'),
                        leading: IconTile(toolIcon(e.tool)),
                        title: Text(toolTitle(l, e.tool)),
                        subtitle: Text(
                          [
                            _time(context, e.at),
                            auditDecisionLabel(l, e.decision),
                            if (e.status != AuditStatus.notRun) l.auditMs(localDigits('${e.durationMs}', fa: _fa(context))),
                            if (e.temporary) l.auditTemporary,
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text(
                          auditStatusLabel(l, e.status),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: switch (e.status) {
                              AuditStatus.ok => pal.success,
                              AuditStatus.error => pal.error,
                              AuditStatus.notRun => pal.muted,
                            },
                          ),
                        ),
                        onTap: () => _detail(e),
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
