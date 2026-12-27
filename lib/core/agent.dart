import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;

import 'package:http/http.dart' as http;

import '../tools/plan_tool.dart';
import '../tools/tool.dart';
import 'llm.dart';
import 'media/inline_images.dart';
import 'models.dart';
import 'permissions.dart';
import 'plan.dart';
import 'tool_audit.dart';

/// A run's model choice (from its persona): a preferred provider, a model
/// for it, and a temperature. All empty = the normal provider order.
class ModelChoice {
  final String? providerId;
  final String model;
  final double? temperature;
  const ModelChoice({this.providerId, this.model = '', this.temperature});
}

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

  /// Told about every tool call once it is settled (ran, failed or was
  /// refused), for the tool activity log.
  final void Function(Chat chat, ToolCallRec call, AuditDecision decision, AuditStatus status, Duration took)? onToolAudit;

  Agent({required this.pool, required this.tools, required this.gate, this.workspace, this.imageClient, this.onToolAudit});

  void _audit(Chat chat, ToolCallRec call, AuditDecision d, AuditStatus s, [Duration took = Duration.zero]) {
    final f = onToolAudit;
    if (f == null) return;
    try {
      f(chat, call, d, s, took);
    } catch (_) {
      // The log must never break a run.
    }
  }

  Future<void> run({
    required Chat chat,
    required String systemPrompt,
    required int maxSteps,
    required CancelToken cancel,
    required void Function() onUpdate,
    bool Function(AgentTool tool)? allowTool,
    ModelChoice model = const ModelChoice(),
    bool unattended = false,
    String? keylessSystemPrompt,
  }) async {
    // The run's plan lives on its first assistant message (the top of the turn).
    ChatMessage? planHolder;
    final planTool = PlanUpdateTool(
      current: () => planHolder?.plan,
      onPlan: (p) {
        planHolder?.plan = p;
        onUpdate();
      },
    );
    try {
      await _loop(
        chat,
        systemPrompt,
        maxSteps,
        cancel,
        onUpdate,
        allowTool,
        model,
        planTool,
        (m) => planHolder ??= m,
        unattended,
        keylessSystemPrompt,
      );
    } finally {
      // Stopped, failed or out of steps: nothing is "in progress" any more.
      final last = chat.messages.isEmpty ? null : chat.messages.last;
      final failed = cancel.isCancelled || (last != null && last.role == 'assistant' && last.error != null);
      if (failed && (planHolder?.plan?.markStopped() ?? false)) onUpdate();
    }
  }

  Future<void> _loop(
    Chat chat,
    String systemPrompt,
    int maxSteps,
    CancelToken cancel,
    void Function() onUpdate,
    bool Function(AgentTool tool)? allowTool,
    ModelChoice model,
    PlanUpdateTool planTool,
    void Function(ChatMessage first) onTurnMessage,
    bool unattended,
    String? keylessSystemPrompt,
  ) async {
    final toolList = [
      for (final t in tools())
        if ((allowTool == null || allowTool(t)) && t.name != kPlanUpdateTool) t,
      planTool,
    ];
    final byName = {for (final t in toolList) t.name: t};
    final schemas = [for (final t in toolList) t.schema];
    // The tool list is sent with every request: its size comes off the budget.
    final schemaTokens = estimateTokens(schemas);
    var budget = kContextBudgetTokens;
    for (var step = 0; step < maxSteps; step++) {
      final msg = ChatMessage(role: 'assistant');
      chat.messages.add(msg);
      onTurnMessage(msg);
      onUpdate();
      late TurnResult r;
      List<Map<String, dynamic>> wire = const [];
      for (var attempt = 0; ; attempt++) {
        // Old file contents and long tool results are stubbed, older turns
        // compacted, so the request stays inside the model's context.
        wire = compactWire(
          toWire(systemPrompt, chat.messages.sublist(0, chat.messages.length - 1), workspace: workspace?.call()),
          budgetTokens: max(4000, budget - schemaTokens),
        );
        try {
          r = await pool.complete(
            messages: wire,
            tools: schemas,
            cancel: cancel,
            preferProvider: model.providerId,
            model: model.model,
            temperature: model.temperature,
            chatId: chat.id,
            keylessSystem: keylessSystemPrompt,
            // Neon Auto moved on to another provider: drop the partial reply.
            onSwitch: (entry) {
              msg
                ..content = ''
                ..reasoning = ''
                ..provider = entry
                ..autoSwitched = true;
              onUpdate();
            },
            onDelta: (acc, provider) {
              msg.content = acc.content.toString();
              msg.reasoning = acc.reasoning.toString();
              msg.provider = provider;
              onUpdate();
            },
          );
          break;
        } on CancelledException {
          msg.error = 'stopped';
          onUpdate();
          return;
        } on ProviderError catch (e) {
          // Neon Auto: no provider can serve this turn (tools / images / privacy / all resting).
          if (e.kind == kAutoNoneError) {
            msg.error = e.message;
            onUpdate();
            return;
          }
          // Neon Free limits: a countdown (one reply per 45 s) or "too long for the free chat".
          if (e.kind == kFreeLimitError) {
            msg.error = freeLimitErrorText(DateTime.now(), e.retryAfter?.inSeconds ?? kNeonFreeIntervalSeconds, e.message);
            onUpdate();
            return;
          }
          if (e.kind == kFreeTooLongError) {
            msg.error = '$kFreeTooLongError\n${e.message}';
            onUpdate();
            return;
          }
          final tooLong = isContextLengthError(e.status, e.message);
          if (tooLong && attempt == 0 && budget > kContextRetryBudgetTokens) {
            // "Prompt is too long": try once more with a much smaller request
            // (kept for the rest of this run).
            budget = kContextRetryBudgetTokens;
            msg
              ..content = ''
              ..reasoning = '';
            onUpdate();
            continue;
          }
          // A model without vision answers image parts with a 4xx; say so plainly.
          msg.error = tooLong
              ? '$kContextTooLongError\n${e.message}'
              : (wireHasImages(wire) && isVisionRejection(e.status, e.message) ? 'no-vision\n${e.message}' : e.message);
          onUpdate();
          return;
        } catch (e) {
          msg.error = e.toString();
          onUpdate();
          return;
        }
      }
      msg.content = r.content;
      msg.reasoning = r.reasoning;
      msg.provider = r.providerName;
      msg.viaAuto = r.viaAuto;
      msg.autoSwitched = r.autoSwitched || msg.autoSwitched;
      msg.keysOff.addAll(r.keysOff.where((k) => !msg.keysOff.contains(k)));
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
      // Neon Free has no tools: a `[[image: …]]` line asks for a picture,
      // which goes through generate_image (and its permission) like a tool call.
      var endAfterTools = false;
      if (r.lean && r.toolCalls.isEmpty && byName.containsKey(kGenerateImageTool)) {
        final im = parseImageMarker(r.content);
        if (im != null) {
          msg.content = im.rest;
          msg.toolCalls.add(
            ToolCallRec(
              id: 'free-image-${DateTime.now().microsecondsSinceEpoch}',
              name: kGenerateImageTool,
              args: jsonEncode({'prompt': im.prompt}),
            ),
          );
          endAfterTools = true;
        }
      }
      onUpdate();
      if (r.toolCalls.isEmpty && !endAfterTools) return;

      for (final call in msg.toolCalls) {
        if (cancel.isCancelled) {
          call.status = ToolStatus.denied;
          call.result = 'cancelled by user';
          _audit(chat, call, AuditDecision.deny, AuditStatus.notRun);
          continue;
        }
        final tool = byName[call.name];
        if (tool == null) {
          call.status = ToolStatus.error;
          call.result = 'error: unknown tool ${call.name}';
          _audit(chat, call, AuditDecision.deny, AuditStatus.error);
          continue;
        }
        // The plan only changes the plan card: it never asks.
        final internal = call.name == kPlanUpdateTool;
        // Unattended (scheduled) run: nobody can approve, so anything that
        // would ask is refused; only tools set to run without asking go on.
        if (unattended && !internal && !unattendedMayRun(call.name, gate.policyOf(call.name))) {
          call.status = ToolStatus.denied;
          call.result = kUnattendedRefusal;
          _audit(chat, call, AuditDecision.deny, AuditStatus.notRun);
          onUpdate();
          continue;
        }
        // "Always allow" runs without a sheet: logged as auto.
        final auto = internal || gate.policyOf(call.name) == ToolPolicy.allow;
        final d = internal ? GateDecision.allowed : await gate.check(call, chatId: chat.id, cancel: cancel);
        if (d != GateDecision.allowed) {
          _audit(chat, call, AuditDecision.deny, AuditStatus.notRun);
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
        final decision = auto ? AuditDecision.auto : AuditDecision.allow;
        // Nothing runs while a permission sheet is open (another chat's).
        if (!internal) await gate.whenIdle(cancel);
        if (cancel.isCancelled) {
          call.status = ToolStatus.denied;
          call.result = 'cancelled by user';
          _audit(chat, call, decision, AuditStatus.notRun);
          onUpdate();
          continue;
        }
        call.status = ToolStatus.running;
        onUpdate();
        final sw = Stopwatch()..start();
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
        sw.stop();
        _audit(chat, call, decision, call.status == ToolStatus.done ? AuditStatus.ok : AuditStatus.error, sw.elapsed);
        onUpdate();
      }
      if (cancel.isCancelled || endAfterTools) return;
    }
    chat.messages.add(ChatMessage(role: 'assistant', error: 'max-steps'));
    onUpdate();
  }
}
