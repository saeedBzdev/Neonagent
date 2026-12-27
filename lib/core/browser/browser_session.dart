/// The agent browser's WebView (one per app run, made on first use).
///
/// Hardening: JavaScript is on (the tools read pages through it) but no
/// JavaScript bridge is added; file and content access are off, mixed
/// content is never allowed, geolocation is off, and every navigation
/// (links, redirects, form posts) must be http(s) to a public host, so
/// file:, content:, javascript:, intent: and data: never load.
///
/// Storage: cookies, cache and site data live in Android WebView's own
/// storage inside this app's private data folder (other apps cannot read
/// it). Neon Agent does not add encryption on top; Settings → Agent browser
/// → Clear browser data deletes it.
library;

import 'dart:async';

import 'package:flutter/widgets.dart' show ChangeNotifier, Color;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'browser_logic.dart';

class BrowserSession extends ChangeNotifier implements BrowserDriver {
  WebViewController? _c;

  /// The WebView controller once a page was opened (the browser screen shows it).
  WebViewController? get controller => _c;

  String url = '';
  String title = '';

  /// Load progress 0–100.
  int progress = 100;

  /// Last main-frame load error, if any.
  String? lastError;

  bool _user = false;
  Completer<void>? _loading;

  /// A page is open (the chat shows the browser bar).
  bool get active => _c != null && url.isNotEmpty && url != 'about:blank';

  @override
  bool get userInControl => _user;

  /// The user takes over (to log in or solve a captcha): agent tools wait.
  void takeOver() {
    _user = true;
    notifyListeners();
  }

  /// Gives control back to the agent.
  void handBack() {
    _user = false;
    notifyListeners();
  }

  Future<WebViewController> _ensure() async {
    final existing = _c;
    if (existing != null) return existing;
    final c = WebViewController();
    await c.setJavaScriptMode(JavaScriptMode.unrestricted);
    await c.setBackgroundColor(const Color(0xFFFFFFFF));
    await c.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (r) => browserNavigationAllowed(r.url) ? NavigationDecision.navigate : NavigationDecision.prevent,
        onPageStarted: (u) {
          url = u;
          progress = 0;
          lastError = null;
          notifyListeners();
        },
        onProgress: (v) {
          progress = v;
          notifyListeners();
        },
        onPageFinished: (u) {
          url = u;
          progress = 100;
          unawaited(_afterLoad(c));
        },
        onUrlChange: (ch) {
          final u = ch.url;
          if (u != null) {
            url = u;
            notifyListeners();
          }
        },
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? true) {
            lastError = e.description;
            progress = 100;
            _done();
            notifyListeners();
          }
        },
      ),
    );
    final pc = c.platform;
    if (pc is AndroidWebViewController) {
      await pc.setAllowFileAccess(false);
      await pc.setAllowContentAccess(false);
      await pc.setMixedContentMode(MixedContentMode.neverAllow);
      await pc.setGeolocationEnabled(false);
      await pc.setMediaPlaybackRequiresUserGesture(true);
    }
    _c = c;
    return c;
  }

  Future<void> _afterLoad(WebViewController c) async {
    try {
      title = await c.getTitle() ?? '';
    } catch (_) {
      title = '';
    }
    _done();
    notifyListeners();
  }

  void _done() {
    final l = _loading;
    _loading = null;
    if (l != null && !l.isCompleted) l.complete();
  }

  Future<void> _waitLoaded(Duration max) async {
    final l = _loading;
    if (l == null) return;
    await l.future.timeout(max, onTimeout: () {});
  }

  @override
  Future<({String url, String title})> open(Uri u) async {
    final why = browserUrlProblem(u);
    if (why != null) throw ArgumentError(why);
    final c = await _ensure();
    _loading = Completer<void>();
    lastError = null;
    url = u.toString();
    notifyListeners();
    await c.loadRequest(u);
    await _waitLoaded(const Duration(seconds: 25));
    final err = lastError;
    if (err != null) throw StateError('the page did not load ($err)');
    return (url: url, title: title);
  }

  @override
  Future<Map<String, dynamic>> evalJson(String script) async {
    final c = _c;
    if (c == null || !active) throw StateError('no page is open; call $kBrowserOpenTool first');
    await _waitLoaded(const Duration(seconds: 10));
    return decodeJsJson(await c.runJavaScriptReturningResult(script));
  }

  @override
  Future<({String url, String title})> settle() async {
    // A click may start a navigation a moment later.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (progress < 100) {
      _loading ??= Completer<void>();
      await _waitLoaded(const Duration(seconds: 15));
    }
    return (url: url, title: title);
  }

  Future<void> goBack() async {
    final c = _c;
    if (c != null && await c.canGoBack()) await c.goBack();
  }

  Future<void> goForward() async {
    final c = _c;
    if (c != null && await c.canGoForward()) await c.goForward();
  }

  Future<void> reload() async {
    await _c?.reload();
  }

  /// Leaves the page (the browser bar goes away); cookies stay.
  Future<void> close() async {
    final c = _c;
    _user = false;
    url = '';
    title = '';
    progress = 100;
    notifyListeners();
    if (c != null) await c.loadRequest(Uri.parse('about:blank'));
  }

  /// Deletes cookies, cache and site storage of the agent browser.
  Future<void> clearData() async {
    await WebViewCookieManager().clearCookies();
    final c = _c ?? WebViewController();
    await c.clearCache();
    await c.clearLocalStorage();
    if (_c != null) await close();
  }
}
