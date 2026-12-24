import 'llm.dart' show CancelToken;
import 'models.dart';

enum GateDecision { allowed, deniedByPolicy, deniedByUser }

/// Asks the user about [call], made by the agent running in chat [chatId].
/// [cancel] fires when that run is stopped; the question should close then.
typedef AskUser = Future<bool> Function(ToolCallRec call, {required String chatId, CancelToken? cancel});

/// Decides whether a tool call may run: per-tool policy (always allow / ask
/// every time / deny). Unknown tools default to "ask". If no UI is attached
/// (`ask == null`) an "ask" policy is treated as a denial.
class PermissionGate {
  final ToolPolicy Function(String tool) policyOf;
  AskUser? ask;

  PermissionGate({required this.policyOf, this.ask});

  Future<GateDecision> check(ToolCallRec call, {String chatId = '', CancelToken? cancel}) async {
    switch (policyOf(call.name)) {
      case ToolPolicy.allow:
        return GateDecision.allowed;
      case ToolPolicy.deny:
        return GateDecision.deniedByPolicy;
      case ToolPolicy.ask:
        final a = ask;
        if (a == null) return GateDecision.deniedByUser;
        if (cancel?.isCancelled ?? false) return GateDecision.deniedByUser;
        final ok = await a(call, chatId: chatId, cancel: cancel);
        return ok ? GateDecision.allowed : GateDecision.deniedByUser;
    }
  }
}
