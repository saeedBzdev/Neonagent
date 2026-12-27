/// Keeps model/tool runs going while the app is in the background and tells
/// the user when one finishes, fails or waits for their OK.
///
/// Android side: AgentRunService (foreground service, type dataSync) and
/// RunNotifications in Kotlin. Notifications never contain the reply text,
/// only the chat title and a short status. If the user declines the Android
/// 13+ notification permission, runs still continue in the background; there
/// is just no notice.
library;

import 'package:flutter/widgets.dart';

import 'native.dart';

/// Localized notification texts, set by the UI (the core has no BuildContext).
class RunTexts {
  final String working, workingDetail, done, failed, needsYou, runsChannel, repliesChannel, untitled;

  /// A scheduled (unattended) run stopped at a tool that needs the user's OK.
  final String needsApproval;

  /// The agent's browser task finished / needs the user to fill a field.
  final String browserDone, browserTakeOver;
  const RunTexts({
    this.needsApproval = 'Needs your approval: open the chat to continue',
    this.browserDone = 'Browser task finished',
    this.browserTakeOver = 'The browser needs you: take over to fill a field',
    required this.working,
    required this.workingDetail,
    required this.done,
    required this.failed,
    required this.needsYou,
    required this.runsChannel,
    required this.repliesChannel,
    required this.untitled,
  });

  static const en = RunTexts(
    working: 'Neon Agent is working',
    workingDetail: 'Keeps going if you switch apps',
    done: 'Reply ready',
    failed: 'The run stopped with an error',
    needsYou: 'Waiting for your permission',
    runsChannel: 'Running tasks',
    repliesChannel: 'Replies',
    untitled: 'Untitled',
  );
}

enum RunOutcome { done, failed, stopped }

class BackgroundRuns {
  final NativeBridge native;

  /// Whether the app is in front; injectable for tests.
  final bool Function() isForeground;

  /// Called once, on the first run, to remember that the notification
  /// permission was asked (so the system dialog is never shown again by us).
  final bool Function() askedBefore;
  final Future<void> Function() markAsked;

  RunTexts texts = RunTexts.en;
  final Set<String> _active = {};
  bool _serviceOn = false;

  BackgroundRuns({
    required this.native,
    required this.askedBefore,
    required this.markAsked,
    bool Function()? isForeground,
  }) : isForeground = isForeground ?? _appInFront;

  static bool _appInFront() {
    try {
      final s = WidgetsBinding.instance.lifecycleState;
      return s == null || s == AppLifecycleState.resumed;
    } catch (_) {
      return true; // no Flutter binding (pure Dart tests)
    }
  }

  bool get serviceOn => _serviceOn;

  /// A run started in [chatId] (the user just sent, so the app is in front).
  Future<void> started(String chatId) async {
    _active.add(chatId);
    _quiet(native.cancelChatNotice(chatId));
    if (!askedBefore()) {
      await markAsked();
      try {
        await native.requestNotifications();
      } catch (_) {
        // Denied or unavailable: the run goes on, just without notices.
      }
    }
    if (_serviceOn || !_active.contains(chatId)) return;
    try {
      _serviceOn = await native.runStart(
        title: texts.working,
        text: texts.workingDetail,
        runsChannel: texts.runsChannel,
        repliesChannel: texts.repliesChannel,
      );
    } catch (_) {
      _serviceOn = false;
    }
    // Everything may have finished while we waited for the dialog.
    if (_active.isEmpty) await _stopService();
  }

  /// The run in [chatId] ended. A notice is shown only when the app is in the
  /// background and the user did not stop the run themselves.
  Future<void> finished(String chatId, {required String title, required RunOutcome outcome}) async {
    _active.remove(chatId);
    if (_active.isEmpty) await _stopService();
    if (outcome == RunOutcome.stopped || isForeground()) return;
    await _notify(chatId, title, outcome == RunOutcome.done ? texts.done : texts.failed);
  }

  /// The end of a scheduled run in [chatId], whether or not the app is in
  /// front. [title] is the task's name; the reply never goes in a notice.
  Future<void> notifyScheduled(String chatId, String title, {required bool ok, bool needsApproval = false}) =>
      _notify(chatId, title, needsApproval ? texts.needsApproval : (ok ? texts.done : texts.failed));

  /// A notice about the agent's browser task in [chatId], also while the app
  /// is open (the user may be in another chat). Never the page's content.
  Future<void> notifyBrowser(String chatId, String title, String text) => _notify(chatId, title, text);

  /// A tool in [chatId] waits for the permission sheet while the app is away.
  Future<void> needsAttention(String chatId, String title) async {
    if (isForeground()) return;
    await _notify(chatId, title, texts.needsYou);
  }

  Future<void> _notify(String chatId, String title, String text) async {
    try {
      await native.notifyChat(
        chatId: chatId,
        title: title.trim().isEmpty ? texts.untitled : title,
        text: text,
        runsChannel: texts.runsChannel,
        repliesChannel: texts.repliesChannel,
      );
    } catch (_) {}
  }

  Future<void> _stopService() async {
    if (!_serviceOn) return;
    _serviceOn = false;
    try {
      await native.runStop();
    } catch (_) {}
  }

  static void _quiet(Future<void> f) => f.catchError((Object _) {});
}
