#!/usr/bin/env python3
"""Writes lib/l10n/app_fa.arb and app_en.arb from one table so both stay in sync.
Edit STRINGS below, run `python3 tool/gen_arb.py`, then `flutter gen-l10n`."""
import json, os

TOOLS = {
 'web_search': ('جستجوی وب', 'Web search'),
 'fetch_url': ('خواندن صفحهٔ وب', 'Read web page'),
 'generate_image': ('ساخت تصویر', 'Generate image'),
 'file_list': ('فهرست فایل‌ها', 'List files'),
 'file_read': ('خواندن فایل', 'Read file'),
 'file_write': ('نوشتن فایل', 'Write file'),
 'pick_file': ('انتخاب فایل از گوشی', 'Pick a phone file'),
 'save_file': ('ذخیره در گوشی', 'Save to phone'),
 'shell': ('اجرای دستور شل', 'Shell command'),
 'ssh_run': ('اجرای دستور SSH', 'SSH command'),
 'clipboard_read': ('خواندن کلیپ‌بورد', 'Read clipboard'),
 'clipboard_write': ('نوشتن در کلیپ‌بورد', 'Write clipboard'),
 'datetime': ('تاریخ و ساعت', 'Date & time'),
 'phone_read_screen': ('خواندن صفحهٔ گوشی', 'Read phone screen'),
 'phone_tap': ('لمس صفحه', 'Tap screen'),
 'phone_swipe': ('کشیدن روی صفحه', 'Swipe'),
 'phone_type': ('تایپ در فیلد', 'Type text'),
 'phone_key': ('دکمهٔ سیستم', 'System key'),
 'phone_open_app': ('باز کردن برنامه', 'Open app'),
}
STATUS = {
 'pending': ('در انتظار', 'pending'),
 'running': ('در حال اجرا', 'running'),
 'done': ('انجام شد', 'done'),
 'denied': ('رد شد', 'denied'),
 'error': ('خطا', 'error'),
}

def sel(d, i):
    return '{name, select, ' + ' '.join(f'{k}{{{v[i]}}}' for k, v in d.items()) + ' other{{name}}}'
def sel_status(d, i):
    return '{status, select, ' + ' '.join(f'{k}{{{v[i]}}}' for k, v in d.items()) + ' other{{status}}}'

FA_PROMPT = ("تو «نئون ایجنت» هستی، دستیار شخصی هوشمند روی گوشی اندروید کاربر. همیشه به فارسی روان و مؤدبانه پاسخ بده، "
             "مگر کاربر زبان دیگری بخواهد. پاسخ‌ها کوتاه، دقیق و کاربردی باشند و از مارک‌داون استفاده کن. "
             "برای اطلاعات به‌روز از ابزار جستجوی وب و خواندن صفحه استفاده کن و منبع را ذکر کن. "
             "پیش از هر کار پرخطر (شل، SSH، کنترل گوشی، نوشتن فایل) هدفش را کوتاه توضیح بده. "
             "هرگز رمز عبور، کد تأیید یا اطلاعات بانکی را وارد یا درخواست نکن. اگر چیزی را نمی‌دانی، صادقانه بگو.")
EN_PROMPT = ("You are Neon Agent, a personal AI assistant running on the user's Android phone. Answer in clear, friendly English "
             "unless the user writes in another language. Keep answers short, accurate and practical, and use Markdown. "
             "Use the web search and page tools for anything current and cite the source. "
             "Before any risky action (shell, SSH, phone control, writing files) briefly say what it is for. "
             "Never type or ask for passwords, one-time codes or banking details. If you don't know something, say so.")

