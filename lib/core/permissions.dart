import 'dart:async';

import 'llm.dart' show CancelToken;
import 'models.dart';

enum GateDecision { allowed, deniedByPolicy, deniedByUser }

/// Asks the user about [call], made by the agent running in chat [chatId].
/// [cancel] fires when that run is stopped; the question should close then.
typedef AskUser = Future<bool> Function(ToolCallRec call, {required String chatId, CancelToken? cancel});

/// Decides whether a tool call may run: per-tool policy (always allow / ask
/// every time / deny). Unknown tools default to "ask". If no UI is attached
/// (`ask == null`) an "ask" policy is treated as a denial.
///
/// While a permission sheet is open [sheetPending] is true and the agent loop
/// waits in [whenIdle] before running anything, so no tool runs until the
/// user decides.

class PermissionGate {
  final ToolPolicy Function(String tool) policyOf;
  AskUser? ask;

  /// Runs [tool] in chat [chatId] without asking when this says so (the
  /// browser tools inside an autonomous browser task the user already
  /// started). Never consulted for a tool whose policy is "deny".
  bool Function(String tool, String chatId)? autoAllow;

  PermissionGate({required this.policyOf, this.ask, this.autoAllow});

  int _pending = 0;
  Completer<void>? _idle;

  /// True while any permission sheet is open (in any chat).
  bool get sheetPending => _pending > 0;

  /// Completes once no permission sheet is open (or [cancel] fires).
  Future<void> whenIdle([CancelToken? cancel]) async {
    while (_pending > 0 && !(cancel?.isCancelled ?? false)) {
      final c = _idle ??= Completer<void>();
      final stop = Completer<void>();
      cancel?.onCancel(() {
        if (!stop.isCompleted) stop.complete();
      });
      await Future.any([c.future, stop.future]);
    }
  }

  /// Asks the user through [ask], marking a sheet as pending meanwhile.
  /// No UI attached means "no".
  Future<bool> askUser(ToolCallRec call, {String chatId = '', CancelToken? cancel}) async {
    final a = ask;
    if (a == null) return false;
    if (cancel?.isCancelled ?? false) return false;
    _pending++;
    try {
      return await a(call, chatId: chatId, cancel: cancel);
    } finally {
      _pending--;
      if (_pending == 0) {
        final c = _idle;
        _idle = null;
        if (c != null && !c.isCompleted) c.complete();
      }
    }
  }

  Future<GateDecision> check(ToolCallRec call, {String chatId = '', CancelToken? cancel}) async {
    final policy = policyOf(call.name);
    if (policy == ToolPolicy.ask && (autoAllow?.call(call.name, chatId) ?? false)) return GateDecision.allowed;
    switch (policy) {
      case ToolPolicy.allow:
        return GateDecision.allowed;
      case ToolPolicy.deny:
        return GateDecision.deniedByPolicy;
      case ToolPolicy.ask:
        final ok = await askUser(call, chatId: chatId, cancel: cancel);
        return ok ? GateDecision.allowed : GateDecision.deniedByUser;
    }
  }
}

/// What a tool call gets in an unattended (scheduled) run when it would need
/// the user's OK. Such runs never approve anything on their own.
const kUnattendedRefusal =
    'denied: this is an unattended scheduled run and this tool needs the user\'s approval, so it was not run. '
    'Finish without it and tell the user they can open this chat and ask again to approve it.';

/// Tools that open a system screen or drive the in-app browser (which the
/// user must be able to watch and confirm): never in an unattended run,
/// whatever their policy.
const kUnattendedBlockedTools = {'pick_file', 'save_file', 'browser_open', 'browser_read', 'browser_fill', 'browser_click'};

/// Whether [tool] may run in an unattended run: only tools set to run
/// without asking ("always allow", or a low-risk default), never one that
/// needs fresh consent, never one that needs the screen.
bool unattendedMayRun(String tool, ToolPolicy policy) =>
    policy == ToolPolicy.allow && !needsFreshConsent(tool) && !kUnattendedBlockedTools.contains(tool);
