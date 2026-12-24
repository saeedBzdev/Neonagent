# Changelog

## [0.1.6] - 2026-12-24
Test build (Phase 1: bugs and security). No release.

- **Permissions**: the permission sheet shows the exact call (command, SSH host, arguments). Shell, SSH, file writing, clipboard writing, phone control and MCP tools ask every time and can never be "always allowed". Reading files and web pages now asks by default. Stop closes an open permission sheet as a denial. Tool results reach the model marked as untrusted data, not instructions.
- **MCP**: a legacy SSE server can only send its endpoint on its own origin (the token never goes elsewhere). Tool definitions are pinned; a changed tool is paused until you tap "Trust new versions". Remote MCP servers, providers and image generation need https (plain http only on the local network). MCP images are size-capped.
- **Local network protection**: fetch_url asks before reading a loopback/LAN/link-local address, checks every redirect hop (including names that resolve to a local address), never sends local or private-looking URLs to the proxy, and caps pages at 5 MB. Settings → Web search → Advanced has a "Use the Neon proxy" switch with a short disclosure.
- **Storage**: chats and settings are encrypted on the phone (key in the Android Keystore); old data is migrated once. If the key is lost, the unreadable data is reset with a new key and you see a one-time notice. Cloud backup and device transfer of app data are off. A chat deleted while it is running no longer comes back.
- **Website preview**: only the site's own folder is served (never the workspace root or uploads), symbolic links cannot escape, the page can only send data to its own folder (strict Content-Security-Policy), and links out open in the browser only from the main page.
- **Accessibility**: messaging apps are on the default deny list, one-time codes are masked, and the deny list is checked again at the moment of every tap or typing.
- **Accessibility (build 8)**: phone control can never act on Neon Agent itself. Every tap, swipe, typing and key is refused when the app in front, the target field or the window under the finger is Neon Agent or cannot be identified. Neon's own windows (including the permission sheet) are left out of screen reads, nothing runs while a permission sheet is open, and after you allow a phone action the app you were working in is brought back first (or the action stops after 3 seconds).
- **No screen access (build 9)**: the Accessibility feature is removed completely. Neon Agent can no longer read the screen, tap, swipe, type or press system keys, and the Phone control settings and deny list are gone; only opening an app by name remains. Old settings that mention the removed tools load normally.

