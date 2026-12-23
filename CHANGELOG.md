# Changelog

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
