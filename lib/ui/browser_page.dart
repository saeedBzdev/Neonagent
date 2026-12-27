/// The in-app browser on screen.
///
/// The WebView itself lives at the app's root ([BrowserHost]), under every
/// screen, from the moment it is made until the app process ends: closing
/// or minimizing the browser screen never disposes or detaches it, so pages
/// keep loading and their scripts keep running while the user is in other
/// chats, and the agent's browser tools work with the screen closed.
///
/// [BrowserPage] is a route whose page area is a transparent "window"
/// through which that WebView shows (it is moved to sit exactly there). It
/// has an address / search bar (http and https only, the same blocks as the
/// tools), back / forward / reload, "Ask the agent about this page", the
/// task's "Submit without asking" switch, take over / hand back, and
/// minimize. While minimized, [BrowserPill] floats over every screen.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/app_state.dart';
import '../core/browser/browser_logic.dart';
import '../core/browser/browser_session.dart';
import '../core/net_guard.dart' show isLocalHost;
import '../l10n/app_localizations.dart';
import 'motion.dart';
import 'theme.dart';

/// Opens the browser screen on [nav] (making the WebView first, blank).
Future<void> openBrowserPage(NavigatorState nav, BrowserSession session, {AppState? state}) async {
  unawaited(session.ensureReady().catchError((Object e) => debugPrint('NeonAgent: browser init failed (${e.runtimeType})')));
  await nav.push(BrowserRoute(session: session, state: state));
}

/// The browser screen's route: opaque (screens under it are not drawn, so
/// the WebView under the navigator shows through the page area) and with
/// no modal barrier (it would swallow touches meant for the page).
class BrowserRoute extends PageRoute<void> {
  final BrowserSession session;
  final AppState? state;
  BrowserRoute({required this.session, this.state});

  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  bool get opaque => true;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 180);

  @override
  Widget buildModalBarrier() => const SizedBox.shrink();

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      BrowserPage(session: session, state: state);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      FadeTransition(opacity: animation, child: child);
}

class BrowserPage extends StatefulWidget {
  final BrowserSession session;

  /// For "Ask the agent about this page" (null in tests: the button hides).
  final AppState? state;
  const BrowserPage({super.key, required this.session, this.state});

  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  final _address = TextEditingController();
  final _focus = FocusNode();
  String? _addressError;
  bool _asking = false;
  BrowserSession get session => widget.session;

  @override
  void initState() {
    super.initState();
    _address.text = session.url == 'about:blank' ? '' : session.url;
    session.addListener(_syncAddress);
    // Not during build: the host listens to the session.
    scheduleMicrotask(() => session.setPageVisible(true));
  }