فارسی:
- **مجوزها**: برگهٔ اجازه، فراخوانی دقیق را نشان می‌دهد (دستور، میزبان SSH، آرگومان‌ها). شل، SSH، نوشتن فایل، نوشتن در کلیپ‌بورد، کنترل گوشی و ابزارهای MCP هر بار اجازه می‌گیرند و هرگز «همیشه مجاز» نمی‌شوند. خواندن فایل و صفحهٔ وب اکنون به‌طور پیش‌فرض اجازه می‌گیرد. دکمهٔ توقف، برگهٔ اجازهٔ باز را به‌عنوان «رد» می‌بندد. خروجی ابزارها به‌صورت دادهٔ نامطمئن به مدل می‌رسد، نه دستور.
- **MCP**: سرور SSE قدیمی فقط روی مبدأ خودش می‌تواند نشانی endpoint بدهد (توکن جای دیگری نمی‌رود). تعریف ابزارها سنجاق می‌شود؛ ابزار تغییرکرده تا زدن «اعتماد به نسخه‌های جدید» متوقف می‌ماند. سرورهای MCP دوردست، ارائه‌دهندگان و ساخت تصویر باید https باشند (http ساده فقط در شبکهٔ محلی). اندازهٔ تصویرهای MCP محدود است.
- **محافظت از شبکهٔ محلی**: fetch_url پیش از خواندن نشانی loopback/شبکهٔ محلی/link-local اجازه می‌گیرد، هر مرحلهٔ تغییر مسیر را بررسی می‌کند (حتی نام‌هایی که به نشانی محلی می‌رسند)، نشانی‌های محلی یا خصوصی را هرگز به پراکسی نمی‌فرستد و صفحه‌ها را به ۵ مگابایت محدود می‌کند. در تنظیمات ← جستجوی وب ← پیشرفته، کلید «استفاده از پراکسی نئون» با توضیح کوتاه اضافه شد.
- **ذخیره‌سازی**: گفتگوها و تنظیمات روی گوشی رمزنگاری می‌شوند (کلید در Android Keystore) و داده‌های قدیمی یک بار منتقل می‌شوند. اگر کلید از دست برود، داده‌های غیرقابل‌خواندن با کلید تازه بازنشانی می‌شوند و یک پیام یک‌باره نمایش داده می‌شود. پشتیبان‌گیری ابری و انتقال داده به دستگاه دیگر خاموش است. گفتگویی که هنگام اجرا حذف شود دیگر برنمی‌گردد.
- **پیش‌نمایش وب‌سایت**: فقط پوشهٔ خود سایت ارائه می‌شود (هرگز ریشهٔ فضای کار یا uploads)، پیوندهای نمادین راه فرار ندارند، صفحه فقط به پوشهٔ خودش می‌تواند داده بفرستد (Content-Security-Policy سخت‌گیرانه) و پیوندهای بیرونی فقط از صفحهٔ اصلی در مرورگر باز می‌شوند.
- **دسترس‌پذیری**: برنامه‌های پیام‌رسان در فهرست ممنوع پیش‌فرض هستند، کدهای یک‌بارمصرف پوشانده می‌شوند و فهرست ممنوع در لحظهٔ هر لمس یا تایپ دوباره بررسی می‌شود.
- **دسترس‌پذیری (ساخت ۸)**: کنترل گوشی هرگز روی خود Neon Agent کار نمی‌کند. هر لمس، کشیدن، تایپ و کلید وقتی برنامهٔ جلو، فیلد هدف یا پنجرهٔ زیر انگشت خود Neon Agent باشد یا قابل شناسایی نباشد رد می‌شود. پنجره‌های خود نئون (از جمله برگهٔ اجازه) در خواندن صفحه نمی‌آیند، تا برگهٔ اجازه باز است هیچ کاری اجرا نمی‌شود و پس از اجازه دادن به یک کار گوشی، ابتدا برنامه‌ای که در آن کار می‌کردید برگردانده می‌شود (وگرنه کار پس از ۳ ثانیه متوقف می‌شود).
- **بدون دسترسی به صفحه (ساخت ۹)**: قابلیت دسترس‌پذیری کاملاً حذف شد. نئون ایجنت دیگر نمی‌تواند صفحه را بخواند، لمس کند، بکشد، تایپ کند یا دکمه‌های سیستم را بزند و تنظیمات «کنترل گوشی» و فهرست ممنوع حذف شدند؛ فقط باز کردن برنامه با نام باقی مانده است. تنظیمات قدیمی که به ابزارهای حذف‌شده اشاره دارند بدون خطا بارگذاری می‌شوند.

