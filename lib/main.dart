import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_locale.dart';
import 'core/app_state.dart';
import 'core/mcp_oauth.dart';
import 'core/native.dart';
import 'core/scheduled_host.dart';
import 'core/secrets.dart';
import 'l10n/app_localizations.dart';
import 'ui/app_lock_gate.dart';
import 'ui/browser_page.dart';
import 'ui/chat_page.dart';
import 'ui/launch_intro.dart';
import 'ui/theme.dart';

export 'core/app_locale.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind the status and navigation bars; screens pad themselves with SafeArea.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  // Hold the Android splash until the orb is decoded, so the intro's first
  // frame shows the very same orb (no blank flash, no jump).
  final binding = WidgetsBinding.instance..deferFirstFrame();
  final orb = await loadOrbImage();
  // The first Flutter frame (which replaces the Android splash) is the launch
  // intro; the app initialises underneath it and fades in when ready.
  runApp(
    LaunchGate<AppState>(
      init: () async {
        final state = AppState(secrets: SecureSecretStore());
        // A scheduled task running in the background lets go of the database first.
        try {
          await const NativeBridge().scheduledHandoff();
        } catch (_) {}
        await state.init(await const NativeBridge().filesDir());
        // Connectors catalog: never blocks the UI, bundled copy always works.
        unawaited(state.connectors.refresh());
        // First start with no provider (or only the Neon Free the app added
        // by itself): Neon Auto, the keyless free-provider router, answers.
        await state.seedNeonAutoIfFresh();
        // From now on scheduled tasks run here, and WorkManager matches the saved tasks.
        attachScheduledHost(state);
        unawaited(state.syncSchedules());
        // MCP servers connect in the background; a chat waits a few seconds for them at most.
        unawaited(state.mcp.ensureConnected());
        return state;
      },
      themeOf: (s) => s.settings.theme,
      orb: orb,
      builder: (_, state) => NeonAgentApp(state: state),
    ),
  );
  binding.allowFirstFrame();
}

/// Background entry point for a scheduled task while the app is closed
/// (started by Kotlin `ScheduledRunner` in its own FlutterEngine, no UI).
@pragma('vm:entry-point')
Future<void> scheduledMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  await runHeadlessScheduled();
}

class NeonAgentApp extends StatefulWidget {
  final AppState state;
  final Widget? home; // screenshots / tests
  const NeonAgentApp({super.key, required this.state, this.home});

  /// The app's navigator (the browser pill opens the browser screen with it).
  static final navigatorKey = GlobalKey<NavigatorState>();

  @override
  State<NeonAgentApp> createState() => _NeonAgentAppState();
}

/// App-link hops land here: the engine pushes the opened URI as a route, so
/// an `neonagent://oauth/callback?…` redirect from the external browser is
/// handed to the pending connector sign-in flow ([OAuthRedirect]).
class _NeonAgentAppState extends State<NeonAgentApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // didPushRouteInformation only fires for the Router API; the engine's
  // default deep-link hop still arrives as a plain route push.
  @override
  // ignore: deprecated_member_use
  Future<bool> didPushRoute(String route) async {
    // Any other deep link is left untouched (not handled by this observer).
    return OAuthRedirect.handleRoute(route);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    // Only theme / language changes rebuild the app shell; chat streaming
    // notifies [AppState] and is listened to by the pages that show it.
    return ListenableBuilder(
      listenable: state.appearance,
      builder: (context, _) {
        final lang = state.settings.language;
        return MaterialApp(
          title: 'Neon Agent',
          navigatorKey: NeonAgentApp.navigatorKey,
          debugShowCheckedModeBanner: false,
          // Default 'system': Light or Dark (graphite) with the phone;
          // 'black' is the true-black AMOLED rendering of the dark theme.
          theme: buildTheme(Brightness.light),
          darkTheme: darkThemeFor(state.settings.theme),
          themeMode: themeModeOf(state.settings.theme),
          builder: (context, child) => Theme(
            // Persian (RTL) text drops Latin tracking: it would break the joins.
            data: themeForDirection(Theme.of(context), Directionality.of(context)),
            child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: overlayStyleFor(context.pal),
            // Optional app lock: covers everything (dialogs included) until unlocked.
            // The browser's WebView lives here, under every screen, for the
            // whole app run (see BrowserHost); the lock covers it too.
            child: AppLockGate(
              lock: state.lock,
              child: BrowserHost(
                session: state.browser,
                state: state,
                navigatorKey: NeonAgentApp.navigatorKey,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
          ),
          // Always resolved through [resolveAppLocale]: `system` follows the
          // phone's primary language live (fa → Persian, anything else →
          // English); WidgetsApp re-runs the callback when it changes.
          locale: lang == 'fa' || lang == 'en' ? Locale(lang) : null,
          supportedLocales: kSupportedLocales,
          localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
          localeListResolutionCallback: (device, supported) => resolveAppLocale(lang, device),
          home: widget.home ?? ChatPage(state: state),
        );
      },
    );
  }
}
