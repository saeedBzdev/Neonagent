/// Settings → About: app name and mark, version and build, a short
/// description, the Telegram channel and GitHub links, and the licenses.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/native.dart';
import '../../core/version.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'settings_widgets.dart';

/// App name shown on the About screen (a brand name: the same in both languages).
const kAboutAppName = 'Neon Agent';

class AboutPage extends StatelessWidget {
  /// Opens a link outside the app (the system browser or the Telegram app);
  /// tests inject one. Returns false when nothing could open it.
  final Future<bool> Function(String url)? openUrl;
  const AboutPage({super.key, this.openUrl});

  Future<void> _open(BuildContext context, String url) async {
    Haptics.tap();
    var ok = false;
    try {
      ok = await (openUrl ?? const NativeBridge().openUrl)(url);
    } catch (_) {
      ok = false;
    }
    if (ok || !context.mounted) return;
    // No app could open it: copy the link so the user can paste it.
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) showToast(context, Icons.link_rounded, L.of(context).aboutOpenFailed);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    return Scaffold(
      appBar: AppBar(title: Text(l.about)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const SizedBox(height: Space.xl),
          const Center(child: NeonMark(size: 88, glow: .6)),
          const SizedBox(height: Space.lg),
          Text(
            kAboutAppName,
            key: const ValueKey('about-name'),
            textAlign: TextAlign.center,
            style: TextStyle(color: pal.text, fontWeight: FontWeight.w700, fontSize: TypeScale.headline),
          ),
          const SizedBox(height: Space.xs),
          Text(
            l.aboutVersionBuild(kAppVersion, '$kAppBuild'),
            key: const ValueKey('about-version'),
            textAlign: TextAlign.center,
            style: TextStyle(color: pal.muted, fontSize: TypeScale.label),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xxl, Space.md, Space.xxl, Space.sm),
            child: Text(
              l.aboutDescription,
              textAlign: TextAlign.center,
              style: TextStyle(color: pal.text, fontSize: TypeScale.body, height: 1.6),
            ),
          ),
          const SizedBox(height: Space.md),
          SettingsGroup(
            children: [
              ListTile(
                key: const ValueKey('about-telegram'),
                leading: const IconTile(Icons.send_rounded),
                title: Text(l.aboutTelegram),
                subtitle: Text('$kTelegramChannel · ${l.aboutTelegramSub}'),
                trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                onTap: () => _open(context, kTelegramUrl),
              ),
              ListTile(
                key: const ValueKey('about-github'),
                leading: const IconTile(Icons.code_rounded),
                title: Text(l.aboutGithub),
                subtitle: Text(l.aboutGithubSub),
                trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                onTap: () => _open(context, kGithubUrl),
              ),
              ListTile(
                key: const ValueKey('about-licenses'),
                leading: const IconTile(Icons.description_outlined),
                title: Text(l.aboutLicenses),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: kAboutAppName,
                  applicationVersion: '$kAppVersion ($kAppBuild)',
                  applicationIcon: const Padding(padding: EdgeInsets.all(Space.sm), child: NeonMark(size: 48, glow: 0)),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xxl, Space.lg, Space.xxl, 0),
            child: Text(
              kGithubUrl,
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              style: TextStyle(color: pal.muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