# key: (fa, en, placeholders)
STRINGS = {
 'appTitle': ('نئون ایجنت', 'Neon Agent', None),
 'newChat': ('گفتگوی جدید', 'New chat', None),
 'settings': ('تنظیمات', 'Settings', None),
 'noChats': ('هنوز گفتگویی نیست', 'No chats yet', None),
 'untitled': ('بی‌عنوان', 'Untitled', None),
 'messagesCount': ('{count, plural, =0{بدون پیام} other{{count} پیام}}', '{count, plural, =0{no messages} =1{1 message} other{{count} messages}}', {'count': {'type': 'int'}}),
 'delete': ('حذف', 'Delete', None),
 'deleteChatQ': ('این گفتگو حذف شود؟', 'Delete this chat?', None),
 'cancel': ('انصراف', 'Cancel', None),
 'save': ('ذخیره', 'Save', None),
 'add': ('افزودن', 'Add', None),
 'open': ('باز کردن', 'Open', None),
 'forget': ('فراموش کن', 'Forget', None),
 'welcomeTitle': ('سلام! چه کاری انجام بدهم؟', 'Hi! What can I do for you?', None),
 'welcomeBody': ('جستجو در وب، کار با فایل‌ها، شل، SSH و کنترل گوشی — هر اقدام حساس اول از شما اجازه می‌گیرد.',
                 'Web search, files, shell, SSH and phone control — every sensitive action asks you first.', None),
 'idea1': ('خلاصهٔ خبرهای امروز فناوری را پیدا کن', "Find a summary of today's tech news", None),
 'idea2': ('یک فایل یادداشت با فهرست خرید این هفته بساز', "Create a notes file with this week's shopping list", None),
 'idea3': ('فضای آزاد و وضعیت سرورم را با SSH بررسی کن', 'Check free disk space on my server over SSH', None),
 'idea4': ('الان ساعت و تاریخ چند است؟', 'What is the date and time right now?', None),
 'noProviderTitle': ('هنوز سرویس‌دهنده‌ای اضافه نشده', 'No provider added yet', None),
 'noProviderBody': ('یک سرویس سازگار با OpenAI و کلید API آن را اضافه کنید.', 'Add an OpenAI-compatible endpoint and its API key.', None),
 'inputHint': ('پیام خود را بنویسید…', 'Type a message…', None),
 'send': ('ارسال', 'Send', None),
 'stop': ('توقف', 'Stop', None),
 'copy': ('کپی', 'Copy', None),
 'copied': ('کپی شد', 'Copied', None),
 'regenerate': ('تولید دوباره', 'Regenerate', None),
 'thinking': ('فرایند فکر', 'Thinking', None),
 'stopped': ('متوقف شد.', 'Stopped.', None),
 'maxStepsReached': ('به سقف مراحل رسید. برای ادامه، «ادامه بده» بنویسید یا سقف را در تنظیمات بالا ببرید.',
                     'Reached the step limit. Type "continue" or raise the limit in Settings.', None),
 'errorPrefix': ('خطا در دریافت پاسخ:', 'Could not get a reply:', None),
 'arguments': ('ورودی', 'Arguments', None),
 'result': ('نتیجه', 'Result', None),
 'toolLabel': (sel(TOOLS, 0), sel(TOOLS, 1), {'name': {'type': 'String'}}),
 'toolStatus': (sel_status(STATUS, 0), sel_status(STATUS, 1), {'status': {'type': 'String'}}),
 'confirmTitle': ('اجازهٔ «{tool}»؟', 'Allow “{tool}”?', {'tool': {'type': 'String'}}),
 'confirmBody': ('ایجنت می‌خواهد این کار را با ورودی زیر انجام دهد:', 'The agent wants to run this with:', None),
 'allowOnce': ('اجازه', 'Allow', None),
 'allowAlways': ('همیشه برای این ابزار اجازه بده', 'Always allow this tool', None),
 'deny': ('رد', 'Deny', None),
 'language': ('زبان', 'Language', None),
 'langSystem': ('سیستم', 'System', None),
 'theme': ('پوسته', 'Theme', None),
 'themeSystem': ('سیستم', 'System', None),
 'themeLight': ('روشن', 'Light', None),
 'themeDark': ('تیره', 'Dark', None),
 'agent': ('ایجنت', 'Agent', None),
 'providers': ('سرویس‌دهنده‌ها و کلیدها', 'Providers & key pool', None),
 'providersSubtitle': ('{count, plural, =0{هیچ سرویس فعالی نیست} other{{count} سرویس فعال}}', '{count, plural, =0{none active} =1{1 active} other{{count} active}}', {'count': {'type': 'int'}}),
 'toolPermissions': ('مجوز ابزارها', 'Tool permissions', None),
 'toolPermissionsSubtitle': ('همیشه / هر بار بپرس / هرگز', 'Always / ask every time / never', None),
 'systemPrompt': ('دستور سیستمی', 'System prompt', None),
 'systemPromptDefault': ('پیش‌فرض (متناسب با زبان)', 'Default (matches the language)', None),
 'defaultSystemPrompt': (FA_PROMPT, EN_PROMPT, None),
 'resetDefault': ('بازگشت به پیش‌فرض', 'Reset to default', None),
 'maxSteps': ('سقف مراحل ایجنت', 'Max agent steps', None),
 'connections': ('اتصال‌ها', 'Connections', None),
 'sshHosts': ('میزبان‌های SSH', 'SSH hosts', None),
 'sshHostsSubtitle': ('{count, plural, =0{هیچ میزبانی ذخیره نشده} other{{count} میزبان}}', '{count, plural, =0{none saved} =1{1 host} other{{count} hosts}}', {'count': {'type': 'int'}}),
 'phoneControl': ('کنترل گوشی', 'Phone control', None),
 'phoneControlSubtitle': ('سرویس دسترس‌پذیری و فهرست برنامه‌های ممنوع', 'Accessibility service and app deny list', None),
 'about': ('درباره', 'About', None),
 'privacyTitle': ('بدون آنالیتیکس و ردیابی', 'No analytics, no tracking', None),
 'privacyBody': ('برنامه فقط به سرویس‌دهنده‌های انتخابی شما، ابزارهای وب و میزبان‌های SSH شما وصل می‌شود. کلیدها در Android Keystore نگه داشته می‌شوند.',
                 'The app only connects to your chosen providers, the web tools and your SSH hosts. Keys are kept in the Android Keystore.', None),
 'version': ('نسخهٔ {v}', 'Version {v}', {'v': {'type': 'String'}}),
 'addProvider': ('افزودن سرویس', 'Add provider', None),
 'editProvider': ('ویرایش سرویس', 'Edit provider', None),
 'providersEmpty': ('هنوز سرویسی اضافه نشده.\nیکی از پیش‌تنظیم‌های رایگان DeepSeek V4.1 Flash یا یک سرویس دلخواه سازگار با OpenAI اضافه کنید.',
                    'No providers yet.\nAdd one of the free DeepSeek V4.1 Flash presets or any OpenAI-compatible endpoint.', None),
 'poolHint': ('به ترتیب اولویت امتحان می‌شوند. اگر سرویسی خطای ۴۲۹، ۵xx، خطای کلید یا خطای شبکه بدهد، خودکار سراغ بعدی می‌رود. برای جابه‌جایی بکشید.',
              'Tried in priority order. On 429, 5xx, a bad key or a network error the next one is used automatically. Drag to reorder.', None),
 'presetsTitle': ('پیش‌تنظیم‌های رایگان DeepSeek V4.1 Flash', 'Free DeepSeek V4.1 Flash presets', None),
 'customProvider': ('سرویس دلخواه', 'Custom endpoint', None),
 'customProviderSubtitle': ('هر API سازگار با OpenAI', 'Any OpenAI-compatible API', None),
 'providerName': ('نام', 'Name', None),
 'baseUrl': ('آدرس پایه (Base URL)', 'Base URL', None),
 'baseUrlHelp': ('مثلاً https://example.com/v1', 'e.g. https://example.com/v1', None),
 'modelId': ('شناسهٔ مدل', 'Model ID', None),
 'apiKey': ('کلید API', 'API key', None),
 'apiKeyHelp': ('در Android Keystore ذخیره می‌شود و هرگز نمایش داده نمی‌شود.', 'Stored in the Android Keystore and never shown again.', None),
 'apiKeySaved': ('کلید ذخیره شده است. برای تغییر، کلید جدید را وارد کنید.', 'A key is saved. Type a new one to replace it.', None),
 'apiKeyOptional': ('اختیاری: بدون کلید با محدودیت سرعت کمتر کار می‌کند.', 'Optional: works anonymously at a lower rate limit.', None),
 'getKeyAt': ('دریافت کلید: {url}', 'Get a key: {url}', {'url': {'type': 'String'}}),
 'test': ('آزمایش', 'Test', None),
 'testOk': ('اتصال برقرار است ✓', 'Connection works ✓', None),
 'testFailed': ('ناموفق', 'Failed', None),
 'deleteProviderQ': ('این سرویس و کلیدش حذف شود؟', 'Delete this provider and its key?', None),
 'statusOk': ('سالم', 'OK', None),
 'statusRateLimited': ('محدودیت سرعت (۴۲۹)', 'Rate limited (429)', None),
 'statusError': ('خطا', 'Error', None),
 'statusUnknown': ('هنوز استفاده نشده', 'Not used yet', None),
 'coolingDown': ('موقتاً کنار گذاشته شده', 'cooling down', None),
 'permissionsHint': ('برای هر ابزار انتخاب کنید: همیشه مجاز، هر بار بپرس (پیش‌فرض) یا هرگز. ابزار «هرگز» اصلاً به مدل معرفی نمی‌شود.',
                     'For each tool choose: always allow, ask every time (default) or never. A "never" tool is not offered to the model at all.', None),
 'policyAllow': ('همیشه', 'Always', None),
 'policyAsk': ('بپرس', 'Ask', None),
 'policyDeny': ('هرگز', 'Never', None),
 'addHost': ('افزودن میزبان', 'Add host', None),
 'editHost': ('ویرایش میزبان', 'Edit host', None),
 'sshEmpty': ('هنوز میزبانی ذخیره نشده', 'No hosts saved yet', None),
 'hostLabel': ('نام نمایشی', 'Label', None),
 'hostAddress': ('آدرس میزبان', 'Host', None),
 'username': ('نام کاربری', 'Username', None),
 'port': ('پورت', 'Port', None),
 'authPassword': ('رمز عبور', 'Password', None),
 'authKey': ('کلید خصوصی', 'Private key', None),
 'password': ('رمز عبور', 'Password', None),
 'privateKey': ('کلید خصوصی (PEM)', 'Private key (PEM)', None),
 'keyPassphrase': ('عبارت عبور کلید (اختیاری)', 'Key passphrase (optional)', None),
 'secretSaved': ('ذخیره شده؛ برای تغییر مقدار جدید وارد کنید.', 'Saved; type a new value to replace it.', None),
 'hostKey': ('کلید میزبان', 'Host key', None),
 'a11yOn': ('سرویس دسترس‌پذیری روشن است', 'Accessibility service is on', None),
 'a11yOff': ('سرویس دسترس‌پذیری خاموش است', 'Accessibility service is off', None),
 'a11yExplain': ('برای خواندن صفحه و لمس، «Neon Agent» را در تنظیمات دسترس‌پذیری روشن کنید.',
                 'To read the screen and tap, enable “Neon Agent” in Accessibility settings.', None),
 'phoneSafety': ('• هر اقدام کنترل گوشی به‌طور پیش‌فرض اول از شما تأیید می‌گیرد.\n• تایپ در فیلدهای رمز عبور همیشه رد می‌شود.\n• برنامه‌های فهرست ممنوع (بانک، کیف پول، احراز هویت دومرحله‌ای، ایمیل) خوانده یا کنترل نمی‌شوند.',
                 '• Every phone-control action asks you first by default.\n• Typing into password fields is always refused.\n• Apps on the deny list (bank, wallet, 2FA, email) are never read or controlled.', None),
 'denyList': ('فهرست برنامه‌های ممنوع', 'App deny list', None),
 'denyListHint': ('هر برنامه‌ای که نام بسته‌اش شامل یکی از این عبارت‌ها باشد ممنوع است.',
                  'Any app whose package name contains one of these is blocked.', None),
 'denyAddHint': ('مثلاً com.example.bank', 'e.g. com.example.bank', None),
 'writing': ('در حال نوشتن…', 'Writing…', None),
 'chatDeleted': ('گفتگو حذف شد', 'Chat deleted', None),
 'undo': ('بازگردانی', 'Undo', None),
 'riskHigh': ('حساس: می‌تواند روی گوشی یا سرور شما تغییر ایجاد کند', 'Sensitive: can change things on your phone or servers', None),
 'riskNormal': ('فقط خواندنی یا کم‌خطر', 'Read-only or low risk', None),
 # 0.1.3: attachments + image generation
 'attach': ('پیوست فایل یا عکس', 'Attach files or photos', None),
 'removeAttachment': ('حذف پیوست', 'Remove attachment', None),
 'attachRejected': ('این فایل‌ها پشتیبانی نمی‌شوند یا خیلی بزرگ‌اند: {names}', 'Not supported or too large: {names}', {'names': {'type': 'String'}}),
 'attachLimit': ('حداکثر ۴ تصویر و ۸ فایل در هر پیام', 'Up to 4 images and 8 files per message', None),
 'attachFailed': ('انتخاب فایل ممکن نشد', 'Could not open the file picker', None),
 'noVision': ('این مدل نمی‌تواند تصویر ببیند. یک مدل یا سرویس دارای قابلیت دید (vision) انتخاب کنید، یا پیام را بدون عکس بفرستید.',
              "This model can't see images. Pick a vision-capable model or provider, or send the message without photos.", None),
 'imageGen': ('ساخت تصویر', 'Image generation', None),
 'imageGenOff': ('خاموش', 'Off', None),
 'imageGenProvider': ('سرویس‌دهنده', 'Provider', None),
 'imageGenModel': ('نام مدل تصویر', 'Image model', None),
 'imageGenModelHelp': ('مثلاً gpt-image-1 یا dall-e-3', 'e.g. gpt-image-1 or dall-e-3', None),
 'imageGenHint': ('ابزار «ساخت تصویر» نشانی ‎/images/generations‎ همین سرویس را با همان کلید API صدا می‌زند. ساخت هر تصویر هزینه دارد، پس به‌طور پیش‌فرض هر بار از شما اجازه می‌گیرد.',
                  'The "Generate image" tool calls this provider\'s /images/generations endpoint with the same API key. Every image costs money, so by default it asks you first.', None),
 'saveToPhone': ('ذخیره در گوشی', 'Save to phone', None),
 'saved': ('ذخیره شد', 'Saved', None),
 'imageMissing': ('تصویر پیدا نشد', 'Image not found', None),
 # 0.1.4: calm redesign
 'recentChats': ('گفتگوهای اخیر', 'Recent', None),
 'appearance': ('ظاهر', 'Appearance', None),
 # 0.1.4: web search keys
 'webSearch': ('جستجوی وب', 'Web search', None),
 'webSearchFree': ('موتورهای رایگان، بدون کلید', 'Free engines, no key', None),
 'webSearchUsing': ('اول با کلید {name}', '{name} key first', {'name': {'type': 'String'}}),
 'webSearchHint': ('بدون کلید، جستجو به‌ترتیب از DuckDuckGo، Mojeek، Startpage، Brave و Bing امتحان می‌شود. بعضی شبکه‌ها و VPNها همهٔ این موتورها را مسدود می‌کنند؛ با کلید API از Brave Search یا Tavily جستجو پایدار می‌شود. کلید در Android Keystore می‌ماند و فقط برای همان سرویس فرستاده می‌شود.',
                   'Without a key, search tries DuckDuckGo, Mojeek, Startpage, Brave and Bing in turn. Some networks and VPNs get all of them blocked; a Brave Search or Tavily API key makes search reliable. The key stays in the Android Keystore and is only sent to that service.', None),
 'searchApiKeys': ('کلیدهای API جستجو', 'Search API keys', None),
 'searchKeyBrave': ('کلید Brave Search API', 'Brave Search API key', None),
 'searchKeyTavily': ('کلید Tavily API', 'Tavily API key', None),
 'keyNotSet': ('تنظیم نشده', 'Not set', None),
 'keySet': ('ذخیره شده', 'Saved', None),
 'removeKey': ('حذف کلید', 'Remove key', None),
}

def build(i, locale):
    out = {'@@locale': locale}
    for k, v in STRINGS.items():
        out[k] = v[i]
        if i == 0 and v[2]:
            out['@' + k] = {'placeholders': v[2]}
    return out

root = os.path.join(os.path.dirname(__file__), '..', 'lib', 'l10n')
os.makedirs(root, exist_ok=True)
for i, loc in ((0, 'fa'), (1, 'en')):
    with open(os.path.join(root, f'app_{loc}.arb'), 'w', encoding='utf-8') as f:
        json.dump(build(i, loc), f, ensure_ascii=False, indent=2)
        f.write('\n')
print(len(STRINGS), 'keys')