## [0.1.5] - 2026-12-23
- **Gemini works as a provider** (Google AI Studio key, OpenAI-compatible endpoint):
  - New **Gemini** preset in Add provider: base URL `https://generativelanguage.googleapis.com/v1beta/openai`, key from https://aistudio.google.com/api-keys, suggested chat models as chips: gemini-3.8-flash, gemini-3.6-flash, gemini-3.5-flash-lite, gemini-helium, gemini-4-neon.
  - **Fetch models** button in the provider sheet: `GET <base>/models` with the key (any OpenAI-compatible host), then pick from a searchable list (`models/` prefix removed).
  - The sheet notes that image models (e.g. gemini-3.1-flash-image) are not chat models, and warns when the model id contains `-image`, `tts`, `imagen` or `embedding`.
  - **Thought signatures**: Gemini 3+ attaches `extra_content.google.thought_signature` to tool calls; it is now kept per call (and per message), saved in chat history, and sent back unchanged in later requests. Missing signatures caused HTTP 400 on tool use. Tool-call deltas are matched by id (Gemini's `index` is not stable). Calls made by another model before a failover get Google's documented `skip_thought_signature_validator` placeholder; `extra_content` is not sent to other providers.
  - **Tool schemas** (built-in and MCP) are reduced to a portable JSON-schema subset for every provider: `$schema`, `additionalProperties`, `default`, `examples`, `exclusiveMinimum`… removed recursively, local `$ref`s inlined, `const` → `enum`, `oneOf` → `anyOf`, `allOf` merged, `required` limited to real properties. For Gemini also `type: [x, "null"]` → `nullable`, non-string enums dropped, and tools without parameters are sent without `parameters`.
  - Image generation: Gemini's `/images/generations` gets `response_format: b64_json`; Settings → Image generation suggests gemini-2.5-flash-image and gemini-3-pro-image-preview (the models Google documents for that endpoint) when a Gemini provider is chosen.
- **Readable provider errors**: error bodies in Google's list form `[{"error": {"code", "message", "status", "details"}}]` are unwrapped to `STATUS: message (reason)`, e.g. `HTTP 400: FAILED_PRECONDITION: …`, also for errors inside the stream. A 429's `RetryInfo.retryDelay` sets the cooldown. The provider card, the Test result and the chat error show the whole message: wrapped, selectable, with a copy button and Show more / Show less for long ones. Failover rules are unchanged.
- **Cleaner provider settings**: model id, base URL and API key are trimmed and stripped of zero-width/BOM characters (U+200B–U+200D, U+FEFF, U+2060) and stray quotes when saved and again on every request (also the image model).
- Workspace file paths in replies are drawn as links (link colour, underlined) so they look tappable.

## [0.1.4] - 2026-12-23
- **Calm redesign** (Gemini/Muse-inspired): airy layout, soft rounded surfaces, one quiet teal accent, no neon glows or gradients.
  - Empty chat: centred greeting with suggestion chips; before any provider exists, one clear "add a provider" row.
  - Floating pill composer (attach · text · send); send is a solid circle, turns into stop while the agent works.
  - Messages: your messages in a soft tinted bubble, replies as plain text on the page; small copy/regenerate actions.
  - Tool cards: collapsed by default, soft surface, tool name + one-line hint (query, path, command) + small status; tap for input/result.
  - Drawer: New chat, recent chats as pill rows (swipe or long-press to delete, undo kept), Settings at the bottom.
  - Settings: grouped sections (Appearance, Agent, Connections, About) with segmented choices; permission sheet restyled (Allow still arms after a delay for sensitive tools; no raw input shown).
  - Tablets/landscape: conversation capped at a comfortable reading width; edge-to-edge system bars.
- **Theme follows the phone by default**: light = pure white, dark = pure black. Settings → Theme: System / Light / Dark.
  Saved "Neon" (the old default) becomes System, "AMOLED" becomes Dark.
- **Web search and page reading via Keenable** (keenable.ai), with automatic fallbacks:
  1. Neon Agent's Keenable proxy (`https://saeedbzdev.cv/api/keenable.php?ep=search|fetch`, header `X-Neon-App`): keyed search for everyone, no key inside the APK. Settings → Web search → Advanced can point it at another URL.
  2. Your own Keenable API key (Settings → Web search, marked Recommended; Android Keystore) → `api.keenable.ai/v1/search` and `/v1/fetch` with `X-API-Key`.
  3. Keyless Keenable (`/v1/search/public`, `/v1/fetch/public`, `X-Keenable-Title: Neon Agent`; rate-limited per IP).
  4. Brave Search API / Tavily (only if you saved a key), then the free result pages: DuckDuckGo → DuckDuckGo lite → Mojeek → Startpage → Brave → Bing → a public SearXNG instance (rotating).
  Requests use realistic Chrome-on-Android headers (Accept-Language fa,en); 403/429, DuckDuckGo's 202 anomaly page and captcha pages count as blocked and the next engine is tried. Errors are one short line (e.g. "keenable-proxy rate limited").
- **fetch_url**: Keenable fetch first (clean Markdown of the page), then a direct GET with browser headers, redirects followed, Latin-1/UTF-8 charset decoding, and short errors (page not found, the site blocked the request, timed out, not a text page).
- **Attachments, easier to find and wider**: the + button in the composer is a clearly visible round button at the start edge (right in Persian). It opens a sheet: **Photos & gallery** (Android Photo Picker, several at once; older phones get the system image picker), **Camera** (one photo), **Files & documents** (system file picker, any type, several). Files are copied into `workspace/uploads/`.
  Word/PowerPoint/Excel/OpenDocument (docx, pptx, xlsx, odt…) text is extracted on the phone and sent to the model like PDF text; other binary files (zip, audio…) are attached with their path instead of being refused.
- **Artifacts you can open**: when the agent writes files (file_write, shell, generated images, MCP images), the reply ends with cards for them: a live preview for websites, the image itself, or the first lines of a note/code file, with **View** (full screen in the app), **Open with…**, **Share** and **Save to phone**.
  Websites are served from their own folder by a small server on the phone's loopback (127.0.0.1, random path per site), so relative CSS, JS and ES modules load; the full-screen view has reload and "view source"; links out open in the browser.
  Links in replies open in the browser, and workspace file paths written as `code` (e.g. `notes/menu.md`) open in the viewer.
- **MCP servers** (Settings → Connections → MCP servers): add / edit / remove servers with name, URL, auth header (Authorization sends `Bearer <token>`, or e.g. `X-API-Key`) and a token kept in the Android Keystore, an on/off switch, connection status with tool count, and a Test button.
  Streamable HTTP (JSON-RPC POST, JSON or SSE answers, `Mcp-Session-Id`, one automatic re-initialize on an expired session) with a fallback to the legacy HTTP+SSE transport. Each tool is offered to the agent as `mcp__<server>__<tool>` with its JSON schema; text and image results are supported (images are saved in `workspace/mcp/` and shown in the tool card). MCP tools ask before every use by default.
  **Keenable** is a one-tap preset (`https://api.keenable.ai/mcp`, `X-API-Key`); while the built-in web_search / fetch_url are on, its search and fetch tools are not offered twice.
- Chat: **copy button on code blocks** (with the language label, horizontally scrollable), **edit and resend** your last message, **rename** a chat (drawer: long-press or the ⋯ button on the open chat), and **Custom instructions & memory** in Settings → Agent (added to every chat's system prompt).

## [0.1.3] - 2026-12-23
- Attachments: a new button in the composer picks one or more files or photos (JPG/PNG/WebP images; PDF, TXT, MD, CSV, JSON and code files). They show as removable thumbnails/chips above the input and as thumbnails in the sent message (tap an image to view it full screen and save it to the phone).
- Attached files are copied into the app workspace (`uploads/`) and stored with the message. Images are downscaled on the phone (max 1600 px, ~1.5 MB) and sent to the model as OpenAI multimodal `image_url` parts (max 4 per message); text files are inlined with their name (clipped at 30,000 characters); PDF text is extracted on Android 15+ and is also readable through the file_read tool.
- If the model rejects images, the chat says clearly that this model can't see images instead of showing a raw error.
- New tool `generate_image` ("Generate image"): calls the chosen provider's OpenAI-compatible `/images/generations` endpoint, saves the PNG/JPEG in `workspace/images/` and shows it inside the tool card (tap for full screen + save to phone). Asks before every use by default, since images cost money.
- Settings → Image generation: choose which configured provider (its saved API key is used) and which image model.

## [0.1.2] - 2026-12-23
- Permissions: "Allow" now covers that tool for the rest of the chat, so the agent stops asking at every step.
- Permission sheet no longer shows the raw tool input; only the tool and its risk level.
- Includes 0.1.1: "Always allow" choice, read-only tools (web search, read page, files, date) run without asking, web search falls back to DDG lite and Bing.
- Signed with the same release key as 0.1.0; installs over it.

## [0.1.0] - 2026-12-23
First version.
- Persian (default, RTL) + English UI via gen-l10n ARB files, instant language switch (System / فارسی / English), per-language default system prompt.
- Streaming chat with Markdown, multiple local chats, copy / regenerate / stop.
- OpenAI-compatible providers with a priority key pool, automatic failover (429, 5xx, 401/403, network) and per-provider status.
- Presets: Inferaft, Fortytwo, Vaaya, OrcaRouter, OVH AI Endpoints (DeepSeek V4.1 Flash, free tiers).
- Agent loop with tool calling, max-steps setting, collapsible tool cards, per-tool permissions (allow / ask / never).
- Tools: web search, fetch URL, workspace files, SAF pick/save, shell, SSH, phone control (AccessibilityService), clipboard, date/time.
- Neon dark / AMOLED / light themes. No analytics or telemetry.
- Interaction design: glowing composer with send→stop morph, animated tool cards, permission bottom sheet with arming Allow for sensitive tools, swipe-to-delete chats with undo, sliding pill switches, lifted drag-reorder, haptics; full reduced-motion support (patterns studied from 21ar/open-ui guides, reference only).