  @override
  void dispose() {
    session.removeListener(_syncAddress);
    final s = session;
    scheduleMicrotask(() => s.setPageVisible(false));
    _address.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _syncAddress() {
    if (_focus.hasFocus) return;
    final u = session.url == 'about:blank' ? '' : session.url;
    if (_address.text != u) _address.text = u;
  }

  Future<void> _go(String input) async {
    final l = L.of(context);
    final u = browserAddressToUri(input);
    if (u == null) return;
    var problem = browserUrlProblem(u);
    if (problem == null && await isLocalHost(u.host)) problem = 'local';
    if (!mounted) return;
    if (problem != null) {
      setState(() => _addressError = l.browserAddressBlocked);
      return;
    }
    setState(() => _addressError = null);
    _focus.unfocus();
    try {
      await session.navigate(u);
    } catch (_) {
      if (mounted) setState(() => _addressError = l.browserAddressBlocked);
    }
  }

  Future<void> _askAgent() async {
    final st = widget.state;
    if (st == null || _asking) return;
    final l = L.of(context);
    setState(() => _asking = true);
    try {
      final a = await st.attachBrowserPage();
      if (!mounted) return;
      if (a == null) {
        setState(() => _addressError = l.browserNothingToAsk);
        return;
      }
      Haptics.tap();
      Navigator.of(context).maybePop();
    } catch (_) {
      if (mounted) setState(() => _addressError = l.browserReadFailed);
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final c = session.controller;
        final user = session.userInControl;
        final task = session.task;
        final driving = session.agentDriving;
        final canNavigate = c != null && !driving;
        return Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: Column(
              children: [
                Material(
                  color: pal.bg,
                  child: SafeArea(
                    bottom: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 8, 2),
                          child: Row(
                            children: [
                              IconButton(
                                key: const ValueKey('browser-minimize'),
                                tooltip: l.browserMinimize,
                                icon: const Icon(Icons.keyboard_arrow_down_rounded),
                                onPressed: () => Navigator.of(context).maybePop(),
                              ),
                              Expanded(
                                child: TextField(
                                  key: const ValueKey('browser-address'),
                                  controller: _address,
                                  focusNode: _focus,
                                  enabled: !driving,
                                  textDirection: TextDirection.ltr,
                                  keyboardType: TextInputType.url,
                                  textInputAction: TextInputAction.go,
                                  autocorrect: false,
                                  maxLines: 1,
                                  style: const TextStyle(fontSize: 14),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    hintText: l.browserAddressHint,
                                    errorText: _addressError,
                                    prefixIcon: const Icon(Icons.public, size: 18),
                                  ),
                                  onSubmitted: _go,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 8, 0),
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: l.browserBack,
                                icon: const Icon(Icons.arrow_back_rounded),
                                onPressed: canNavigate ? session.goBack : null,
                              ),
                              IconButton(
                                tooltip: l.browserForward,
                                icon: const Icon(Icons.arrow_forward_rounded),
                                onPressed: canNavigate ? session.goForward : null,
                              ),
                              IconButton(
                                tooltip: l.browserReload,
                                icon: const Icon(Icons.refresh_rounded),
                                onPressed: c == null ? null : session.reload,
                              ),
                              const Spacer(),
                              if (widget.state != null)
                                TextButton.icon(
                                  key: const ValueKey('browser-ask-agent'),
                                  onPressed: session.active && !_asking ? _askAgent : null,
                                  icon: const Icon(Icons.forum_outlined, size: 18),
                                  label: Text(l.browserAskAgent),
                                ),
                            ],
                          ),
                        ),
                        if (task != null && task.running) ...[
                          _ControlBanner(user: user, needsYou: task.status == BrowserTaskStatus.needsYou),
                          SwitchListTile(
                            key: const ValueKey('browser-submit-toggle'),
                            dense: true,
                            value: task.submitWithoutAsking,
                            onChanged: session.setSubmitWithoutAsking,
                            title: Text(l.browserSubmitWithoutAsking, style: const TextStyle(fontSize: 13.5)),
                            subtitle: Text(l.browserSubmitWithoutAskingHint, style: TextStyle(fontSize: 12, color: pal.muted)),
                          ),
                        ],
                        if (session.progress < 100) LinearProgressIndicator(value: session.progress / 100, minHeight: 2),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: c == null || !session.active
                      ? ColoredBox(
                          color: pal.bg,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(l.browserEmpty, textAlign: TextAlign.center, style: TextStyle(color: pal.muted, height: 1.6)),
                            ),
                          ),
                        )
                      : _ViewportWindow(session: session, absorb: driving),
                ),
                Material(
                  color: pal.bg,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: user
                          ? FilledButton.icon(
                              key: const ValueKey('browser-hand-back'),
                              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                              onPressed: () {
                                Haptics.tap();
                                session.handBack();
                              },
                              icon: const Icon(Icons.smart_toy_outlined),
                              label: Text(l.browserHandBack),
                            )
                          : OutlinedButton.icon(
                              key: const ValueKey('browser-take-over'),
                              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                              onPressed: c == null || !(task?.running ?? false)
                                  ? null
                                  : () {
                                      Haptics.tap();
                                      session.takeOver();
                                    },
                              icon: const Icon(Icons.pan_tool_alt_outlined),
                              label: Text(l.browserTakeOver),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ControlBanner extends StatelessWidget {
  final bool user;
  final bool needsYou;
  const _ControlBanner({required this.user, required this.needsYou});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final text = user ? l.browserUserControl : (needsYou ? l.browserNeedsYou : l.browserAgentControl);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('browser-control-banner'),
        width: double.infinity,
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
        color: user || needsYou ? pal.accentSoft : pal.surface,
        child: Row(
          children: [
            Icon(user || needsYou ? Icons.pan_tool_alt_outlined : Icons.smart_toy_outlined, size: 18, color: user ? pal.accent : pal.muted),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(fontSize: 13, height: 1.4, color: pal.text))),
          ],
        ),
      ),
    );
  }
}

/// The transparent page area: reports where it is so the WebView under the
/// screens is drawn exactly there. While the agent drives, it swallows the
/// user's touches (they watch; "Take over" gives them the page).
class _ViewportWindow extends StatefulWidget {
  final BrowserSession session;
  final bool absorb;
  const _ViewportWindow({required this.session, required this.absorb});

  @override
  State<_ViewportWindow> createState() => _ViewportWindowState();
}

class _ViewportWindowState extends State<_ViewportWindow> {
  void _report() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    widget.session.setViewport(box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    return LayoutBuilder(
      builder: (context, _) => widget.absorb
          ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}, onPanDown: (_) {}, child: const SizedBox.expand())
          : const IgnorePointer(child: SizedBox.expand()),
    );
  }
}

