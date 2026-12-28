/// Token usage and cost: the quiet line under a reply and the chat's
/// "Usage" sheet (chat ⋮ → Usage).
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../core/usage.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import '../tokens.dart';

bool isFaLocale(BuildContext context) => Localizations.localeOf(context).languageCode == 'fa';

/// "1.2k in · 340 out · $0.004" (localised); the cost part only when known.
String usageLineText(L l, TokenUsage u, double? cost, {required bool fa}) {
  String c(int n) => compactTokens(n, fa: fa, k: l.usageK, m: l.usageM);
  return [
    l.usageIn(c(u.input)),
    l.usageOut(c(u.output)),
    if (cost != null) l.usageCost(formatUsd(cost, fa: fa)),
  ].join(' · ');
}

/// The usage line for the assistant message at [index], summed over every
/// agent-loop step of its turn; null when it is not the turn's last message
/// or no step reported usage.
String? usageLineFor(BuildContext context, AppState state, Chat chat, int index) {
  if (!state.settings.showUsage) return null;
  final turn = turnMessagesEndingAt(chat.messages, index);
  if (turn.isEmpty) return null;
  final r = costOfMessages(turn, state.settings.prices);
  if (r.usage == null) return null;
  return usageLineText(L.of(context), r.usage!, r.cost, fa: isFaLocale(context));
}

/// Subtle one-line usage under a reply.
class UsageLine extends StatelessWidget {
  final String text;
  const UsageLine({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: Space.xs, top: 2),
      child: Text(
        text,
        key: const ValueKey('usage-line'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, color: pal.muted.withValues(alpha: .85), height: 1.3),
      ),
    );
  }
}

/// Per-chat totals, broken down by model.
Future<void> showUsageSheet(BuildContext context, AppState state, Chat chat) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(child: UsageSheet(state: state, chat: chat)),
  );
}

class UsageSheet extends StatelessWidget {
  final AppState state;
  final Chat chat;
  const UsageSheet({super.key, required this.state, required this.chat});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final fa = isFaLocale(context);
    final prices = state.settings.prices;
    final withUsage = [for (final m in chat.messages) if (m.role == 'assistant' && m.usage != null) m];
    final r = costOfMessages(withUsage, prices);
    final u = r.usage;
    String n(int v) => groupedTokens(v, fa: fa);

    final byModel = <String, List<ChatMessage>>{};
    for (final m in withUsage) {
      byModel.putIfAbsent(m.usage!.model ?? '?', () => []).add(m);
    }

    Widget row(String label, String value, {Key? key, bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(color: pal.muted, fontSize: 14))),
          Text(
            value,
            key: key,
            style: TextStyle(color: pal.text, fontSize: 14, fontWeight: strong ? FontWeight.w700 : FontWeight.w500),
          ),
        ],
      ),
    );

    return SingleChildScrollView(
      key: const ValueKey('usage-sheet'),
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.usageTitle, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: Space.md),
          if (u == null)
            Text(l.usageNone, style: TextStyle(color: pal.muted, height: 1.45))
          else ...[
            row(l.usageInput, n(u.input), key: const ValueKey('usage-total-in')),
            if (u.cached > 0) row(l.usageCached, n(u.cached)),
            row(l.usageOutput, n(u.output), key: const ValueKey('usage-total-out')),
            if (u.reasoning > 0) row(l.usageReasoning, n(u.reasoning)),
            row(l.usageTotal, n(u.total), strong: true),
            row(
              l.usageCostLabel,
              r.cost == null ? l.usageUnknownCost : l.usageCost(formatUsd(r.cost!, fa: fa)),
              key: const ValueKey('usage-total-cost'),
              strong: true,
            ),
            const SizedBox(height: Space.xs),
            Text(l.usageReplies(withUsage.length), style: TextStyle(color: pal.muted, fontSize: 12.5)),
            if (r.unpricedModels.isNotEmpty) ...[
              const SizedBox(height: Space.sm),
              Text(
                l.usageNoPrice(r.unpricedModels.join(', ')),
                key: const ValueKey('usage-no-price'),
                style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.4),
              ),
            ],
            if (byModel.length > 1) ...[
              const SizedBox(height: Space.lg),
              Text(l.usageByModel, style: TextStyle(color: pal.text, fontWeight: FontWeight.w700)),
              const SizedBox(height: Space.xs),
              for (final e in byModel.entries)
                () {
                  final mr = costOfMessages(e.value, prices);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: fa ? TextAlign.right : TextAlign.left),
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        Text(usageLineText(l, mr.usage!, mr.cost, fa: fa), style: TextStyle(color: pal.muted, fontSize: 12.5)),
                      ],
                    ),
                  );
                }(),
            ],
          ],
        ],
      ),
    );
  }
}
