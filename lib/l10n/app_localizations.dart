import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fa.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of L
/// returned by `L.of(context)`.
///
/// Applications need to include `L.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: L.localizationsDelegates,
///   supportedLocales: L.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the L.supportedLocales
/// property.
abstract class L {
  L(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static L of(BuildContext context) {
    return Localizations.of<L>(context, L)!;
  }

  static const LocalizationsDelegate<L> delegate = _LDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fa'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In fa, this message translates to:
  /// **'نئون ایجنت'**
  String get appTitle;

  /// No description provided for @newChat.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوی جدید'**
  String get newChat;

  /// No description provided for @settings.
  ///
  /// In fa, this message translates to:
  /// **'تنظیمات'**
  String get settings;

  /// No description provided for @noChats.
  ///
  /// In fa, this message translates to:
  /// **'هنوز گفتگویی نیست'**
  String get noChats;

  /// No description provided for @untitled.
  ///
  /// In fa, this message translates to:
  /// **'بی‌عنوان'**
  String get untitled;

  /// No description provided for @messagesCount.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, =0{بدون پیام} other{{count} پیام}}'**
  String messagesCount(int count);

  /// No description provided for @delete.
  ///
  /// In fa, this message translates to:
  /// **'حذف'**
  String get delete;

  /// No description provided for @deleteChatQ.
  ///
  /// In fa, this message translates to:
  /// **'این گفتگو حذف شود؟'**
  String get deleteChatQ;

  /// No description provided for @cancel.
  ///
  /// In fa, this message translates to:
  /// **'انصراف'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In fa, this message translates to:
  /// **'ذخیره'**
  String get save;

  /// No description provided for @add.
  ///
  /// In fa, this message translates to:
  /// **'افزودن'**
  String get add;

  /// No description provided for @open.
  ///
  /// In fa, this message translates to:
  /// **'باز کردن'**
  String get open;

  /// No description provided for @forget.
  ///
  /// In fa, this message translates to:
  /// **'فراموش کن'**
  String get forget;

  /// No description provided for @welcomeTitle.
  ///
  /// In fa, this message translates to:
  /// **'سلام! چه کاری انجام بدهم؟'**
  String get welcomeTitle;

  /// No description provided for @welcomeBody.
  ///
  /// In fa, this message translates to:
  /// **'جستجو در وب، کار با فایل‌ها، شل و SSH — هر اقدام حساس اول از شما اجازه می‌گیرد.'**
  String get welcomeBody;

  /// No description provided for @idea1.
  ///
  /// In fa, this message translates to:
  /// **'خلاصهٔ خبرهای امروز فناوری را پیدا کن'**
  String get idea1;

  /// No description provided for @idea2.
  ///
  /// In fa, this message translates to:
  /// **'یک فایل یادداشت با فهرست خرید این هفته بساز'**
  String get idea2;

  /// No description provided for @idea3.
  ///
  /// In fa, this message translates to:
  /// **'فضای آزاد و وضعیت سرورم را با SSH بررسی کن'**
  String get idea3;

  /// No description provided for @idea4.
  ///
  /// In fa, this message translates to:
  /// **'الان ساعت و تاریخ چند است؟'**
  String get idea4;

  /// No description provided for @noProviderTitle.
  ///
  /// In fa, this message translates to:
  /// **'هنوز سرویس‌دهنده‌ای اضافه نشده'**
  String get noProviderTitle;

  /// No description provided for @noProviderBody.
  ///
  /// In fa, this message translates to:
  /// **'یک سرویس سازگار با OpenAI و کلید API آن را اضافه کنید.'**
  String get noProviderBody;

  /// No description provided for @inputHint.
  ///
  /// In fa, this message translates to:
  /// **'پیام خود را بنویسید…'**
  String get inputHint;

  /// No description provided for @send.
  ///
  /// In fa, this message translates to:
  /// **'ارسال'**
  String get send;

  /// No description provided for @stop.
  ///
  /// In fa, this message translates to:
  /// **'توقف'**
  String get stop;

  /// No description provided for @copy.
  ///
  /// In fa, this message translates to:
  /// **'کپی'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In fa, this message translates to:
  /// **'کپی شد'**
  String get copied;

  /// No description provided for @regenerate.
  ///
  /// In fa, this message translates to:
  /// **'تولید دوباره'**
  String get regenerate;

  /// No description provided for @thinking.
  ///
  /// In fa, this message translates to:
  /// **'فرایند فکر'**
  String get thinking;

  /// No description provided for @stopped.
  ///
  /// In fa, this message translates to:
  /// **'متوقف شد.'**
  String get stopped;

  /// No description provided for @maxStepsReached.
  ///
  /// In fa, this message translates to:
  /// **'به سقف مراحل رسید. برای ادامه، «ادامه بده» بنویسید یا سقف را در تنظیمات بالا ببرید.'**
  String get maxStepsReached;

  /// No description provided for @errorPrefix.
  ///
  /// In fa, this message translates to:
  /// **'خطا در دریافت پاسخ:'**
  String get errorPrefix;

  /// No description provided for @arguments.
  ///
  /// In fa, this message translates to:
  /// **'ورودی'**
  String get arguments;

  /// No description provided for @result.
  ///
  /// In fa, this message translates to:
  /// **'نتیجه'**
  String get result;

  /// No description provided for @toolLabel.
  ///
  /// In fa, this message translates to:
  /// **'{name, select, web_search{جستجوی وب} fetch_url{خواندن صفحهٔ وب} generate_image{ساخت تصویر} generate_video{ساخت ویدیو} file_list{فهرست فایل‌ها} file_read{خواندن فایل} file_write{نوشتن فایل} pick_file{انتخاب فایل از گوشی} save_file{ذخیره در گوشی} shell{اجرای دستور شل} ssh_run{اجرای دستور SSH} clipboard_read{خواندن کلیپ‌بورد} clipboard_write{نوشتن در کلیپ‌بورد} datetime{تاریخ و ساعت} phone_open_app{باز کردن برنامه} fetch_url_local{دسترسی به شبکهٔ محلی} memory_save{ذخیره در حافظه} kb_search{جستجوی دانش‌نامه} plan_update{برنامهٔ کار} skill_load{خواندن مهارت} browser_open{باز کردن صفحه در مرورگر} browser_read{خواندن صفحهٔ مرورگر} browser_fill{پر کردن فرم} browser_click{کلیک در مرورگر} browser_submit{ارسال یا پرداخت در صفحه} other{{name}}}'**
  String toolLabel(String name);

  /// No description provided for @toolStatus.
  ///
  /// In fa, this message translates to:
  /// **'{status, select, pending{در انتظار} running{در حال اجرا} done{انجام شد} denied{رد شد} error{خطا} other{{status}}}'**
  String toolStatus(String status);

  /// No description provided for @confirmTitle.
  ///
  /// In fa, this message translates to:
  /// **'اجازهٔ «{tool}»؟'**
  String confirmTitle(String tool);

  /// No description provided for @confirmBody.
  ///
  /// In fa, this message translates to:
  /// **'ایجنت می‌خواهد این کار را با ورودی زیر انجام دهد:'**
  String get confirmBody;

  /// No description provided for @allowOnce.
  ///
  /// In fa, this message translates to:
  /// **'فقط همین بار'**
  String get allowOnce;

  /// No description provided for @allowAlways.
  ///
  /// In fa, this message translates to:
  /// **'همیشه برای این ابزار اجازه بده'**
  String get allowAlways;

  /// No description provided for @allowInChat.
  ///
  /// In fa, this message translates to:
  /// **'در این چت اجازه بده'**
  String get allowInChat;

  /// No description provided for @permDetails.
  ///
  /// In fa, this message translates to:
  /// **'دقیقاً چه اجرا می‌شود'**
  String get permDetails;

  /// No description provided for @permAskEveryTime.
  ///
  /// In fa, this message translates to:
  /// **'این ابزار حساس است و هر بار دوباره پرسیده می‌شود.'**
  String get permAskEveryTime;

  /// No description provided for @deny.
  ///
  /// In fa, this message translates to:
  /// **'رد'**
  String get deny;

  /// No description provided for @language.
  ///
  /// In fa, this message translates to:
  /// **'زبان'**
  String get language;

  /// No description provided for @langSystem.
  ///
  /// In fa, this message translates to:
  /// **'سیستم'**
  String get langSystem;

  /// No description provided for @theme.
  ///
  /// In fa, this message translates to:
  /// **'پوسته'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In fa, this message translates to:
  /// **'سیستم'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In fa, this message translates to:
  /// **'روشن'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In fa, this message translates to:
  /// **'تیره'**
  String get themeDark;

  /// No description provided for @agent.
  ///
  /// In fa, this message translates to:
  /// **'ایجنت'**
  String get agent;

  /// No description provided for @providers.
  ///
  /// In fa, this message translates to:
  /// **'سرویس‌دهنده‌ها و کلیدها'**
  String get providers;

  /// No description provided for @providersSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, =0{هیچ سرویس فعالی نیست} other{{count} سرویس فعال}}'**
  String providersSubtitle(int count);

  /// No description provided for @toolPermissions.
  ///
  /// In fa, this message translates to:
  /// **'مجوز ابزارها'**
  String get toolPermissions;

  /// No description provided for @toolPermissionsSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'همیشه / هر بار بپرس / هرگز'**
  String get toolPermissionsSubtitle;

  /// No description provided for @systemPrompt.
  ///
  /// In fa, this message translates to:
  /// **'دستور سیستمی'**
  String get systemPrompt;

  /// No description provided for @systemPromptDefault.
  ///
  /// In fa, this message translates to:
  /// **'پیش‌فرض (متناسب با زبان)'**
  String get systemPromptDefault;

  /// No description provided for @defaultSystemPrompt.
  ///
  /// In fa, this message translates to:
  /// **'تو «نئون ایجنت» هستی، دستیار شخصی هوشمند روی گوشی اندروید کاربر. همیشه به فارسی روان و مؤدبانه پاسخ بده، مگر کاربر زبان دیگری بخواهد. پاسخ‌ها کوتاه، دقیق و کاربردی باشند و از مارک‌داون استفاده کن. برای اطلاعات به‌روز از ابزار جستجوی وب و خواندن صفحه استفاده کن و منبع را ذکر کن. پیش از هر کار پرخطر (شل، SSH، باز کردن برنامه، نوشتن فایل) هدفش را کوتاه توضیح بده. تو هیچ دسترسی‌ای به صفحهٔ گوشی نداری: نمی‌توانی صفحه را ببینی یا بخوانی، لمس کنی، بکشی یا تایپ کنی؛ چنین ادعایی نکن. هرگز رمز عبور، کد تأیید یا اطلاعات بانکی را وارد یا درخواست نکن. اگر چیزی را نمی‌دانی، صادقانه بگو.'**
  String get defaultSystemPrompt;

  /// No description provided for @resetDefault.
  ///
  /// In fa, this message translates to:
  /// **'بازگشت به پیش‌فرض'**
  String get resetDefault;

  /// No description provided for @maxSteps.
  ///
  /// In fa, this message translates to:
  /// **'سقف مراحل ایجنت'**
  String get maxSteps;

  /// No description provided for @connections.
  ///
  /// In fa, this message translates to:
  /// **'اتصال‌ها'**
  String get connections;

  /// No description provided for @sshHosts.
  ///
  /// In fa, this message translates to:
  /// **'میزبان‌های SSH'**
  String get sshHosts;

  /// No description provided for @sshHostsSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, =0{هیچ میزبانی ذخیره نشده} other{{count} میزبان}}'**
  String sshHostsSubtitle(int count);

  /// No description provided for @about.
  ///
  /// In fa, this message translates to:
  /// **'درباره'**
  String get about;

  /// No description provided for @privacyTitle.
  ///
  /// In fa, this message translates to:
  /// **'بدون آنالیتیکس و ردیابی'**
  String get privacyTitle;

  /// No description provided for @privacyBody.
  ///
  /// In fa, this message translates to:
  /// **'برنامه فقط به سرویس‌دهنده‌های انتخابی شما، ابزارهای وب و میزبان‌های SSH شما وصل می‌شود. کلیدها در Android Keystore نگه داشته می‌شوند.'**
  String get privacyBody;

  /// No description provided for @version.
  ///
  /// In fa, this message translates to:
  /// **'نسخهٔ {v}'**
  String version(String v);

  /// No description provided for @addProvider.
  ///
  /// In fa, this message translates to:
  /// **'افزودن سرویس'**
  String get addProvider;

  /// No description provided for @editProvider.
  ///
  /// In fa, this message translates to:
  /// **'ویرایش سرویس'**
  String get editProvider;

  /// No description provided for @providersEmpty.
  ///
  /// In fa, this message translates to:
  /// **'هنوز سرویسی اضافه نشده.\nیکی از پیش‌تنظیم‌های رایگان DeepSeek V4.1 Flash یا یک سرویس دلخواه سازگار با OpenAI اضافه کنید.'**
  String get providersEmpty;

  /// No description provided for @poolHint.
  ///
  /// In fa, this message translates to:
  /// **'به ترتیب اولویت امتحان می‌شوند. اگر سرویسی خطای ۴۲۹، ۵xx، خطای کلید یا خطای شبکه بدهد، خودکار سراغ بعدی می‌رود. برای جابه‌جایی بکشید.'**
  String get poolHint;

  /// No description provided for @presetsTitle.
  ///
  /// In fa, this message translates to:
  /// **'پیش‌تنظیم‌های رایگان DeepSeek V4.1 Flash'**
  String get presetsTitle;

  /// No description provided for @customProvider.
  ///
  /// In fa, this message translates to:
  /// **'سرویس دلخواه'**
  String get customProvider;

  /// No description provided for @customProviderSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'هر API سازگار با OpenAI'**
  String get customProviderSubtitle;

  /// No description provided for @providerName.
  ///
  /// In fa, this message translates to:
  /// **'نام'**
  String get providerName;

  /// No description provided for @baseUrl.
  ///
  /// In fa, this message translates to:
  /// **'آدرس پایه (Base URL)'**
  String get baseUrl;

  /// No description provided for @baseUrlHelp.
  ///
  /// In fa, this message translates to:
  /// **'مثلاً https://example.com/v1'**
  String get baseUrlHelp;

  /// No description provided for @modelId.
  ///
  /// In fa, this message translates to:
  /// **'شناسهٔ مدل'**
  String get modelId;

  /// No description provided for @apiKey.
  ///
  /// In fa, this message translates to:
  /// **'کلید API'**
  String get apiKey;

  /// No description provided for @apiKeyHelp.
  ///
  /// In fa, this message translates to:
  /// **'در Android Keystore ذخیره می‌شود و هرگز نمایش داده نمی‌شود.'**
  String get apiKeyHelp;

  /// No description provided for @apiKeySaved.
  ///
  /// In fa, this message translates to:
  /// **'کلید ذخیره شده است. برای تغییر، کلید جدید را وارد کنید.'**
  String get apiKeySaved;

  /// No description provided for @apiKeyOptional.
  ///
  /// In fa, this message translates to:
  /// **'اختیاری: بدون کلید با محدودیت سرعت کمتر کار می‌کند.'**
  String get apiKeyOptional;

  /// No description provided for @getKeyAt.
  ///
  /// In fa, this message translates to:
  /// **'دریافت کلید: {url}'**
  String getKeyAt(String url);

  /// No description provided for @test.
  ///
  /// In fa, this message translates to:
  /// **'آزمایش'**
  String get test;

  /// No description provided for @testOk.
  ///
  /// In fa, this message translates to:
  /// **'اتصال برقرار است ✓'**
  String get testOk;

  /// No description provided for @testFailed.
  ///
  /// In fa, this message translates to:
  /// **'ناموفق'**
  String get testFailed;

  /// No description provided for @deleteProviderQ.
  ///
  /// In fa, this message translates to:
  /// **'این سرویس و کلیدش حذف شود؟'**
  String get deleteProviderQ;

  /// No description provided for @statusOk.
  ///
  /// In fa, this message translates to:
  /// **'سالم'**
  String get statusOk;

  /// No description provided for @statusRateLimited.
  ///
  /// In fa, this message translates to:
  /// **'محدودیت سرعت (۴۲۹)'**
  String get statusRateLimited;

  /// No description provided for @statusError.
  ///
  /// In fa, this message translates to:
  /// **'خطا'**
  String get statusError;

  /// No description provided for @statusUnknown.
  ///
  /// In fa, this message translates to:
  /// **'هنوز استفاده نشده'**
  String get statusUnknown;

  /// No description provided for @coolingDown.
  ///
  /// In fa, this message translates to:
  /// **'موقتاً کنار گذاشته شده'**
  String get coolingDown;

  /// No description provided for @permissionsHint.
  ///
  /// In fa, this message translates to:
  /// **'برای هر ابزار انتخاب کنید: همیشه مجاز، هر بار بپرس (پیش‌فرض) یا هرگز. ابزار «هرگز» اصلاً به مدل معرفی نمی‌شود.'**
  String get permissionsHint;

  /// No description provided for @policyAllow.
  ///
  /// In fa, this message translates to:
  /// **'همیشه'**
  String get policyAllow;

  /// No description provided for @policyAsk.
  ///
  /// In fa, this message translates to:
  /// **'بپرس'**
  String get policyAsk;

  /// No description provided for @policyDeny.
  ///
  /// In fa, this message translates to:
  /// **'هرگز'**
  String get policyDeny;

  /// No description provided for @addHost.
  ///
  /// In fa, this message translates to:
  /// **'افزودن میزبان'**
  String get addHost;

  /// No description provided for @editHost.
  ///
  /// In fa, this message translates to:
  /// **'ویرایش میزبان'**
  String get editHost;

  /// No description provided for @sshEmpty.
  ///
  /// In fa, this message translates to:
  /// **'هنوز میزبانی ذخیره نشده'**
  String get sshEmpty;

  /// No description provided for @hostLabel.
  ///
  /// In fa, this message translates to:
  /// **'نام نمایشی'**
  String get hostLabel;

  /// No description provided for @hostAddress.
  ///
  /// In fa, this message translates to:
  /// **'آدرس میزبان'**
  String get hostAddress;

  /// No description provided for @username.
  ///
  /// In fa, this message translates to:
  /// **'نام کاربری'**
  String get username;

  /// No description provided for @port.
  ///
  /// In fa, this message translates to:
  /// **'پورت'**
  String get port;

  /// No description provided for @authPassword.
  ///
  /// In fa, this message translates to:
  /// **'رمز عبور'**
  String get authPassword;

  /// No description provided for @authKey.
  ///
  /// In fa, this message translates to:
  /// **'کلید خصوصی'**
  String get authKey;

  /// No description provided for @password.
  ///
  /// In fa, this message translates to:
  /// **'رمز عبور'**
  String get password;

  /// No description provided for @privateKey.
  ///
  /// In fa, this message translates to:
  /// **'کلید خصوصی (PEM)'**
  String get privateKey;

  /// No description provided for @keyPassphrase.
  ///
  /// In fa, this message translates to:
  /// **'عبارت عبور کلید (اختیاری)'**
  String get keyPassphrase;

  /// No description provided for @secretSaved.
  ///
  /// In fa, this message translates to:
  /// **'ذخیره شده؛ برای تغییر مقدار جدید وارد کنید.'**
  String get secretSaved;

  /// No description provided for @hostKey.
  ///
  /// In fa, this message translates to:
  /// **'کلید میزبان'**
  String get hostKey;

  /// No description provided for @writing.
  ///
  /// In fa, this message translates to:
  /// **'در حال نوشتن…'**
  String get writing;

  /// No description provided for @chatDeleted.
  ///
  /// In fa, this message translates to:
  /// **'گفتگو حذف شد'**
  String get chatDeleted;

  /// No description provided for @dataResetNotice.
  ///
  /// In fa, this message translates to:
  /// **'داده‌های محلی رمزگشایی نشد و بازنشانی شد.'**
  String get dataResetNotice;

  /// No description provided for @undo.
  ///
  /// In fa, this message translates to:
  /// **'بازگردانی'**
  String get undo;

  /// No description provided for @riskHigh.
  ///
  /// In fa, this message translates to:
  /// **'حساس: می‌تواند روی گوشی یا سرور شما تغییر ایجاد کند'**
  String get riskHigh;

  /// No description provided for @riskNormal.
  ///
  /// In fa, this message translates to:
  /// **'فقط خواندنی یا کم‌خطر'**
  String get riskNormal;

  /// No description provided for @riskMcp.
  ///
  /// In fa, this message translates to:
  /// **'ابزار خارجی (MCP): این برنامه رفتار آن را تضمین نمی‌کند'**
  String get riskMcp;

  /// No description provided for @httpsRequired.
  ///
  /// In fa, this message translates to:
  /// **'برای آدرس‌های غیرمحلی فقط https مجاز است (توکن با http رمزنشده ارسال می‌شود).'**
  String get httpsRequired;

  /// No description provided for @mcpToolsChanged.
  ///
  /// In fa, this message translates to:
  /// **'{count} ابزار تغییر کرده و متوقف است'**
  String mcpToolsChanged(int count);

  /// No description provided for @mcpChangedHint.
  ///
  /// In fa, this message translates to:
  /// **'تعریف این ابزارها از زمان تأیید شما تغییر کرده است. تا دوباره تأییدشان نکنید به مدل داده نمی‌شوند.'**
  String get mcpChangedHint;

  /// No description provided for @mcpTrustChanges.
  ///
  /// In fa, this message translates to:
  /// **'اعتماد به نسخهٔ جدید'**
  String get mcpTrustChanges;

  /// No description provided for @attach.
  ///
  /// In fa, this message translates to:
  /// **'پیوست فایل یا عکس'**
  String get attach;

  /// No description provided for @removeAttachment.
  ///
  /// In fa, this message translates to:
  /// **'حذف پیوست'**
  String get removeAttachment;

  /// No description provided for @attachRejected.
  ///
  /// In fa, this message translates to:
  /// **'این فایل‌ها پشتیبانی نمی‌شوند یا خیلی بزرگ‌اند: {names}'**
  String attachRejected(String names);

  /// No description provided for @attachLimit.
  ///
  /// In fa, this message translates to:
  /// **'حداکثر ۴ تصویر و ۸ فایل در هر پیام'**
  String get attachLimit;

  /// No description provided for @attachFailed.
  ///
  /// In fa, this message translates to:
  /// **'انتخاب فایل ممکن نشد'**
  String get attachFailed;

  /// No description provided for @noVision.
  ///
  /// In fa, this message translates to:
  /// **'این مدل نمی‌تواند تصویر ببیند. یک مدل یا سرویس دارای قابلیت دید (vision) انتخاب کنید، یا پیام را بدون عکس بفرستید.'**
  String get noVision;

  /// No description provided for @imageGen.
  ///
  /// In fa, this message translates to:
  /// **'ساخت تصویر'**
  String get imageGen;

  /// No description provided for @imageGenOff.
  ///
  /// In fa, this message translates to:
  /// **'خاموش'**
  String get imageGenOff;

  /// No description provided for @imageGenProvider.
  ///
  /// In fa, this message translates to:
  /// **'سرویس‌دهنده'**
  String get imageGenProvider;

  /// No description provided for @imageGenModel.
  ///
  /// In fa, this message translates to:
  /// **'نام مدل تصویر'**
  String get imageGenModel;

  /// No description provided for @imageGenModelHelp.
  ///
  /// In fa, this message translates to:
  /// **'مثلاً gpt-image-1 یا dall-e-3'**
  String get imageGenModelHelp;

  /// No description provided for @imageGenHint.
  ///
  /// In fa, this message translates to:
  /// **'ابزار «ساخت تصویر» نشانی ‎/images/generations‎ همین سرویس را با همان کلید API صدا می‌زند. ساخت هر تصویر هزینه دارد، پس به‌طور پیش‌فرض هر بار از شما اجازه می‌گیرد.'**
  String get imageGenHint;

  /// No description provided for @saveToPhone.
  ///
  /// In fa, this message translates to:
  /// **'ذخیره در گوشی'**
  String get saveToPhone;

  /// No description provided for @saved.
  ///
  /// In fa, this message translates to:
  /// **'ذخیره شد'**
  String get saved;

  /// No description provided for @imageMissing.
  ///
  /// In fa, this message translates to:
  /// **'تصویر پیدا نشد'**
  String get imageMissing;

  /// No description provided for @recentChats.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوهای اخیر'**
  String get recentChats;

  /// No description provided for @appearance.
  ///
  /// In fa, this message translates to:
  /// **'ظاهر'**
  String get appearance;

  /// No description provided for @webSearch.
  ///
  /// In fa, this message translates to:
  /// **'جستجوی وب'**
  String get webSearch;

  /// No description provided for @webSearchFree.
  ///
  /// In fa, this message translates to:
  /// **'موتورهای رایگان، بدون کلید'**
  String get webSearchFree;

  /// No description provided for @webSearchUsing.
  ///
  /// In fa, this message translates to:
  /// **'اول با کلید {name}'**
  String webSearchUsing(String name);

  /// No description provided for @webSearchHint.
  ///
  /// In fa, this message translates to:
  /// **'جستجو و خواندن صفحه‌ها با Keenable انجام می‌شود: اول از راه پراکسی نئون ایجنت (بدون نیاز به کلید)، بعد با کلید خودتان اگر وارد کرده باشید، بعد Keenable رایگان. اگر هیچ‌کدام در دسترس نبود، Brave/Tavily (با کلید) و موتورهای رایگان دیگر امتحان می‌شوند. کلیدها در Android Keystore می‌مانند و فقط برای همان سرویس فرستاده می‌شوند.'**
  String get webSearchHint;

  /// No description provided for @searchApiKeys.
  ///
  /// In fa, this message translates to:
  /// **'کلیدهای API جستجو'**
  String get searchApiKeys;

  /// No description provided for @searchKeyBrave.
  ///
  /// In fa, this message translates to:
  /// **'کلید Brave Search API'**
  String get searchKeyBrave;

  /// No description provided for @searchKeyTavily.
  ///
  /// In fa, this message translates to:
  /// **'کلید Tavily API'**
  String get searchKeyTavily;

  /// No description provided for @keyNotSet.
  ///
  /// In fa, this message translates to:
  /// **'تنظیم نشده'**
  String get keyNotSet;

  /// No description provided for @keySet.
  ///
  /// In fa, this message translates to:
  /// **'ذخیره شده'**
  String get keySet;

  /// No description provided for @removeKey.
  ///
  /// In fa, this message translates to:
  /// **'حذف کلید'**
  String get removeKey;

  /// No description provided for @attachGallery.
  ///
  /// In fa, this message translates to:
  /// **'گالری و عکس‌ها'**
  String get attachGallery;

  /// No description provided for @attachGalleryHint.
  ///
  /// In fa, this message translates to:
  /// **'چند عکس را با هم انتخاب کنید'**
  String get attachGalleryHint;

  /// No description provided for @attachCamera.
  ///
  /// In fa, this message translates to:
  /// **'دوربین'**
  String get attachCamera;

  /// No description provided for @attachCameraHint.
  ///
  /// In fa, this message translates to:
  /// **'همین حالا یک عکس بگیرید'**
  String get attachCameraHint;

  /// No description provided for @attachFiles.
  ///
  /// In fa, this message translates to:
  /// **'فایل و سند'**
  String get attachFiles;

  /// No description provided for @attachFilesHint.
  ///
  /// In fa, this message translates to:
  /// **'PDF، Word، متن، CSV، کد یا هر فایل دیگر'**
  String get attachFilesHint;

  /// No description provided for @artifactView.
  ///
  /// In fa, this message translates to:
  /// **'نمایش'**
  String get artifactView;

  /// No description provided for @viewSource.
  ///
  /// In fa, this message translates to:
  /// **'نمایش کد'**
  String get viewSource;

  /// No description provided for @openWith.
  ///
  /// In fa, this message translates to:
  /// **'باز کردن با…'**
  String get openWith;

  /// No description provided for @share.
  ///
  /// In fa, this message translates to:
  /// **'اشتراک‌گذاری'**
  String get share;

  /// No description provided for @reload.
  ///
  /// In fa, this message translates to:
  /// **'بارگذاری دوباره'**
  String get reload;

  /// No description provided for @artifactWebsite.
  ///
  /// In fa, this message translates to:
  /// **'وب‌سایت'**
  String get artifactWebsite;

  /// No description provided for @artifactImage.
  ///
  /// In fa, this message translates to:
  /// **'تصویر'**
  String get artifactImage;

  /// No description provided for @artifactDocument.
  ///
  /// In fa, this message translates to:
  /// **'سند'**
  String get artifactDocument;

  /// No description provided for @artifactCode.
  ///
  /// In fa, this message translates to:
  /// **'کد'**
  String get artifactCode;

  /// No description provided for @artifactFile.
  ///
  /// In fa, this message translates to:
  /// **'فایل'**
  String get artifactFile;

  /// No description provided for @artifactMissing.
  ///
  /// In fa, this message translates to:
  /// **'این فایل دیگر وجود ندارد'**
  String get artifactMissing;

  /// No description provided for @noAppToOpen.
  ///
  /// In fa, this message translates to:
  /// **'برنامه‌ای روی گوشی این فایل را باز نمی‌کند'**
  String get noAppToOpen;

  /// No description provided for @previewUnavailable.
  ///
  /// In fa, this message translates to:
  /// **'پیش‌نمایش این نوع فایل در برنامه ممکن نیست؛ با برنامهٔ دیگری بازش کنید.'**
  String get previewUnavailable;

  /// No description provided for @linkCopied.
  ///
  /// In fa, this message translates to:
  /// **'مرورگری پیدا نشد؛ پیوند کپی شد'**
  String get linkCopied;

  /// No description provided for @copyCode.
  ///
  /// In fa, this message translates to:
  /// **'کپی کد'**
  String get copyCode;

  /// No description provided for @editMessage.
  ///
  /// In fa, this message translates to:
  /// **'ویرایش و ارسال دوباره'**
  String get editMessage;

  /// No description provided for @editingMessage.
  ///
  /// In fa, this message translates to:
  /// **'ویرایش آخرین پیام شما'**
  String get editingMessage;

  /// No description provided for @renameChat.
  ///
  /// In fa, this message translates to:
  /// **'تغییر نام'**
  String get renameChat;

  /// No description provided for @chatName.
  ///
  /// In fa, this message translates to:
  /// **'نام گفتگو'**
  String get chatName;

  /// No description provided for @chatOptions.
  ///
  /// In fa, this message translates to:
  /// **'گزینه‌های گفتگو'**
  String get chatOptions;

  /// No description provided for @customInstructions.
  ///
  /// In fa, this message translates to:
  /// **'دستورالعمل‌های شخصی'**
  String get customInstructions;

  /// No description provided for @customInstructionsEmpty.
  ///
  /// In fa, this message translates to:
  /// **'تنظیم نشده'**
  String get customInstructionsEmpty;

  /// No description provided for @customInstructionsHint.
  ///
  /// In fa, this message translates to:
  /// **'چیزهایی که ایجنت همیشه باید دربارهٔ شما بداند و اینکه پاسخ‌ها را چطور می‌خواهید. به همهٔ گفتگوها اضافه می‌شود.'**
  String get customInstructionsHint;

  /// No description provided for @webSearchKeenable.
  ///
  /// In fa, this message translates to:
  /// **'جستجوی داخلی Keenable'**
  String get webSearchKeenable;

  /// No description provided for @webSearchKeenableOwn.
  ///
  /// In fa, this message translates to:
  /// **'جستجوی Keenable با کلید شما'**
  String get webSearchKeenableOwn;

  /// No description provided for @searchEngineKeenable.
  ///
  /// In fa, this message translates to:
  /// **'موتور جستجو: Keenable'**
  String get searchEngineKeenable;

  /// No description provided for @searchKeyKeenable.
  ///
  /// In fa, this message translates to:
  /// **'کلید Keenable API'**
  String get searchKeyKeenable;

  /// No description provided for @recommended.
  ///
  /// In fa, this message translates to:
  /// **'پیشنهادی'**
  String get recommended;

  /// No description provided for @otherSearchKeys.
  ///
  /// In fa, this message translates to:
  /// **'سرویس‌های جستجوی دیگر (اختیاری)'**
  String get otherSearchKeys;

  /// No description provided for @advanced.
  ///
  /// In fa, this message translates to:
  /// **'پیشرفته'**
  String get advanced;

  /// No description provided for @searchProxy.
  ///
  /// In fa, this message translates to:
  /// **'نشانی پراکسی جستجو'**
  String get searchProxy;

  /// No description provided for @useSearchProxy.
  ///
  /// In fa, this message translates to:
  /// **'استفاده از پراکسی نئون'**
  String get useSearchProxy;

  /// No description provided for @useSearchProxyHint.
  ///
  /// In fa, this message translates to:
  /// **'وقتی روشن است، متن جستجوها و نشانی صفحه‌هایی که می‌خوانید اول به سرور نئون ایجنت (saeedbzdev.cv) و از آن‌جا به Keenable فرستاده می‌شود. نشانی‌های دارای توکن یا کلید و آدرس‌های محلی همیشه مستقیم باز می‌شوند. خاموش کنید تا مستقیم به Keenable و موتورهای دیگر برود.'**
  String get useSearchProxyHint;

  /// No description provided for @searchProxyDefault.
  ///
  /// In fa, this message translates to:
  /// **'پیش‌فرض: پراکسی نئون ایجنت'**
  String get searchProxyDefault;

  /// No description provided for @searchProxyHelp.
  ///
  /// In fa, this message translates to:
  /// **'خالی بگذارید تا پراکسی خود برنامه استفاده شود. باید مثل Keenable پاسخ دهد (?ep=search و ?ep=fetch).'**
  String get searchProxyHelp;

  /// No description provided for @connectors.
  ///
  /// In fa, this message translates to:
  /// **'کانکتورها'**
  String get connectors;

  /// No description provided for @connectorsSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, =0{هیچ سروری فعال نیست} other{{count} سرور فعال}}'**
  String connectorsSubtitle(int count);

  /// No description provided for @connectorsSearch.
  ///
  /// In fa, this message translates to:
  /// **'جست‌وجوی کانکتورها'**
  String get connectorsSearch;

  /// No description provided for @connectorsEmpty.
  ///
  /// In fa, this message translates to:
  /// **'کانکتوری پیدا نشد'**
  String get connectorsEmpty;

  /// No description provided for @connectorsYourServers.
  ///
  /// In fa, this message translates to:
  /// **'سرورهای شما'**
  String get connectorsYourServers;

  /// No description provided for @connectorsAddCustom.
  ///
  /// In fa, this message translates to:
  /// **'افزودن سرور دلخواه'**
  String get connectorsAddCustom;

  /// No description provided for @mcpServers.
  ///
  /// In fa, this message translates to:
  /// **'سرورهای MCP'**
  String get mcpServers;

  /// No description provided for @mcpServersSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, =0{هیچ سروری فعال نیست} other{{count} سرور فعال}}'**
  String mcpServersSubtitle(int count);

  /// No description provided for @mcpHint.
  ///
  /// In fa, this message translates to:
  /// **'ابزارهای سرورهای MCP (پروتکل Model Context) به ایجنت اضافه می‌شوند. Streamable HTTP و SSE پشتیبانی می‌شود. هر ابزار MCP به‌طور پیش‌فرض اول از شما اجازه می‌گیرد؛ توکن‌ها در Android Keystore می‌مانند.'**
  String get mcpHint;

  /// No description provided for @mcpEmpty.
  ///
  /// In fa, this message translates to:
  /// **'هنوز سروری اضافه نشده'**
  String get mcpEmpty;

  /// No description provided for @mcpAdd.
  ///
  /// In fa, this message translates to:
  /// **'افزودن سرور'**
  String get mcpAdd;

  /// No description provided for @mcpEdit.
  ///
  /// In fa, this message translates to:
  /// **'ویرایش سرور'**
  String get mcpEdit;

  /// No description provided for @mcpUrl.
  ///
  /// In fa, this message translates to:
  /// **'نشانی سرور'**
  String get mcpUrl;

  /// No description provided for @mcpUrlHelp.
  ///
  /// In fa, this message translates to:
  /// **'نقطهٔ Streamable HTTP یا SSE، مثلاً https://example.com/mcp'**
  String get mcpUrlHelp;

  /// No description provided for @mcpHeader.
  ///
  /// In fa, this message translates to:
  /// **'سرآیند احراز هویت'**
  String get mcpHeader;

  /// No description provided for @mcpHeaderHelp.
  ///
  /// In fa, this message translates to:
  /// **'Authorization توکن را به شکل «Bearer …» می‌فرستد؛ یا مثلاً X-API-Key'**
  String get mcpHeaderHelp;

  /// No description provided for @mcpToken.
  ///
  /// In fa, this message translates to:
  /// **'توکن یا کلید API (اختیاری)'**
  String get mcpToken;

  /// No description provided for @mcpConnected.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, =0{وصل است · بدون ابزار} other{وصل است · {count} ابزار}}'**
  String mcpConnected(int count);

  /// No description provided for @mcpConnecting.
  ///
  /// In fa, this message translates to:
  /// **'در حال اتصال…'**
  String get mcpConnecting;

  /// No description provided for @mcpNotConnected.
  ///
  /// In fa, this message translates to:
  /// **'هنوز وصل نشده'**
  String get mcpNotConnected;

  /// No description provided for @mcpDisabled.
  ///
  /// In fa, this message translates to:
  /// **'خاموش'**
  String get mcpDisabled;

  /// No description provided for @mcpDeleteQ.
  ///
  /// In fa, this message translates to:
  /// **'این سرور و توکنش حذف شود؟'**
  String get mcpDeleteQ;

  /// No description provided for @mcpQuickAdd.
  ///
  /// In fa, this message translates to:
  /// **'افزودن سریع'**
  String get mcpQuickAdd;

  /// No description provided for @suggestedModels.
  ///
  /// In fa, this message translates to:
  /// **'مدل‌های پیشنهادی'**
  String get suggestedModels;

  /// No description provided for @fetchModels.
  ///
  /// In fa, this message translates to:
  /// **'دریافت فهرست مدل‌ها'**
  String get fetchModels;

  /// No description provided for @fetchModelsFailed.
  ///
  /// In fa, this message translates to:
  /// **'فهرست مدل‌ها دریافت نشد: {error}'**
  String fetchModelsFailed(String error);

  /// No description provided for @noModelsFound.
  ///
  /// In fa, this message translates to:
  /// **'این سرویس هیچ مدلی برنگرداند'**
  String get noModelsFound;

  /// No description provided for @pickModel.
  ///
  /// In fa, this message translates to:
  /// **'انتخاب مدل'**
  String get pickModel;

  /// No description provided for @filterModels.
  ///
  /// In fa, this message translates to:
  /// **'جستجو در مدل‌ها'**
  String get filterModels;

  /// No description provided for @geminiImageHint.
  ///
  /// In fa, this message translates to:
  /// **'مدل‌های تصویری (مثل gemini-3.1-flash-image) مدل گفتگو نیستند؛ آن‌ها را در تنظیمات ← ساخت تصویر انتخاب کنید.'**
  String get geminiImageHint;

  /// No description provided for @nonChatModelWarning.
  ///
  /// In fa, this message translates to:
  /// **'این شناسه شبیه یک مدل تصویر یا گفتار است، نه مدل گفتگو؛ گفتگو با آن خطا می‌دهد. مدل‌های تصویری را در «ساخت تصویر» بگذارید.'**
  String get nonChatModelWarning;

  /// No description provided for @imageGenGeminiHint.
  ///
  /// In fa, this message translates to:
  /// **'برای Gemini: مدل gemini-2.5-flash-image یا gemini-3-pro-image-preview (مستندات Google این دو را برای ‎/images/generations‎ نام برده است).'**
  String get imageGenGeminiHint;

  /// No description provided for @copyError.
  ///
  /// In fa, this message translates to:
  /// **'کپی خطا'**
  String get copyError;

  /// No description provided for @showMore.
  ///
  /// In fa, this message translates to:
  /// **'بیشتر'**
  String get showMore;

  /// No description provided for @showLess.
  ///
  /// In fa, this message translates to:
  /// **'کمتر'**
  String get showLess;

  /// No description provided for @mcpKeenableHint.
  ///
  /// In fa, this message translates to:
  /// **'جستجو و خواندن وب. جستجوی داخلی برنامه از قبل با Keenable کار می‌کند، پس فقط ابزارهای اضافه‌اش اضافه می‌شوند.'**
  String get mcpKeenableHint;

  /// No description provided for @videoGen.
  ///
  /// In fa, this message translates to:
  /// **'ساخت ویدیو'**
  String get videoGen;

  /// No description provided for @mediaGen.
  ///
  /// In fa, this message translates to:
  /// **'ساخت تصویر و ویدیو'**
  String get mediaGen;

  /// No description provided for @videoGenModel.
  ///
  /// In fa, this message translates to:
  /// **'نام مدل ویدیو'**
  String get videoGenModel;

  /// No description provided for @videoGenModelHelp.
  ///
  /// In fa, this message translates to:
  /// **'مدلی که سرویس برای ‎/videos‎ پشتیبانی می‌کند'**
  String get videoGenModelHelp;

  /// No description provided for @videoGenSeconds.
  ///
  /// In fa, this message translates to:
  /// **'مدت پیش‌فرض (ثانیه)'**
  String get videoGenSeconds;

  /// No description provided for @videoGenSize.
  ///
  /// In fa, this message translates to:
  /// **'اندازهٔ پیش‌فرض'**
  String get videoGenSize;

  /// No description provided for @videoGenHint.
  ///
  /// In fa, this message translates to:
  /// **'ابزار «ساخت ویدیو» از API ناهمگام ‎/videos‎ به سبک OpenAI استفاده می‌کند: ساخت کار، پیگیری پیشرفت (تا ۱۰ دقیقه، قابل لغو) و دریافت فایل MP4 با همان کلید API. هر ویدیو هزینه دارد، پس هر بار از شما اجازه می‌گیرد.'**
  String get videoGenHint;

  /// No description provided for @artifactVideo.
  ///
  /// In fa, this message translates to:
  /// **'ویدیو'**
  String get artifactVideo;

  /// No description provided for @play.
  ///
  /// In fa, this message translates to:
  /// **'پخش'**
  String get play;

  /// No description provided for @pause.
  ///
  /// In fa, this message translates to:
  /// **'توقف'**
  String get pause;

  /// No description provided for @mediaLoadFailed.
  ///
  /// In fa, this message translates to:
  /// **'نمایش این فایل ممکن نشد'**
  String get mediaLoadFailed;

  /// No description provided for @videoLoading.
  ///
  /// In fa, this message translates to:
  /// **'در حال آماده‌سازی ویدیو…'**
  String get videoLoading;

  /// No description provided for @groupModels.
  ///
  /// In fa, this message translates to:
  /// **'مدل‌ها'**
  String get groupModels;

  /// No description provided for @groupTools.
  ///
  /// In fa, this message translates to:
  /// **'ابزارها و دسترسی'**
  String get groupTools;

  /// No description provided for @groupPersonal.
  ///
  /// In fa, this message translates to:
  /// **'شخصی‌سازی'**
  String get groupPersonal;

  /// No description provided for @chatsToday.
  ///
  /// In fa, this message translates to:
  /// **'امروز'**
  String get chatsToday;

  /// No description provided for @chatsEarlier.
  ///
  /// In fa, this message translates to:
  /// **'قبل‌تر'**
  String get chatsEarlier;

  /// No description provided for @tapToSkip.
  ///
  /// In fa, this message translates to:
  /// **'برای رد شدن لمس کنید'**
  String get tapToSkip;

  /// No description provided for @searchChats.
  ///
  /// In fa, this message translates to:
  /// **'جستجو در گفتگوها'**
  String get searchChats;

  /// No description provided for @clearSearch.
  ///
  /// In fa, this message translates to:
  /// **'پاک کردن جستجو'**
  String get clearSearch;

  /// No description provided for @noSearchResults.
  ///
  /// In fa, this message translates to:
  /// **'چیزی پیدا نشد'**
  String get noSearchResults;

  /// No description provided for @pinnedChats.
  ///
  /// In fa, this message translates to:
  /// **'سنجاق‌شده'**
  String get pinnedChats;

  /// No description provided for @pinChat.
  ///
  /// In fa, this message translates to:
  /// **'سنجاق کردن'**
  String get pinChat;

  /// No description provided for @unpinChat.
  ///
  /// In fa, this message translates to:
  /// **'برداشتن سنجاق'**
  String get unpinChat;

  /// No description provided for @pinnedLabel.
  ///
  /// In fa, this message translates to:
  /// **'سنجاق‌شده'**
  String get pinnedLabel;

  /// No description provided for @sharedTextTitle.
  ///
  /// In fa, this message translates to:
  /// **'متن اشتراکی'**
  String get sharedTextTitle;

  /// No description provided for @shareToNewChat.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوی جدید'**
  String get shareToNewChat;

  /// No description provided for @shareToCurrentChat.
  ///
  /// In fa, this message translates to:
  /// **'افزودن به همین گفتگو'**
  String get shareToCurrentChat;

  /// No description provided for @sharedDraftReady.
  ///
  /// In fa, this message translates to:
  /// **'متن اشتراکی در کادر پیام است؛ پیش از ارسال آن را بررسی کنید.'**
  String get sharedDraftReady;

  /// No description provided for @bgWorking.
  ///
  /// In fa, this message translates to:
  /// **'نئون ایجنت در حال کار است'**
  String get bgWorking;

  /// No description provided for @bgWorkingDetail.
  ///
  /// In fa, this message translates to:
  /// **'اگر به برنامهٔ دیگری بروید هم ادامه می‌دهد'**
  String get bgWorkingDetail;

  /// No description provided for @bgDone.
  ///
  /// In fa, this message translates to:
  /// **'پاسخ آماده است'**
  String get bgDone;

  /// No description provided for @bgFailed.
  ///
  /// In fa, this message translates to:
  /// **'اجرا با خطا متوقف شد'**
  String get bgFailed;

  /// No description provided for @bgNeedsYou.
  ///
  /// In fa, this message translates to:
  /// **'منتظر اجازهٔ شماست'**
  String get bgNeedsYou;

  /// No description provided for @bgChannelRuns.
  ///
  /// In fa, this message translates to:
  /// **'کارهای در حال اجرا'**
  String get bgChannelRuns;

  /// No description provided for @bgChannelReplies.
  ///
  /// In fa, this message translates to:
  /// **'پاسخ‌ها'**
  String get bgChannelReplies;

  /// No description provided for @voiceInput.
  ///
  /// In fa, this message translates to:
  /// **'ورودی صوتی'**
  String get voiceInput;

  /// No description provided for @stopListening.
  ///
  /// In fa, this message translates to:
  /// **'توقف شنیدن'**
  String get stopListening;

  /// No description provided for @micDenied.
  ///
  /// In fa, this message translates to:
  /// **'اجازهٔ میکروفون داده نشد. می‌توانید آن را در تنظیمات اندروید ← برنامه‌ها ← Neon Agent ← مجوزها روشن کنید.'**
  String get micDenied;

  /// No description provided for @sttUnavailable.
  ///
  /// In fa, this message translates to:
  /// **'تشخیص گفتار روی این گوشی در دسترس نیست.'**
  String get sttUnavailable;

  /// No description provided for @sttNoSpeech.
  ///
  /// In fa, this message translates to:
  /// **'صدایی شنیده نشد. دوباره امتحان کنید.'**
  String get sttNoSpeech;

  /// No description provided for @sttNetwork.
  ///
  /// In fa, this message translates to:
  /// **'تشخیص گفتار به اینترنت نیاز داشت و وصل نشد.'**
  String get sttNetwork;

  /// No description provided for @sttNoLanguage.
  ///
  /// In fa, this message translates to:
  /// **'تشخیص گفتار برای این زبان روی گوشی نصب نیست.'**
  String get sttNoLanguage;

  /// No description provided for @sttFailed.
  ///
  /// In fa, this message translates to:
  /// **'تشخیص گفتار متوقف شد.'**
  String get sttFailed;

  /// No description provided for @readAloud.
  ///
  /// In fa, this message translates to:
  /// **'خواندن با صدا'**
  String get readAloud;

  /// No description provided for @stopReading.
  ///
  /// In fa, this message translates to:
  /// **'توقف خواندن'**
  String get stopReading;

  /// No description provided for @ttsUnavailable.
  ///
  /// In fa, this message translates to:
  /// **'موتور تبدیل متن به گفتار روی این گوشی در دسترس نیست.'**
  String get ttsUnavailable;

  /// No description provided for @ttsNoVoice.
  ///
  /// In fa, this message translates to:
  /// **'صدایی برای این زبان نصب نیست. در تنظیمات اندروید ← تبدیل متن به گفتار یکی اضافه کنید.'**
  String get ttsNoVoice;

  /// No description provided for @tempChat.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوی موقت'**
  String get tempChat;

  /// No description provided for @tempChatBanner.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوی موقت: ذخیره نمی‌شود، در فهرست و جستجو نمی‌آید و حافظه را نه می‌خواند نه تغییر می‌دهد.'**
  String get tempChatBanner;

  /// No description provided for @tempLeaveTitle.
  ///
  /// In fa, this message translates to:
  /// **'این گفتگوی موقت پاک شود؟'**
  String get tempLeaveTitle;

  /// No description provided for @tempLeaveBody.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوهای موقت ذخیره نمی‌شوند. با خروج، همهٔ پیام‌هایش برای همیشه پاک می‌شود.'**
  String get tempLeaveBody;

  /// No description provided for @discard.
  ///
  /// In fa, this message translates to:
  /// **'پاک کردن'**
  String get discard;

  /// No description provided for @memory.
  ///
  /// In fa, this message translates to:
  /// **'حافظه'**
  String get memory;

  /// No description provided for @memorySubtitle.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, =0{خالی} other{{count} مورد}}'**
  String memorySubtitle(int count);

  /// No description provided for @memoryIntro.
  ///
  /// In fa, this message translates to:
  /// **'نکته‌هایی که ایجنت در گفتگوهای عادی به خاطر دارد. گفتگوهای موقت و گفتگوهایی که حافظه‌شان خاموش است نه آن را می‌خوانند و نه چیزی به آن اضافه می‌کنند.'**
  String get memoryIntro;

  /// No description provided for @memoryEmpty.
  ///
  /// In fa, this message translates to:
  /// **'هنوز چیزی در حافظه نیست.'**
  String get memoryEmpty;

  /// No description provided for @memoryAdd.
  ///
  /// In fa, this message translates to:
  /// **'افزودن به حافظه'**
  String get memoryAdd;

  /// No description provided for @memoryEdit.
  ///
  /// In fa, this message translates to:
  /// **'ویرایش حافظه'**
  String get memoryEdit;

  /// No description provided for @memoryHint.
  ///
  /// In fa, this message translates to:
  /// **'مثلاً: پاسخ‌های کوتاه را ترجیح می‌دهم.'**
  String get memoryHint;

  /// No description provided for @memoryDeleted.
  ///
  /// In fa, this message translates to:
  /// **'از حافظه حذف شد'**
  String get memoryDeleted;

  /// No description provided for @memoryDeleteAll.
  ///
  /// In fa, this message translates to:
  /// **'پاک کردن کل حافظه'**
  String get memoryDeleteAll;

  /// No description provided for @memoryDeleteAllBody.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, other{همهٔ {count} مورد حافظه برای همیشه پاک می‌شود.}}'**
  String memoryDeleteAllBody(int count);

  /// No description provided for @memoryNotAdded.
  ///
  /// In fa, this message translates to:
  /// **'اضافه نشد: خالی، تکراری یا حافظه پر است.'**
  String get memoryNotAdded;

  /// No description provided for @useMemory.
  ///
  /// In fa, this message translates to:
  /// **'استفاده از حافظه در این گفتگو'**
  String get useMemory;

  /// No description provided for @memoryOffInChat.
  ///
  /// In fa, this message translates to:
  /// **'حافظه در این گفتگو خاموش است'**
  String get memoryOffInChat;

  /// No description provided for @backup.
  ///
  /// In fa, this message translates to:
  /// **'پشتیبان‌گیری'**
  String get backup;

  /// No description provided for @backupSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'خروجی رمزگذاری‌شده از گفتگوها، حافظه و تنظیمات'**
  String get backupSubtitle;

  /// No description provided for @backupIntro.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوهای ذخیره‌شده (با سنجاق‌ها)، حافظه و تنظیمات در یک فایل .neonbak ذخیره می‌شوند که با رمزی که خودتان انتخاب می‌کنید رمزگذاری شده است. گفتگوهای موقت هرگز در آن نیستند و فایل‌های پیوست روی همین گوشی می‌مانند.'**
  String get backupIntro;

  /// No description provided for @backupExport.
  ///
  /// In fa, this message translates to:
  /// **'ساخت نسخهٔ پشتیبان'**
  String get backupExport;

  /// No description provided for @backupImport.
  ///
  /// In fa, this message translates to:
  /// **'بازیابی از نسخهٔ پشتیبان'**
  String get backupImport;

  /// No description provided for @backupIncludeSecrets.
  ///
  /// In fa, this message translates to:
  /// **'همراه با کلیدهای API و گذرواژه‌ها'**
  String get backupIncludeSecrets;

  /// No description provided for @backupIncludeSecretsSub.
  ///
  /// In fa, this message translates to:
  /// **'خاموش: کلیدهای API، توکن‌های MCP و اطلاعات ورود SSH روی همین گوشی می‌مانند.'**
  String get backupIncludeSecretsSub;

  /// No description provided for @backupSecretsWarning.
  ///
  /// In fa, this message translates to:
  /// **'فایل شامل کلیدهای API، توکن‌های MCP و گذرواژه‌ها و کلیدهای SSH شما خواهد بود. هر کس رمز فایل را بداند می‌تواند از آن‌ها استفاده کند. فایل و رمزش را امن نگه دارید.'**
  String get backupSecretsWarning;

  /// No description provided for @backupIncludeSecretsConfirm.
  ///
  /// In fa, this message translates to:
  /// **'اضافه شوند'**
  String get backupIncludeSecretsConfirm;

  /// No description provided for @backupPassword.
  ///
  /// In fa, this message translates to:
  /// **'رمز'**
  String get backupPassword;

  /// No description provided for @backupPasswordRepeat.
  ///
  /// In fa, this message translates to:
  /// **'تکرار رمز'**
  String get backupPasswordRepeat;

  /// No description provided for @backupPasswordShort.
  ///
  /// In fa, this message translates to:
  /// **'دست‌کم {min} نویسه'**
  String backupPasswordShort(int min);

  /// No description provided for @backupPasswordMismatch.
  ///
  /// In fa, this message translates to:
  /// **'دو رمز یکی نیستند'**
  String get backupPasswordMismatch;

  /// No description provided for @backupPasswordNote.
  ///
  /// In fa, this message translates to:
  /// **'رمز فراموش‌شده را نمی‌توان بازیابی کرد.'**
  String get backupPasswordNote;

  /// No description provided for @backupEncrypting.
  ///
  /// In fa, this message translates to:
  /// **'در حال رمزگذاری…'**
  String get backupEncrypting;

  /// No description provided for @backupDecrypting.
  ///
  /// In fa, this message translates to:
  /// **'در حال رمزگشایی…'**
  String get backupDecrypting;

  /// No description provided for @backupSaved.
  ///
  /// In fa, this message translates to:
  /// **'نسخهٔ پشتیبان ذخیره شد'**
  String get backupSaved;

  /// No description provided for @backupExportFailed.
  ///
  /// In fa, this message translates to:
  /// **'ذخیرهٔ نسخهٔ پشتیبان ممکن نشد'**
  String get backupExportFailed;

  /// No description provided for @backupErrNotBackup.
  ///
  /// In fa, this message translates to:
  /// **'این فایل نسخهٔ پشتیبان Neon Agent نیست.'**
  String get backupErrNotBackup;

  /// No description provided for @backupErrNewer.
  ///
  /// In fa, this message translates to:
  /// **'این نسخهٔ پشتیبان با نسخهٔ جدیدتری از Neon Agent ساخته شده است. برنامه را به‌روز کنید و دوباره امتحان کنید.'**
  String get backupErrNewer;

  /// No description provided for @backupErrWrongPassword.
  ///
  /// In fa, this message translates to:
  /// **'رمز اشتباه است.'**
  String get backupErrWrongPassword;

  /// No description provided for @backupErrTampered.
  ///
  /// In fa, this message translates to:
  /// **'فایل پشتیبان آسیب دیده یا تغییر کرده است و قابل اعتماد نیست.'**
  String get backupErrTampered;

  /// No description provided for @backupErrRead.
  ///
  /// In fa, this message translates to:
  /// **'خواندن فایل ممکن نشد.'**
  String get backupErrRead;

  /// No description provided for @backupFound.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوها: {chats} · موارد حافظه: {memory}'**
  String backupFound(int chats, int memory);

  /// No description provided for @backupHasSecrets.
  ///
  /// In fa, this message translates to:
  /// **'این فایل کلیدهای API و گذرواژه‌ها را هم دارد.'**
  String get backupHasSecrets;

  /// No description provided for @backupMerge.
  ///
  /// In fa, this message translates to:
  /// **'ادغام'**
  String get backupMerge;

  /// No description provided for @backupMergeSub.
  ///
  /// In fa, this message translates to:
  /// **'موارد تازه اضافه می‌شوند و موارد موجود دست نمی‌خورند.'**
  String get backupMergeSub;

  /// No description provided for @backupReplace.
  ///
  /// In fa, this message translates to:
  /// **'جایگزینی'**
  String get backupReplace;

  /// No description provided for @backupReplaceSub.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوها، حافظه و تنظیمات فعلی پاک می‌شوند و نسخهٔ پشتیبان جایشان را می‌گیرد.'**
  String get backupReplaceSub;

  /// No description provided for @backupReplaceConfirm.
  ///
  /// In fa, this message translates to:
  /// **'همهٔ گفتگوها، حافظه و تنظیمات این گوشی با نسخهٔ پشتیبان جایگزین شوند؟ این کار برگشت‌پذیر نیست.'**
  String get backupReplaceConfirm;

  /// No description provided for @backupImportSecretsAsk.
  ///
  /// In fa, this message translates to:
  /// **'کلیدهای API و گذرواژه‌های این فایل هم وارد شوند؟ جای کلیدهای هم‌نام ذخیره‌شده در این گوشی را می‌گیرند.'**
  String get backupImportSecretsAsk;

  /// No description provided for @backupImportSecretsYes.
  ///
  /// In fa, this message translates to:
  /// **'وارد کردن کلیدها'**
  String get backupImportSecretsYes;

  /// No description provided for @backupImportSecretsNo.
  ///
  /// In fa, this message translates to:
  /// **'بدون کلیدها'**
  String get backupImportSecretsNo;

  /// No description provided for @backupImported.
  ///
  /// In fa, this message translates to:
  /// **'وارد شد: {chats} گفتگو، {memory} مورد حافظه'**
  String backupImported(int chats, int memory);

  /// No description provided for @securityTitle.
  ///
  /// In fa, this message translates to:
  /// **'امنیت'**
  String get securityTitle;

  /// No description provided for @securitySubtitle.
  ///
  /// In fa, this message translates to:
  /// **'قفل برنامه و پنهان‌سازی صفحه'**
  String get securitySubtitle;

  /// No description provided for @appLock.
  ///
  /// In fa, this message translates to:
  /// **'قفل برنامه'**
  String get appLock;

  /// No description provided for @appLockSub.
  ///
  /// In fa, this message translates to:
  /// **'برای باز کردن نئون ایجنت، اثر انگشت، چهره یا قفل صفحهٔ گوشی خواسته می‌شود.'**
  String get appLockSub;

  /// No description provided for @appLockTimeout.
  ///
  /// In fa, this message translates to:
  /// **'قفل پس از'**
  String get appLockTimeout;

  /// No description provided for @lockImmediately.
  ///
  /// In fa, this message translates to:
  /// **'بلافاصله'**
  String get lockImmediately;

  /// No description provided for @lock30s.
  ///
  /// In fa, this message translates to:
  /// **'۳۰ ثانیه'**
  String get lock30s;

  /// No description provided for @lock1m.
  ///
  /// In fa, this message translates to:
  /// **'۱ دقیقه'**
  String get lock1m;

  /// No description provided for @lock5m.
  ///
  /// In fa, this message translates to:
  /// **'۵ دقیقه'**
  String get lock5m;

  /// No description provided for @secureScreen.
  ///
  /// In fa, this message translates to:
  /// **'پنهان در برنامه‌های اخیر'**
  String get secureScreen;

  /// No description provided for @secureScreenSub.
  ///
  /// In fa, this message translates to:
  /// **'محتوای برنامه در فهرست برنامه‌های اخیر نمایش داده نمی‌شود و گرفتن اسکرین‌شات ممکن نیست.'**
  String get secureScreenSub;

  /// No description provided for @lockPromptTitle.
  ///
  /// In fa, this message translates to:
  /// **'باز کردن قفل نئون ایجنت'**
  String get lockPromptTitle;

  /// No description provided for @lockPromptEnable.
  ///
  /// In fa, this message translates to:
  /// **'برای روشن کردن قفل برنامه، هویت خود را تأیید کنید'**
  String get lockPromptEnable;

  /// No description provided for @lockPromptDisable.
  ///
  /// In fa, this message translates to:
  /// **'برای خاموش کردن قفل برنامه، هویت خود را تأیید کنید'**
  String get lockPromptDisable;

  /// No description provided for @lockedTitle.
  ///
  /// In fa, this message translates to:
  /// **'نئون ایجنت قفل است'**
  String get lockedTitle;

  /// No description provided for @unlock.
  ///
  /// In fa, this message translates to:
  /// **'باز کردن قفل'**
  String get unlock;

  /// No description provided for @lockNotEnrolled.
  ///
  /// In fa, this message translates to:
  /// **'روی این گوشی اثر انگشت، چهره یا قفل صفحه تنظیم نشده است. برای استفاده از قفل برنامه، یکی را در تنظیمات گوشی فعال کنید.'**
  String get lockNotEnrolled;

  /// No description provided for @lockUnsupported.
  ///
  /// In fa, this message translates to:
  /// **'قفل برنامه به اندروید ۹ یا جدیدتر با اثر انگشت، چهره یا قفل صفحه نیاز دارد.'**
  String get lockUnsupported;

  /// No description provided for @lockUnavailable.
  ///
  /// In fa, this message translates to:
  /// **'حسگر اثر انگشت یا چهره الان در دسترس نیست. کمی بعد دوباره امتحان کنید.'**
  String get lockUnavailable;

  /// No description provided for @lockLockout.
  ///
  /// In fa, this message translates to:
  /// **'تلاش‌ها بیش از حد بود. بعداً دوباره امتحان کنید یا از رمز، الگو یا پین گوشی استفاده کنید.'**
  String get lockLockout;

  /// No description provided for @lockFailed.
  ///
  /// In fa, this message translates to:
  /// **'تأیید هویت انجام نشد. دوباره امتحان کنید.'**
  String get lockFailed;

  /// No description provided for @lockStaysOff.
  ///
  /// In fa, this message translates to:
  /// **'قفل برنامه خاموش ماند.'**
  String get lockStaysOff;

  /// No description provided for @lockStaysOn.
  ///
  /// In fa, this message translates to:
  /// **'قفل برنامه روشن ماند.'**
  String get lockStaysOn;

  /// No description provided for @lockEnabled.
  ///
  /// In fa, this message translates to:
  /// **'قفل برنامه روشن شد'**
  String get lockEnabled;

  /// No description provided for @secureScreenFailed.
  ///
  /// In fa, this message translates to:
  /// **'این تنظیم اعمال نشد'**
  String get secureScreenFailed;

  /// No description provided for @exportChat.
  ///
  /// In fa, this message translates to:
  /// **'خروجی گرفتن از گفتگو'**
  String get exportChat;

  /// No description provided for @exportMessage.
  ///
  /// In fa, this message translates to:
  /// **'خروجی گرفتن از پیام'**
  String get exportMessage;

  /// No description provided for @exportSaveMarkdown.
  ///
  /// In fa, this message translates to:
  /// **'ذخیره به‌صورت Markdown'**
  String get exportSaveMarkdown;

  /// No description provided for @exportSavePdf.
  ///
  /// In fa, this message translates to:
  /// **'ذخیره به‌صورت PDF'**
  String get exportSavePdf;

  /// No description provided for @exportShareMarkdown.
  ///
  /// In fa, this message translates to:
  /// **'اشتراک‌گذاری Markdown'**
  String get exportShareMarkdown;

  /// No description provided for @exportSharePdf.
  ///
  /// In fa, this message translates to:
  /// **'اشتراک‌گذاری PDF'**
  String get exportSharePdf;

  /// No description provided for @exportBuilding.
  ///
  /// In fa, this message translates to:
  /// **'در حال ساخت فایل…'**
  String get exportBuilding;

  /// No description provided for @exportSaved.
  ///
  /// In fa, this message translates to:
  /// **'فایل ذخیره شد'**
  String get exportSaved;

  /// No description provided for @exportFailed.
  ///
  /// In fa, this message translates to:
  /// **'ساخت یا ذخیرهٔ فایل ممکن نشد'**
  String get exportFailed;

  /// No description provided for @exportNoShare.
  ///
  /// In fa, this message translates to:
  /// **'برنامه‌ای برای اشتراک‌گذاری پیدا نشد'**
  String get exportNoShare;

  /// No description provided for @exportTempNote.
  ///
  /// In fa, this message translates to:
  /// **'این گفتگو موقت است؛ فایل فقط جایی ساخته می‌شود که خودتان انتخاب کنید.'**
  String get exportTempNote;

  /// No description provided for @exportYou.
  ///
  /// In fa, this message translates to:
  /// **'شما'**
  String get exportYou;

  /// No description provided for @exportAssistant.
  ///
  /// In fa, this message translates to:
  /// **'دستیار'**
  String get exportAssistant;

  /// No description provided for @exportExportedOn.
  ///
  /// In fa, this message translates to:
  /// **'تاریخ خروجی'**
  String get exportExportedOn;

  /// No description provided for @exportTools.
  ///
  /// In fa, this message translates to:
  /// **'ابزارها'**
  String get exportTools;

  /// No description provided for @exportAttachments.
  ///
  /// In fa, this message translates to:
  /// **'پیوست‌ها'**
  String get exportAttachments;

  /// No description provided for @exportFiles.
  ///
  /// In fa, this message translates to:
  /// **'فایل‌های ساخته‌شده'**
  String get exportFiles;

  /// No description provided for @exportError.
  ///
  /// In fa, this message translates to:
  /// **'خطا'**
  String get exportError;

  /// No description provided for @exportPage.
  ///
  /// In fa, this message translates to:
  /// **'صفحهٔ {page} از {total}'**
  String exportPage(int page, int total);

  /// No description provided for @exportMathNote.
  ///
  /// In fa, this message translates to:
  /// **'فرمول‌ها به‌صورت متن LaTeX نمایش داده شده‌اند.'**
  String get exportMathNote;

  /// No description provided for @usageIn.
  ///
  /// In fa, this message translates to:
  /// **'{n} ورودی'**
  String usageIn(String n);

  /// No description provided for @usageOut.
  ///
  /// In fa, this message translates to:
  /// **'{n} خروجی'**
  String usageOut(String n);

  /// No description provided for @usageCost.
  ///
  /// In fa, this message translates to:
  /// **'{cost} دلار'**
  String usageCost(String cost);

  /// No description provided for @usageK.
  ///
  /// In fa, this message translates to:
  /// **' هزار'**
  String get usageK;

  /// No description provided for @usageM.
  ///
  /// In fa, this message translates to:
  /// **' میلیون'**
  String get usageM;

  /// No description provided for @usageTitle.
  ///
  /// In fa, this message translates to:
  /// **'مصرف توکن'**
  String get usageTitle;

  /// No description provided for @usageInput.
  ///
  /// In fa, this message translates to:
  /// **'توکن ورودی'**
  String get usageInput;

  /// No description provided for @usageOutput.
  ///
  /// In fa, this message translates to:
  /// **'توکن خروجی'**
  String get usageOutput;

  /// No description provided for @usageCached.
  ///
  /// In fa, this message translates to:
  /// **'کش‌شده (بخشی از ورودی)'**
  String get usageCached;

  /// No description provided for @usageReasoning.
  ///
  /// In fa, this message translates to:
  /// **'استدلال (بخشی از خروجی)'**
  String get usageReasoning;

  /// No description provided for @usageTotal.
  ///
  /// In fa, this message translates to:
  /// **'مجموع توکن‌ها'**
  String get usageTotal;

  /// No description provided for @usageCostLabel.
  ///
  /// In fa, this message translates to:
  /// **'هزینه'**
  String get usageCostLabel;

  /// No description provided for @usageReplies.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, =0{هیچ پاسخی} other{{count} پاسخ}} با آمار مصرف'**
  String usageReplies(int count);

  /// No description provided for @usageByModel.
  ///
  /// In fa, this message translates to:
  /// **'به تفکیک مدل'**
  String get usageByModel;

  /// No description provided for @usageNone.
  ///
  /// In fa, this message translates to:
  /// **'هنوز مصرفی در این گفتگو ثبت نشده است. برخی سرویس‌ها مصرف توکن را گزارش نمی‌کنند.'**
  String get usageNone;

  /// No description provided for @usageNoPrice.
  ///
  /// In fa, this message translates to:
  /// **'قیمتی برای این مدل‌ها تعیین نشده، پس فقط توکن‌ها نمایش داده می‌شوند: {models}'**
  String usageNoPrice(String models);

  /// No description provided for @usageUnknownCost.
  ///
  /// In fa, this message translates to:
  /// **'نامشخص'**
  String get usageUnknownCost;

  /// No description provided for @usageSettings.
  ///
  /// In fa, this message translates to:
  /// **'مصرف و هزینه'**
  String get usageSettings;

  /// No description provided for @usageSettingsSub.
  ///
  /// In fa, this message translates to:
  /// **'توکن‌ها و هزینهٔ پاسخ‌ها، قیمت مدل‌ها'**
  String get usageSettingsSub;

  /// No description provided for @showUsage.
  ///
  /// In fa, this message translates to:
  /// **'نمایش مصرف زیر پاسخ‌ها'**
  String get showUsage;

  /// No description provided for @showUsageSub.
  ///
  /// In fa, this message translates to:
  /// **'یک خط کوچک با تعداد توکن‌ها، و هزینه وقتی برای مدل قیمت تعیین کرده باشید.'**
  String get showUsageSub;

  /// No description provided for @pricesTitle.
  ///
  /// In fa, this message translates to:
  /// **'قیمت مدل‌ها (دلار برای هر ۱ میلیون توکن)'**
  String get pricesTitle;

  /// No description provided for @pricesEmpty.
  ///
  /// In fa, this message translates to:
  /// **'هنوز قیمتی ثبت نشده. بدون قیمت فقط تعداد توکن‌ها نمایش داده می‌شود و هزینه حدس زده نمی‌شود.'**
  String get pricesEmpty;

  /// No description provided for @pricesNote.
  ///
  /// In fa, this message translates to:
  /// **'مدل با شناسهٔ دقیق آن پیدا می‌شود. توکن‌های کش‌شده با قیمت ورودی حساب می‌شوند.'**
  String get pricesNote;

  /// No description provided for @addPrice.
  ///
  /// In fa, this message translates to:
  /// **'افزودن قیمت'**
  String get addPrice;

  /// No description provided for @editPrice.
  ///
  /// In fa, this message translates to:
  /// **'ویرایش قیمت'**
  String get editPrice;

  /// No description provided for @addPricePreset.
  ///
  /// In fa, this message translates to:
  /// **'افزودن از نمونه‌ها'**
  String get addPricePreset;

  /// No description provided for @pricePresetsNote.
  ///
  /// In fa, this message translates to:
  /// **'قیمت‌های DeepSeek نرخ ساعات اوج هستند (بررسی‌شده در دسامبر ۲۰۲۶؛ ساعات غیراوج نصف است). مدل‌های :free رایگان‌اند. قیمت فعلی را در صفحهٔ سرویس خود بررسی کنید.'**
  String get pricePresetsNote;

  /// No description provided for @pricePresetsAllAdded.
  ///
  /// In fa, this message translates to:
  /// **'همهٔ نمونه‌ها از قبل اضافه شده‌اند'**
  String get pricePresetsAllAdded;

  /// No description provided for @priceModel.
  ///
  /// In fa, this message translates to:
  /// **'شناسهٔ مدل'**
  String get priceModel;

  /// No description provided for @priceInput.
  ///
  /// In fa, this message translates to:
  /// **'ورودی (دلار / ۱ میلیون)'**
  String get priceInput;

  /// No description provided for @priceOutput.
  ///
  /// In fa, this message translates to:
  /// **'خروجی (دلار / ۱ میلیون)'**
  String get priceOutput;

  /// No description provided for @priceInvalid.
  ///
  /// In fa, this message translates to:
  /// **'یک عدد صفر یا بزرگ‌تر وارد کنید'**
  String get priceInvalid;

  /// No description provided for @priceModelRequired.
  ///
  /// In fa, this message translates to:
  /// **'شناسهٔ مدل را وارد کنید'**
  String get priceModelRequired;

  /// No description provided for @pricePerM.
  ///
  /// In fa, this message translates to:
  /// **'ورودی {inp} · خروجی {out}'**
  String pricePerM(String inp, String out);

  /// No description provided for @toolActivity.
  ///
  /// In fa, this message translates to:
  /// **'فعالیت ابزارها'**
  String get toolActivity;

  /// No description provided for @toolActivitySub.
  ///
  /// In fa, this message translates to:
  /// **'گزارش هر بار اجرای ابزار، بدون محتوای فایل یا خروجی'**
  String get toolActivitySub;

  /// No description provided for @toolActivityEmpty.
  ///
  /// In fa, this message translates to:
  /// **'هنوز ابزاری اجرا نشده است.'**
  String get toolActivityEmpty;

  /// No description provided for @toolActivityNone.
  ///
  /// In fa, this message translates to:
  /// **'موردی با این فیلتر نیست.'**
  String get toolActivityNone;

  /// No description provided for @toolActivityNote.
  ///
  /// In fa, this message translates to:
  /// **'فقط روی همین دستگاه و رمزگذاری‌شده نگه داشته می‌شود؛ حداکثر {count} مورد آخر. در پشتیبان‌گیری نیست. از گفتگوهای موقت فقط نام ابزار و نتیجه ثبت می‌شود.'**
  String toolActivityNote(int count);

  /// No description provided for @auditAllTools.
  ///
  /// In fa, this message translates to:
  /// **'همهٔ ابزارها'**
  String get auditAllTools;

  /// No description provided for @auditAllStatus.
  ///
  /// In fa, this message translates to:
  /// **'همهٔ وضعیت‌ها'**
  String get auditAllStatus;

  /// No description provided for @auditStatusOk.
  ///
  /// In fa, this message translates to:
  /// **'موفق'**
  String get auditStatusOk;

  /// No description provided for @auditStatusError.
  ///
  /// In fa, this message translates to:
  /// **'خطا'**
  String get auditStatusError;

  /// No description provided for @auditStatusNotRun.
  ///
  /// In fa, this message translates to:
  /// **'اجرا نشد'**
  String get auditStatusNotRun;

  /// No description provided for @auditDecisionAllow.
  ///
  /// In fa, this message translates to:
  /// **'اجازه داده شد'**
  String get auditDecisionAllow;

  /// No description provided for @auditDecisionDeny.
  ///
  /// In fa, this message translates to:
  /// **'رد شد'**
  String get auditDecisionDeny;

  /// No description provided for @auditDecisionAuto.
  ///
  /// In fa, this message translates to:
  /// **'خودکار'**
  String get auditDecisionAuto;

  /// No description provided for @auditTime.
  ///
  /// In fa, this message translates to:
  /// **'زمان'**
  String get auditTime;

  /// No description provided for @auditTool.
  ///
  /// In fa, this message translates to:
  /// **'ابزار'**
  String get auditTool;

  /// No description provided for @auditDecision.
  ///
  /// In fa, this message translates to:
  /// **'اجازه'**
  String get auditDecision;

  /// No description provided for @auditStatus.
  ///
  /// In fa, this message translates to:
  /// **'نتیجه'**
  String get auditStatus;

  /// No description provided for @auditDuration.
  ///
  /// In fa, this message translates to:
  /// **'مدت'**
  String get auditDuration;

  /// No description provided for @auditChat.
  ///
  /// In fa, this message translates to:
  /// **'گفتگو'**
  String get auditChat;

  /// No description provided for @auditArgs.
  ///
  /// In fa, this message translates to:
  /// **'خلاصهٔ ورودی'**
  String get auditArgs;

  /// No description provided for @auditTemporary.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوی موقت'**
  String get auditTemporary;

  /// No description provided for @auditMs.
  ///
  /// In fa, this message translates to:
  /// **'{ms} میلی‌ثانیه'**
  String auditMs(String ms);

  /// No description provided for @auditClear.
  ///
  /// In fa, this message translates to:
  /// **'پاک کردن همه'**
  String get auditClear;

  /// No description provided for @auditClearQ.
  ///
  /// In fa, this message translates to:
  /// **'کل گزارش فعالیت ابزارها پاک شود؟'**
  String get auditClearQ;

  /// No description provided for @auditCleared.
  ///
  /// In fa, this message translates to:
  /// **'گزارش پاک شد'**
  String get auditCleared;

  /// No description provided for @auditExport.
  ///
  /// In fa, this message translates to:
  /// **'خروجی Markdown'**
  String get auditExport;

  /// No description provided for @auditFilter.
  ///
  /// In fa, this message translates to:
  /// **'فیلتر'**
  String get auditFilter;

  /// No description provided for @diffTitle.
  ///
  /// In fa, this message translates to:
  /// **'تغییرات فایل'**
  String get diffTitle;

  /// No description provided for @diffNewFile.
  ///
  /// In fa, this message translates to:
  /// **'فایل جدید'**
  String get diffNewFile;

  /// No description provided for @diffAppend.
  ///
  /// In fa, this message translates to:
  /// **'افزودن به انتها'**
  String get diffAppend;

  /// No description provided for @diffCounts.
  ///
  /// In fa, this message translates to:
  /// **'+{added} −{removed}'**
  String diffCounts(int added, int removed);

  /// No description provided for @diffSizes.
  ///
  /// In fa, this message translates to:
  /// **'حجم: {old} ← {now}'**
  String diffSizes(String old, String now);

  /// No description provided for @diffBinary.
  ///
  /// In fa, this message translates to:
  /// **'فایل باینری یا بزرگ است؛ فقط حجم نمایش داده می‌شود.'**
  String get diffBinary;

  /// No description provided for @diffTruncated.
  ///
  /// In fa, this message translates to:
  /// **'{count} خط دیگر نمایش داده نشده'**
  String diffTruncated(int count);

  /// No description provided for @diffUnchanged.
  ///
  /// In fa, this message translates to:
  /// **'محتوا تغییری نمی‌کند.'**
  String get diffUnchanged;

  /// No description provided for @diffShow.
  ///
  /// In fa, this message translates to:
  /// **'نمایش تغییرات'**
  String get diffShow;

  /// No description provided for @diffHide.
  ///
  /// In fa, this message translates to:
  /// **'پنهان کردن تغییرات'**
  String get diffHide;

  /// No description provided for @planTitle.
  ///
  /// In fa, this message translates to:
  /// **'برنامه'**
  String get planTitle;

  /// No description provided for @planProgress.
  ///
  /// In fa, this message translates to:
  /// **'{done}/{total}'**
  String planProgress(int done, int total);

  /// No description provided for @planProgressA11y.
  ///
  /// In fa, this message translates to:
  /// **'برنامه: {done} از {total} مرحله تمام شده'**
  String planProgressA11y(int done, int total);

  /// No description provided for @planStepStatus.
  ///
  /// In fa, this message translates to:
  /// **'{status, select, pending{در انتظار} in_progress{در حال انجام} done{انجام شد} failed{ناموفق} skipped{رد شد} stopped{متوقف شد} other{{status}}}'**
  String planStepStatus(String status);

  /// No description provided for @planShowSteps.
  ///
  /// In fa, this message translates to:
  /// **'نمایش مراحل'**
  String get planShowSteps;

  /// No description provided for @planHideSteps.
  ///
  /// In fa, this message translates to:
  /// **'پنهان کردن مراحل'**
  String get planHideSteps;

  /// No description provided for @exportPlan.
  ///
  /// In fa, this message translates to:
  /// **'برنامه'**
  String get exportPlan;

  /// No description provided for @personas.
  ///
  /// In fa, this message translates to:
  /// **'پرسوناها'**
  String get personas;

  /// No description provided for @personasSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, other{{count} پرسونا}}'**
  String personasSubtitle(int count);

  /// No description provided for @personasIntro.
  ///
  /// In fa, this message translates to:
  /// **'هر پرسونا مدل، دستور سیستمی، ابزارها و حافظهٔ خودش را دارد. پرسونای «پیش‌فرض» تنظیمات قبلی شما را نگه می‌دارد و حذف نمی‌شود.'**
  String get personasIntro;

  /// No description provided for @personaDefaultName.
  ///
  /// In fa, this message translates to:
  /// **'پیش‌فرض'**
  String get personaDefaultName;

  /// No description provided for @personaAdd.
  ///
  /// In fa, this message translates to:
  /// **'پرسونای جدید'**
  String get personaAdd;

  /// No description provided for @personaEdit.
  ///
  /// In fa, this message translates to:
  /// **'ویرایش پرسونا'**
  String get personaEdit;

  /// No description provided for @personaName.
  ///
  /// In fa, this message translates to:
  /// **'نام'**
  String get personaName;

  /// No description provided for @personaNameRequired.
  ///
  /// In fa, this message translates to:
  /// **'یک نام بنویسید'**
  String get personaNameRequired;

  /// No description provided for @personaEmoji.
  ///
  /// In fa, this message translates to:
  /// **'ایموجی'**
  String get personaEmoji;

  /// No description provided for @personaProvider.
  ///
  /// In fa, this message translates to:
  /// **'سرویس‌دهندهٔ پیش‌فرض'**
  String get personaProvider;

  /// No description provided for @personaProviderAuto.
  ///
  /// In fa, this message translates to:
  /// **'ترتیب معمول سرویس‌ها'**
  String get personaProviderAuto;

  /// No description provided for @personaProviderHint.
  ///
  /// In fa, this message translates to:
  /// **'اگر این سرویس در دسترس نباشد، بقیهٔ سرویس‌ها به ترتیب امتحان می‌شوند.'**
  String get personaProviderHint;

  /// No description provided for @personaModel.
  ///
  /// In fa, this message translates to:
  /// **'مدل'**
  String get personaModel;

  /// No description provided for @personaModelHint.
  ///
  /// In fa, this message translates to:
  /// **'خالی = مدل خود سرویس'**
  String get personaModelHint;

  /// No description provided for @personaPrompt.
  ///
  /// In fa, this message translates to:
  /// **'دستور سیستمی'**
  String get personaPrompt;

  /// No description provided for @personaPromptHint.
  ///
  /// In fa, this message translates to:
  /// **'خالی = دستور پیش‌فرض برنامه'**
  String get personaPromptHint;

  /// No description provided for @personaTemperature.
  ///
  /// In fa, this message translates to:
  /// **'دما (Temperature)'**
  String get personaTemperature;

  /// No description provided for @personaTemperatureDefault.
  ///
  /// In fa, this message translates to:
  /// **'پیش‌فرض سرویس'**
  String get personaTemperatureDefault;

  /// No description provided for @personaTools.
  ///
  /// In fa, this message translates to:
  /// **'ابزارهای مجاز'**
  String get personaTools;

  /// No description provided for @personaToolsHint.
  ///
  /// In fa, this message translates to:
  /// **'فقط این ابزارها به مدل پیشنهاد می‌شوند. ابزارهای پرخطر همچنان هر بار اجازه می‌خواهند.'**
  String get personaToolsHint;

  /// No description provided for @personaAllTools.
  ///
  /// In fa, this message translates to:
  /// **'همهٔ ابزارها'**
  String get personaAllTools;

  /// No description provided for @personaToolsCount.
  ///
  /// In fa, this message translates to:
  /// **'{count} از {total} ابزار'**
  String personaToolsCount(int count, int total);

  /// No description provided for @personaDelete.
  ///
  /// In fa, this message translates to:
  /// **'حذف پرسونا'**
  String get personaDelete;

  /// No description provided for @personaDeleteQ.
  ///
  /// In fa, this message translates to:
  /// **'«{name}» حذف شود؟ حافظهٔ آن هم پاک می‌شود و گفتگوهایش به پرسونای پیش‌فرض منتقل می‌شوند.'**
  String personaDeleteQ(String name);

  /// No description provided for @personaPick.
  ///
  /// In fa, this message translates to:
  /// **'پرسونا'**
  String get personaPick;

  /// No description provided for @personaSwitchTitle.
  ///
  /// In fa, this message translates to:
  /// **'پرسونا عوض شود؟'**
  String get personaSwitchTitle;

  /// No description provided for @personaSwitchBody.
  ///
  /// In fa, this message translates to:
  /// **'از پیام بعدی، این گفتگو با «{name}» ادامه پیدا می‌کند. پیام‌های قبلی دست نمی‌خورند.'**
  String personaSwitchBody(String name);

  /// No description provided for @personaSwitch.
  ///
  /// In fa, this message translates to:
  /// **'عوض کن'**
  String get personaSwitch;

  /// No description provided for @personaManage.
  ///
  /// In fa, this message translates to:
  /// **'مدیریت پرسوناها'**
  String get personaManage;

  /// No description provided for @memoryPersonaHint.
  ///
  /// In fa, this message translates to:
  /// **'هر پرسونا حافظهٔ جداگانه‌ای دارد.'**
  String get memoryPersonaHint;

  /// No description provided for @kbTitle.
  ///
  /// In fa, this message translates to:
  /// **'دانش‌نامه'**
  String get kbTitle;

  /// No description provided for @kbSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, other{{count} فایل سنجاق‌شده}}'**
  String kbSubtitle(int count);

  /// No description provided for @kbIntro.
  ///
  /// In fa, this message translates to:
  /// **'فایل‌هایی که این‌جا سنجاق می‌کنید (متن، مارک‌داون، کد، CSV، JSON و متن PDF) فقط برای همین پرسونا جست‌وجو می‌شوند و تکه‌های مرتبطشان به‌عنوان «مرجع غیرقابل‌اعتماد» به مدل داده می‌شود. یک نسخه در پوشهٔ خصوصی برنامه نگه داشته می‌شود، بیرون از فضای کاری.'**
  String get kbIntro;

  /// No description provided for @kbUsage.
  ///
  /// In fa, this message translates to:
  /// **'{used} از {total} · {files} از {maxFiles} فایل'**
  String kbUsage(String used, String total, int files, int maxFiles);

  /// No description provided for @kbAdd.
  ///
  /// In fa, this message translates to:
  /// **'افزودن فایل'**
  String get kbAdd;

  /// No description provided for @kbFromPhone.
  ///
  /// In fa, this message translates to:
  /// **'از حافظهٔ گوشی'**
  String get kbFromPhone;

  /// No description provided for @kbFromWorkspace.
  ///
  /// In fa, this message translates to:
  /// **'از فضای کاری'**
  String get kbFromWorkspace;

  /// No description provided for @kbWorkspaceEmpty.
  ///
  /// In fa, this message translates to:
  /// **'فایل متنی، کد یا PDF در فضای کاری نیست.'**
  String get kbWorkspaceEmpty;

  /// No description provided for @kbEmpty.
  ///
  /// In fa, this message translates to:
  /// **'هنوز فایلی سنجاق نشده است.'**
  String get kbEmpty;

  /// No description provided for @kbAlways.
  ///
  /// In fa, this message translates to:
  /// **'همیشه همراه پیام'**
  String get kbAlways;

  /// No description provided for @kbAlwaysHint.
  ///
  /// In fa, this message translates to:
  /// **'«همیشه همراه پیام» کل فایل را به هر گفتگو اضافه می‌کند (فقط فایل‌های تا ۸٬۰۰۰ نویسه). بقیه فقط وقتی به پرسش مربوط باشند استفاده می‌شوند.'**
  String get kbAlwaysHint;

  /// No description provided for @kbAlwaysTooBig.
  ///
  /// In fa, this message translates to:
  /// **'برای «همیشه همراه» بزرگ است'**
  String get kbAlwaysTooBig;

  /// No description provided for @kbRemove.
  ///
  /// In fa, this message translates to:
  /// **'حذف از دانش‌نامه'**
  String get kbRemove;

  /// No description provided for @kbRemoveQ.
  ///
  /// In fa, this message translates to:
  /// **'«{name}» از دانش‌نامه حذف شود؟'**
  String kbRemoveQ(String name);

  /// No description provided for @kbMissing.
  ///
  /// In fa, this message translates to:
  /// **'متن این فایل در نسخهٔ پشتیبان نبود؛ دوباره اضافه‌اش کنید.'**
  String get kbMissing;

  /// No description provided for @kbAdded.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, other{{count} فایل اضافه شد}}'**
  String kbAdded(int count);

  /// No description provided for @kbAddFailed.
  ///
  /// In fa, this message translates to:
  /// **'{name}: {reason}'**
  String kbAddFailed(String name, String reason);

  /// No description provided for @kbReason.
  ///
  /// In fa, this message translates to:
  /// **'{reason, select, unsupported{این نوع فایل پشتیبانی نمی‌شود} pdfNoText{متن این PDF خوانده نشد؛ رد شد} notText{فایل متنی نیست یا خوانده نشد} empty{فایل خالی است} tooLarge{بیش از ۱ مگابایت متن} quotaFull{سقف ۵ مگابایت این پرسونا پر است} tooMany{سقف ۵۰ فایل پر است} duplicate{این فایل قبلاً اضافه شده} other{{reason}}}'**
  String kbReason(String reason);

  /// No description provided for @kbSaveFirst.
  ///
  /// In fa, this message translates to:
  /// **'برای سنجاق کردن فایل، اول پرسونا را ذخیره کنید.'**
  String get kbSaveFirst;

  /// No description provided for @kbInUse.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, other{دانش‌نامه فعال: {count} فایل}}'**
  String kbInUse(int count);

  /// No description provided for @kbReferenced.
  ///
  /// In fa, this message translates to:
  /// **'فایل‌های مرجع'**
  String get kbReferenced;

  /// No description provided for @backupKbNote.
  ///
  /// In fa, this message translates to:
  /// **'فایل‌های دانش‌نامه تا ۸ مگابایت همراه متنشان ذخیره می‌شوند؛ بیشتر از آن فقط نامشان می‌آید و پس از بازیابی باید دوباره اضافه شوند.'**
  String get backupKbNote;

  /// No description provided for @scheduledTasks.
  ///
  /// In fa, this message translates to:
  /// **'کارهای زمان‌بندی‌شده'**
  String get scheduledTasks;

  /// No description provided for @scheduledTasksSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, =0{هنوز کاری نیست} other{{count} کار}}'**
  String scheduledTasksSubtitle(int count);

  /// No description provided for @tasksIntro.
  ///
  /// In fa, this message translates to:
  /// **'یک دستور را در زمان مشخص، بدون حضور شما، با پرسونای دلخواه اجرا کنید. هر کار گفتگوی خودش را دارد و نتیجهٔ هر اجرا به آن اضافه می‌شود. در این اجراها هیچ ابزاری خودکار تأیید نمی‌شود: ابزاری که اجازهٔ شما را لازم دارد اجرا نمی‌شود و اعلانی می‌گیرید تا در گفتگو ادامه دهید. زمان اجرا را اندروید تنظیم می‌کند و ممکن است چند دقیقه دیرتر باشد.'**
  String get tasksIntro;

  /// No description provided for @tasksEmpty.
  ///
  /// In fa, this message translates to:
  /// **'هنوز کار زمان‌بندی‌شده‌ای نیست.'**
  String get tasksEmpty;

  /// No description provided for @taskAdd.
  ///
  /// In fa, this message translates to:
  /// **'کار جدید'**
  String get taskAdd;

  /// No description provided for @taskEdit.
  ///
  /// In fa, this message translates to:
  /// **'ویرایش کار'**
  String get taskEdit;

  /// No description provided for @taskName.
  ///
  /// In fa, this message translates to:
  /// **'نام'**
  String get taskName;

  /// No description provided for @taskNameRequired.
  ///
  /// In fa, this message translates to:
  /// **'یک نام بنویسید'**
  String get taskNameRequired;

  /// No description provided for @taskPrompt.
  ///
  /// In fa, this message translates to:
  /// **'دستور'**
  String get taskPrompt;

  /// No description provided for @taskPromptHint.
  ///
  /// In fa, this message translates to:
  /// **'مثلاً: خلاصهٔ خبرهای فناوری امروز را بنویس'**
  String get taskPromptHint;

  /// No description provided for @taskPromptRequired.
  ///
  /// In fa, this message translates to:
  /// **'بنویسید ایجنت چه کند'**
  String get taskPromptRequired;

  /// No description provided for @taskSchedule.
  ///
  /// In fa, this message translates to:
  /// **'زمان‌بندی'**
  String get taskSchedule;

  /// No description provided for @taskKind.
  ///
  /// In fa, this message translates to:
  /// **'{kind, select, once{یک بار} interval{تکرار} daily{روزانه} weekly{هفتگی} other{{kind}}}'**
  String taskKind(String kind);

  /// No description provided for @taskDate.
  ///
  /// In fa, this message translates to:
  /// **'تاریخ'**
  String get taskDate;

  /// No description provided for @taskTime.
  ///
  /// In fa, this message translates to:
  /// **'ساعت'**
  String get taskTime;

  /// No description provided for @taskEvery.
  ///
  /// In fa, this message translates to:
  /// **'هر'**
  String get taskEvery;

  /// No description provided for @taskDay.
  ///
  /// In fa, this message translates to:
  /// **'روز'**
  String get taskDay;

  /// No description provided for @taskMinutes.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, other{{count} دقیقه}}'**
  String taskMinutes(int count);

  /// No description provided for @taskHours.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, other{{count} ساعت}}'**
  String taskHours(int count);

  /// No description provided for @taskWeekday.
  ///
  /// In fa, this message translates to:
  /// **'{day, select, d1{دوشنبه} d2{سه‌شنبه} d3{چهارشنبه} d4{پنج‌شنبه} d5{جمعه} d6{شنبه} d7{یکشنبه} other{{day}}}'**
  String taskWeekday(String day);

  /// No description provided for @taskSummaryOnce.
  ///
  /// In fa, this message translates to:
  /// **'یک بار، {when}'**
  String taskSummaryOnce(String when);

  /// No description provided for @taskSummaryInterval.
  ///
  /// In fa, this message translates to:
  /// **'هر {every}'**
  String taskSummaryInterval(String every);

  /// No description provided for @taskSummaryDaily.
  ///
  /// In fa, this message translates to:
  /// **'هر روز ساعت {time}'**
  String taskSummaryDaily(String time);

  /// No description provided for @taskSummaryWeekly.
  ///
  /// In fa, this message translates to:
  /// **'هر {day} ساعت {time}'**
  String taskSummaryWeekly(String day, String time);

  /// No description provided for @taskNetwork.
  ///
  /// In fa, this message translates to:
  /// **'فقط با اتصال اینترنت'**
  String get taskNetwork;

  /// No description provided for @taskNetworkHint.
  ///
  /// In fa, this message translates to:
  /// **'تا وصل شدن اینترنت صبر می‌کند.'**
  String get taskNetworkHint;

  /// No description provided for @taskUnattendedNote.
  ///
  /// In fa, this message translates to:
  /// **'بدون حضور شما اجرا می‌شود: فقط ابزارهایی که بدون پرسش اجازه دارند اجرا می‌شوند و بقیه رد می‌شوند.'**
  String get taskUnattendedNote;

  /// No description provided for @taskPastTime.
  ///
  /// In fa, this message translates to:
  /// **'زمانی در آینده انتخاب کنید'**
  String get taskPastTime;

  /// No description provided for @taskScheduleFailed.
  ///
  /// In fa, this message translates to:
  /// **'زمان‌بندی این کار ممکن نشد؛ خاموش ذخیره شد.'**
  String get taskScheduleFailed;

  /// No description provided for @taskRunNow.
  ///
  /// In fa, this message translates to:
  /// **'الان اجرا کن'**
  String get taskRunNow;

  /// No description provided for @taskRunStarted.
  ///
  /// In fa, this message translates to:
  /// **'اجرا شروع شد؛ نتیجه در گفتگوی این کار است.'**
  String get taskRunStarted;

  /// No description provided for @taskRunning.
  ///
  /// In fa, this message translates to:
  /// **'در حال اجرا…'**
  String get taskRunning;

  /// No description provided for @taskOpenChat.
  ///
  /// In fa, this message translates to:
  /// **'گفتگوی نتیجه'**
  String get taskOpenChat;

  /// No description provided for @taskDelete.
  ///
  /// In fa, this message translates to:
  /// **'حذف کار'**
  String get taskDelete;

  /// No description provided for @taskDeleteQ.
  ///
  /// In fa, this message translates to:
  /// **'«{name}» حذف شود؟ گفتگوی نتیجه‌هایش می‌ماند.'**
  String taskDeleteQ(String name);

  /// No description provided for @taskNeverRun.
  ///
  /// In fa, this message translates to:
  /// **'هنوز اجرا نشده'**
  String get taskNeverRun;

  /// No description provided for @taskLastRun.
  ///
  /// In fa, this message translates to:
  /// **'آخرین اجرا: {when} · {status}'**
  String taskLastRun(String when, String status);

  /// No description provided for @taskStatus.
  ///
  /// In fa, this message translates to:
  /// **'{status, select, ok{انجام شد} failed{ناموفق} needsApproval{منتظر تأیید شما} interrupted{متوقف شد} other{{status}}}'**
  String taskStatus(String status);

  /// No description provided for @taskNeedsApprovalNotice.
  ///
  /// In fa, this message translates to:
  /// **'اجازهٔ شما لازم است؛ برای ادامه گفتگو را باز کنید'**
  String get taskNeedsApprovalNotice;

  /// No description provided for @taskEnabled.
  ///
  /// In fa, this message translates to:
  /// **'روشن'**
  String get taskEnabled;

  /// No description provided for @backupTasksNote.
  ///
  /// In fa, this message translates to:
  /// **'کارهای زمان‌بندی‌شده هم ذخیره می‌شوند و پس از بازیابی خاموش هستند تا خودتان روشنشان کنید.'**
  String get backupTasksNote;

  /// No description provided for @contextTooLong.
  ///
  /// In fa, this message translates to:
  /// **'این گفتگو برای این مدل (یا سطح رایگان آن) بیش از حد طولانی شده است. یک گفتگوی جدید شروع کنید یا مدلی با پنجرهٔ متن بزرگ‌تر انتخاب کنید.'**
  String get contextTooLong;

  /// No description provided for @switchModel.
  ///
  /// In fa, this message translates to:
  /// **'تغییر مدل'**
  String get switchModel;

  /// No description provided for @riskBrowserSubmit.
  ///
  /// In fa, this message translates to:
  /// **'این کلیک ممکن است فرمی را ارسال کند، پرداختی انجام دهد یا چیزی بفرستد. فقط اگر مطمئن هستید اجازه دهید.'**
  String get riskBrowserSubmit;

  /// No description provided for @skillsTitle.
  ///
  /// In fa, this message translates to:
  /// **'مهارت‌ها'**
  String get skillsTitle;

  /// No description provided for @skillsSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'بسته‌های دستورالعمل SKILL.md برای ایجنت'**
  String get skillsSubtitle;

  /// No description provided for @skillsIntro.
  ///
  /// In fa, this message translates to:
  /// **'مهارت یک فایل SKILL.md است (نام، توضیح کوتاه و متن دستورالعمل). از فایل، فایل zip یا نشانی https وارد کنید و برای هر پرسونا روشنش کنید. فقط نام و توضیح مهارت‌های روشن به مدل گفته می‌شود و مدل در صورت نیاز متن کامل را می‌خواند.'**
  String get skillsIntro;

  /// No description provided for @skillsForPersona.
  ///
  /// In fa, this message translates to:
  /// **'مهارت‌های روشن برای پرسونا'**
  String get skillsForPersona;

  /// No description provided for @skillsEmpty.
  ///
  /// In fa, this message translates to:
  /// **'هنوز مهارتی وارد نشده است.'**
  String get skillsEmpty;

  /// No description provided for @skillImport.
  ///
  /// In fa, this message translates to:
  /// **'وارد کردن'**
  String get skillImport;

  /// No description provided for @skillFromFile.
  ///
  /// In fa, this message translates to:
  /// **'از فایل'**
  String get skillFromFile;

  /// No description provided for @skillFromFileHint.
  ///
  /// In fa, this message translates to:
  /// **'SKILL.md یا فایل zip شامل آن'**
  String get skillFromFileHint;

  /// No description provided for @skillFromUrl.
  ///
  /// In fa, this message translates to:
  /// **'از نشانی اینترنتی (https)'**
  String get skillFromUrl;

  /// No description provided for @skillImported.
  ///
  /// In fa, this message translates to:
  /// **'مهارت «{name}» وارد و روشن شد'**
  String skillImported(String name);

  /// No description provided for @skillImportFailed.
  ///
  /// In fa, this message translates to:
  /// **'وارد کردن مهارت ممکن نشد'**
  String get skillImportFailed;

  /// No description provided for @skillImportError.
  ///
  /// In fa, this message translates to:
  /// **'{kind, select, notSkill{این فایل SKILL.md معتبری نیست (سربرگ YAML با name و description لازم است)} badName{مهارت نام معتبری ندارد} noDescription{مهارت توضیح (description) ندارد} tooLarge{فایل بیش از حد بزرگ است (SKILL.md تا ۲۵۶ کیلوبایت، zip تا ۲ مگابایت)} badZip{فایل zip خوانده نشد یا امن نیست} noSkillInZip{در فایل zip هیچ SKILL.md پیدا نشد} badUrl{فقط نشانی https یک سایت عمومی پذیرفته می‌شود} network{دریافت فایل ممکن نشد} limit{سقف ۵۰ مهارت پر است} other{خطای ناشناخته}}'**
  String skillImportError(String kind);

  /// No description provided for @skillUntrustedNote.
  ///
  /// In fa, this message translates to:
  /// **'متن مهارت از منبع بیرونی است و قابل اعتماد فرض نمی‌شود: نمی‌تواند مجوز ابزاری بدهد یا تنظیمات را تغییر دهد.'**
  String get skillUntrustedNote;

  /// No description provided for @skillEnabled.
  ///
  /// In fa, this message translates to:
  /// **'روشن برای این پرسونا'**
  String get skillEnabled;

  /// No description provided for @skillDelete.
  ///
  /// In fa, this message translates to:
  /// **'حذف مهارت'**
  String get skillDelete;

  /// No description provided for @skillDeleteQ.
  ///
  /// In fa, this message translates to:
  /// **'مهارت «{name}» از همهٔ پرسوناها حذف شود؟'**
  String skillDeleteQ(String name);

  /// No description provided for @skillsSecurityNote.
  ///
  /// In fa, this message translates to:
  /// **'مهارت‌ها روی همین گوشی ذخیره می‌شوند و در پشتیبان‌گیری هم می‌آیند. مدل متن مهارت را فقط با ابزار فقط‌خواندنی skill_load می‌بیند و آن را دادهٔ غیرقابل اعتماد می‌داند؛ هیچ مهارتی نمی‌تواند مجوز ابزار بدهد یا تأیید شما را دور بزند.'**
  String get skillsSecurityNote;

  /// No description provided for @browserTitle.
  ///
  /// In fa, this message translates to:
  /// **'مرورگر ایجنت'**
  String get browserTitle;

  /// No description provided for @browserBack.
  ///
  /// In fa, this message translates to:
  /// **'عقب'**
  String get browserBack;

  /// No description provided for @browserForward.
  ///
  /// In fa, this message translates to:
  /// **'جلو'**
  String get browserForward;

  /// No description provided for @browserReload.
  ///
  /// In fa, this message translates to:
  /// **'بارگذاری دوباره'**
  String get browserReload;

  /// No description provided for @browserAgentControl.
  ///
  /// In fa, this message translates to:
  /// **'ایجنت این مرورگر را کنترل می‌کند و شما تماشا می‌کنید. برای ورود به حساب یا حل کپچا، کنترل را در دست بگیرید.'**
  String get browserAgentControl;

  /// No description provided for @browserUserControl.
  ///
  /// In fa, this message translates to:
  /// **'کنترل دست شماست؛ ایجنت منتظر می‌ماند. رمز و شمارهٔ کارت را فقط خودتان وارد کنید؛ این مقادیر هرگز برای مدل فرستاده نمی‌شوند.'**
  String get browserUserControl;

  /// No description provided for @browserEmpty.
  ///
  /// In fa, this message translates to:
  /// **'نشانی یا عبارتی برای جستجو در نوار بالا بنویسید، یا از ایجنت بخواهید صفحه‌ای را باز کند.'**
  String get browserEmpty;

  /// No description provided for @browserTakeOver.
  ///
  /// In fa, this message translates to:
  /// **'در دست گرفتن کنترل'**
  String get browserTakeOver;

  /// No description provided for @browserHandBack.
  ///
  /// In fa, this message translates to:
  /// **'بازگرداندن کنترل به ایجنت'**
  String get browserHandBack;

  /// No description provided for @browserYouHaveControl.
  ///
  /// In fa, this message translates to:
  /// **'کنترل دست شماست'**
  String get browserYouHaveControl;

  /// No description provided for @browserAgentControlShort.
  ///
  /// In fa, this message translates to:
  /// **'ایجنت در حال مرور است'**
  String get browserAgentControlShort;

  /// No description provided for @browserWatch.
  ///
  /// In fa, this message translates to:
  /// **'تماشا'**
  String get browserWatch;

  /// No description provided for @browserClose.
  ///
  /// In fa, this message translates to:
  /// **'بستن صفحه'**
  String get browserClose;

  /// No description provided for @browserSettingsTitle.
  ///
  /// In fa, this message translates to:
  /// **'مرورگر ایجنت'**
  String get browserSettingsTitle;

  /// No description provided for @browserSettingsNote.
  ///
  /// In fa, this message translates to:
  /// **'صفحه‌هایی که ایجنت باز می‌کند در مرورگر داخلی برنامه (WebView) اجرا می‌شوند. کوکی‌ها و دادهٔ سایت‌ها در حافظهٔ خصوصی همین برنامه روی گوشی می‌مانند و برنامه‌های دیگر به آن دسترسی ندارند؛ نئون ایجنت رمزگذاری جداگانه‌ای روی آن اضافه نمی‌کند.'**
  String get browserSettingsNote;

  /// No description provided for @browserClearData.
  ///
  /// In fa, this message translates to:
  /// **'پاک کردن دادهٔ مرورگر'**
  String get browserClearData;

  /// No description provided for @browserClearDataQ.
  ///
  /// In fa, this message translates to:
  /// **'همهٔ کوکی‌ها، حافظهٔ پنهان و دادهٔ سایت‌های مرورگر ایجنت پاک شود؟ از حساب‌هایی که در آن وارد شده‌اید خارج می‌شوید.'**
  String get browserClearDataQ;

  /// No description provided for @browserDataCleared.
  ///
  /// In fa, this message translates to:
  /// **'دادهٔ مرورگر پاک شد'**
  String get browserDataCleared;

  /// No description provided for @browserClearFailed.
  ///
  /// In fa, this message translates to:
  /// **'پاک کردن دادهٔ مرورگر ممکن نشد'**
  String get browserClearFailed;

  /// No description provided for @ok.
  ///
  /// In fa, this message translates to:
  /// **'باشه'**
  String get ok;

  /// No description provided for @retry.
  ///
  /// In fa, this message translates to:
  /// **'تلاش دوباره'**
  String get retry;

  /// No description provided for @useOwnApi.
  ///
  /// In fa, this message translates to:
  /// **'استفاده از API خودم'**
  String get useOwnApi;

  /// No description provided for @freeTooLong.
  ///
  /// In fa, this message translates to:
  /// **'این پیام برای «نئون رایگان» بیش از حد طولانی است (حداکثر حدود ۱۶٬۰۰۰ نویسه همراه با گفتگو). پیام را کوتاه‌تر کنید، گفتگوی تازه‌ای شروع کنید یا API خودتان را اضافه کنید.'**
  String get freeTooLong;

  /// No description provided for @freeLimitWait.
  ///
  /// In fa, this message translates to:
  /// **'{seconds, plural, other{«نئون رایگان» هر ۴۵ ثانیه یک پاسخ می‌دهد. {seconds} ثانیهٔ دیگر دوباره امتحان کنید.}}'**
  String freeLimitWait(int seconds);

  /// No description provided for @freeLimitReady.
  ///
  /// In fa, this message translates to:
  /// **'اکنون می‌توانید دوباره امتحان کنید.'**
  String get freeLimitReady;

  /// No description provided for @freeLimitAutoRetry.
  ///
  /// In fa, this message translates to:
  /// **'وقتی آماده شد خودکار دوباره بفرست'**
  String get freeLimitAutoRetry;

  /// No description provided for @freeLimitRetryIn.
  ///
  /// In fa, this message translates to:
  /// **'{seconds, plural, other{تلاش دوباره ({seconds})}}'**
  String freeLimitRetryIn(int seconds);

  /// No description provided for @modelPickerTitle.
  ///
  /// In fa, this message translates to:
  /// **'مدل'**
  String get modelPickerTitle;

  /// No description provided for @neonFreeSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'رایگان، بدون کلید · فقط گفتگو · هر ۴۵ ثانیه یک پاسخ'**
  String get neonFreeSubtitle;

  /// No description provided for @neonFreeAbout.
  ///
  /// In fa, this message translates to:
  /// **'دربارهٔ نئون رایگان'**
  String get neonFreeAbout;

  /// No description provided for @neonFreeInfo.
  ///
  /// In fa, this message translates to:
  /// **'«نئون رایگان» از سرویس عمومی و رایگان Pollinations (text.pollinations.ai) استفاده می‌کند؛ ثبت‌نام و کلید لازم ندارد.\n\n• فقط گفتگو: ابزارها (فایل، مرورگر، دستورها) در دسترس نیستند. برای کارهای ایجنتی، API خودتان را از «سفارشی» اضافه کنید.\n• محدودیت: هر ۴۵ ثانیه یک پاسخ برای هر شبکه و حداکثر حدود ۱۶٬۰۰۰ نویسه در هر درخواست؛ گفتگوهای طولانی از قدیمی‌ترین پیام‌ها کوتاه می‌شوند.\n• حریم خصوصی: این سرویس شخص ثالث و غیرقابل اعتماد به شمار می‌آید. فقط متن همین گفتگو فرستاده می‌شود؛ حافظه، دانش‌نامه، مهارت‌ها، دستورهای شخصی، فایل‌ها، تصاویر و هیچ کلیدی فرستاده نمی‌شود. اطلاعات خصوصی یا حساس ننویسید.\n• ساخت تصویر (image.pollinations.ai) ممکن است متن درخواست و تصویر را عمومی در حافظهٔ موقت نگه دارد.\n• سرویس رایگان است و تضمینی برای در دسترس بودن ندارد.'**
  String get neonFreeInfo;

  /// No description provided for @modelOff.
  ///
  /// In fa, this message translates to:
  /// **'خاموش'**
  String get modelOff;

  /// No description provided for @modelCustom.
  ///
  /// In fa, this message translates to:
  /// **'سفارشی: API خودم'**
  String get modelCustom;

  /// No description provided for @modelCustomSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'Groq، OpenRouter، Gemini، Cloudflare یا هر API سازگار با OpenAI — برای کارهای ایجنتی'**
  String get modelCustomSubtitle;

  /// No description provided for @ownApiGuideTitle.
  ///
  /// In fa, this message translates to:
  /// **'افزودن API خودتان'**
  String get ownApiGuideTitle;

  /// No description provided for @ownApiGuide.
  ///
  /// In fa, this message translates to:
  /// **'۱. یک کلید رایگان بگیرید: Groq ‏(console.groq.com/keys)، OpenRouter ‏(openrouter.ai/settings/keys)، Gemini ‏(aistudio.google.com/api-keys) یا Cloudflare Workers AI (در نشانی، ACCOUNT_ID را با شناسهٔ حسابتان عوض کنید).\n۲. «افزودن سرویس» را بزنید، یکی را انتخاب کنید (یا «سفارشی» برای هر نشانی پایهٔ سازگار با OpenAI)، کلید را بچسبانید و «آزمایش» را بزنید.\n۳. در گفتگو از منوی مدل آن را انتخاب کنید. کلیدها رمزنگاری‌شده فقط روی همین گوشی می‌مانند.'**
  String get ownApiGuide;

  /// No description provided for @neonFreeImageNotice.
  ///
  /// In fa, this message translates to:
  /// **'متن درخواست و تصویرها ممکن است در سرویس عمومی ذخیره و دیده شوند؛ محتوای خصوصی ننویسید.'**
  String get neonFreeImageNotice;

  /// No description provided for @neonFreeAgentHint.
  ///
  /// In fa, this message translates to:
  /// **'«نئون رایگان» فقط گفتگو می‌کند و ابزار ندارد. برای کار با سایت، فایل یا گوشی، API خودتان را اضافه کنید.'**
  String get neonFreeAgentHint;

  /// No description provided for @browserMinimize.
  ///
  /// In fa, this message translates to:
  /// **'کوچک کردن'**
  String get browserMinimize;

  /// No description provided for @browserAddressHint.
  ///
  /// In fa, this message translates to:
  /// **'نشانی یا جستجو'**
  String get browserAddressHint;

  /// No description provided for @browserAddressBlocked.
  ///
  /// In fa, this message translates to:
  /// **'این نشانی اینجا باز نمی‌شود (فقط سایت‌های عمومی http و https).'**
  String get browserAddressBlocked;

  /// No description provided for @browserNothingToAsk.
  ///
  /// In fa, this message translates to:
  /// **'صفحه‌ای باز نیست.'**
  String get browserNothingToAsk;

  /// No description provided for @browserReadFailed.
  ///
  /// In fa, this message translates to:
  /// **'خواندن این صفحه ممکن نشد.'**
  String get browserReadFailed;

  /// No description provided for @browserAskAgent.
  ///
  /// In fa, this message translates to:
  /// **'پرسیدن از ایجنت'**
  String get browserAskAgent;

  /// No description provided for @browserPageAttached.
  ///
  /// In fa, this message translates to:
  /// **'صفحه به پیام بعدی پیوست شد؛ سؤالتان را بنویسید.'**
  String get browserPageAttached;

  /// No description provided for @browserSubmitWithoutAsking.
  ///
  /// In fa, this message translates to:
  /// **'ارسال فرم بدون پرسیدن'**
  String get browserSubmitWithoutAsking;

  /// No description provided for @browserSubmitWithoutAskingHint.
  ///
  /// In fa, this message translates to:
  /// **'فقط برای همین کار و فرم‌های معمولی. پرداخت، سفارش، انتقال پول و حذف همیشه می‌پرسند.'**
  String get browserSubmitWithoutAskingHint;

  /// No description provided for @browserNeedsYou.
  ///
  /// In fa, this message translates to:
  /// **'مرورگر به شما نیاز دارد: تأیید کنید یا کنترل را در دست بگیرید.'**
  String get browserNeedsYou;

  /// No description provided for @browserLoading.
  ///
  /// In fa, this message translates to:
  /// **'{percent, plural, other{در حال بارگذاری {percent}٪}}'**
  String browserLoading(int percent);

  /// No description provided for @browserTaskDone.
  ///
  /// In fa, this message translates to:
  /// **'کار تمام شد'**
  String get browserTaskDone;

  /// No description provided for @browserTaskFailed.
  ///
  /// In fa, this message translates to:
  /// **'کار با خطا متوقف شد'**
  String get browserTaskFailed;

  /// No description provided for @browserOpenPage.
  ///
  /// In fa, this message translates to:
  /// **'صفحهٔ باز'**
  String get browserOpenPage;

  /// No description provided for @browserStop.
  ///
  /// In fa, this message translates to:
  /// **'توقف و بستن مرورگر'**
  String get browserStop;

  /// No description provided for @browserTaskStartedNotice.
  ///
  /// In fa, this message translates to:
  /// **'ایجنت از مرورگر استفاده می‌کند. فرم‌ها فقط با تأیید شما ارسال می‌شوند؛ این را می‌توانید در مرورگر تغییر دهید.'**
  String get browserTaskStartedNotice;

  /// No description provided for @browserNoticeDone.
  ///
  /// In fa, this message translates to:
  /// **'کار مرورگر تمام شد'**
  String get browserNoticeDone;

  /// No description provided for @browserNoticeTakeOver.
  ///
  /// In fa, this message translates to:
  /// **'مرورگر به شما نیاز دارد: کنترل را بگیرید و فیلد را خودتان پر کنید'**
  String get browserNoticeTakeOver;

  /// No description provided for @neonAutoName.
  ///
  /// In fa, this message translates to:
  /// **'نئون خودکار'**
  String get neonAutoName;

  /// No description provided for @neonAutoSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'رایگان، بدون کلید · خودش سرویسِ در دسترس را انتخاب می‌کند'**
  String get neonAutoSubtitle;

  /// No description provided for @neonAutoRecommended.
  ///
  /// In fa, this message translates to:
  /// **'پیشنهادی'**
  String get neonAutoRecommended;

  /// No description provided for @neonAutoAbout.
  ///
  /// In fa, this message translates to:
  /// **'دربارهٔ نئون خودکار'**
  String get neonAutoAbout;

  /// No description provided for @neonAutoInfo.
  ///
  /// In fa, this message translates to:
  /// **'«نئون خودکار» هر پیام را به اولین سرویس رایگانی می‌فرستد که همین حالا جواب می‌دهد، و اگر به محدودیت یا خطا بخورد، بی‌صدا همان پیام را با سرویس بعدی دوباره می‌فرستد.\n\n• زنجیره: کلیدهای خودتان (اگر «اول کلیدهای خودم» روشن باشد)، سپس Kilo Gateway، سپس flm و در آخر Pollinations. ترتیب را در تنظیمات نئون خودکار عوض کنید.\n• ابزارها: Kilo و flm ابزار (مرورگر، فایل، گوشی، MCP) را پشتیبانی می‌کنند؛ Pollinations فقط گفتگوست. هیچ سرویس رایگانِ بدون کلید تصویر نمی‌بیند؛ برای تصویر، کلید خودتان (مثلاً Gemini) را اضافه کنید.\n• محدودیت: هر سرویس سهمیهٔ خودش را دارد (مثلاً flm دقیقه‌ای ۶۰ و روزانه ۲۰٬۰۰۰ درخواست). نئون خودکار مصرف را روی گوشی می‌شمارد و سرویسِ تمام‌شده را رد می‌کند.\n• حریم خصوصی: سرویس‌های بدون کلید شخص ثالث و غیرقابل اعتمادند و ممکن است متن را نگه دارند. فقط متن همین گفتگو و دستورهای لازم فرستاده می‌شود؛ حافظه، دانش‌نامه، مهارت‌ها، دستورهای شخصی و هیچ کلیدی فرستاده نمی‌شود. اطلاعات حساس ننویسید یا «فقط سرویس‌هایی که داده نگه نمی‌دارند» را روشن کنید.\n• این سرویس‌ها رایگان‌اند و تضمینی برای در دسترس ماندنشان نیست.'**
  String get neonAutoInfo;

  /// No description provided for @neonAutoSettings.
  ///
  /// In fa, this message translates to:
  /// **'تنظیمات نئون خودکار'**
  String get neonAutoSettings;

  /// No description provided for @neonAutoIntro.
  ///
  /// In fa, this message translates to:
  /// **'نئون خودکار سرویس‌های زیر را به همین ترتیب امتحان می‌کند و اگر یکی به محدودیت یا خطا بخورد، بی‌صدا سراغ بعدی می‌رود. برای تغییر ترتیب، بکشید.'**
  String get neonAutoIntro;

  /// No description provided for @neonAutoPreferOwn.
  ///
  /// In fa, this message translates to:
  /// **'اول کلیدهای خودم'**
  String get neonAutoPreferOwn;

  /// No description provided for @neonAutoPreferOwnSub.
  ///
  /// In fa, this message translates to:
  /// **'سرویس‌هایی که با کلید خودتان اضافه کرده‌اید پیش از سرویس‌های رایگانِ بدون کلید امتحان می‌شوند.'**
  String get neonAutoPreferOwnSub;

  /// No description provided for @neonAutoPrivateOnly.
  ///
  /// In fa, this message translates to:
  /// **'فقط سرویس‌هایی که داده نگه نمی‌دارند'**
  String get neonAutoPrivateOnly;

  /// No description provided for @neonAutoPrivateOnlySub.
  ///
  /// In fa, this message translates to:
  /// **'سرویس‌های «ممکن است داده نگه دارد» کنار گذاشته می‌شوند.'**
  String get neonAutoPrivateOnlySub;

  /// No description provided for @neonAutoPrivacyInfo.
  ///
  /// In fa, this message translates to:
  /// **'Kilo Gateway، flm و Pollinations سرویس‌های عمومی و بدون کلیدند: نمی‌دانیم پشت آن‌ها کدام مدل است و برخی مسیرهایشان ممکن است متن درخواست را ثبت کنند. ردهٔ رایگان Gemini هم ممکن است از متن برای آموزش استفاده کند. این‌ها «ممکن است داده نگه دارد» علامت خورده‌اند.\n\nبا روشن کردن این گزینه، نئون خودکار فقط از کلیدهای خودتان استفاده می‌کند که چنین علامتی ندارند (مثلاً Groq، OpenRouter، Cloudflare یا API سفارشی). به سیاست حریم خصوصی هر سرویس هم نگاه کنید.'**
  String get neonAutoPrivacyInfo;

  /// No description provided for @neonAutoOrder.
  ///
  /// In fa, this message translates to:
  /// **'ترتیب امتحان'**
  String get neonAutoOrder;

  /// No description provided for @neonAutoBuiltIn.
  ///
  /// In fa, this message translates to:
  /// **'داخلی · بدون کلید'**
  String get neonAutoBuiltIn;

  /// No description provided for @neonAutoYourKey.
  ///
  /// In fa, this message translates to:
  /// **'کلید شما'**
  String get neonAutoYourKey;

  /// No description provided for @neonAutoTagTools.
  ///
  /// In fa, this message translates to:
  /// **'ابزار'**
  String get neonAutoTagTools;

  /// No description provided for @neonAutoTagChatOnly.
  ///
  /// In fa, this message translates to:
  /// **'فقط گفتگو'**
  String get neonAutoTagChatOnly;

  /// No description provided for @neonAutoTagVision.
  ///
  /// In fa, this message translates to:
  /// **'تصویر'**
  String get neonAutoTagVision;

  /// No description provided for @neonAutoTagMayLog.
  ///
  /// In fa, this message translates to:
  /// **'ممکن است داده نگه دارد'**
  String get neonAutoTagMayLog;

  /// No description provided for @neonAutoReady.
  ///
  /// In fa, this message translates to:
  /// **'آماده'**
  String get neonAutoReady;

  /// No description provided for @neonAutoResting.
  ///
  /// In fa, this message translates to:
  /// **'استراحت تا {time}'**
  String neonAutoResting(String time);

  /// No description provided for @neonAutoKeyRefused.
  ///
  /// In fa, this message translates to:
  /// **'کلید رد شد · خاموش شد'**
  String get neonAutoKeyRefused;

  /// No description provided for @neonAutoTurnOnAgain.
  ///
  /// In fa, this message translates to:
  /// **'دوباره روشن کن'**
  String get neonAutoTurnOnAgain;

  /// No description provided for @neonAutoUsedToday.
  ///
  /// In fa, this message translates to:
  /// **'{count, plural, other{امروز {count} درخواست}}'**
  String neonAutoUsedToday(int count);

  /// No description provided for @neonAutoAddKey.
  ///
  /// In fa, this message translates to:
  /// **'افزودن کلید خودم'**
  String get neonAutoAddKey;

  /// No description provided for @neonAutoNoOwn.
  ///
  /// In fa, this message translates to:
  /// **'هنوز کلیدی اضافه نکرده‌اید. با یک کلید رایگان (Gemini، Groq، OpenRouter، Cloudflare) سهمیهٔ بیشتر و تصویر هم خواهید داشت.'**
  String get neonAutoNoOwn;

  /// No description provided for @neonAutoAnsweredBy.
  ///
  /// In fa, this message translates to:
  /// **'پاسخ از {name}'**
  String neonAutoAnsweredBy(String name);

  /// No description provided for @neonAutoSwitched.
  ///
  /// In fa, this message translates to:
  /// **'به {name} رفت'**
  String neonAutoSwitched(String name);

  /// No description provided for @neonAutoKeyOffNote.
  ///
  /// In fa, this message translates to:
  /// **'کلید {name} رد شد؛ نئون خودکار آن را خاموش کرد. کلید را در «ارائه‌دهنده‌ها» درست کنید.'**
  String neonAutoKeyOffNote(String name);

  /// No description provided for @autoNoneTools.
  ///
  /// In fa, this message translates to:
  /// **'هیچ سرویس رایگانی که ابزار داشته باشد روشن نیست. برای کارهای ایجنتی (مرورگر، فایل، گوشی) کلید خودتان را اضافه کنید یا Kilo/flm را در تنظیمات نئون خودکار روشن کنید.'**
  String get autoNoneTools;

  /// No description provided for @autoNoneVision.
  ///
  /// In fa, this message translates to:
  /// **'هیچ‌کدام از سرویس‌های نئون خودکار تصویر نمی‌بیند. یک ارائه‌دهندهٔ تصویر‌خوان (مثلاً Gemini) را با کلید خودتان اضافه کنید یا تصویر را بردارید.'**
  String get autoNoneVision;

  /// No description provided for @autoNonePrivate.
  ///
  /// In fa, this message translates to:
  /// **'هیچ سرویسی بدون علامت «ممکن است داده نگه دارد» روشن نیست. کلید خودتان را اضافه کنید یا «فقط سرویس‌هایی که داده نگه نمی‌دارند» را خاموش کنید.'**
  String get autoNonePrivate;

  /// No description provided for @autoNoneOff.
  ///
  /// In fa, this message translates to:
  /// **'همهٔ سرویس‌های نئون خودکار خاموش‌اند. یکی را در تنظیمات نئون خودکار روشن کنید یا کلید خودتان را اضافه کنید.'**
  String get autoNoneOff;

  /// No description provided for @autoNoneBusy.
  ///
  /// In fa, this message translates to:
  /// **'{minutes, plural, other{همهٔ سرویس‌های رایگان فعلاً به سقف مصرف رسیده‌اند. حدود {minutes} دقیقهٔ دیگر دوباره امتحان کنید یا کلید خودتان را اضافه کنید.}}'**
  String autoNoneBusy(int minutes);

  /// No description provided for @autoNoneBusyLong.
  ///
  /// In fa, this message translates to:
  /// **'همهٔ سرویس‌های رایگان فعلاً به سقف مصرف رسیده‌اند. بعداً دوباره امتحان کنید یا کلید خودتان را اضافه کنید.'**
  String get autoNoneBusyLong;

  /// No description provided for @aboutAppSubtitle.
  ///
  /// In fa, this message translates to:
  /// **'نسخه، کانال تلگرام، گیت‌هاب و مجوزها'**
  String get aboutAppSubtitle;

  /// No description provided for @aboutDescription.
  ///
  /// In fa, this message translates to:
  /// **'دستیار هوش مصنوعی سبک و شخصی برای اندروید که روی گوشی شما کار می‌کند.'**
  String get aboutDescription;

  /// No description provided for @aboutVersionBuild.
  ///
  /// In fa, this message translates to:
  /// **'نسخهٔ {v} (ساخت {build})'**
  String aboutVersionBuild(String v, String build);

  /// No description provided for @aboutTelegram.
  ///
  /// In fa, this message translates to:
  /// **'کانال تلگرام'**
  String get aboutTelegram;

  /// No description provided for @aboutTelegramSub.
  ///
  /// In fa, this message translates to:
  /// **'خبرها و نسخه‌های تازه'**
  String get aboutTelegramSub;

  /// No description provided for @aboutGithub.
  ///
  /// In fa, this message translates to:
  /// **'گیت‌هاب'**
  String get aboutGithub;

  /// No description provided for @aboutGithubSub.
  ///
  /// In fa, this message translates to:
  /// **'کد منبع و گزارش مشکل'**
  String get aboutGithubSub;

  /// No description provided for @aboutLicenses.
  ///
  /// In fa, this message translates to:
  /// **'مجوزهای متن‌باز'**
  String get aboutLicenses;

  /// No description provided for @aboutOpenFailed.
  ///
  /// In fa, this message translates to:
  /// **'باز نشد. نشانی کپی شد.'**
  String get aboutOpenFailed;

  /// No description provided for @themeBlack.
  ///
  /// In fa, this message translates to:
  /// **'سیاه'**
  String get themeBlack;

  /// No description provided for @themeBlackNote.
  ///
  /// In fa, this message translates to:
  /// **'سیاه یعنی مشکیِ کامل برای صفحه‌های OLED؛ کم‌مصرف‌تر و آرام‌تر در تاریکی.'**
  String get themeBlackNote;

  /// No description provided for @answeredByAuto.
  ///
  /// In fa, this message translates to:
  /// **'پاسخ از نئون خودکار، {name}'**
  String answeredByAuto(String name);

  /// No description provided for @permAction.
  ///
  /// In fa, this message translates to:
  /// **'کار'**
  String get permAction;

  /// No description provided for @permSite.
  ///
  /// In fa, this message translates to:
  /// **'سایت'**
  String get permSite;

  /// No description provided for @neonAutoUsedOf.
  ///
  /// In fa, this message translates to:
  /// **'{used} از {limit} امروز'**
  String neonAutoUsedOf(int used, int limit);

  /// No description provided for @suggestedHint.
  ///
  /// In fa, this message translates to:
  /// **'سرویس‌های واقعی برای شروع امروز: کلید خودتان را اضافه کنید؛ روی همین دستگاه می‌ماند.'**
  String get suggestedHint;

  /// No description provided for @benefitGemini.
  ///
  /// In fa, this message translates to:
  /// **'سهمیه رایگان با محدودیت کم'**
  String get benefitGemini;

  /// No description provided for @benefitGroq.
  ///
  /// In fa, this message translates to:
  /// **'رایگان و بسیار سریع'**
  String get benefitGroq;

  /// No description provided for @benefitDeepseek.
  ///
  /// In fa, this message translates to:
  /// **'بسیار ارزان، استدلال قوی'**
  String get benefitDeepseek;

  /// No description provided for @benefitOpenrouter.
  ///
  /// In fa, this message translates to:
  /// **'مدل‌های رایگان و ارزان'**
  String get benefitOpenrouter;

  /// No description provided for @getKey.
  ///
  /// In fa, this message translates to:
  /// **'دریافت کلید'**
  String get getKey;

  /// No description provided for @connectorsStore.
  ///
  /// In fa, this message translates to:
  /// **'فروشگاه'**
  String get connectorsStore;

  /// No description provided for @connectorsSetup.
  ///
  /// In fa, this message translates to:
  /// **'راه‌اندازی کانکتور'**
  String get connectorsSetup;

  /// No description provided for @connectorsSetupHint.
  ///
  /// In fa, this message translates to:
  /// **'اول نشانی و کلید را وارد کنید، سپس سایت کانکتور را باز کنید تا وارد شوید و دسترسی را تأیید کنید. تیک سبز فقط پس از تأیید واقعی اتصال ظاهر می‌شود.'**
  String get connectorsSetupHint;

  /// No description provided for @connectorsOpenSite.
  ///
  /// In fa, this message translates to:
  /// **'باز کردن سایت و دریافت کلید'**
  String get connectorsOpenSite;

  /// No description provided for @connectorsNeedsKey.
  ///
  /// In fa, this message translates to:
  /// **'نیازمند کلید'**
  String get connectorsNeedsKey;

  /// No description provided for @connectorsVerifyFailed.
  ///
  /// In fa, this message translates to:
  /// **'تأیید اتصال ناموفق بود'**
  String get connectorsVerifyFailed;

  /// No description provided for @connectorsVerifyBtn.
  ///
  /// In fa, this message translates to:
  /// **'تأیید و اتصال'**
  String get connectorsVerifyBtn;

  /// No description provided for @connectorsSignInTitle.
  ///
  /// In fa, this message translates to:
  /// **'ورود به {name}'**
  String connectorsSignInTitle(String name);

  /// No description provided for @connectorsCheckingOAuth.
  ///
  /// In fa, this message translates to:
  /// **'بررسی پشتیبانی از ورود…'**
  String get connectorsCheckingOAuth;

  /// No description provided for @connectorsOAuthHint.
  ///
  /// In fa, this message translates to:
  /// **'نئون‌ایجنت {name} را در مرورگر شما باز می‌کند. در آنجا وارد شوید و دسترسی را تأیید کنید — اتصال از طریق همان مجوز ثبت می‌شود. چیزی برای تایپ کردن نیست.'**
  String connectorsOAuthHint(String name);

  /// No description provided for @connectorsOpeningBrowser.
  ///
  /// In fa, this message translates to:
  /// **'باز کردن مرورگر…'**
  String get connectorsOpeningBrowser;

  /// No description provided for @connectorsManualToggle.
  ///
  /// In fa, this message translates to:
  /// **'پیشرفته: راه‌اندازی دستی'**
  String get connectorsManualToggle;

  /// No description provided for @connectorsVerifiedTitle.
  ///
  /// In fa, this message translates to:
  /// **'اتصال تأیید شد'**
  String get connectorsVerifiedTitle;

  /// No description provided for @connectorsVerifiedBody.
  ///
  /// In fa, this message translates to:
  /// **'{name} متصل شد و ابزارهای آن آماده است.'**
  String connectorsVerifiedBody(String name);

  /// No description provided for @connectorsDone.
  ///
  /// In fa, this message translates to:
  /// **'تمام'**
  String get connectorsDone;

  /// No description provided for @connectorsSignInFailed.
  ///
  /// In fa, this message translates to:
  /// **'ورود ناموفق بود'**
  String get connectorsSignInFailed;
}

class _LDelegate extends LocalizationsDelegate<L> {
  const _LDelegate();

  @override
  Future<L> load(Locale locale) {
    return SynchronousFuture<L>(lookupL(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fa'].contains(locale.languageCode);

  @override
  bool shouldReload(_LDelegate old) => false;
}

L lookupL(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return LEn();
    case 'fa':
      return LFa();
  }

  throw FlutterError(
    'L.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
