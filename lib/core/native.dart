import 'package:flutter/services.dart';

/// Thin wrapper over the app's own Kotlin code (MainActivity). No
/// third-party plugins involved, and no access to the phone screen.
class NativeBridge {
  static const _ch = MethodChannel('neonagent/native');
  const NativeBridge();

  Future<T?> _call<T>(String m, [Map<String, dynamic>? a]) {
    // Calls that put a system screen over the app (pickers, share sheet,
    // permission dialogs) must not trip the app lock. The unlock prompt itself
    // is covered by [AppLock.busy].
    if (!ExternalUi.methods.contains(m)) return _ch.invokeMethod<T>(m, a);
    ExternalUi.begin();
    return _ch.invokeMethod<T>(m, a).whenComplete(ExternalUi.end);
  }

  Future<String> filesDir() async => (await _call<String>('filesDir')) ?? '';

  /// Text another app shared to Neon (share sheet), once; null when none is waiting.
  Future<String?> takeSharedText() => _call<String>('takeSharedText');

  /// The chat whose "reply ready" notification was tapped, once; null when none.
  Future<String?> takeOpenChat() => _call<String>('takeOpenChat');

  /// Starts (or updates) the foreground service that keeps a run alive in the
  /// background, with its quiet "working" notification. False if Android refused.
  Future<bool> runStart({required String title, required String text, required String runsChannel, required String repliesChannel}) async =>
      (await _call<bool>('runStart', {'title': title, 'text': text, 'runsChannel': runsChannel, 'repliesChannel': repliesChannel})) ?? false;

  Future<void> runStop() => _call<bool>('runStop');

  /// A notification for one chat (reply ready / error / waiting). False when notifications are off.
  Future<bool> notifyChat({required String chatId, required String title, required String text, required String runsChannel, required String repliesChannel}) async =>
      (await _call<bool>('notifyChat', {
        'chatId': chatId,
        'title': title,
        'text': text,
        'runsChannel': runsChannel,
        'repliesChannel': repliesChannel,
      })) ??
      false;

  Future<void> cancelChatNotice(String chatId) => _call<bool>('cancelChatNotice', {'chatId': chatId});

  /// Starts voice input in [lang] (fa-IR / en-US). Asks for RECORD_AUDIO on the
  /// first use. Returns started | denied | unavailable | busy.
  Future<String> sttStart(String lang) async => (await _call<String>('sttStart', {'lang': lang})) ?? 'unavailable';
  Future<void> sttStop() => _call<bool>('sttStop');
  Future<void> sttCancel() => _call<bool>('sttCancel');

  /// Reads [text] aloud in [lang]. Returns ok | nolang | unavailable | busy.
  Future<String> ttsSpeak(String text, String lang) async => (await _call<String>('ttsSpeak', {'text': text, 'lang': lang})) ?? 'unavailable';
  Future<void> ttsStop() => _call<bool>('ttsStop');

  /// Android 13+: asks for POST_NOTIFICATIONS (no-op before 13). True when notifications can be shown.
  Future<bool> requestNotifications() async => (await _call<bool>('requestNotifications')) ?? false;

  /// Opens the system file picker (SAF). Returns {name, size, text} or null if cancelled.
  Future<Map<String, dynamic>?> pickFile({int maxBytes = 1 << 20}) async {
    final r = await _call<Map>('pickFile', {'maxBytes': maxBytes});
    return r == null ? null : Map<String, dynamic>.from(r);
  }

  /// SAF "save as": the user chooses where. Returns the content URI or null.
  Future<String?> saveFile(String name, String content) => _call<String>('saveFile', {'name': name, 'content': content});

  /// Opens the system picker for one or more attachments. Each picked file is
  /// copied into [dir]; images are downscaled to at most [maxDim] px and about
  /// [maxImageBytes]. Returns one map per file: {name, path, mime, size, kind
  /// (image | pdf | other), binary, pdfText?, error?}; empty if cancelled.
  /// [source]: `gallery` (Android Photo Picker, several images), `camera`
  /// (one photo) or `files` (system document picker, any type, several).
  Future<List<Map<String, dynamic>>> pickAttachments({
    required String dir,
    String source = 'files',
    int maxItems = 4,
    int maxImageBytes = 1536 * 1024,
    int maxDim = 1600,
    int maxFileBytes = 20 << 20,
  }) async {
    final r = await _call<List>('pickAttachments', {
      'dir': dir,
      'source': source,
      'maxItems': maxItems,
      'maxImageBytes': maxImageBytes,
      'maxDim': maxDim,
      'maxFileBytes': maxFileBytes,
    });
    return [for (final e in r ?? const []) Map<String, dynamic>.from(e as Map)];
  }

  /// SAF "save as" for an existing file (e.g. a generated image). Returns the content URI or null.
  Future<String?> saveFileFrom(String path, String name, String mime) => _call<String>('saveFileFrom', {'path': path, 'name': name, 'mime': mime});

