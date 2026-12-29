# Neon Agent

<p align="center"><img src="assets/icon/neon_agent_icon.png" width="96" alt="Neon Agent"></p>

[فارسی](#فارسی) · [English](#english)

**1.0** · Neon Auto (free, no key) · new design · true-black AMOLED theme — [Download the latest release](https://github.com/saeedBzdev/Neonagent/releases/latest)

<p align="center">
  <img src="docs/screenshots/en-chat-black.png" width="30%" alt="Chat, Black theme">
  <img src="docs/screenshots/en-neon-auto-light.png" width="30%" alt="Neon Auto settings, Light theme">
  <img src="docs/screenshots/en-approval-black.png" width="30%" alt="Approval sheet, Black theme">
</p>

---

## فارسی

**نئون ایجنت** یک دستیار هوش مصنوعی شخصی و سبک برای اندروید است، با رابط کاملاً فارسی (راست‌به‌چپ) و انگلیسی.
مدل محلی یا توزیع لینوکس داخل برنامه ندارد؛ به هر API سازگار با OpenAI وصل می‌شود.

<p align="center">
  <img src="shots/empty-light.png" width="23%"> <img src="shots/chat-dark.png" width="23%"> <img src="shots/permission-light.png" width="23%"> <img src="shots/en-chat-dark.png" width="23%">
</p>

### امکانات نسخهٔ ۰.۱
- **گفتگو**: پاسخ جریانی (streaming)، مارک‌داون، چند گفتگوی ذخیره‌شده روی گوشی، کپی پیام، تولید دوباره، توقف.
- **سرویس‌دهنده‌ها و استخر کلید**: هر endpoint سازگار با OpenAI (آدرس پایه، شناسهٔ مدل، کلید API). چند سرویس به ترتیب اولویت؛
  در صورت خطای ۴۲۹، ۵xx، خطای کلید (۴۰۱/۴۰۳) یا خطای شبکه، خودکار سراغ بعدی می‌رود و وضعیت هر سرویس نمایش داده می‌شود.
  پیش‌تنظیم‌های رایگان DeepSeek V4.1 Flash: Inferaft، Fortytwo، Vaaya، OrcaRouter، OVH AI Endpoints (آدرس‌ها قابل ویرایش‌اند)؛ و Gemini (کلید Google AI Studio، نقطهٔ سازگار با OpenAI).
  کلیدها با `flutter_secure_storage` در Android Keystore نگه داشته می‌شوند و هرگز لاگ نمی‌شوند.
- **حلقهٔ ایجنت** با tool calling استاندارد OpenAI، سقف مراحل قابل تنظیم، کارت‌های جمع‌شوندهٔ ابزار (ورودی و نتیجه).
- **مجوز هر ابزار**: همیشه / هر بار بپرس (پیش‌فرض) / هرگز.
- **ابزارها**: جستجوی وب (بدون کلید: DuckDuckGo، Mojeek، Startpage، Brave، Bing؛ یا کلید اختیاری Brave Search / Tavily)، خواندن صفحه، فایل‌ها (پوشهٔ کاری برنامه + انتخاب/ذخیرهٔ فایل با SAF)،
  شل (`/system/bin/sh` در sandbox برنامه با timeout)، SSH (میزبان‌های ذخیره‌شده با رمز یا کلید خصوصی، TOFU برای کلید میزبان)،
  کنترل گوشی با AccessibilityService (خواندن صفحه به‌صورت درخت متنی، لمس، کشیدن، تایپ، بازگشت/خانه، باز کردن برنامه با نام)،
  کلیپ‌بورد، تاریخ و ساعت.
- **ایمنی کنترل گوشی**: هر اقدام به‌طور پیش‌فرض تأیید می‌خواهد؛ تایپ در فیلد رمز همیشه رد می‌شود؛ فهرست ممنوع قابل ویرایش
  (بانک، کیف پول، احراز هویت دومرحله‌ای، ایمیل).
- **دوزبانه**: فارسی (پیش‌فرض) و انگلیسی با ARBهای gen-l10n؛ انتخاب زبان در تنظیمات (سیستم / فارسی / English) فوراً اعمال و ذخیره می‌شود.
  دستور سیستمی پیش‌فرض هر زبان جداست.
- **بدون آنالیتیکس و تلهمتری**. تنها اتصال‌های شبکه: سرویس‌دهنده‌های انتخابی، ابزارهای وب و میزبان‌های SSH شما.

### طراحی (۰.۱.۴)
رابطی آرام به سبک برنامه‌های Gemini و Muse: صفحهٔ سفید در حالت روشن و مشکی در حالت تیره (پیش‌فرض: مثل گوشی)، سطح‌های نرم و گرد،
فاصله‌های دلباز و یک رنگ تأکید ملایم. پاسخ‌ها متن ساده روی صفحه‌اند، پیام شما در حبابی کم‌رنگ، کارت ابزارها جمع‌شده با یک خط وضعیت.

### تازه‌های ۰.۱.۴
- جستجو و خواندن صفحه با Keenable (اول از راه پراکسی خود برنامه، بعد کلید خودتان، بعد Keenable رایگان و موتورهای دیگر).
- پیوست از گالری، دوربین یا هر فایل و سندی (متن PDF و Word روی گوشی استخراج می‌شود).
- فایل‌هایی که ایجنت می‌سازد (سایت، یادداشت، کد، تصویر) به شکل کارت با پیش‌نمایش، «نمایش»، «باز کردن با…»، اشتراک‌گذاری و ذخیره در گوشی.
- سرورهای MCP در تنظیمات، با افزودن سریع Keenable.

### ساخت
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```
اسکرین‌شات‌ها: `flutter test tool/screens/screenshots_test.dart --update-goldens`

### امضا
کلید امضا در مخزن نیست. GitHub Actions (`.github/workflows/build.yml`) با secretهای
`NEONAGENT_KEYSTORE_BASE64`، `NEONAGENT_KEYSTORE_PASSWORD`، `NEONAGENT_KEY_ALIAS` و `NEONAGENT_KEY_PASSWORD` امضا می‌کند؛
اگر نباشند با کلید debug امضا می‌کند و در خروجی اعلام می‌کند.

---

## English

**Neon Agent** is a lightweight personal AI agent for Android with a fully Persian (RTL) and English UI.
No bundled Linux distro and no local models: it talks to any OpenAI-compatible API.

### v0.1 features
- **Chat**: streaming replies, Markdown, multiple chats saved locally (Hive), copy, regenerate, stop.
- **Providers & key pool**: any OpenAI-compatible endpoint (base URL, model id, API key). Several providers in priority order with
  automatic failover on 429, 5xx, bad key (401/403) or network errors, per-provider status and cooldown (honours `Retry-After`).
  Presets for free DeepSeek V4.1 Flash hosts — Inferaft, Fortytwo, Vaaya, OrcaRouter, OVH AI Endpoints — all editable; plus Gemini (Google AI Studio key, OpenAI-compatible endpoint, with Fetch models).
  Keys live in the Android Keystore via `flutter_secure_storage` and are never logged.
- **Agent loop** using OpenAI tool calling, configurable max steps, collapsible tool-call cards with arguments and results.
- **Per-tool permission**: always allow / ask every time (default) / never (a "never" tool is not offered to the model).
- **Tools**: `web_search` (DuckDuckGo HTML, no key), `fetch_url` (readable text), `file_list/read/write` (app workspace folder),
  `pick_file` / `save_file` (Storage Access Framework, the user chooses the file), `shell` (`/system/bin/sh` in the app sandbox, timeout),
  `ssh_run` (dartssh2, saved hosts with password or private key in secure storage, trust-on-first-use host keys),
  `phone_open_app` (launch an app by name through a launcher intent), `clipboard_read/write`, `datetime`.
- **No screen access**: since 0.1.6+9 there is no AccessibilityService; the app cannot read, tap, swipe or type on the phone screen.
- **Bilingual**: Persian (default, RTL) and English (LTR) through gen-l10n ARB files (`lib/l10n/app_fa.arb`, `app_en.arb`, generated by
  `tool/gen_arb.py`); language switch in Settings (System / فارسی / English) applies instantly and is persisted; default system prompt per language.
- **No analytics, no telemetry.** Network access only to your chosen providers, the web tools and your SSH hosts.

### Design (0.1.4)
A calm interface in the spirit of the Gemini and Muse apps: a pure white page in light mode and a pure black page in dark mode
(following the phone by default), soft neutral surfaces, generous spacing, Vazirmatn throughout, and one quiet teal accent
used only for actions, selection and focus. Replies are plain text on the page, your messages sit in a soft tinted bubble,
tool calls are collapsed cards with a one-line hint and a small status, and the composer is a floating pill.
Colour roles live in `lib/ui/theme.dart` (`Palette.white` / `Palette.black`); motion tokens in `lib/ui/motion.dart`
(150 / 240 / 340 ms, ease-out, no overshoot). With the system "remove animations" setting every duration becomes zero, the
typing dots and spinners stop, and the tool card body swaps instantly (`test/motion_test.dart`).
Screenshots in `shots/` are rendered by `tool/screens/screenshots_test.dart` (light and dark).

### Web search
`web_search` and `fetch_url` use [Keenable](https://keenable.ai): first through Neon Agent's proxy (no key needed),
then your own Keenable key if you add one in Settings → Web search, then keyless Keenable. If none answers, a saved
Brave Search / Tavily key and then free engines (DuckDuckGo, Mojeek, Startpage, Brave, Bing, SearXNG) are tried.
The proxy URL can be changed in Settings → Web search → Advanced.

### Files, artifacts and MCP (0.1.4)
- Attach photos from the gallery, take one with the camera, or pick any file/document (PDF and Word text is extracted on the phone).
- Files the agent makes (websites, notes, code, images) appear as cards with a preview, View (in-app, sites served from the
  phone's loopback so CSS/JS load), Open with…, Share and Save to phone.
- Settings → MCP servers: remote MCP tool servers (Streamable HTTP or SSE), with a one-tap Keenable preset.

### Build
Flutter 3.50.x (Dart 3.14), JDK 17, Android SDK 36/37.
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64   # → build/app/outputs/flutter-apk/app-release.apk
```
Screenshots (goldens, fictional data): `flutter test tool/screens/screenshots_test.dart --update-goldens` → `shots/`.

### Signing / CI
No signing key is in this repository. `.github/workflows/build.yml` (manual `workflow_dispatch` or a `v*` tag) runs analyze + tests and
builds a release arm64 APK signed from the repo secrets `NEONAGENT_KEYSTORE_BASE64` (base64 of the .jks), `NEONAGENT_KEYSTORE_PASSWORD`,
`NEONAGENT_KEY_ALIAS`, `NEONAGENT_KEY_PASSWORD`. It verifies the signing certificate and uploads the APK plus a `.sha256` file as an artifact.
If a secret is missing it falls back to the debug key, names the file `…-DEBUG-SIGNED.apk` and says so in a warning and the job summary.
Locally, without `android/app/key.properties`, release builds are debug-signed too.

### Privacy
Chats, settings and SSH host entries are stored only on the device. API keys, SSH passwords and private keys are stored with
`flutter_secure_storage`. `android:allowBackup="false"`.

### License
Personal project. Vazirmatn font: SIL Open Font License 1.1.
