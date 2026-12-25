import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'tokens.dart';

/// User-facing text for a lock outcome; null when there is nothing to say.
String? lockMessage(L l, LockOutcome? o) => switch (o) {
  null || LockOutcome.ok || LockOutcome.cancelled => null,
  LockOutcome.notEnrolled => l.lockNotEnrolled,
  LockOutcome.unsupported => l.lockUnsupported,
  LockOutcome.unavailable => l.lockUnavailable,
  LockOutcome.lockout => l.lockLockout,
  LockOutcome.failed => l.lockFailed,
};

/// Covers the whole app (dialogs and sheets included) while [lock] is locked,
/// follows the app lifecycle to lock again after the timeout, and opens the
/// system prompt by itself once per lock (then from the Unlock button).
class AppLockGate extends StatefulWidget {
  final AppLock lock;
  final Widget child;
  const AppLockGate({super.key, required this.lock, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  late final AppLifecycleListener _life;
  bool _prompted = false;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onStateChange: _onLife);
    widget.lock.addListener(_changed);
    _maybePrompt();
  }

  @override
  void didUpdateWidget(AppLockGate old) {
    super.didUpdateWidget(old);
    if (old.lock != widget.lock) {
      old.lock.removeListener(_changed);
      widget.lock.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.lock.removeListener(_changed);
    _life.dispose();
    super.dispose();
  }

  void _onLife(AppLifecycleState s) {
    switch (s) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        widget.lock.onHidden();
      case AppLifecycleState.resumed:
        widget.lock.onResumed();
        _maybePrompt();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  void _changed() {
    if (!widget.lock.locked) _prompted = false;
    if (mounted) setState(() {});
    _maybePrompt();
  }

  /// Opens the prompt once per lock, only while the app is in front (a prompt
  /// started in the background would never show).
  void _maybePrompt() {
    final lock = widget.lock;
    if (_prompted || !lock.locked || lock.busy) return;
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    _prompted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _unlock();
    });
  }

  Future<void> _unlock() async {
    if (!widget.lock.locked || widget.lock.busy) return;
    await widget.lock.unlock(title: L.of(context).lockPromptTitle);
  }

  @override
  Widget build(BuildContext context) {
    final lock = widget.lock;
    final locked = lock.locked;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: locked,
          child: TickerMode(enabled: !locked, child: widget.child),
        ),
        if (locked) _LockCover(lock: lock, onUnlock: _unlock),
      ],
    );
  }
}

class _LockCover extends StatelessWidget {
  final AppLock lock;
  final VoidCallback onUnlock;
  const _LockCover({required this.lock, required this.onUnlock});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final msg = lockMessage(l, lock.lastOutcome);
    // Opaque: nothing of the chat shows through, and it takes every touch.
    return Material(
      key: const ValueKey('app-lock-cover'),
      color: pal.bg,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(Space.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const NeonMark(size: 72, glow: .6),
                const SizedBox(height: Space.xl),
                Icon(Icons.lock_outline_rounded, color: pal.muted, size: 22),
                const SizedBox(height: Space.sm),
                Text(
                  l.lockedTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: pal.text, fontSize: TypeScale.title, fontWeight: FontWeight.w600),
                ),
                if (msg != null) ...[
                  const SizedBox(height: Space.md),
                  Text(
                    msg,
                    key: const ValueKey('app-lock-message'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: pal.muted, fontSize: TypeScale.label),
                  ),
                ],
                const SizedBox(height: Space.xl),
                FilledButton.icon(
                  key: const ValueKey('app-lock-unlock'),
                  onPressed: lock.busy ? null : onUnlock,
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: Text(l.unlock),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
