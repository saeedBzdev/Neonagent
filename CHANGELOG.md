# Changelog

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
- **Web search works on blocked networks**: realistic Chrome-on-Android headers (Accept-Language fa,en); 403/429, DuckDuckGo's 202 anomaly page and captcha / "verifying your browser" pages are treated as blocked and the next engine is tried.
  Keyless order: DuckDuckGo → DuckDuckGo lite → Mojeek → Startpage → Brave → Bing.
  Optional **Brave Search API** or **Tavily** key in Settings → Web search (stored in the Android Keystore); when set it is used first.
  When everything is blocked the tool says so in one line: "search blocked by all engines; add a search API key in Settings → Web search".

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
