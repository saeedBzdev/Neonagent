/// Where a scheduled task's run happens, called from Kotlin
/// (`ScheduledRunner`) on the `neonagent/scheduled` channel:
///
/// * App open: its own [AppState] runs it ([attachScheduledHost]), so only
///   one isolate ever has the database open.
/// * App closed: a background FlutterEngine starts [runHeadlessScheduled]
///   (entry point `scheduledMain` in main.dart), which opens the database,
///   runs the one task, closes the database and reports back. If the user
///   opens the app meanwhile, Kotlin asks it to `abort` first.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce/hive_ce.dart';

import '../l10n/app_localizations.dart';
import 'app_locale.dart';
import 'app_state.dart';
import 'background_runs.dart';
import 'native.dart';
import 'scheduled_tasks.dart';
import 'secrets.dart';

const _channel = MethodChannel('neonagent/scheduled');

/// The app's strings for [state]'s language (no BuildContext here).
L scheduledL(AppState state) => lookupL(resolveAppLocale(state.settings.language, PlatformDispatcher.instance.locales));

RunTexts runTextsOf(L l) => RunTexts(
  working: l.bgWorking,
  workingDetail: l.bgWorkingDetail,
  done: l.bgDone,
  failed: l.bgFailed,
  needsYou: l.bgNeedsYou,
  needsApproval: l.taskNeedsApprovalNotice,
  browserDone: l.browserNoticeDone,
  browserTakeOver: l.browserNoticeTakeOver,
  runsChannel: l.bgChannelRuns,
  repliesChannel: l.bgChannelReplies,
  untitled: l.untitled,
);

/// What Kotlin gets back: ok | failed | needsApproval | interrupted | skipped.
String outcomeName(TaskRunStatus? s) => s?.name ?? 'skipped';

/// App open: scheduled runs go through [state]. [handler] is exposed for tests.
Future<Object?> Function(MethodCall) scheduledHostHandler(AppState state) => (call) async {
  final args = call.arguments is Map ? Map<String, dynamic>.from(call.arguments as Map) : const <String, dynamic>{};
  final id = args['taskId'];
  if (id is! String) return 'skipped';
  switch (call.method) {
    case 'run':
      try {
        final l = scheduledL(state);
        return outcomeName(await state.runScheduledTask(id, defaultPrompt: l.defaultSystemPrompt));
      } catch (_) {
        return 'failed';
      }
    case 'cancel':
      state.cancelTaskRun(id);
      return true;
  }
  return null;
};

void attachScheduledHost(AppState state) => _channel.setMethodCallHandler(scheduledHostHandler(state));

/// App closed: runs the one task Kotlin hands over, then closes the database.
Future<void> runHeadlessScheduled() async {
  AppState? state;
  String? taskId;
  Future<void>? work;
  _channel.setMethodCallHandler((call) async {
    if (call.method != 'abort') return null;
    // The user opened the app: stop, save, and let go of the database.
    final s = state;
    final id = taskId;
    if (s != null && id != null) s.cancelTaskRun(id);
    try {
      await work?.timeout(const Duration(seconds: 4));
    } catch (_) {}
    try {
      await Hive.close();
    } catch (_) {}
    return true;
  });
  var outcome = 'failed';
  Future<void> body() async {
    taskId = await _channel.invokeMethod<String>('takeTask');
    final id = taskId;
    if (id == null) {
      outcome = 'skipped';
      return;
    }
    final s = state = AppState(secrets: SecureSecretStore());
    await s.init(await const NativeBridge().filesDir(), headless: true);
    final l = scheduledL(s);
    s.background.texts = runTextsOf(l);
    outcome = outcomeName(await s.runScheduledTask(id, defaultPrompt: l.defaultSystemPrompt));
  }

  try {
    await (work = body());
  } catch (e) {
    debugPrint('NeonAgent: scheduled run failed (${e.runtimeType})');
    outcome = 'failed';
  } finally {
    final s = state;
    if (s != null) {
      for (final m in s.mcpServers) {
        try {
          s.mcp.disconnect(m.id);
        } catch (_) {}
      }
    }
    try {
      await Hive.close();
    } catch (_) {}
    try {
      await _channel.invokeMethod<bool>('finished', outcome);
    } catch (_) {}
  }
}