  /// Hands a workspace file to another app: "Open with…" chooser, or the
  /// share sheet when [share] is true (FileProvider content URI, read-only).
  Future<bool> openFile(String path, {String? mime, bool share = false, String? title}) async =>
      (await _call<bool>('openFile', {'path': path, 'mime': mime ?? '', 'share': share, 'title': ?title})) ?? false;

  /// Opens a link in the phone's browser.
  Future<bool> openUrl(String url) async => (await _call<bool>('openUrl', {'url': url})) ?? false;

  /// Launcher apps whose label or package contains [name].
  Future<List<Map<String, String>>> findApps(String name) async {
    final r = await _call<List>('findApps', {'name': name}) ?? [];
    return [for (final e in r) Map<String, String>.from(e as Map)];
  }

  Future<bool> launch(String pkg) async => (await _call<bool>('launch', {'pkg': pkg})) ?? false;

  /// App lock: whether the phone can verify the user (biometric or its screen
  /// lock). ok | none (nothing enrolled) | unavailable (try later) | unsupported.
  Future<String> lockStatus() async => (await _call<String>('lockStatus')) ?? 'unsupported';

  /// Shows the system unlock prompt. ok | cancel | lockout | none | unavailable | busy | error | unsupported.
  Future<String> lockAuthenticate({required String title, String subtitle = ''}) async =>
      (await _call<String>('lockAuthenticate', {'title': title, 'subtitle': subtitle})) ?? 'error';

  /// FLAG_SECURE: the app is blank in Recents and can't be captured.
  Future<void> setSecureScreen(bool on) => _call<bool>('setSecureScreen', {'on': on});

  /// Scheduled tasks (WorkManager): enqueue one task's work ([WorkSpec.toArgs]). False if refused.
  Future<bool> scheduleTask(Map<String, Object> args) async => (await _call<bool>('scheduleTask', args)) ?? false;

  Future<void> cancelTask(String id) => _call<bool>('cancelTask', {'id': id});

  /// The tasks' works: {id, state, next (epoch ms or 0)}.
  Future<List<Map<String, dynamic>>> listScheduled() async {
    final r = await _call<List>('listScheduled');
    return [for (final e in r ?? const []) Map<String, dynamic>.from(e as Map)];
  }

  /// Before the app opens its database: stops a scheduled run that is going
  /// on in the background (headless) and waits until it has let go of it.
  Future<void> scheduledHandoff() => _call<bool>('scheduledHandoff');
}

/// Tracks native calls that cover the app with a system screen, so that
/// leaving the app for them (and coming back) does not lock it.
class ExternalUi {
  ExternalUi._();

  static const methods = {'pickFile', 'saveFile', 'saveFileFrom', 'pickAttachments', 'openFile', 'requestNotifications', 'sttStart'};

  /// How long after such a call returns a pause still counts as caused by it.
  static const grace = Duration(seconds: 3);

  static DateTime Function() now = DateTime.now;
  static int _depth = 0;
  static DateTime? _lastEnd;

  static void begin() => _depth++;

  static void end() {
    if (_depth > 0) _depth--;
    _lastEnd = now();
  }

  /// A system screen is up, or one closed a moment ago.
  static bool get active => _depth > 0 || (_lastEnd != null && now().difference(_lastEnd!) < grace);

  /// Tests only.
  static void reset() {
    _depth = 0;
    _lastEnd = null;
    now = DateTime.now;
  }
}

/// Calls from the Kotlin side (`neonagent/events`): shareReceived, openChat,
/// sttPartial / sttFinal / sttError / sttEnd, ttsDone. One handler for the
/// channel, any number of listeners per method.
class NativeEvents {
  static const _ch = MethodChannel('neonagent/events');
  static final Map<String, List<Future<void> Function()>> _on = {};
  static final Map<String, List<void Function(Object? args)>> _onArgs = {};

  static void listen(String method, Future<void> Function() f) {
    _on.putIfAbsent(method, () => []).add(f);
    _ch.setMethodCallHandler(dispatch);
  }

  static void cancel(String method, Future<void> Function() f) => _on[method]?.remove(f);

  /// Like [listen], for events that carry a value.
  static void listenArgs(String method, void Function(Object? args) f) {
    _onArgs.putIfAbsent(method, () => []).add(f);
    _ch.setMethodCallHandler(dispatch);
  }

  static void cancelArgs(String method, void Function(Object? args) f) => _onArgs[method]?.remove(f);

  /// Delivers one event (the channel handler; tests call it directly).
  static Future<Object?> dispatch(MethodCall call) async {
    for (final f in List.of(_onArgs[call.method] ?? const <void Function(Object?)>[])) {
      f(call.arguments);
    }
    for (final f in List.of(_on[call.method] ?? const <Future<void> Function()>[])) {
      await f();
    }
    return null;
  }
}
