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
/// waits in [whenIdle] before running anything, so no screen is read and no
/// tool runs until the user decides. [beforeRun] runs after an allowed
/// decision and before the tool; a non-null result is an error and the tool
/// does not run (phone_* tools use it to bring the target app back in front
/// of NeonAgent).
typedef BeforeRun = Future<String?> Function(ToolCallRec call, CancelToken cancel);

class PermissionGate {
  final ToolPolicy Function(String tool) policyOf;
  AskUser? ask;
  BeforeRun? beforeRun;

  PermissionGate({required this.policyOf, this.ask, this.beforeRun});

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
    switch (policyOf(call.name)) {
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
