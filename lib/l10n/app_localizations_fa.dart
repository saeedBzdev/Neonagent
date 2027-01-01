// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Persian (`fa`).
class LFa extends L {
  LFa([String locale = 'fa']) : super(locale);

  @override
  String get appTitle => 'نئون ایجنت';

  @override
  String get newChat => 'گفتگوی جدید';

  @override
  String get settings => 'تنظیمات';

  @override
  String get noChats => 'هنوز گفتگویی نیست';

  @override
  String get untitled => 'بی‌عنوان';

  @override
  String messagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count پیام',
      zero: 'بدون پیام',
    );
    return '$_temp0';
  }

  @override
  String get delete => 'حذف';

  @override
  String get deleteChatQ => 'این گفتگو حذف شود؟';

  @override
  String get cancel => 'انصراف';

  @override
  String get save => 'ذخیره';

  @override
  String get add => 'افزودن';

  @override
  String get open => 'باز کردن';

  @override
  String get forget => 'فراموش کن';

  @override
  String get welcomeTitle => 'سلام! چه کاری انجام بدهم؟';

  @override
  String get welcomeBody =>
      'جستجو در وب، کار با فایل‌ها، شل و SSH — هر اقدام حساس اول از شما اجازه می‌گیرد.';

  @override
  String get idea1 => 'خلاصهٔ خبرهای امروز فناوری را پیدا کن';

  @override
  String get idea2 => 'یک فایل یادداشت با فهرست خرید این هفته بساز';

  @override
  String get idea3 => 'فضای آزاد و وضعیت سرورم را با SSH بررسی کن';

  @override
  String get idea4 => 'الان ساعت و تاریخ چند است؟';

  @override
  String get noProviderTitle => 'هنوز سرویس‌دهنده‌ای اضافه نشده';

  @override
  String get noProviderBody =>
      'یک سرویس سازگار با OpenAI و کلید API آن را اضافه کنید.';

  @override
  String get inputHint => 'پیام خود را بنویسید…';

  @override
  String get send => 'ارسال';

  @override
  String get stop => 'توقف';

  @override
  String get copy => 'کپی';

  @override
  String get copied => 'کپی شد';

  @override
  String get regenerate => 'تولید دوباره';

  @override
  String get thinking => 'فرایند فکر';

  @override
  String get stopped => 'متوقف شد.';

  @override
  String get maxStepsReached =>
      'به سقف مراحل رسید. برای ادامه، «ادامه بده» بنویسید یا سقف را در تنظیمات بالا ببرید.';

  @override
  String get errorPrefix => 'خطا در دریافت پاسخ:';

  @override
  String get arguments => 'ورودی';

  @override
  String get result => 'نتیجه';

  @override
  String toolLabel(String name) {
    String _temp0 = intl.Intl.selectLogic(name, {
      'web_search': 'جستجوی وب',
      'fetch_url': 'خواندن صفحهٔ وب',
      'generate_image': 'ساخت تصویر',
      'generate_video': 'ساخت ویدیو',
      'file_list': 'فهرست فایل‌ها',
      'file_read': 'خواندن فایل',
      'file_write': 'نوشتن فایل',
      'pick_file': 'انتخاب فایل از گوشی',
      'save_file': 'ذخیره در گوشی',
      'shell': 'اجرای دستور شل',
      'ssh_run': 'اجرای دستور SSH',
      'clipboard_read': 'خواندن کلیپ‌بورد',
      'clipboard_write': 'نوشتن در کلیپ‌بورد',
      'datetime': 'تاریخ و ساعت',
      'phone_open_app': 'باز کردن برنامه',
      'fetch_url_local': 'دسترسی به شبکهٔ محلی',
      'memory_save': 'ذخیره در حافظه',
      'kb_search': 'جستجوی دانش‌نامه',
      'plan_update': 'برنامهٔ کار',
      'skill_load': 'خواندن مهارت',
      'browser_open': 'باز کردن صفحه در مرورگر',
      'browser_read': 'خواندن صفحهٔ مرورگر',
      'browser_fill': 'پر کردن فرم',
      'browser_click': 'کلیک در مرورگر',
      'browser_submit': 'ارسال یا پرداخت در صفحه',
      'other': '$name',
    });
    return '$_temp0';
  }

  @override
  String toolStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'pending': 'در انتظار',
      'running': 'در حال اجرا',
      'done': 'انجام شد',
      'denied': 'رد شد',
      'error': 'خطا',
      'other': '$status',
    });
    return '$_temp0';
  }

  @override
  String confirmTitle(String tool) {
    return 'اجازهٔ «$tool»؟';
  }

  @override
  String get confirmBody => 'ایجنت می‌خواهد این کار را با ورودی زیر انجام دهد:';

  @override
  String get allowOnce => 'فقط همین بار';

  @override
  String get allowAlways => 'همیشه برای این ابزار اجازه بده';

  @override
  String get allowInChat => 'در این چت اجازه بده';

  @override
  String get permDetails => 'دقیقاً چه اجرا می‌شود';

  @override
  String get permAskEveryTime =>
      'این ابزار حساس است و هر بار دوباره پرسیده می‌شود.';

  @override
  String get deny => 'رد';

  @override
  String get language => 'زبان';

  @override
  String get langSystem => 'سیستم';

  @override
  String get theme => 'پوسته';

  @override
  String get themeSystem => 'سیستم';

  @override
  String get themeLight => 'روشن';

  @override
  String get themeDark => 'تیره';

  @override
  String get agent => 'ایجنت';

  @override
  String get providers => 'سرویس‌دهنده‌ها و کلیدها';

  @override
  String providersSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count سرویس فعال',
      zero: 'هیچ سرویس فعالی نیست',
    );
    return '$_temp0';
  }

  @override
  String get toolPermissions => 'مجوز ابزارها';

  @override
  String get toolPermissionsSubtitle => 'همیشه / هر بار بپرس / هرگز';

  @override
  String get systemPrompt => 'دستور سیستمی';

  @override
  String get systemPromptDefault => 'پیش‌فرض (متناسب با زبان)';

  @override
  String get defaultSystemPrompt =>
      'تو «نئون ایجنت» هستی، دستیار شخصی هوشمند روی گوشی اندروید کاربر. همیشه به فارسی روان و مؤدبانه پاسخ بده، مگر کاربر زبان دیگری بخواهد. پاسخ‌ها کوتاه، دقیق و کاربردی باشند و از مارک‌داون استفاده کن. برای اطلاعات به‌روز از ابزار جستجوی وب و خواندن صفحه استفاده کن و منبع را ذکر کن. پیش از هر کار پرخطر (شل، SSH، باز کردن برنامه، نوشتن فایل) هدفش را کوتاه توضیح بده. تو هیچ دسترسی‌ای به صفحهٔ گوشی نداری: نمی‌توانی صفحه را ببینی یا بخوانی، لمس کنی، بکشی یا تایپ کنی؛ چنین ادعایی نکن. هرگز رمز عبور، کد تأیید یا اطلاعات بانکی را وارد یا درخواست نکن. اگر چیزی را نمی‌دانی، صادقانه بگو.';

  @override
  String get resetDefault => 'بازگشت به پیش‌فرض';

  @override
  String get maxSteps => 'سقف مراحل ایجنت';

  @override
  String get connections => 'اتصال‌ها';

  @override
  String get sshHosts => 'میزبان‌های SSH';

  @override
  String sshHostsSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count میزبان',
      zero: 'هیچ میزبانی ذخیره نشده',
    );
    return '$_temp0';
  }

  @override
  String get about => 'درباره';

  @override
  String get privacyTitle => 'بدون آنالیتیکس و ردیابی';

  @override
  String get privacyBody =>
      'برنامه فقط به سرویس‌دهنده‌های انتخابی شما، ابزارهای وب و میزبان‌های SSH شما وصل می‌شود. کلیدها در Android Keystore نگه داشته می‌شوند.';

  @override
  String version(String v) {
    return 'نسخهٔ $v';
  }

  @override
  String get addProvider => 'افزودن سرویس';

  @override
  String get editProvider => 'ویرایش سرویس';

  @override
  String get providersEmpty =>
      'هنوز سرویسی اضافه نشده.\nیکی از پیش‌تنظیم‌های رایگان DeepSeek V4.1 Flash یا یک سرویس دلخواه سازگار با OpenAI اضافه کنید.';

  @override
  String get poolHint =>
      'به ترتیب اولویت امتحان می‌شوند. اگر سرویسی خطای ۴۲۹، ۵xx، خطای کلید یا خطای شبکه بدهد، خودکار سراغ بعدی می‌رود. برای جابه‌جایی بکشید.';

  @override
  String get presetsTitle => 'پیش‌تنظیم‌های رایگان DeepSeek V4.1 Flash';

  @override
  String get customProvider => 'سرویس دلخواه';

  @override
  String get customProviderSubtitle => 'هر API سازگار با OpenAI';

  @override
  String get providerName => 'نام';

  @override
  String get baseUrl => 'آدرس پایه (Base URL)';

  @override
  String get baseUrlHelp => 'مثلاً https://example.com/v1';

  @override
  String get modelId => 'شناسهٔ مدل';

  @override
  String get apiKey => 'کلید API';

  @override
  String get apiKeyHelp =>
      'در Android Keystore ذخیره می‌شود و هرگز نمایش داده نمی‌شود.';

  @override
  String get apiKeySaved =>
      'کلید ذخیره شده است. برای تغییر، کلید جدید را وارد کنید.';

  @override
  String get apiKeyOptional =>
      'اختیاری: بدون کلید با محدودیت سرعت کمتر کار می‌کند.';

  @override
  String getKeyAt(String url) {
    return 'دریافت کلید: $url';
  }

  @override
  String get test => 'آزمایش';

  @override
  String get testOk => 'اتصال برقرار است ✓';

  @override
  String get testFailed => 'ناموفق';

  @override
  String get deleteProviderQ => 'این سرویس و کلیدش حذف شود؟';

  @override
  String get statusOk => 'سالم';

  @override
  String get statusRateLimited => 'محدودیت سرعت (۴۲۹)';

  @override
  String get statusError => 'خطا';

  @override
  String get statusUnknown => 'هنوز استفاده نشده';

  @override
  String get coolingDown => 'موقتاً کنار گذاشته شده';

  @override
  String get permissionsHint =>
      'برای هر ابزار انتخاب کنید: همیشه مجاز، هر بار بپرس (پیش‌فرض) یا هرگز. ابزار «هرگز» اصلاً به مدل معرفی نمی‌شود.';

  @override
  String get policyAllow => 'همیشه';

  @override
  String get policyAsk => 'بپرس';

  @override
  String get policyDeny => 'هرگز';

  @override
  String get addHost => 'افزودن میزبان';

  @override
  String get editHost => 'ویرایش میزبان';

  @override
  String get sshEmpty => 'هنوز میزبانی ذخیره نشده';

  @override
  String get hostLabel => 'نام نمایشی';

  @override
  String get hostAddress => 'آدرس میزبان';

  @override
  String get username => 'نام کاربری';

  @override
  String get port => 'پورت';

  @override
  String get authPassword => 'رمز عبور';

  @override
  String get authKey => 'کلید خصوصی';

  @override
  String get password => 'رمز عبور';

  @override
  String get privateKey => 'کلید خصوصی (PEM)';

  @override
  String get keyPassphrase => 'عبارت عبور کلید (اختیاری)';

  @override
  String get secretSaved => 'ذخیره شده؛ برای تغییر مقدار جدید وارد کنید.';

  @override
  String get hostKey => 'کلید میزبان';

  @override
  String get writing => 'در حال نوشتن…';

  @override
  String get chatDeleted => 'گفتگو حذف شد';

  @override
  String get dataResetNotice => 'داده‌های محلی رمزگشایی نشد و بازنشانی شد.';

  @override
  String get undo => 'بازگردانی';

  @override
  String get riskHigh => 'حساس: می‌تواند روی گوشی یا سرور شما تغییر ایجاد کند';

  @override
  String get riskNormal => 'فقط خواندنی یا کم‌خطر';

  @override
  String get riskMcp =>
      'ابزار خارجی (MCP): این برنامه رفتار آن را تضمین نمی‌کند';

  @override
  String get httpsRequired =>
      'برای آدرس‌های غیرمحلی فقط https مجاز است (توکن با http رمزنشده ارسال می‌شود).';

  @override
  String mcpToolsChanged(int count) {
    return '$count ابزار تغییر کرده و متوقف است';
  }

  @override
  String get mcpChangedHint =>
      'تعریف این ابزارها از زمان تأیید شما تغییر کرده است. تا دوباره تأییدشان نکنید به مدل داده نمی‌شوند.';

  @override
  String get mcpTrustChanges => 'اعتماد به نسخهٔ جدید';

  @override
  String get attach => 'پیوست فایل یا عکس';

  @override
  String get removeAttachment => 'حذف پیوست';

  @override
  String attachRejected(String names) {
    return 'این فایل‌ها پشتیبانی نمی‌شوند یا خیلی بزرگ‌اند: $names';
  }

  @override
  String get attachLimit => 'حداکثر ۴ تصویر و ۸ فایل در هر پیام';

  @override
  String get attachFailed => 'انتخاب فایل ممکن نشد';

  @override
  String get noVision =>
      'این مدل نمی‌تواند تصویر ببیند. یک مدل یا سرویس دارای قابلیت دید (vision) انتخاب کنید، یا پیام را بدون عکس بفرستید.';

  @override
  String get imageGen => 'ساخت تصویر';

  @override
  String get imageGenOff => 'خاموش';

  @override
  String get imageGenProvider => 'سرویس‌دهنده';

  @override
  String get imageGenModel => 'نام مدل تصویر';

  @override
  String get imageGenModelHelp => 'مثلاً gpt-image-1 یا dall-e-3';

  @override
  String get imageGenHint =>
      'ابزار «ساخت تصویر» نشانی ‎/images/generations‎ همین سرویس را با همان کلید API صدا می‌زند. ساخت هر تصویر هزینه دارد، پس به‌طور پیش‌فرض هر بار از شما اجازه می‌گیرد.';

  @override
  String get saveToPhone => 'ذخیره در گوشی';

  @override
  String get saved => 'ذخیره شد';

  @override
  String get imageMissing => 'تصویر پیدا نشد';

  @override
  String get recentChats => 'گفتگوهای اخیر';

  @override
  String get appearance => 'ظاهر';

  @override
  String get webSearch => 'جستجوی وب';

  @override
  String get webSearchFree => 'موتورهای رایگان، بدون کلید';

  @override
  String webSearchUsing(String name) {
    return 'اول با کلید $name';
  }

  @override
  String get webSearchHint =>
      'جستجو و خواندن صفحه‌ها با Keenable انجام می‌شود: اول از راه پراکسی نئون ایجنت (بدون نیاز به کلید)، بعد با کلید خودتان اگر وارد کرده باشید، بعد Keenable رایگان. اگر هیچ‌کدام در دسترس نبود، Brave/Tavily (با کلید) و موتورهای رایگان دیگر امتحان می‌شوند. کلیدها در Android Keystore می‌مانند و فقط برای همان سرویس فرستاده می‌شوند.';

  @override
  String get searchApiKeys => 'کلیدهای API جستجو';

  @override
  String get searchKeyBrave => 'کلید Brave Search API';

  @override
  String get searchKeyTavily => 'کلید Tavily API';

  @override
  String get keyNotSet => 'تنظیم نشده';

  @override
  String get keySet => 'ذخیره شده';

  @override
  String get removeKey => 'حذف کلید';

  @override
  String get attachGallery => 'گالری و عکس‌ها';

  @override
  String get attachGalleryHint => 'چند عکس را با هم انتخاب کنید';

  @override
  String get attachCamera => 'دوربین';

  @override
  String get attachCameraHint => 'همین حالا یک عکس بگیرید';

  @override
  String get attachFiles => 'فایل و سند';

  @override
  String get attachFilesHint => 'PDF، Word، متن، CSV، کد یا هر فایل دیگر';

  @override
  String get artifactView => 'نمایش';

  @override
  String get viewSource => 'نمایش کد';

  @override
  String get openWith => 'باز کردن با…';

  @override
  String get share => 'اشتراک‌گذاری';

  @override
  String get reload => 'بارگذاری دوباره';

  @override
  String get artifactWebsite => 'وب‌سایت';

  @override
  String get artifactImage => 'تصویر';

  @override
  String get artifactDocument => 'سند';

  @override
  String get artifactCode => 'کد';

  @override
  String get artifactFile => 'فایل';

  @override
  String get artifactMissing => 'این فایل دیگر وجود ندارد';

  @override
  String get noAppToOpen => 'برنامه‌ای روی گوشی این فایل را باز نمی‌کند';

  @override
  String get previewUnavailable =>
      'پیش‌نمایش این نوع فایل در برنامه ممکن نیست؛ با برنامهٔ دیگری بازش کنید.';

  @override
  String get linkCopied => 'مرورگری پیدا نشد؛ پیوند کپی شد';

  @override
  String get copyCode => 'کپی کد';

  @override
  String get editMessage => 'ویرایش و ارسال دوباره';

  @override
  String get editingMessage => 'ویرایش آخرین پیام شما';

  @override
  String get renameChat => 'تغییر نام';

  @override
  String get chatName => 'نام گفتگو';

  @override
  String get chatOptions => 'گزینه‌های گفتگو';

  @override
  String get customInstructions => 'دستورالعمل‌های شخصی';

  @override
  String get customInstructionsEmpty => 'تنظیم نشده';

  @override
  String get customInstructionsHint =>
      'چیزهایی که ایجنت همیشه باید دربارهٔ شما بداند و اینکه پاسخ‌ها را چطور می‌خواهید. به همهٔ گفتگوها اضافه می‌شود.';

  @override
  String get webSearchKeenable => 'جستجوی داخلی Keenable';

  @override
  String get webSearchKeenableOwn => 'جستجوی Keenable با کلید شما';

  @override
  String get searchEngineKeenable => 'موتور جستجو: Keenable';

  @override
  String get searchKeyKeenable => 'کلید Keenable API';

  @override
  String get recommended => 'پیشنهادی';

  @override
  String get otherSearchKeys => 'سرویس‌های جستجوی دیگر (اختیاری)';

  @override
  String get advanced => 'پیشرفته';

  @override
  String get searchProxy => 'نشانی پراکسی جستجو';

  @override
  String get useSearchProxy => 'استفاده از پراکسی نئون';

  @override
  String get useSearchProxyHint =>
      'وقتی روشن است، متن جستجوها و نشانی صفحه‌هایی که می‌خوانید اول به سرور نئون ایجنت (saeedbzdev.cv) و از آن‌جا به Keenable فرستاده می‌شود. نشانی‌های دارای توکن یا کلید و آدرس‌های محلی همیشه مستقیم باز می‌شوند. خاموش کنید تا مستقیم به Keenable و موتورهای دیگر برود.';

  @override
  String get searchProxyDefault => 'پیش‌فرض: پراکسی نئون ایجنت';

  @override
  String get searchProxyHelp =>
      'خالی بگذارید تا پراکسی خود برنامه استفاده شود. باید مثل Keenable پاسخ دهد (?ep=search و ?ep=fetch).';

  @override
  String get connectors => 'کانکتورها';

  @override
  String connectorsSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count سرور فعال',
      zero: 'هیچ سروری فعال نیست',
    );
    return '$_temp0';
  }

  @override
  String get connectorsSearch => 'جست‌وجوی کانکتورها';

  @override
  String get connectorsEmpty => 'کانکتوری پیدا نشد';

  @override
  String get connectorsYourServers => 'سرورهای شما';

  @override
  String get connectorsAddCustom => 'افزودن سرور دلخواه';

  @override
  String get mcpServers => 'سرورهای MCP';

  @override
  String mcpServersSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count سرور فعال',
      zero: 'هیچ سروری فعال نیست',
    );
    return '$_temp0';
  }

  @override
  String get mcpHint =>
      'ابزارهای سرورهای MCP (پروتکل Model Context) به ایجنت اضافه می‌شوند. Streamable HTTP و SSE پشتیبانی می‌شود. هر ابزار MCP به‌طور پیش‌فرض اول از شما اجازه می‌گیرد؛ توکن‌ها در Android Keystore می‌مانند.';

  @override
  String get mcpEmpty => 'هنوز سروری اضافه نشده';

  @override
  String get mcpAdd => 'افزودن سرور';

  @override
  String get mcpEdit => 'ویرایش سرور';

  @override
  String get mcpUrl => 'نشانی سرور';

  @override
  String get mcpUrlHelp =>
      'نقطهٔ Streamable HTTP یا SSE، مثلاً https://example.com/mcp';

  @override
  String get mcpHeader => 'سرآیند احراز هویت';

  @override
  String get mcpHeaderHelp =>
      'Authorization توکن را به شکل «Bearer …» می‌فرستد؛ یا مثلاً X-API-Key';

  @override
  String get mcpToken => 'توکن یا کلید API (اختیاری)';

  @override
  String mcpConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'وصل است · $count ابزار',
      zero: 'وصل است · بدون ابزار',
    );
    return '$_temp0';
  }

  @override
  String get mcpConnecting => 'در حال اتصال…';

  @override
  String get mcpNotConnected => 'هنوز وصل نشده';

  @override
  String get mcpDisabled => 'خاموش';

  @override
  String get mcpDeleteQ => 'این سرور و توکنش حذف شود؟';

  @override
  String get mcpQuickAdd => 'افزودن سریع';

  @override
  String get suggestedModels => 'مدل‌های پیشنهادی';

  @override
  String get fetchModels => 'دریافت فهرست مدل‌ها';

  @override
  String fetchModelsFailed(String error) {
    return 'فهرست مدل‌ها دریافت نشد: $error';
  }

  @override
  String get noModelsFound => 'این سرویس هیچ مدلی برنگرداند';

  @override
  String get pickModel => 'انتخاب مدل';

  @override
  String get filterModels => 'جستجو در مدل‌ها';

  @override
  String get geminiImageHint =>
      'مدل‌های تصویری (مثل gemini-3.1-flash-image) مدل گفتگو نیستند؛ آن‌ها را در تنظیمات ← ساخت تصویر انتخاب کنید.';

  @override
  String get nonChatModelWarning =>
      'این شناسه شبیه یک مدل تصویر یا گفتار است، نه مدل گفتگو؛ گفتگو با آن خطا می‌دهد. مدل‌های تصویری را در «ساخت تصویر» بگذارید.';

  @override
  String get imageGenGeminiHint =>
      'برای Gemini: مدل gemini-2.5-flash-image یا gemini-3-pro-image-preview (مستندات Google این دو را برای ‎/images/generations‎ نام برده است).';

  @override
  String get copyError => 'کپی خطا';

  @override
  String get showMore => 'بیشتر';

  @override
  String get showLess => 'کمتر';

  @override
  String get mcpKeenableHint =>
      'جستجو و خواندن وب. جستجوی داخلی برنامه از قبل با Keenable کار می‌کند، پس فقط ابزارهای اضافه‌اش اضافه می‌شوند.';

  @override
  String get videoGen => 'ساخت ویدیو';

  @override
  String get mediaGen => 'ساخت تصویر و ویدیو';

  @override
  String get videoGenModel => 'نام مدل ویدیو';

  @override
  String get videoGenModelHelp =>
      'مدلی که سرویس برای ‎/videos‎ پشتیبانی می‌کند';

  @override
  String get videoGenSeconds => 'مدت پیش‌فرض (ثانیه)';

  @override
  String get videoGenSize => 'اندازهٔ پیش‌فرض';

  @override
  String get videoGenHint =>
      'ابزار «ساخت ویدیو» از API ناهمگام ‎/videos‎ به سبک OpenAI استفاده می‌کند: ساخت کار، پیگیری پیشرفت (تا ۱۰ دقیقه، قابل لغو) و دریافت فایل MP4 با همان کلید API. هر ویدیو هزینه دارد، پس هر بار از شما اجازه می‌گیرد.';

  @override
  String get artifactVideo => 'ویدیو';

  @override
  String get play => 'پخش';

  @override
  String get pause => 'توقف';

  @override
  String get mediaLoadFailed => 'نمایش این فایل ممکن نشد';

  @override
  String get videoLoading => 'در حال آماده‌سازی ویدیو…';

  @override
  String get groupModels => 'مدل‌ها';

  @override
  String get groupTools => 'ابزارها و دسترسی';

  @override
  String get groupPersonal => 'شخصی‌سازی';

  @override
  String get chatsToday => 'امروز';

  @override
  String get chatsEarlier => 'قبل‌تر';

  @override
  String get tapToSkip => 'برای رد شدن لمس کنید';

  @override
  String get searchChats => 'جستجو در گفتگوها';

  @override
  String get clearSearch => 'پاک کردن جستجو';

  @override
  String get noSearchResults => 'چیزی پیدا نشد';

  @override
  String get pinnedChats => 'سنجاق‌شده';

  @override
  String get pinChat => 'سنجاق کردن';

  @override
  String get unpinChat => 'برداشتن سنجاق';

  @override
  String get pinnedLabel => 'سنجاق‌شده';

  @override
  String get sharedTextTitle => 'متن اشتراکی';

  @override
  String get shareToNewChat => 'گفتگوی جدید';

  @override
  String get shareToCurrentChat => 'افزودن به همین گفتگو';

  @override
  String get sharedDraftReady =>
      'متن اشتراکی در کادر پیام است؛ پیش از ارسال آن را بررسی کنید.';

  @override
  String get bgWorking => 'نئون ایجنت در حال کار است';

  @override
  String get bgWorkingDetail => 'اگر به برنامهٔ دیگری بروید هم ادامه می‌دهد';

  @override
  String get bgDone => 'پاسخ آماده است';

  @override
  String get bgFailed => 'اجرا با خطا متوقف شد';

  @override
  String get bgNeedsYou => 'منتظر اجازهٔ شماست';

  @override
  String get bgChannelRuns => 'کارهای در حال اجرا';

  @override
  String get bgChannelReplies => 'پاسخ‌ها';

  @override
  String get voiceInput => 'ورودی صوتی';

  @override
  String get stopListening => 'توقف شنیدن';

  @override
  String get micDenied =>
      'اجازهٔ میکروفون داده نشد. می‌توانید آن را در تنظیمات اندروید ← برنامه‌ها ← Neon Agent ← مجوزها روشن کنید.';

  @override
  String get sttUnavailable => 'تشخیص گفتار روی این گوشی در دسترس نیست.';

  @override
  String get sttNoSpeech => 'صدایی شنیده نشد. دوباره امتحان کنید.';

  @override
  String get sttNetwork => 'تشخیص گفتار به اینترنت نیاز داشت و وصل نشد.';

  @override
  String get sttNoLanguage => 'تشخیص گفتار برای این زبان روی گوشی نصب نیست.';

  @override
  String get sttFailed => 'تشخیص گفتار متوقف شد.';

  @override
  String get readAloud => 'خواندن با صدا';

  @override
  String get stopReading => 'توقف خواندن';

  @override
  String get ttsUnavailable =>
      'موتور تبدیل متن به گفتار روی این گوشی در دسترس نیست.';

  @override
  String get ttsNoVoice =>
      'صدایی برای این زبان نصب نیست. در تنظیمات اندروید ← تبدیل متن به گفتار یکی اضافه کنید.';

  @override
  String get tempChat => 'گفتگوی موقت';

  @override
  String get tempChatBanner =>
      'گفتگوی موقت: ذخیره نمی‌شود، در فهرست و جستجو نمی‌آید و حافظه را نه می‌خواند نه تغییر می‌دهد.';

  @override
  String get tempLeaveTitle => 'این گفتگوی موقت پاک شود؟';

  @override
  String get tempLeaveBody =>
      'گفتگوهای موقت ذخیره نمی‌شوند. با خروج، همهٔ پیام‌هایش برای همیشه پاک می‌شود.';

  @override
  String get discard => 'پاک کردن';

  @override
  String get memory => 'حافظه';

  @override
  String memorySubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مورد',
      zero: 'خالی',
    );
    return '$_temp0';
  }

  @override
  String get memoryIntro =>
      'نکته‌هایی که ایجنت در گفتگوهای عادی به خاطر دارد. گفتگوهای موقت و گفتگوهایی که حافظه‌شان خاموش است نه آن را می‌خوانند و نه چیزی به آن اضافه می‌کنند.';

  @override
  String get memoryEmpty => 'هنوز چیزی در حافظه نیست.';

  @override
  String get memoryAdd => 'افزودن به حافظه';

  @override
  String get memoryEdit => 'ویرایش حافظه';

  @override
  String get memoryHint => 'مثلاً: پاسخ‌های کوتاه را ترجیح می‌دهم.';

  @override
  String get memoryDeleted => 'از حافظه حذف شد';

  @override
  String get memoryDeleteAll => 'پاک کردن کل حافظه';

  @override
  String memoryDeleteAllBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'همهٔ $count مورد حافظه برای همیشه پاک می‌شود.',
    );
    return '$_temp0';
  }

  @override
  String get memoryNotAdded => 'اضافه نشد: خالی، تکراری یا حافظه پر است.';

  @override
  String get useMemory => 'استفاده از حافظه در این گفتگو';

  @override
  String get memoryOffInChat => 'حافظه در این گفتگو خاموش است';

  @override
  String get backup => 'پشتیبان‌گیری';

  @override
  String get backupSubtitle => 'خروجی رمزگذاری‌شده از گفتگوها، حافظه و تنظیمات';

  @override
  String get backupIntro =>
      'گفتگوهای ذخیره‌شده (با سنجاق‌ها)، حافظه و تنظیمات در یک فایل .neonbak ذخیره می‌شوند که با رمزی که خودتان انتخاب می‌کنید رمزگذاری شده است. گفتگوهای موقت هرگز در آن نیستند و فایل‌های پیوست روی همین گوشی می‌مانند.';

  @override
  String get backupExport => 'ساخت نسخهٔ پشتیبان';

  @override
  String get backupImport => 'بازیابی از نسخهٔ پشتیبان';

  @override
  String get backupIncludeSecrets => 'همراه با کلیدهای API و گذرواژه‌ها';

  @override
  String get backupIncludeSecretsSub =>
      'خاموش: کلیدهای API، توکن‌های MCP و اطلاعات ورود SSH روی همین گوشی می‌مانند.';

  @override
  String get backupSecretsWarning =>
      'فایل شامل کلیدهای API، توکن‌های MCP و گذرواژه‌ها و کلیدهای SSH شما خواهد بود. هر کس رمز فایل را بداند می‌تواند از آن‌ها استفاده کند. فایل و رمزش را امن نگه دارید.';

  @override
  String get backupIncludeSecretsConfirm => 'اضافه شوند';

  @override
  String get backupPassword => 'رمز';

  @override
  String get backupPasswordRepeat => 'تکرار رمز';

  @override
  String backupPasswordShort(int min) {
    return 'دست‌کم $min نویسه';
  }

  @override
  String get backupPasswordMismatch => 'دو رمز یکی نیستند';

  @override
  String get backupPasswordNote => 'رمز فراموش‌شده را نمی‌توان بازیابی کرد.';

  @override
  String get backupEncrypting => 'در حال رمزگذاری…';

  @override
  String get backupDecrypting => 'در حال رمزگشایی…';

  @override
  String get backupSaved => 'نسخهٔ پشتیبان ذخیره شد';

  @override
  String get backupExportFailed => 'ذخیرهٔ نسخهٔ پشتیبان ممکن نشد';

  @override
  String get backupErrNotBackup => 'این فایل نسخهٔ پشتیبان Neon Agent نیست.';

  @override
  String get backupErrNewer =>
      'این نسخهٔ پشتیبان با نسخهٔ جدیدتری از Neon Agent ساخته شده است. برنامه را به‌روز کنید و دوباره امتحان کنید.';

  @override
  String get backupErrWrongPassword => 'رمز اشتباه است.';

  @override
  String get backupErrTampered =>
      'فایل پشتیبان آسیب دیده یا تغییر کرده است و قابل اعتماد نیست.';

  @override
  String get backupErrRead => 'خواندن فایل ممکن نشد.';

  @override
  String backupFound(int chats, int memory) {
    return 'گفتگوها: $chats · موارد حافظه: $memory';
  }

  @override
  String get backupHasSecrets =>
      'این فایل کلیدهای API و گذرواژه‌ها را هم دارد.';

  @override
  String get backupMerge => 'ادغام';

  @override
  String get backupMergeSub =>
      'موارد تازه اضافه می‌شوند و موارد موجود دست نمی‌خورند.';

  @override
  String get backupReplace => 'جایگزینی';

  @override
  String get backupReplaceSub =>
      'گفتگوها، حافظه و تنظیمات فعلی پاک می‌شوند و نسخهٔ پشتیبان جایشان را می‌گیرد.';

  @override
  String get backupReplaceConfirm =>
      'همهٔ گفتگوها، حافظه و تنظیمات این گوشی با نسخهٔ پشتیبان جایگزین شوند؟ این کار برگشت‌پذیر نیست.';

  @override
  String get backupImportSecretsAsk =>
      'کلیدهای API و گذرواژه‌های این فایل هم وارد شوند؟ جای کلیدهای هم‌نام ذخیره‌شده در این گوشی را می‌گیرند.';

  @override
  String get backupImportSecretsYes => 'وارد کردن کلیدها';

  @override
  String get backupImportSecretsNo => 'بدون کلیدها';

  @override
  String backupImported(int chats, int memory) {
    return 'وارد شد: $chats گفتگو، $memory مورد حافظه';
  }

  @override
  String get securityTitle => 'امنیت';

  @override
  String get securitySubtitle => 'قفل برنامه و پنهان‌سازی صفحه';

  @override
  String get appLock => 'قفل برنامه';

  @override
  String get appLockSub =>
      'برای باز کردن نئون ایجنت، اثر انگشت، چهره یا قفل صفحهٔ گوشی خواسته می‌شود.';

  @override
  String get appLockTimeout => 'قفل پس از';

  @override
  String get lockImmediately => 'بلافاصله';

  @override
  String get lock30s => '۳۰ ثانیه';

  @override
  String get lock1m => '۱ دقیقه';

  @override
  String get lock5m => '۵ دقیقه';

  @override
  String get secureScreen => 'پنهان در برنامه‌های اخیر';

  @override
  String get secureScreenSub =>
      'محتوای برنامه در فهرست برنامه‌های اخیر نمایش داده نمی‌شود و گرفتن اسکرین‌شات ممکن نیست.';

  @override
  String get lockPromptTitle => 'باز کردن قفل نئون ایجنت';

  @override
  String get lockPromptEnable =>
      'برای روشن کردن قفل برنامه، هویت خود را تأیید کنید';

  @override
  String get lockPromptDisable =>
      'برای خاموش کردن قفل برنامه، هویت خود را تأیید کنید';

  @override
  String get lockedTitle => 'نئون ایجنت قفل است';

  @override
  String get unlock => 'باز کردن قفل';

  @override
  String get lockNotEnrolled =>
      'روی این گوشی اثر انگشت، چهره یا قفل صفحه تنظیم نشده است. برای استفاده از قفل برنامه، یکی را در تنظیمات گوشی فعال کنید.';

  @override
  String get lockUnsupported =>
      'قفل برنامه به اندروید ۹ یا جدیدتر با اثر انگشت، چهره یا قفل صفحه نیاز دارد.';

  @override
  String get lockUnavailable =>
      'حسگر اثر انگشت یا چهره الان در دسترس نیست. کمی بعد دوباره امتحان کنید.';

  @override
  String get lockLockout =>
      'تلاش‌ها بیش از حد بود. بعداً دوباره امتحان کنید یا از رمز، الگو یا پین گوشی استفاده کنید.';

  @override
  String get lockFailed => 'تأیید هویت انجام نشد. دوباره امتحان کنید.';

  @override
  String get lockStaysOff => 'قفل برنامه خاموش ماند.';

  @override
  String get lockStaysOn => 'قفل برنامه روشن ماند.';

  @override
  String get lockEnabled => 'قفل برنامه روشن شد';

  @override
  String get secureScreenFailed => 'این تنظیم اعمال نشد';

  @override
  String get exportChat => 'خروجی گرفتن از گفتگو';

  @override
  String get exportMessage => 'خروجی گرفتن از پیام';

  @override
  String get exportSaveMarkdown => 'ذخیره به‌صورت Markdown';

  @override
  String get exportSavePdf => 'ذخیره به‌صورت PDF';

  @override
  String get exportShareMarkdown => 'اشتراک‌گذاری Markdown';

  @override
  String get exportSharePdf => 'اشتراک‌گذاری PDF';

  @override
  String get exportBuilding => 'در حال ساخت فایل…';

  @override
  String get exportSaved => 'فایل ذخیره شد';

  @override
  String get exportFailed => 'ساخت یا ذخیرهٔ فایل ممکن نشد';

  @override
  String get exportNoShare => 'برنامه‌ای برای اشتراک‌گذاری پیدا نشد';

  @override
  String get exportTempNote =>
      'این گفتگو موقت است؛ فایل فقط جایی ساخته می‌شود که خودتان انتخاب کنید.';

  @override
  String get exportYou => 'شما';

  @override
  String get exportAssistant => 'دستیار';

  @override
  String get exportExportedOn => 'تاریخ خروجی';

  @override
  String get exportTools => 'ابزارها';

  @override
  String get exportAttachments => 'پیوست‌ها';

  @override
  String get exportFiles => 'فایل‌های ساخته‌شده';

  @override
  String get exportError => 'خطا';

  @override
  String exportPage(int page, int total) {
    return 'صفحهٔ $page از $total';
  }

  @override
  String get exportMathNote => 'فرمول‌ها به‌صورت متن LaTeX نمایش داده شده‌اند.';

  @override
  String usageIn(String n) {
    return '$n ورودی';
  }

  @override
  String usageOut(String n) {
    return '$n خروجی';
  }

  @override
  String usageCost(String cost) {
    return '$cost دلار';
  }

  @override
  String get usageK => ' هزار';

  @override
  String get usageM => ' میلیون';

  @override
  String get usageTitle => 'مصرف توکن';

  @override
  String get usageInput => 'توکن ورودی';

  @override
  String get usageOutput => 'توکن خروجی';

  @override
  String get usageCached => 'کش‌شده (بخشی از ورودی)';

  @override
  String get usageReasoning => 'استدلال (بخشی از خروجی)';

  @override
  String get usageTotal => 'مجموع توکن‌ها';

  @override
  String get usageCostLabel => 'هزینه';

  @override
  String usageReplies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count پاسخ',
      zero: 'هیچ پاسخی',
    );
    return '$_temp0 با آمار مصرف';
  }

  @override
  String get usageByModel => 'به تفکیک مدل';

  @override
  String get usageNone =>
      'هنوز مصرفی در این گفتگو ثبت نشده است. برخی سرویس‌ها مصرف توکن را گزارش نمی‌کنند.';

  @override
  String usageNoPrice(String models) {
    return 'قیمتی برای این مدل‌ها تعیین نشده، پس فقط توکن‌ها نمایش داده می‌شوند: $models';
  }

  @override
  String get usageUnknownCost => 'نامشخص';

  @override
  String get usageSettings => 'مصرف و هزینه';

  @override
  String get usageSettingsSub => 'توکن‌ها و هزینهٔ پاسخ‌ها، قیمت مدل‌ها';

  @override
  String get showUsage => 'نمایش مصرف زیر پاسخ‌ها';

  @override
  String get showUsageSub =>
      'یک خط کوچک با تعداد توکن‌ها، و هزینه وقتی برای مدل قیمت تعیین کرده باشید.';

  @override
  String get pricesTitle => 'قیمت مدل‌ها (دلار برای هر ۱ میلیون توکن)';

  @override
  String get pricesEmpty =>
      'هنوز قیمتی ثبت نشده. بدون قیمت فقط تعداد توکن‌ها نمایش داده می‌شود و هزینه حدس زده نمی‌شود.';

  @override
  String get pricesNote =>
      'مدل با شناسهٔ دقیق آن پیدا می‌شود. توکن‌های کش‌شده با قیمت ورودی حساب می‌شوند.';

  @override
  String get addPrice => 'افزودن قیمت';

  @override
  String get editPrice => 'ویرایش قیمت';

  @override
  String get addPricePreset => 'افزودن از نمونه‌ها';

  @override
  String get pricePresetsNote =>
      'قیمت‌های DeepSeek نرخ ساعات اوج هستند (بررسی‌شده در دسامبر ۲۰۲۶؛ ساعات غیراوج نصف است). مدل‌های :free رایگان‌اند. قیمت فعلی را در صفحهٔ سرویس خود بررسی کنید.';

  @override
  String get pricePresetsAllAdded => 'همهٔ نمونه‌ها از قبل اضافه شده‌اند';

  @override
  String get priceModel => 'شناسهٔ مدل';

  @override
  String get priceInput => 'ورودی (دلار / ۱ میلیون)';

  @override
  String get priceOutput => 'خروجی (دلار / ۱ میلیون)';

  @override
  String get priceInvalid => 'یک عدد صفر یا بزرگ‌تر وارد کنید';

  @override
  String get priceModelRequired => 'شناسهٔ مدل را وارد کنید';

  @override
  String pricePerM(String inp, String out) {
    return 'ورودی $inp · خروجی $out';
  }

  @override
  String get toolActivity => 'فعالیت ابزارها';

  @override
  String get toolActivitySub =>
      'گزارش هر بار اجرای ابزار، بدون محتوای فایل یا خروجی';

  @override
  String get toolActivityEmpty => 'هنوز ابزاری اجرا نشده است.';

  @override
  String get toolActivityNone => 'موردی با این فیلتر نیست.';

  @override
  String toolActivityNote(int count) {
    return 'فقط روی همین دستگاه و رمزگذاری‌شده نگه داشته می‌شود؛ حداکثر $count مورد آخر. در پشتیبان‌گیری نیست. از گفتگوهای موقت فقط نام ابزار و نتیجه ثبت می‌شود.';
  }

  @override
  String get auditAllTools => 'همهٔ ابزارها';

  @override
  String get auditAllStatus => 'همهٔ وضعیت‌ها';

  @override
  String get auditStatusOk => 'موفق';

  @override
  String get auditStatusError => 'خطا';

  @override
  String get auditStatusNotRun => 'اجرا نشد';

  @override
  String get auditDecisionAllow => 'اجازه داده شد';

  @override
  String get auditDecisionDeny => 'رد شد';

  @override
  String get auditDecisionAuto => 'خودکار';

  @override
  String get auditTime => 'زمان';

  @override
  String get auditTool => 'ابزار';

  @override
  String get auditDecision => 'اجازه';

  @override
  String get auditStatus => 'نتیجه';

  @override
  String get auditDuration => 'مدت';

  @override
  String get auditChat => 'گفتگو';

  @override
  String get auditArgs => 'خلاصهٔ ورودی';

  @override
  String get auditTemporary => 'گفتگوی موقت';

  @override
  String auditMs(String ms) {
    return '$ms میلی‌ثانیه';
  }

  @override
  String get auditClear => 'پاک کردن همه';

  @override
  String get auditClearQ => 'کل گزارش فعالیت ابزارها پاک شود؟';

  @override
  String get auditCleared => 'گزارش پاک شد';

  @override
  String get auditExport => 'خروجی Markdown';

  @override
  String get auditFilter => 'فیلتر';

  @override
  String get diffTitle => 'تغییرات فایل';

  @override
  String get diffNewFile => 'فایل جدید';

  @override
  String get diffAppend => 'افزودن به انتها';

  @override
  String diffCounts(int added, int removed) {
    return '+$added −$removed';
  }

  @override
  String diffSizes(String old, String now) {
    return 'حجم: $old ← $now';
  }

  @override
  String get diffBinary =>
      'فایل باینری یا بزرگ است؛ فقط حجم نمایش داده می‌شود.';

  @override
  String diffTruncated(int count) {
    return '$count خط دیگر نمایش داده نشده';
  }

  @override
  String get diffUnchanged => 'محتوا تغییری نمی‌کند.';

  @override
  String get diffShow => 'نمایش تغییرات';

  @override
  String get diffHide => 'پنهان کردن تغییرات';

  @override
  String get planTitle => 'برنامه';

  @override
  String planProgress(int done, int total) {
    return '$done/$total';
  }

  @override
  String planProgressA11y(int done, int total) {
    return 'برنامه: $done از $total مرحله تمام شده';
  }

  @override
  String planStepStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'pending': 'در انتظار',
      'in_progress': 'در حال انجام',
      'done': 'انجام شد',
      'failed': 'ناموفق',
      'skipped': 'رد شد',
      'stopped': 'متوقف شد',
      'other': '$status',
    });
    return '$_temp0';
  }

  @override
  String get planShowSteps => 'نمایش مراحل';

  @override
  String get planHideSteps => 'پنهان کردن مراحل';

  @override
  String get exportPlan => 'برنامه';

  @override
  String get personas => 'پرسوناها';

  @override
  String personasSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count پرسونا',
    );
    return '$_temp0';
  }

  @override
  String get personasIntro =>
      'هر پرسونا مدل، دستور سیستمی، ابزارها و حافظهٔ خودش را دارد. پرسونای «پیش‌فرض» تنظیمات قبلی شما را نگه می‌دارد و حذف نمی‌شود.';

  @override
  String get personaDefaultName => 'پیش‌فرض';

  @override
  String get personaAdd => 'پرسونای جدید';

  @override
  String get personaEdit => 'ویرایش پرسونا';

  @override
  String get personaName => 'نام';

  @override
  String get personaNameRequired => 'یک نام بنویسید';

  @override
  String get personaEmoji => 'ایموجی';

  @override
  String get personaProvider => 'سرویس‌دهندهٔ پیش‌فرض';

  @override
  String get personaProviderAuto => 'ترتیب معمول سرویس‌ها';

  @override
  String get personaProviderHint =>
      'اگر این سرویس در دسترس نباشد، بقیهٔ سرویس‌ها به ترتیب امتحان می‌شوند.';

  @override
  String get personaModel => 'مدل';

  @override
  String get personaModelHint => 'خالی = مدل خود سرویس';

  @override
  String get personaPrompt => 'دستور سیستمی';

  @override
  String get personaPromptHint => 'خالی = دستور پیش‌فرض برنامه';

  @override
  String get personaTemperature => 'دما (Temperature)';

  @override
  String get personaTemperatureDefault => 'پیش‌فرض سرویس';

  @override
  String get personaTools => 'ابزارهای مجاز';

  @override
  String get personaToolsHint =>
      'فقط این ابزارها به مدل پیشنهاد می‌شوند. ابزارهای پرخطر همچنان هر بار اجازه می‌خواهند.';

  @override
  String get personaAllTools => 'همهٔ ابزارها';

  @override
  String personaToolsCount(int count, int total) {
    return '$count از $total ابزار';
  }

  @override
  String get personaDelete => 'حذف پرسونا';

  @override
  String personaDeleteQ(String name) {
    return '«$name» حذف شود؟ حافظهٔ آن هم پاک می‌شود و گفتگوهایش به پرسونای پیش‌فرض منتقل می‌شوند.';
  }

  @override
  String get personaPick => 'پرسونا';

  @override
  String get personaSwitchTitle => 'پرسونا عوض شود؟';

  @override
  String personaSwitchBody(String name) {
    return 'از پیام بعدی، این گفتگو با «$name» ادامه پیدا می‌کند. پیام‌های قبلی دست نمی‌خورند.';
  }

  @override
  String get personaSwitch => 'عوض کن';

  @override
  String get personaManage => 'مدیریت پرسوناها';

  @override
  String get memoryPersonaHint => 'هر پرسونا حافظهٔ جداگانه‌ای دارد.';

  @override
  String get kbTitle => 'دانش‌نامه';

  @override
  String kbSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فایل سنجاق‌شده',
    );
    return '$_temp0';
  }

  @override
  String get kbIntro =>
      'فایل‌هایی که این‌جا سنجاق می‌کنید (متن، مارک‌داون، کد، CSV، JSON و متن PDF) فقط برای همین پرسونا جست‌وجو می‌شوند و تکه‌های مرتبطشان به‌عنوان «مرجع غیرقابل‌اعتماد» به مدل داده می‌شود. یک نسخه در پوشهٔ خصوصی برنامه نگه داشته می‌شود، بیرون از فضای کاری.';

  @override
  String kbUsage(String used, String total, int files, int maxFiles) {
    return '$used از $total · $files از $maxFiles فایل';
  }

  @override
  String get kbAdd => 'افزودن فایل';

  @override
  String get kbFromPhone => 'از حافظهٔ گوشی';

  @override
  String get kbFromWorkspace => 'از فضای کاری';

  @override
  String get kbWorkspaceEmpty => 'فایل متنی، کد یا PDF در فضای کاری نیست.';

  @override
  String get kbEmpty => 'هنوز فایلی سنجاق نشده است.';

  @override
  String get kbAlways => 'همیشه همراه پیام';

  @override
  String get kbAlwaysHint =>
      '«همیشه همراه پیام» کل فایل را به هر گفتگو اضافه می‌کند (فقط فایل‌های تا ۸٬۰۰۰ نویسه). بقیه فقط وقتی به پرسش مربوط باشند استفاده می‌شوند.';

  @override
  String get kbAlwaysTooBig => 'برای «همیشه همراه» بزرگ است';

  @override
  String get kbRemove => 'حذف از دانش‌نامه';

  @override
  String kbRemoveQ(String name) {
    return '«$name» از دانش‌نامه حذف شود؟';
  }

  @override
  String get kbMissing =>
      'متن این فایل در نسخهٔ پشتیبان نبود؛ دوباره اضافه‌اش کنید.';

  @override
  String kbAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count فایل اضافه شد',
    );
    return '$_temp0';
  }

  @override
  String kbAddFailed(String name, String reason) {
    return '$name: $reason';
  }

  @override
  String kbReason(String reason) {
    String _temp0 = intl.Intl.selectLogic(reason, {
      'unsupported': 'این نوع فایل پشتیبانی نمی‌شود',
      'pdfNoText': 'متن این PDF خوانده نشد؛ رد شد',
      'notText': 'فایل متنی نیست یا خوانده نشد',
      'empty': 'فایل خالی است',
      'tooLarge': 'بیش از ۱ مگابایت متن',
      'quotaFull': 'سقف ۵ مگابایت این پرسونا پر است',
      'tooMany': 'سقف ۵۰ فایل پر است',
      'duplicate': 'این فایل قبلاً اضافه شده',
      'other': '$reason',
    });
    return '$_temp0';
  }

  @override
  String get kbSaveFirst => 'برای سنجاق کردن فایل، اول پرسونا را ذخیره کنید.';

  @override
  String kbInUse(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'دانش‌نامه فعال: $count فایل',
    );
    return '$_temp0';
  }

  @override
  String get kbReferenced => 'فایل‌های مرجع';

  @override
  String get backupKbNote =>
      'فایل‌های دانش‌نامه تا ۸ مگابایت همراه متنشان ذخیره می‌شوند؛ بیشتر از آن فقط نامشان می‌آید و پس از بازیابی باید دوباره اضافه شوند.';

  @override
  String get scheduledTasks => 'کارهای زمان‌بندی‌شده';

  @override
  String scheduledTasksSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count کار',
      zero: 'هنوز کاری نیست',
    );
    return '$_temp0';
  }

  @override
  String get tasksIntro =>
      'یک دستور را در زمان مشخص، بدون حضور شما، با پرسونای دلخواه اجرا کنید. هر کار گفتگوی خودش را دارد و نتیجهٔ هر اجرا به آن اضافه می‌شود. در این اجراها هیچ ابزاری خودکار تأیید نمی‌شود: ابزاری که اجازهٔ شما را لازم دارد اجرا نمی‌شود و اعلانی می‌گیرید تا در گفتگو ادامه دهید. زمان اجرا را اندروید تنظیم می‌کند و ممکن است چند دقیقه دیرتر باشد.';

  @override
  String get tasksEmpty => 'هنوز کار زمان‌بندی‌شده‌ای نیست.';

  @override
  String get taskAdd => 'کار جدید';

  @override
  String get taskEdit => 'ویرایش کار';

  @override
  String get taskName => 'نام';

  @override
  String get taskNameRequired => 'یک نام بنویسید';

  @override
  String get taskPrompt => 'دستور';

  @override
  String get taskPromptHint => 'مثلاً: خلاصهٔ خبرهای فناوری امروز را بنویس';

  @override
  String get taskPromptRequired => 'بنویسید ایجنت چه کند';

  @override
  String get taskSchedule => 'زمان‌بندی';

  @override
  String taskKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'once': 'یک بار',
      'interval': 'تکرار',
      'daily': 'روزانه',
      'weekly': 'هفتگی',
      'other': '$kind',
    });
    return '$_temp0';
  }

  @override
  String get taskDate => 'تاریخ';

  @override
  String get taskTime => 'ساعت';

  @override
  String get taskEvery => 'هر';

  @override
  String get taskDay => 'روز';

  @override
  String taskMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقیقه',
    );
    return '$_temp0';
  }

  @override
  String taskHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ساعت',
    );
    return '$_temp0';
  }

  @override
  String taskWeekday(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      'd1': 'دوشنبه',
      'd2': 'سه‌شنبه',
      'd3': 'چهارشنبه',
      'd4': 'پنج‌شنبه',
      'd5': 'جمعه',
      'd6': 'شنبه',
      'd7': 'یکشنبه',
      'other': '$day',
    });
    return '$_temp0';
  }

  @override
  String taskSummaryOnce(String when) {
    return 'یک بار، $when';
  }

  @override
  String taskSummaryInterval(String every) {
    return 'هر $every';
  }

  @override
  String taskSummaryDaily(String time) {
    return 'هر روز ساعت $time';
  }

  @override
  String taskSummaryWeekly(String day, String time) {
    return 'هر $day ساعت $time';
  }

  @override
  String get taskNetwork => 'فقط با اتصال اینترنت';

  @override
  String get taskNetworkHint => 'تا وصل شدن اینترنت صبر می‌کند.';

  @override
  String get taskUnattendedNote =>
      'بدون حضور شما اجرا می‌شود: فقط ابزارهایی که بدون پرسش اجازه دارند اجرا می‌شوند و بقیه رد می‌شوند.';

  @override
  String get taskPastTime => 'زمانی در آینده انتخاب کنید';

  @override
  String get taskScheduleFailed =>
      'زمان‌بندی این کار ممکن نشد؛ خاموش ذخیره شد.';

  @override
  String get taskRunNow => 'الان اجرا کن';

  @override
  String get taskRunStarted => 'اجرا شروع شد؛ نتیجه در گفتگوی این کار است.';

  @override
  String get taskRunning => 'در حال اجرا…';

  @override
  String get taskOpenChat => 'گفتگوی نتیجه';

  @override
  String get taskDelete => 'حذف کار';

  @override
  String taskDeleteQ(String name) {
    return '«$name» حذف شود؟ گفتگوی نتیجه‌هایش می‌ماند.';
  }

  @override
  String get taskNeverRun => 'هنوز اجرا نشده';

  @override
  String taskLastRun(String when, String status) {
    return 'آخرین اجرا: $when · $status';
  }

  @override
  String taskStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'ok': 'انجام شد',
      'failed': 'ناموفق',
      'needsApproval': 'منتظر تأیید شما',
      'interrupted': 'متوقف شد',
      'other': '$status',
    });
    return '$_temp0';
  }

  @override
  String get taskNeedsApprovalNotice =>
      'اجازهٔ شما لازم است؛ برای ادامه گفتگو را باز کنید';

  @override
  String get taskEnabled => 'روشن';

  @override
  String get backupTasksNote =>
      'کارهای زمان‌بندی‌شده هم ذخیره می‌شوند و پس از بازیابی خاموش هستند تا خودتان روشنشان کنید.';

  @override
  String get contextTooLong =>
      'این گفتگو برای این مدل (یا سطح رایگان آن) بیش از حد طولانی شده است. یک گفتگوی جدید شروع کنید یا مدلی با پنجرهٔ متن بزرگ‌تر انتخاب کنید.';

  @override
  String get switchModel => 'تغییر مدل';

  @override
  String get riskBrowserSubmit =>
      'این کلیک ممکن است فرمی را ارسال کند، پرداختی انجام دهد یا چیزی بفرستد. فقط اگر مطمئن هستید اجازه دهید.';

  @override
  String get skillsTitle => 'مهارت‌ها';

  @override
  String get skillsSubtitle => 'بسته‌های دستورالعمل SKILL.md برای ایجنت';

  @override
  String get skillsIntro =>
      'مهارت یک فایل SKILL.md است (نام، توضیح کوتاه و متن دستورالعمل). از فایل، فایل zip یا نشانی https وارد کنید و برای هر پرسونا روشنش کنید. فقط نام و توضیح مهارت‌های روشن به مدل گفته می‌شود و مدل در صورت نیاز متن کامل را می‌خواند.';

  @override
  String get skillsForPersona => 'مهارت‌های روشن برای پرسونا';

  @override
  String get skillsEmpty => 'هنوز مهارتی وارد نشده است.';

  @override
  String get skillImport => 'وارد کردن';

  @override
  String get skillFromFile => 'از فایل';

  @override
  String get skillFromFileHint => 'SKILL.md یا فایل zip شامل آن';

  @override
  String get skillFromUrl => 'از نشانی اینترنتی (https)';

  @override
  String skillImported(String name) {
    return 'مهارت «$name» وارد و روشن شد';
  }

  @override
  String get skillImportFailed => 'وارد کردن مهارت ممکن نشد';

  @override
  String skillImportError(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'notSkill': 'این فایل SKILL.md معتبری نیست (سربرگ YAML با name و description لازم است)',
      'badName': 'مهارت نام معتبری ندارد',
      'noDescription': 'مهارت توضیح (description) ندارد',
      'tooLarge': 'فایل بیش از حد بزرگ است (SKILL.md تا ۲۵۶ کیلوبایت، zip تا ۲ مگابایت)',
      'badZip': 'فایل zip خوانده نشد یا امن نیست',
      'noSkillInZip': 'در فایل zip هیچ SKILL.md پیدا نشد',
      'badUrl': 'فقط نشانی https یک سایت عمومی پذیرفته می‌شود',
      'network': 'دریافت فایل ممکن نشد',
      'limit': 'سقف ۵۰ مهارت پر است',
      'other': 'خطای ناشناخته',
    });
    return '$_temp0';
  }

  @override
  String get skillUntrustedNote =>
      'متن مهارت از منبع بیرونی است و قابل اعتماد فرض نمی‌شود: نمی‌تواند مجوز ابزاری بدهد یا تنظیمات را تغییر دهد.';

  @override
  String get skillEnabled => 'روشن برای این پرسونا';

  @override
  String get skillDelete => 'حذف مهارت';

  @override
  String skillDeleteQ(String name) {
    return 'مهارت «$name» از همهٔ پرسوناها حذف شود؟';
  }

  @override
  String get skillsSecurityNote =>
      'مهارت‌ها روی همین گوشی ذخیره می‌شوند و در پشتیبان‌گیری هم می‌آیند. مدل متن مهارت را فقط با ابزار فقط‌خواندنی skill_load می‌بیند و آن را دادهٔ غیرقابل اعتماد می‌داند؛ هیچ مهارتی نمی‌تواند مجوز ابزار بدهد یا تأیید شما را دور بزند.';

  @override
  String get browserTitle => 'مرورگر ایجنت';

  @override
  String get browserBack => 'عقب';

  @override
  String get browserForward => 'جلو';

  @override
  String get browserReload => 'بارگذاری دوباره';

  @override
  String get browserAgentControl =>
      'ایجنت این مرورگر را کنترل می‌کند و شما تماشا می‌کنید. برای ورود به حساب یا حل کپچا، کنترل را در دست بگیرید.';

  @override
  String get browserUserControl =>
      'کنترل دست شماست؛ ایجنت منتظر می‌ماند. رمز و شمارهٔ کارت را فقط خودتان وارد کنید؛ این مقادیر هرگز برای مدل فرستاده نمی‌شوند.';

  @override
  String get browserEmpty =>
      'نشانی یا عبارتی برای جستجو در نوار بالا بنویسید، یا از ایجنت بخواهید صفحه‌ای را باز کند.';

  @override
  String get browserTakeOver => 'در دست گرفتن کنترل';

  @override
  String get browserHandBack => 'بازگرداندن کنترل به ایجنت';

  @override
  String get browserYouHaveControl => 'کنترل دست شماست';

  @override
  String get browserAgentControlShort => 'ایجنت در حال مرور است';

  @override
  String get browserWatch => 'تماشا';

  @override
  String get browserClose => 'بستن صفحه';

  @override
  String get browserSettingsTitle => 'مرورگر ایجنت';

  @override
  String get browserSettingsNote =>
      'صفحه‌هایی که ایجنت باز می‌کند در مرورگر داخلی برنامه (WebView) اجرا می‌شوند. کوکی‌ها و دادهٔ سایت‌ها در حافظهٔ خصوصی همین برنامه روی گوشی می‌مانند و برنامه‌های دیگر به آن دسترسی ندارند؛ نئون ایجنت رمزگذاری جداگانه‌ای روی آن اضافه نمی‌کند.';

  @override
  String get browserClearData => 'پاک کردن دادهٔ مرورگر';

  @override
  String get browserClearDataQ =>
      'همهٔ کوکی‌ها، حافظهٔ پنهان و دادهٔ سایت‌های مرورگر ایجنت پاک شود؟ از حساب‌هایی که در آن وارد شده‌اید خارج می‌شوید.';

  @override
  String get browserDataCleared => 'دادهٔ مرورگر پاک شد';

  @override
  String get browserClearFailed => 'پاک کردن دادهٔ مرورگر ممکن نشد';

  @override
  String get ok => 'باشه';

  @override
  String get retry => 'تلاش دوباره';

  @override
  String get useOwnApi => 'استفاده از API خودم';

  @override
  String get freeTooLong =>
      'این پیام برای «نئون رایگان» بیش از حد طولانی است (حداکثر حدود ۱۶٬۰۰۰ نویسه همراه با گفتگو). پیام را کوتاه‌تر کنید، گفتگوی تازه‌ای شروع کنید یا API خودتان را اضافه کنید.';

  @override
  String freeLimitWait(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other:
          '«نئون رایگان» هر ۴۵ ثانیه یک پاسخ می‌دهد. $seconds ثانیهٔ دیگر دوباره امتحان کنید.',
    );
    return '$_temp0';
  }

  @override
  String get freeLimitReady => 'اکنون می‌توانید دوباره امتحان کنید.';

  @override
  String get freeLimitAutoRetry => 'وقتی آماده شد خودکار دوباره بفرست';

  @override
  String freeLimitRetryIn(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'تلاش دوباره ($seconds)',
    );
    return '$_temp0';
  }

  @override
  String get modelPickerTitle => 'مدل';

  @override
  String get neonFreeSubtitle =>
      'رایگان، بدون کلید · فقط گفتگو · هر ۴۵ ثانیه یک پاسخ';

  @override
  String get neonFreeAbout => 'دربارهٔ نئون رایگان';

  @override
  String get neonFreeInfo =>
      '«نئون رایگان» از سرویس عمومی و رایگان Pollinations (text.pollinations.ai) استفاده می‌کند؛ ثبت‌نام و کلید لازم ندارد.\n\n• فقط گفتگو: ابزارها (فایل، مرورگر، دستورها) در دسترس نیستند. برای کارهای ایجنتی، API خودتان را از «سفارشی» اضافه کنید.\n• محدودیت: هر ۴۵ ثانیه یک پاسخ برای هر شبکه و حداکثر حدود ۱۶٬۰۰۰ نویسه در هر درخواست؛ گفتگوهای طولانی از قدیمی‌ترین پیام‌ها کوتاه می‌شوند.\n• حریم خصوصی: این سرویس شخص ثالث و غیرقابل اعتماد به شمار می‌آید. فقط متن همین گفتگو فرستاده می‌شود؛ حافظه، دانش‌نامه، مهارت‌ها، دستورهای شخصی، فایل‌ها، تصاویر و هیچ کلیدی فرستاده نمی‌شود. اطلاعات خصوصی یا حساس ننویسید.\n• ساخت تصویر (image.pollinations.ai) ممکن است متن درخواست و تصویر را عمومی در حافظهٔ موقت نگه دارد.\n• سرویس رایگان است و تضمینی برای در دسترس بودن ندارد.';

  @override
  String get modelOff => 'خاموش';

  @override
  String get modelCustom => 'سفارشی: API خودم';

  @override
  String get modelCustomSubtitle =>
      'Groq، OpenRouter، Gemini، Cloudflare یا هر API سازگار با OpenAI — برای کارهای ایجنتی';

  @override
  String get ownApiGuideTitle => 'افزودن API خودتان';

  @override
  String get ownApiGuide =>
      '۱. یک کلید رایگان بگیرید: Groq ‏(console.groq.com/keys)، OpenRouter ‏(openrouter.ai/settings/keys)، Gemini ‏(aistudio.google.com/api-keys) یا Cloudflare Workers AI (در نشانی، ACCOUNT_ID را با شناسهٔ حسابتان عوض کنید).\n۲. «افزودن سرویس» را بزنید، یکی را انتخاب کنید (یا «سفارشی» برای هر نشانی پایهٔ سازگار با OpenAI)، کلید را بچسبانید و «آزمایش» را بزنید.\n۳. در گفتگو از منوی مدل آن را انتخاب کنید. کلیدها رمزنگاری‌شده فقط روی همین گوشی می‌مانند.';

  @override
  String get neonFreeImageNotice =>
      'متن درخواست و تصویرها ممکن است در سرویس عمومی ذخیره و دیده شوند؛ محتوای خصوصی ننویسید.';

  @override
  String get neonFreeAgentHint =>
      '«نئون رایگان» فقط گفتگو می‌کند و ابزار ندارد. برای کار با سایت، فایل یا گوشی، API خودتان را اضافه کنید.';

  @override
  String get browserMinimize => 'کوچک کردن';

  @override
  String get browserAddressHint => 'نشانی یا جستجو';

  @override
  String get browserAddressBlocked =>
      'این نشانی اینجا باز نمی‌شود (فقط سایت‌های عمومی http و https).';

  @override
  String get browserNothingToAsk => 'صفحه‌ای باز نیست.';

  @override
  String get browserReadFailed => 'خواندن این صفحه ممکن نشد.';

  @override
  String get browserAskAgent => 'پرسیدن از ایجنت';

  @override
  String get browserPageAttached =>
      'صفحه به پیام بعدی پیوست شد؛ سؤالتان را بنویسید.';

  @override
  String get browserSubmitWithoutAsking => 'ارسال فرم بدون پرسیدن';

  @override
  String get browserSubmitWithoutAskingHint =>
      'فقط برای همین کار و فرم‌های معمولی. پرداخت، سفارش، انتقال پول و حذف همیشه می‌پرسند.';

  @override
  String get browserNeedsYou =>
      'مرورگر به شما نیاز دارد: تأیید کنید یا کنترل را در دست بگیرید.';

  @override
  String browserLoading(int percent) {
    String _temp0 = intl.Intl.pluralLogic(
      percent,
      locale: localeName,
      other: 'در حال بارگذاری $percent٪',
    );
    return '$_temp0';
  }

  @override
  String get browserTaskDone => 'کار تمام شد';

  @override
  String get browserTaskFailed => 'کار با خطا متوقف شد';

  @override
  String get browserOpenPage => 'صفحهٔ باز';

  @override
  String get browserStop => 'توقف و بستن مرورگر';

  @override
  String get browserTaskStartedNotice =>
      'ایجنت از مرورگر استفاده می‌کند. فرم‌ها فقط با تأیید شما ارسال می‌شوند؛ این را می‌توانید در مرورگر تغییر دهید.';

  @override
  String get browserNoticeDone => 'کار مرورگر تمام شد';

  @override
  String get browserNoticeTakeOver =>
      'مرورگر به شما نیاز دارد: کنترل را بگیرید و فیلد را خودتان پر کنید';

  @override
  String get neonAutoName => 'نئون خودکار';

  @override
  String get neonAutoSubtitle =>
      'رایگان، بدون کلید · خودش سرویسِ در دسترس را انتخاب می‌کند';

  @override
  String get neonAutoRecommended => 'پیشنهادی';

  @override
  String get neonAutoAbout => 'دربارهٔ نئون خودکار';

  @override
  String get neonAutoInfo =>
      '«نئون خودکار» هر پیام را به اولین سرویس رایگانی می‌فرستد که همین حالا جواب می‌دهد، و اگر به محدودیت یا خطا بخورد، بی‌صدا همان پیام را با سرویس بعدی دوباره می‌فرستد.\n\n• زنجیره: کلیدهای خودتان (اگر «اول کلیدهای خودم» روشن باشد)، سپس Kilo Gateway، سپس flm و در آخر Pollinations. ترتیب را در تنظیمات نئون خودکار عوض کنید.\n• ابزارها: Kilo و flm ابزار (مرورگر، فایل، گوشی، MCP) را پشتیبانی می‌کنند؛ Pollinations فقط گفتگوست. هیچ سرویس رایگانِ بدون کلید تصویر نمی‌بیند؛ برای تصویر، کلید خودتان (مثلاً Gemini) را اضافه کنید.\n• محدودیت: هر سرویس سهمیهٔ خودش را دارد (مثلاً flm دقیقه‌ای ۶۰ و روزانه ۲۰٬۰۰۰ درخواست). نئون خودکار مصرف را روی گوشی می‌شمارد و سرویسِ تمام‌شده را رد می‌کند.\n• حریم خصوصی: سرویس‌های بدون کلید شخص ثالث و غیرقابل اعتمادند و ممکن است متن را نگه دارند. فقط متن همین گفتگو و دستورهای لازم فرستاده می‌شود؛ حافظه، دانش‌نامه، مهارت‌ها، دستورهای شخصی و هیچ کلیدی فرستاده نمی‌شود. اطلاعات حساس ننویسید یا «فقط سرویس‌هایی که داده نگه نمی‌دارند» را روشن کنید.\n• این سرویس‌ها رایگان‌اند و تضمینی برای در دسترس ماندنشان نیست.';

  @override
  String get neonAutoSettings => 'تنظیمات نئون خودکار';

  @override
  String get neonAutoIntro =>
      'نئون خودکار سرویس‌های زیر را به همین ترتیب امتحان می‌کند و اگر یکی به محدودیت یا خطا بخورد، بی‌صدا سراغ بعدی می‌رود. برای تغییر ترتیب، بکشید.';

  @override
  String get neonAutoPreferOwn => 'اول کلیدهای خودم';

  @override
  String get neonAutoPreferOwnSub =>
      'سرویس‌هایی که با کلید خودتان اضافه کرده‌اید پیش از سرویس‌های رایگانِ بدون کلید امتحان می‌شوند.';

  @override
  String get neonAutoPrivateOnly => 'فقط سرویس‌هایی که داده نگه نمی‌دارند';

  @override
  String get neonAutoPrivateOnlySub =>
      'سرویس‌های «ممکن است داده نگه دارد» کنار گذاشته می‌شوند.';

  @override
  String get neonAutoPrivacyInfo =>
      'Kilo Gateway، flm و Pollinations سرویس‌های عمومی و بدون کلیدند: نمی‌دانیم پشت آن‌ها کدام مدل است و برخی مسیرهایشان ممکن است متن درخواست را ثبت کنند. ردهٔ رایگان Gemini هم ممکن است از متن برای آموزش استفاده کند. این‌ها «ممکن است داده نگه دارد» علامت خورده‌اند.\n\nبا روشن کردن این گزینه، نئون خودکار فقط از کلیدهای خودتان استفاده می‌کند که چنین علامتی ندارند (مثلاً Groq، OpenRouter، Cloudflare یا API سفارشی). به سیاست حریم خصوصی هر سرویس هم نگاه کنید.';

  @override
  String get neonAutoOrder => 'ترتیب امتحان';

  @override
  String get neonAutoBuiltIn => 'داخلی · بدون کلید';

  @override
  String get neonAutoYourKey => 'کلید شما';

  @override
  String get neonAutoTagTools => 'ابزار';

  @override
  String get neonAutoTagChatOnly => 'فقط گفتگو';

  @override
  String get neonAutoTagVision => 'تصویر';

  @override
  String get neonAutoTagMayLog => 'ممکن است داده نگه دارد';

  @override
  String get neonAutoReady => 'آماده';

  @override
  String neonAutoResting(String time) {
    return 'استراحت تا $time';
  }

  @override
  String get neonAutoKeyRefused => 'کلید رد شد · خاموش شد';

  @override
  String get neonAutoTurnOnAgain => 'دوباره روشن کن';

  @override
  String neonAutoUsedToday(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'امروز $count درخواست',
    );
    return '$_temp0';
  }

  @override
  String get neonAutoAddKey => 'افزودن کلید خودم';

  @override
  String get neonAutoNoOwn =>
      'هنوز کلیدی اضافه نکرده‌اید. با یک کلید رایگان (Gemini، Groq، OpenRouter، Cloudflare) سهمیهٔ بیشتر و تصویر هم خواهید داشت.';

  @override
  String neonAutoAnsweredBy(String name) {
    return 'پاسخ از $name';
  }

  @override
  String neonAutoSwitched(String name) {
    return 'به $name رفت';
  }

  @override
  String neonAutoKeyOffNote(String name) {
    return 'کلید $name رد شد؛ نئون خودکار آن را خاموش کرد. کلید را در «ارائه‌دهنده‌ها» درست کنید.';
  }

  @override
  String get autoNoneTools =>
      'هیچ سرویس رایگانی که ابزار داشته باشد روشن نیست. برای کارهای ایجنتی (مرورگر، فایل، گوشی) کلید خودتان را اضافه کنید یا Kilo/flm را در تنظیمات نئون خودکار روشن کنید.';

  @override
  String get autoNoneVision =>
      'هیچ‌کدام از سرویس‌های نئون خودکار تصویر نمی‌بیند. یک ارائه‌دهندهٔ تصویر‌خوان (مثلاً Gemini) را با کلید خودتان اضافه کنید یا تصویر را بردارید.';

  @override
  String get autoNonePrivate =>
      'هیچ سرویسی بدون علامت «ممکن است داده نگه دارد» روشن نیست. کلید خودتان را اضافه کنید یا «فقط سرویس‌هایی که داده نگه نمی‌دارند» را خاموش کنید.';

  @override
  String get autoNoneOff =>
      'همهٔ سرویس‌های نئون خودکار خاموش‌اند. یکی را در تنظیمات نئون خودکار روشن کنید یا کلید خودتان را اضافه کنید.';

  @override
  String autoNoneBusy(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other:
          'همهٔ سرویس‌های رایگان فعلاً به سقف مصرف رسیده‌اند. حدود $minutes دقیقهٔ دیگر دوباره امتحان کنید یا کلید خودتان را اضافه کنید.',
    );
    return '$_temp0';
  }

  @override
  String get autoNoneBusyLong =>
      'همهٔ سرویس‌های رایگان فعلاً به سقف مصرف رسیده‌اند. بعداً دوباره امتحان کنید یا کلید خودتان را اضافه کنید.';

  @override
  String get aboutAppSubtitle => 'نسخه، کانال تلگرام، گیت‌هاب و مجوزها';

  @override
  String get aboutDescription =>
      'دستیار هوش مصنوعی سبک و شخصی برای اندروید که روی گوشی شما کار می‌کند.';

  @override
  String aboutVersionBuild(String v, String build) {
    return 'نسخهٔ $v (ساخت $build)';
  }

  @override
  String get aboutTelegram => 'کانال تلگرام';

  @override
  String get aboutTelegramSub => 'خبرها و نسخه‌های تازه';

  @override
  String get aboutGithub => 'گیت‌هاب';

  @override
  String get aboutGithubSub => 'کد منبع و گزارش مشکل';

  @override
  String get aboutLicenses => 'مجوزهای متن‌باز';

  @override
  String get aboutOpenFailed => 'باز نشد. نشانی کپی شد.';

  @override
  String get themeBlack => 'سیاه';

  @override
  String get themeBlackNote =>
      'سیاه یعنی مشکیِ کامل برای صفحه‌های OLED؛ کم‌مصرف‌تر و آرام‌تر در تاریکی.';

  @override
  String answeredByAuto(String name) {
    return 'پاسخ از نئون خودکار، $name';
  }

  @override
  String get permAction => 'کار';

  @override
  String get permSite => 'سایت';

  @override
  String neonAutoUsedOf(int used, int limit) {
    return '$used از $limit امروز';
  }

  @override
  String get suggestedHint =>
      'سرویس‌های واقعی برای شروع امروز: کلید خودتان را اضافه کنید؛ روی همین دستگاه می‌ماند.';

  @override
  String get benefitGemini => 'سهمیه رایگان با محدودیت کم';

  @override
  String get benefitGroq => 'رایگان و بسیار سریع';

  @override
  String get benefitDeepseek => 'بسیار ارزان، استدلال قوی';

  @override
  String get benefitOpenrouter => 'مدل‌های رایگان و ارزان';

  @override
  String get getKey => 'دریافت کلید';

  @override
  String get connectorsStore => 'فروشگاه';

  @override
  String get connectorsSetup => 'راه‌اندازی کانکتور';

  @override
  String get connectorsSetupHint =>
      'اول نشانی و کلید را وارد کنید، سپس سایت کانکتور را باز کنید تا وارد شوید و دسترسی را تأیید کنید. تیک سبز فقط پس از تأیید واقعی اتصال ظاهر می‌شود.';

  @override
  String get connectorsOpenSite => 'باز کردن سایت و دریافت کلید';

  @override
  String get connectorsNeedsKey => 'نیازمند کلید';

  @override
  String get connectorsVerifyFailed => 'تأیید اتصال ناموفق بود';

  @override
  String get connectorsVerifyBtn => 'تأیید و اتصال';

  @override
  String connectorsSignInTitle(String name) {
    return 'ورود به $name';
  }

  @override
  String get connectorsCheckingOAuth => 'بررسی پشتیبانی از ورود…';

  @override
  String connectorsOAuthHint(String name) {
    return 'نئون‌ایجنت $name را در مرورگر شما باز می‌کند. در آنجا وارد شوید و دسترسی را تأیید کنید — اتصال از طریق همان مجوز ثبت می‌شود. چیزی برای تایپ کردن نیست.';
  }

  @override
  String get connectorsOpeningBrowser => 'باز کردن مرورگر…';

  @override
  String get connectorsManualToggle => 'پیشرفته: راه‌اندازی دستی';

  @override
  String get connectorsVerifiedTitle => 'اتصال تأیید شد';

  @override
  String connectorsVerifiedBody(String name) {
    return '$name متصل شد و ابزارهای آن آماده است.';
  }

  @override
  String get connectorsDone => 'تمام';

  @override
  String get connectorsSignInFailed => 'ورود ناموفق بود';
}
