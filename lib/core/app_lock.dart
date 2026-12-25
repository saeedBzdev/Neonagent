import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'models.dart';
import 'native.dart';

/// What an unlock / enable / disable attempt came to.
enum LockOutcome {
  ok,

  /// The user closed the prompt: nothing changes (a locked app stays locked).
  cancelled,

  /// Too many tries; the phone itself unlocks the prompt again later.
  lockout,

  /// No biometric and no screen lock on this phone.
  notEnrolled,

  /// The sensor is busy or off for now.
  unavailable,

  /// The phone can't do it (Android 8 or older, no support).
  unsupported,

  /// Anything else (the app was in the background, a native error).
  failed,
}

/// Optional app lock (off by default). Locks on a cold start and when the
/// app comes back after [AppSettings.lockTimeout] seconds in the background,
/// and only the phone's own biometric / screen-lock prompt opens it. Leaving
/// for a system screen the app opened (file picker, share sheet, permission
/// dialog) does not lock, for up to [externalCap].
class AppLock extends ChangeNotifier {
  final NativeBridge native;
  final AppSettings Function() settings;
  final Future<void> Function() save;
  final DateTime Function() now;

  AppLock({required this.native, required this.settings, required this.save, DateTime Function()? now}) : now = now ?? DateTime.now;

  /// A pause caused by a picker / share sheet / permission dialog never locks
  /// unless the user stays away this long.
  static const externalCap = Duration(minutes: 10);

  bool _locked = false;
  bool _busy = false;
  DateTime? _hiddenAt;
  bool _hiddenForExternal = false;
  LockOutcome? _last;

  bool get enabled => settings().appLock;

  /// Content is covered until [unlock] succeeds.
  bool get locked => _locked;

  /// A system prompt is open.
  bool get busy => _busy;

  /// The last unlock attempt's outcome while locked (for the lock screen's message).
  LockOutcome? get lastOutcome => _last;

  Duration get timeout => Duration(seconds: settings().lockTimeout);

  void coldStart() {
    _locked = enabled;
    _hiddenAt = null;
    _last = null;
    notifyListeners();
  }

  /// The app went to the background (hidden / paused).
  void onHidden() {
    if (!enabled || _locked || _hiddenAt != null) return;
    _hiddenAt = now();
    _hiddenForExternal = _busy || ExternalUi.active;
  }

  /// The app is in front again: lock when it was away for at least the timeout.
  void onResumed() {
    final at = _hiddenAt;
    _hiddenAt = null;
    if (!enabled || _locked || at == null) return;
    final away = now().difference(at);
    if (_hiddenForExternal && away <= externalCap) return;
    if (away >= timeout) {
      _locked = true;
      _last = null;
      notifyListeners();
    }
  }

  static LockOutcome _outcome(String r) => switch (r) {
    'ok' => LockOutcome.ok,
    'cancel' => LockOutcome.cancelled,
    'lockout' => LockOutcome.lockout,
    'none' => LockOutcome.notEnrolled,
    'unavailable' => LockOutcome.unavailable,
    'unsupported' => LockOutcome.unsupported,
    _ => LockOutcome.failed,
  };

  /// Whether this phone can verify the user right now.
  Future<LockOutcome> status() async {
    try {
      return _outcome(await native.lockStatus());
    } on PlatformException {
      return LockOutcome.failed;
    } on MissingPluginException {
      return LockOutcome.unsupported;
    }
  }

  Future<LockOutcome> _authenticate(String title, String subtitle) async {
    try {
      return _outcome(await native.lockAuthenticate(title: title, subtitle: subtitle));
    } on PlatformException {
      return LockOutcome.failed;
    } on MissingPluginException {
      return LockOutcome.unsupported;
    }
  }

  Future<LockOutcome> _guarded(Future<LockOutcome> Function() f) async {
    if (_busy) return LockOutcome.failed;
    _busy = true;
    notifyListeners();
    try {
      return await f();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Shows the system prompt; opens the app on success. Cancelling keeps it
  /// locked. If the phone no longer has any biometric or screen lock (so it
  /// could never be opened), the lock turns itself off.
  Future<LockOutcome> unlock({required String title, String subtitle = ''}) async {
    if (!_locked) return LockOutcome.ok;
    final r = await _guarded(() async {
      final r = await _authenticate(title, subtitle);
      if (r == LockOutcome.ok) {
        _locked = false;
      } else if (r == LockOutcome.notEnrolled && await status() == LockOutcome.notEnrolled) {
        settings().appLock = false;
        _locked = false;
        await save();
      }
      return r;
    });
    _last = _locked ? r : null;
    notifyListeners();
    return r;
  }

  /// Turns the lock on, only after the phone can verify the user and one
  /// prompt succeeded. Otherwise it stays off and the outcome says why.
  Future<LockOutcome> enable({required String title, String subtitle = ''}) => _guarded(() async {
    if (enabled) return LockOutcome.ok;
    final s = await status();
    if (s != LockOutcome.ok) return s;
    final r = await _authenticate(title, subtitle);
    if (r != LockOutcome.ok) return r;
    settings().appLock = true;
    _locked = false;
    _hiddenAt = null;
    await save();
    return LockOutcome.ok;
  });

  /// Turns the lock off; asks for the biometric / screen lock first when the
  /// phone still has one.
  Future<LockOutcome> disable({required String title, String subtitle = ''}) => _guarded(() async {
    if (!enabled) return LockOutcome.ok;
    final s = await status();
    if (s == LockOutcome.ok) {
      final r = await _authenticate(title, subtitle);
      if (r != LockOutcome.ok) return r;
    } else if (s != LockOutcome.notEnrolled && s != LockOutcome.unsupported) {
      return s;
    }
    settings().appLock = false;
    _locked = false;
    _hiddenAt = null;
    await save();
    return LockOutcome.ok;
  });

  Future<void> setTimeoutSeconds(int seconds) async {
    if (!AppSettings.lockTimeouts.contains(seconds)) return;
    settings().lockTimeout = seconds;
    await save();
  }

  /// FLAG_SECURE on or off; false (and unchanged) when Android refused.
  Future<bool> setSecureScreen(bool on) async {
    try {
      await native.setSecureScreen(on);
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
    settings().secureScreen = on;
    await save();
    return true;
  }

  /// Re-applies the saved FLAG_SECURE on start.
  Future<void> applySecureScreen() async {
    try {
      await native.setSecureScreen(settings().secureScreen);
    } on PlatformException catch (e) {
      debugPrint('setSecureScreen: ${e.code}');
    } on MissingPluginException {
      // Tests / no Android host.
    }
  }
}
