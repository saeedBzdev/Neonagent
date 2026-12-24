import 'dart:ui' show Locale;

/// The two languages the app ships.
const kSupportedLocales = [Locale('fa'), Locale('en')];

/// The app's language for a [setting] of `system` | `fa` | `en`.
///
/// `fa` / `en` are explicit choices. `system` (the default, also used on a
/// first run with no saved settings) follows the phone's *primary* language:
/// Persian when it is Persian, English for everything else (de, ar, tr, …).
/// An unknown setting value is treated as `system`.
Locale resolveAppLocale(String setting, List<Locale>? device) {
  if (setting == 'fa' || setting == 'en') return Locale(setting);
  final primary = (device == null || device.isEmpty) ? null : device.first;
  return primary?.languageCode == 'fa' ? const Locale('fa') : const Locale('en');
}
