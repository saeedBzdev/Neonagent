import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/app_state.dart';
import 'core/native.dart';
import 'core/secrets.dart';
import 'l10n/app_localizations.dart';
import 'ui/chat_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind the status and navigation bars; screens pad themselves with SafeArea.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final state = AppState(secrets: SecureSecretStore());
  await state.init(await const NativeBridge().filesDir());
  // MCP servers connect in the background; a chat waits a few seconds for them at most.
  state.mcp.ensureConnected();
  runApp(NeonAgentApp(state: state));
}

const kSupportedLocales = [Locale('fa'), Locale('en')];

/// 'system' follows the phone's languages (fa or en); anything else falls back to Persian.
Locale resolveAppLocale(String setting, List<Locale>? device) {
  if (setting == 'fa' || setting == 'en') return Locale(setting);
  for (final l in device ?? const <Locale>[]) {
    if (l.languageCode == 'fa' || l.languageCode == 'en') return Locale(l.languageCode);
  }
  return const Locale('fa');
}

class NeonAgentApp extends StatelessWidget {
  final AppState state;
  final Widget? home; // screenshots / tests
  const NeonAgentApp({super.key, required this.state, this.home});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final lang = state.settings.language;
        return MaterialApp(
          title: 'Neon Agent',
          debugShowCheckedModeBanner: false,
          // Default 'system': white when the phone is light, black when it is dark.
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: themeModeOf(state.settings.theme),
          builder: (context, child) =>
              AnnotatedRegion<SystemUiOverlayStyle>(value: overlayStyleFor(context.pal), child: child ?? const SizedBox.shrink()),
          locale: lang == 'system' ? null : Locale(lang),
          supportedLocales: kSupportedLocales,
          localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
          localeListResolutionCallback: (device, supported) => resolveAppLocale(lang, device),
          home: home ?? ChatPage(state: state),
        );
      },
    );
  }
}
