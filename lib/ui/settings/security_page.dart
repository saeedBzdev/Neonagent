import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/app_lock.dart';
import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../l10n/app_localizations.dart';
import '../app_lock_gate.dart';
import '../theme.dart';
import '../tokens.dart';
import 'settings_widgets.dart';

/// Settings → Security: optional app lock (off by default), its timeout, and FLAG_SECURE.
class SecurityPage extends StatefulWidget {
  final AppState state;
  const SecurityPage({super.key, required this.state});

  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  LockOutcome? _status;

  AppLock get _lock => widget.state.lock;

  @override
  void initState() {
    super.initState();
    _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    final s = await _lock.status();
    if (mounted) setState(() => _status = s);
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggleLock(bool on) async {
    final l = L.of(context);
    final r = on
        ? await _lock.enable(title: l.lockPromptTitle, subtitle: l.lockPromptEnable)
        : await _lock.disable(title: l.lockPromptTitle, subtitle: l.lockPromptDisable);
    if (!mounted) return;
    if (r == LockOutcome.ok) {
      if (on) _say(l.lockEnabled);
      return;
    }
    if (r == LockOutcome.notEnrolled || r == LockOutcome.unsupported) unawaited(_refreshStatus());
    _say(lockMessage(l, r) ?? (on ? l.lockStaysOff : l.lockStaysOn));
  }

  Future<void> _toggleSecure(bool on) async {
    final l = L.of(context);
    if (!await _lock.setSecureScreen(on)) _say(l.secureScreenFailed);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.state, _lock]),
      builder: (context, _) {
        final st = widget.state.settings;
        final busy = _lock.busy;
        // Without biometric or screen lock the switch stays off and says why.
        final canEnable = _status == null || _status == LockOutcome.ok || _status == LockOutcome.unavailable;
        final explain = !st.appLock && _status != null ? lockMessage(l, _status) : null;
        return Scaffold(
          appBar: AppBar(title: Text(l.securityTitle)),
          body: ListView(
            padding: EdgeInsets.only(top: Space.sm, bottom: 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              SettingsGroup(
                children: [
                  SwitchListTile(
                    key: const ValueKey('security-app-lock'),
                    secondary: const IconTile(Icons.fingerprint_rounded),
                    title: Text(l.appLock),
                    subtitle: Text(explain ?? l.appLockSub, style: TextStyle(color: explain != null ? pal.warning : null)),
                    value: st.appLock,
                    onChanged: busy || (!st.appLock && !canEnable) ? null : _toggleLock,
                  ),
                  if (st.appLock)
                    SettingsChoice<int>(
                      key: const ValueKey('security-lock-timeout'),
                      icon: Icons.timer_outlined,
                      title: l.appLockTimeout,
                      dense: true,
                      options: [for (final s in AppSettings.lockTimeouts) (s, _timeoutLabel(l, s))],
                      value: st.lockTimeout,
                      onChanged: (v) => _lock.setTimeoutSeconds(v),
                    ),
                  SwitchListTile(
                    key: const ValueKey('security-secure-screen'),
                    secondary: const IconTile(Icons.visibility_off_outlined),
                    title: Text(l.secureScreen),
                    subtitle: Text(l.secureScreenSub),
                    value: st.secureScreen,
                    onChanged: _toggleSecure,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  static String _timeoutLabel(L l, int s) => switch (s) {
    0 => l.lockImmediately,
    30 => l.lock30s,
    60 => l.lock1m,
    _ => l.lock5m,
  };
}
