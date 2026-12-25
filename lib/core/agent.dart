import 'dart:async';

import 'package:http/http.dart' as http;

import '../tools/tool.dart';
import 'llm.dart';
import 'media/inline_images.dart';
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

  /// HTTP client for downloading inline images a model returned by URL (tests inject one).
  final http.Client Function()? imageClient;

  Agent({required this.pool, required this.tools, required this.gate, this.workspace, this.imageClient});

  Future<void> run({
    required Chat chat,
    required String systemPrompt,
    required int maxSteps,
    required CancelToken cancel,
    required void Function() onUpdate,
    bool Function(AgentTool tool)? allowTool,
  }) async {
    final toolList = [for (final t in tools()) if (allowTool == null || allowTool(t)) t];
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
      msg.usage = r.usage;
      msg.toolCalls.addAll(r.toolCalls);
      final ws = workspace?.call();
      if (r.images.isNotEmpty && ws != null) {
        // Inline images from the model become artifact cards on this reply.
        try {
          for (final rel in await saveInlineImages(r.images, ws, client: imageClient)) {
            if (!msg.artifacts.contains(rel)) msg.artifacts.add(rel);
          }
        } catch (_) {
          // A broken image must not fail the reply; the text still shows.
        }
      }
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
        call.status = ToolStatus.running;
        onUpdate();
        try {
          // Long tools (generate_video) report progress through the zone; the card shows it.
          call.result = await runZoned(
            () => tool.run(call.argMap, cancel),
            zoneValues: {
              kToolProgressKey: (String note) {
                call.progress = note;
                onUpdate();
              },
            },
          );
          call.progress = null;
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
