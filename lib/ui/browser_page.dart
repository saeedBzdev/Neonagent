/// The agent browser on screen: watch what the agent does live, take over
/// (log in, solve a captcha) and hand control back. Also the small bar the
/// chat shows while a page is open.
library;

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/browser/browser_session.dart';
import '../l10n/app_localizations.dart';
import 'motion.dart';
import 'theme.dart';

class BrowserPage extends StatelessWidget {
  final BrowserSession session;
  const BrowserPage({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final c = session.controller;
        final user = session.userInControl;
        final host = Uri.tryParse(session.url)?.host ?? '';
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  session.title.isNotEmpty ? session.title : l.browserTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: pal.text),
                ),
                if (host.isNotEmpty)
                  Text(
                    host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(fontSize: 12, color: pal.muted),
                  ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: l.browserBack,
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: c == null || !user ? null : session.goBack,
              ),
              IconButton(
                tooltip: l.browserForward,
                icon: const Icon(Icons.arrow_forward_rounded),
                onPressed: c == null || !user ? null : session.goForward,
              ),
              IconButton(
                tooltip: l.browserReload,
                icon: const Icon(Icons.refresh_rounded),
                onPressed: c == null ? null : session.reload,
              ),
            ],
          ),
          body: Column(
            children: [
              Semantics(
                liveRegion: true,
                child: Container(
                  key: const ValueKey('browser-control-banner'),
                  width: double.infinity,
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 10),
                  color: user ? pal.accentSoft : pal.surface,
                  child: Row(
                    children: [
                      Icon(user ? Icons.pan_tool_alt_outlined : Icons.smart_toy_outlined, size: 18, color: user ? pal.accent : pal.muted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          user ? l.browserUserControl : l.browserAgentControl,
                          style: TextStyle(fontSize: 13, height: 1.4, color: pal.text),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (session.progress < 100) LinearProgressIndicator(value: session.progress / 100, minHeight: 2),
              Expanded(
                child: c == null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(l.browserEmpty, textAlign: TextAlign.center, style: TextStyle(color: pal.muted, height: 1.6)),
                        ),
                      )
                    // While the agent drives, taps do nothing: the user watches.
                    : IgnorePointer(ignoring: !user, child: WebViewWidget(controller: c)),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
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
                      onPressed: c == null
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
        );
      },
    );
  }
}

/// The strip above the composer while the agent browser has a page open.
class BrowserBar extends StatelessWidget {
  final BrowserSession session;
  const BrowserBar({super.key, required this.session});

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      session.title.isNotEmpty ? session.title : host,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: pal.text),
                    ),
                    Text(
                      session.userInControl ? l.browserYouHaveControl : l.browserAgentControlShort,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: pal.muted),
                    ),
                  ],
                ),
              ),
              TextButton(
                key: const ValueKey('browser-watch'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BrowserPage(session: session))),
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
