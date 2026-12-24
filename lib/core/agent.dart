import 'dart:async';

import '../tools/tool.dart';
import 'llm.dart';
import 'models.dart';
import 'permissions.dart';

/// The agent loop: ask the model, run the tool calls it makes (through the
/// permission gate), feed results back, repeat until it answers in plain
/// text or [maxSteps] model calls are used.
class Agent {
  final ProviderPool pool;
  final List<AgentTool> Function() tools;
  final PermissionGate gate;

  /// App workspace, to resolve attachment paths when building the request.
  final String Function()? workspace;

  Agent({required this.pool, required this.tools, required this.gate, this.workspace});

  Future<void> run({
    required Chat chat,
    required String systemPrompt,
    required int maxSteps,
    required CancelToken cancel,
    required void Function() onUpdate,
  }) async {
    final toolList = tools();
    final byName = {for (final t in toolList) t.name: t};
    final schemas = [for (final t in toolList) t.schema];
    for (var step = 0; step < maxSteps; step++) {
      final msg = ChatMessage(role: 'assistant');
      chat.messages.add(msg);
      onUpdate();
      TurnResult r;
      final wire = toWire(systemPrompt, chat.messages.sublist(0, chat.messages.length - 1), workspace: workspace?.call());
      try {
        r = await pool.complete(
          messages: wire,
          tools: schemas,
          cancel: cancel,
          onDelta: (acc, provider) {
            msg.content = acc.content.toString();
            msg.reasoning = acc.reasoning.toString();
            msg.provider = provider;
            onUpdate();
          },
        );
      } on CancelledException {
        msg.error = 'stopped';
        onUpdate();
        return;
      } on ProviderError catch (e) {
        // A model without vision answers image parts with a 4xx; say so plainly.
        msg.error = wireHasImages(wire) && isVisionRejection(e.status, e.message) ? 'no-vision\n${e.message}' : e.message;
        onUpdate();
        return;
      } catch (e) {
        msg.error = e.toString();
        onUpdate();
        return;
      }
      msg.content = r.content;
      msg.reasoning = r.reasoning;
      msg.provider = r.providerName;
      msg.extra = r.extra;
      msg.toolCalls.addAll(r.toolCalls);
      onUpdate();
      if (r.toolCalls.isEmpty) return;

      for (final call in msg.toolCalls) {
        if (cancel.isCancelled) {
          call.status = ToolStatus.denied;
          call.result = 'cancelled by user';
          continue;
        }
        final tool = byName[call.name];
        if (tool == null) {
          call.status = ToolStatus.error;
          call.result = 'error: unknown tool ${call.name}';
          continue;
        }
        final d = await gate.check(call, chatId: chat.id, cancel: cancel);
        if (d != GateDecision.allowed) {
          if (cancel.isCancelled) {
            call.status = ToolStatus.denied;
            call.result = 'cancelled by user';
            onUpdate();
            continue;
          }
          call.status = ToolStatus.denied;
          call.result = d == GateDecision.deniedByPolicy ? 'denied: the user disabled this tool' : 'denied: the user declined this action';
          onUpdate();
          continue;
        }
        // Nothing runs while a permission sheet is open (another chat's).
        await gate.whenIdle(cancel);
        if (cancel.isCancelled) {
          call.status = ToolStatus.denied;
          call.result = 'cancelled by user';
          onUpdate();
          continue;
        }
        final prep = gate.beforeRun;
        if (prep != null) {
          String? err;
          try {
            err = await prep(call, cancel);
          } catch (e) {
            err = '$e';
          }
          if (err != null) {
            call.result = 'error: $err';
            call.status = ToolStatus.error;
            onUpdate();
            continue;
          }
        }
        call.status = ToolStatus.running;
        onUpdate();
        try {
          call.result = await tool.run(call.argMap, cancel);
          call.status = ToolStatus.done;
        } on ToolFailure catch (e) {
          call.result = 'error: ${e.message}';
          call.status = ToolStatus.error;
        } catch (e) {
          call.result = cancel.isCancelled ? 'cancelled by user' : 'error: $e';
          call.status = ToolStatus.error;
        }
        onUpdate();
      }
      if (cancel.isCancelled) return;
    }
    chat.messages.add(ChatMessage(role: 'assistant', error: 'max-steps'));
    onUpdate();
  }
}