/// The app root's browser layer: the one WebView (under the screens, never
/// disposed), the app itself, and the floating pill while minimized.
class BrowserHost extends StatelessWidget {
  final BrowserSession session;
  final AppState? state;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  const BrowserHost({super.key, required this.session, required this.navigatorKey, required this.child, this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      // The app is passed through untouched, so a browser change never rebuilds it.
      child: KeyedSubtree(key: const ValueKey('browser-host-app'), child: child),
      builder: (context, app) {
        final c = session.controller;
        final vp = session.viewport;
        return Stack(
          fit: StackFit.expand,
          children: [
            if (c == null)
              const SizedBox.shrink(key: ValueKey('browser-host-web'))
            else if (vp == null)
              Positioned.fill(key: const ValueKey('browser-host-web'), child: _HostedWebView(controller: c))
            else
              Positioned.fromRect(key: const ValueKey('browser-host-web'), rect: vp, child: _HostedWebView(controller: c)),
            app!,
            if (session.active && !session.pageVisible)
              BrowserPill(
                key: const ValueKey('browser-host-pill'),
                session: session,
                onOpen: () {
                  final nav = navigatorKey.currentState;
                  if (nav != null) unawaited(openBrowserPage(nav, session, state: state));
                },
                onStop: () => state != null ? unawaited(state!.stopBrowserTask()) : unawaited(session.close()),
              )
            else
              const SizedBox.shrink(key: ValueKey('browser-host-pill')),
          ],
        );
      },
    );
  }
}

class _HostedWebView extends StatelessWidget {
  final WebViewController controller;
  const _HostedWebView({required this.controller});

  // A GlobalKey keeps the platform view when the layer moves or resizes.
  static final _key = GlobalKey(debugLabel: 'neon-webview');

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: WebViewWidget(key: _key, controller: controller));
}

/// The small floating pill shown on every screen while the browser is
/// minimized: site + status; tap to bring the browser back, ✕ to stop.
class BrowserPill extends StatelessWidget {
  final BrowserSession session;
  final VoidCallback onOpen;
  final VoidCallback onStop;
  const BrowserPill({super.key, required this.session, required this.onOpen, required this.onStop});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final host = Uri.tryParse(session.url)?.host ?? '';
    final task = session.task;
    final status = switch (task?.status) {
      _ when session.userInControl => l.browserYouHaveControl,
      BrowserTaskStatus.needsYou => l.browserNeedsYou,
      BrowserTaskStatus.working => session.progress < 100 ? l.browserLoading(session.progress) : l.browserAgentControlShort,
      BrowserTaskStatus.done => l.browserTaskDone,
      BrowserTaskStatus.failed => l.browserTaskFailed,
      _ => session.progress < 100 ? l.browserLoading(session.progress) : l.browserOpenPage,
    };
    final alert = task?.status == BrowserTaskStatus.needsYou;
    final top = MediaQuery.paddingOf(context).top + 60;
    return Positioned(
      top: top,
      left: 0,
      right: 0,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Material(
            color: alert ? pal.accentSoft : pal.surface,
            elevation: 6,
            shadowColor: Colors.black.withValues(alpha: .25),
            shape: StadiumBorder(side: BorderSide(color: alert ? pal.accent : pal.line)),
            clipBehavior: Clip.antiAlias,
            child: Semantics(
              button: true,
              label: '${l.browserTitle}: $host, $status',
              child: InkWell(
                key: const ValueKey('browser-pill'),
                onTap: () {
                  Haptics.tap();
                  onOpen();
                },
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 4, 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(alert ? Icons.pan_tool_alt_outlined : Icons.public, size: 18, color: pal.accent),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              host.isEmpty ? l.browserTitle : host,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: pal.text),
                            ),
                            Text(status, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: pal.muted)),
                          ],
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: l.browserStop,
                        child: InkResponse(
                          key: const ValueKey('browser-pill-stop'),
                          radius: 22,
                          onTap: () {
                            Haptics.tap();
                            onStop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Icon(Icons.close_rounded, size: 18, color: pal.muted),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The strip above the composer while the agent browser has a page open
/// (kept for older layouts; the chat now relies on [BrowserPill]).
class BrowserBar extends StatelessWidget {
  final BrowserSession session;
  final AppState? state;
  const BrowserBar({super.key, required this.session, this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (!session.active) return const SizedBox.shrink();
        final l = L.of(context);
        final pal = context.pal;
        final host = Uri.tryParse(session.url)?.host ?? session.url;
        return Container(
          key: const ValueKey('browser-bar'),
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
          decoration: BoxDecoration(
            border: Border.all(color: pal.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(session.userInControl ? Icons.pan_tool_alt_outlined : Icons.public, size: 18, color: pal.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  session.title.isNotEmpty ? session.title : host,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: pal.text),
                ),
              ),
              TextButton(
                key: const ValueKey('browser-watch'),
                onPressed: () => openBrowserPage(Navigator.of(context), session, state: state),
                child: Text(l.browserWatch),
              ),
              IconButton(
                tooltip: l.browserClose,
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: session.close,
              ),
            ],
          ),
        );
      },
    );
  }
}
