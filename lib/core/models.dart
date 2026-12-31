import 'dart:convert';
import 'dart:math';

import 'llm/neon_auto.dart';
import 'llm/neon_free.dart';
import 'persona.dart';
import 'plan.dart';
import 'usage.dart';

String newId() {
  final r = Random.secure();
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  return '$t${List.generate(6, (_) => r.nextInt(36).toRadixString(36)).join()}';
}

enum ToolStatus { pending, running, done, denied, error }

/// One tool call requested by the model, plus what happened to it.
class ToolCallRec {
  final String id;
  final String name;
  String args; // raw JSON string as sent by the model
  ToolStatus status;
  String? result;

  /// Provider-specific data sent with the call (OpenAI-compat `extra_content`,
  /// e.g. Gemini's `{"google": {"thought_signature": …}}`). Echoed back unchanged.
  Map<String, dynamic>? extra;

  /// Live progress of a running long tool (not stored).
  String? progress;

  ToolCallRec({required this.id, required this.name, this.args = '', this.status = ToolStatus.pending, this.result, this.extra});

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'args': args,
    'status': status.name,
    'result': result,
    if (extra != null && extra!.isNotEmpty) 'extra': extra,
  };

  factory ToolCallRec.fromJson(Map<String, dynamic> j) => ToolCallRec(
    id: j['id'] as String,
    name: j['name'] as String,
    args: j['args'] as String? ?? '',
    status: ToolStatus.values.firstWhere((s) => s.name == j['status'], orElse: () => ToolStatus.error),
    result: j['result'] as String?,
    extra: j['extra'] is Map ? Map<String, dynamic>.from(j['extra'] as Map) : null,
  );

  /// Parsed arguments; an empty map if the model sent invalid JSON.
  Map<String, dynamic> get argMap {
    try {
      final v = jsonDecode(args.trim().isEmpty ? '{}' : args);
      return v is Map<String, dynamic> ? v : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}

/// A file the user attached to a message. The file itself is a copy inside
/// the app workspace (e.g. `uploads/…`); [path] is relative to the workspace.
class Attachment {
  final String path;
  final String name;
  final String mime;
  final String kind; // image | text | pdf | doc (docx/pptx/xlsx/odt, text extracted) | file (other binary)
  final int size;

  /// Extracted text of a PDF (a sidecar file in the workspace), if any.
  final String? textPath;

  const Attachment({required this.path, required this.name, this.mime = '', required this.kind, this.size = 0, this.textPath});

  bool get isImage => kind == 'image';

  Map<String, dynamic> toJson() => {
    'path': path,
    'name': name,
    'mime': mime,
    'kind': kind,
    'size': size,
    if (textPath != null) 'textPath': textPath,
  };

  factory Attachment.fromJson(Map<String, dynamic> j) => Attachment(
    path: j['path'] as String? ?? '',
    name: j['name'] as String? ?? '',
    mime: j['mime'] as String? ?? '',
    kind: j['kind'] as String? ?? 'text',
    size: (j['size'] as num?)?.toInt() ?? 0,
    textPath: j['textPath'] as String?,
  );
}

/// At most this many files (of which at most 4 images) per message.
const kMaxAttachments = 8;

const kImageExtensions = {'jpg', 'jpeg', 'png', 'webp'};
const kTextExtensions = {
  'txt',
  'md',
  'markdown',
  'csv',
  'tsv',
  'json',
  'jsonl',
  'xml',
  'yaml',
  'yml',
  'toml',
  'ini',
  'cfg',
  'conf',
  'log',
  'env',
  'html',
  'htm',
  'css',
  'scss',
  'js',
  'mjs',
  'cjs',
  'ts',
  'tsx',
  'jsx',
  'dart',
  'py',
  'java',
  'kt',
  'kts',
  'gradle',
  'c',
  'h',
  'cc',
  'cpp',
  'hpp',
  'cs',
  'go',
  'rs',
  'rb',
  'php',
  'swift',
  'm',
  'sh',
  'bash',
  'zsh',
  'ps1',
  'bat',
  'sql',
  'r',
  'lua',
  'pl',
  'scala',
  'vue',
  'svelte',
  'tex',
  'srt',
  'vtt',
  'properties',
  'gitignore',
  'dockerfile',
  'makefile',
};

/// image | pdf | text, or null when the file is not supported as an attachment.
/// [binary] is the native side's guess from the first bytes (NUL bytes found).
String? attachmentKind(String name, String? mime, {bool binary = false}) {
  final n = name.toLowerCase();
  final dot = n.lastIndexOf('.');
  final ext = dot >= 0 ? n.substring(dot + 1) : n;
  final m = (mime ?? '').toLowerCase();
  if (kImageExtensions.contains(ext) || m == 'image/jpeg' || m == 'image/png' || m == 'image/webp') return 'image';
  if (ext == 'pdf' || m == 'application/pdf') return 'pdf';
  if (binary) return null;
  if (kTextExtensions.contains(ext) || m.startsWith('text/') || m.contains('json') || m.contains('xml') || m.contains('yaml')) {
    return 'text';
  }
  // Unknown extension but no NUL bytes: plain text in practice (code files often come as octet-stream).
  return m.startsWith('image/') || m.startsWith('video/') || m.startsWith('audio/') ? null : 'text';
}

class ChatMessage {
  final String id;
  final String role; // user | assistant
  String content;
  String reasoning;
  final List<ToolCallRec> toolCalls;
  final List<Attachment> attachments;

  /// Workspace files the agent made in the turn this message ends (artifact cards).
  final List<String> artifacts;
  String? error;
  String? provider; // which provider answered

  /// Answered through Neon Auto ([provider] is the entry that answered).
  bool viaAuto;

  /// Neon Auto switched to another entry while answering (partial text dropped).
  bool autoSwitched;

  /// The user's providers whose key was refused while answering (Neon Auto turned them off).
  final List<String> keysOff;

  /// Message-level `extra_content` from the provider (e.g. a Gemini thought
  /// signature on a text turn). Echoed back unchanged.
  Map<String, dynamic>? extra;

  /// Tokens this model call used (one agent-loop step), as the provider
  /// reported them; null when it reported none (or for data saved before 0.1.9).
  TokenUsage? usage;

  /// The run's checklist (`plan_update`), kept on the turn's first assistant
  /// message. Null for messages without one (and all data before 0.1.9).
  AgentPlan? plan;

  /// Knowledge-base files given to the model for the turn this message ends
  /// (file names, shown as small chips).
  final List<String> kbRefs;
  final DateTime at;

  ChatMessage({
    String? id,
    required this.role,
    this.content = '',
    this.reasoning = '',
    List<ToolCallRec>? toolCalls,
    List<Attachment>? attachments,
    List<String>? artifacts,
    this.error,
    this.provider,
    this.viaAuto = false,
    this.autoSwitched = false,
    List<String>? keysOff,
    this.extra,
    this.usage,
    this.plan,
    List<String>? kbRefs,
    DateTime? at,
  }) : id = id ?? newId(),
       keysOff = keysOff ?? [],
       kbRefs = kbRefs ?? [],
       toolCalls = toolCalls ?? [],
       attachments = attachments ?? [],
       artifacts = artifacts ?? [],
       at = at ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role,
    'content': content,
    if (reasoning.isNotEmpty) 'reasoning': reasoning,
    if (toolCalls.isNotEmpty) 'toolCalls': toolCalls.map((t) => t.toJson()).toList(),
    if (attachments.isNotEmpty) 'attachments': attachments.map((a) => a.toJson()).toList(),
    if (artifacts.isNotEmpty) 'artifacts': artifacts,
    if (error != null) 'error': error,
    if (provider != null) 'provider': provider,
    if (viaAuto) 'viaAuto': true,
    if (autoSwitched) 'autoSwitched': true,
    if (keysOff.isNotEmpty) 'keysOff': keysOff,
    if (extra != null && extra!.isNotEmpty) 'extra': extra,
    if (usage != null && !usage!.isEmpty) 'usage': usage!.toJson(),
    if (plan != null && plan!.steps.isNotEmpty) 'plan': plan!.toJson(),
    if (kbRefs.isNotEmpty) 'kbRefs': kbRefs,
    'at': at.millisecondsSinceEpoch,
  };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id: j['id'] as String?,
    role: j['role'] as String,
    content: j['content'] as String? ?? '',
    reasoning: j['reasoning'] as String? ?? '',
    toolCalls: [for (final t in (j['toolCalls'] as List? ?? [])) ToolCallRec.fromJson(Map<String, dynamic>.from(t as Map))],
    attachments: [for (final a in (j['attachments'] as List? ?? [])) Attachment.fromJson(Map<String, dynamic>.from(a as Map))],
    artifacts: [for (final a in (j['artifacts'] as List? ?? [])) a.toString()],
    error: j['error'] as String?,
    provider: j['provider'] as String?,
    viaAuto: j['viaAuto'] == true,
    autoSwitched: j['autoSwitched'] == true,
    keysOff: [for (final k in (j['keysOff'] is List ? j['keysOff'] as List : const [])) if (k is String) k],
    extra: j['extra'] is Map ? Map<String, dynamic>.from(j['extra'] as Map) : null,
    usage: TokenUsage.fromJson(j['usage']),
    plan: AgentPlan.fromJson(j['plan']),
    kbRefs: [for (final r in (j['kbRefs'] is List ? j['kbRefs'] as List : const [])) r.toString()],
    at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int? ?? 0),
  );
}

class Chat {
  final String id;
  String title;
  final DateTime createdAt;
  DateTime updatedAt;
  final List<ChatMessage> messages;

  /// Kept at the top of the drawer; [pinnedAt] orders the pinned ones.
  bool pinned;
  DateTime? pinnedAt;

  /// Long-term memory is read (system prompt) and may be written (the
  /// `memory_save` tool) in this chat. Per chat; on by default.
  bool useMemory;

  /// A temporary (incognito) chat: lives only in RAM, is never written to
  /// Hive, never listed, searched or pinned, and never touches memory.
  /// Not serialized: a temporary chat cannot come back from storage.
  final bool temporary;

  /// The persona this chat runs with (data from before personas = Default).
  /// Changing it applies from the next message.
  String personaId;

  Chat({
    String? id,
    this.title = '',
    DateTime? createdAt,
    DateTime? updatedAt,
    List<ChatMessage>? messages,
    this.pinned = false,
    this.pinnedAt,
    this.useMemory = true,
    this.temporary = false,
    this.personaId = kDefaultPersonaId,
  })
    : id = id ?? newId(),
      createdAt = createdAt ?? DateTime.now(),
      updatedAt = updatedAt ?? DateTime.now(),
      messages = messages ?? [];

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
    'messages': messages.map((m) => m.toJson()).toList(),
    if (pinned) 'pinned': true,
    if (pinned && pinnedAt != null) 'pinnedAt': pinnedAt!.millisecondsSinceEpoch,
    if (!useMemory) 'useMemory': false,
    if (personaId != kDefaultPersonaId) 'personaId': personaId,
  };

  factory Chat.fromJson(Map<String, dynamic> j) => Chat(
    id: j['id'] as String,
    title: j['title'] as String? ?? '',
    createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int? ?? 0),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(j['updatedAt'] as int? ?? 0),
    messages: [for (final m in (j['messages'] as List? ?? [])) ChatMessage.fromJson(Map<String, dynamic>.from(m as Map))],
    pinned: j['pinned'] == true,
    pinnedAt: j['pinnedAt'] is int ? DateTime.fromMillisecondsSinceEpoch(j['pinnedAt'] as int) : null,
    useMemory: j['useMemory'] != false,
    personaId: j['personaId'] is String && (j['personaId'] as String).isNotEmpty ? j['personaId'] as String : kDefaultPersonaId,
  );

  /// Memory is read and written in this chat.
  bool get memoryOn => useMemory && !temporary;
}

/// An OpenAI-compatible endpoint. The API key is NOT part of this object:
/// it lives in secure storage under [ProviderConfig.id].
class ProviderConfig {
  final String id;
  String name;
  String baseUrl;
  String model;
  bool enabled;
  String? presetId;

  /// The host rejected `stream_options: {include_usage: true}` once, so it is
  /// no longer sent (cleared when the provider is edited).
  bool noStreamUsage;

  ProviderConfig({
    String? id,
    required this.name,
    required this.baseUrl,
    required this.model,
    this.enabled = true,
    this.presetId,
    this.noStreamUsage = false,
  }) : id = id ?? newId();

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'baseUrl': baseUrl,
    'model': model,
    'enabled': enabled,
    'presetId': presetId,
    if (noStreamUsage) 'noStreamUsage': true,
  };

  factory ProviderConfig.fromJson(Map<String, dynamic> j) => ProviderConfig(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    baseUrl: j['baseUrl'] as String? ?? '',
    model: j['model'] as String? ?? '',
    enabled: j['enabled'] as bool? ?? true,
    presetId: j['presetId'] as String?,
    noStreamUsage: j['noStreamUsage'] == true,
  );

  /// The model id as sent: trimmed, without zero-width characters or stray quotes.
  String get cleanModel => cleanConfigText(model);

  /// The built-in keyless Neon Free chat (Pollinations Classic): sent a lean,
  /// tool-less request without any API key (see neon_free.dart).
  bool get isNeonFree => presetId == kNeonFreePresetId || isNeonFreeHost(Uri.tryParse(cleanConfigText(baseUrl))?.host ?? '');

  /// The Neon Auto entry: not an endpoint itself, it routes each request
  /// over a chain of free providers (see neon_auto.dart).
  bool get isNeonAuto => presetId == kNeonAutoPresetId;

  /// True for Google's Gemini API hosts (AI Studio / Vertex OpenAI-compatible endpoints).
  bool get isGemini => isGeminiHost(Uri.tryParse(cleanConfigText(baseUrl))?.host ?? '');

  String get _trimmedBase {
    var b = cleanConfigText(baseUrl);
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    return b;
  }

  /// `<base>/chat/completions`, tolerant of a trailing slash or a pasted full path.
  Uri get chatUri {
    final b = _trimmedBase;
    if (b.endsWith('/chat/completions')) return Uri.parse(b);
    // Pollinations' OpenAI-compatible chat lives at `/openai` itself.
    if (isNeonFree && b.endsWith('/openai')) return Uri.parse(b);
    return Uri.parse('$b/chat/completions');
  }

  /// `<base>/images/generations`; a pasted chat URL has its `/chat/completions` stripped first.
  Uri get imagesUri {
    var b = _trimmedBase;
    if (b.endsWith('/images/generations')) return Uri.parse(b);
    if (b.endsWith('/chat/completions')) b = b.substring(0, b.length - '/chat/completions'.length);
    return Uri.parse('$b/images/generations');
  }

  /// `<base>/models` (OpenAI-compatible model list).
  Uri get modelsUri {
    var b = _trimmedBase;
    for (final tail in const ['/chat/completions', '/images/generations']) {
      if (b.endsWith(tail)) b = b.substring(0, b.length - tail.length);
    }
    return Uri.parse('$b/models');
  }

  /// Cleans the user-typed fields in place (called on save).
  void sanitize() {
    noStreamUsage = false; // edited: find out again whether the host takes stream_options
    name = name.trim();
    baseUrl = cleanConfigText(baseUrl);
    model = cleanConfigText(model);
  }
}

final _invisible = RegExp('[\u200B-\u200D\uFEFF\u2060\u00AD\u200E\u200F\u202A-\u202E]');
const _quotes = '"\'`\u201C\u201D\u2018\u2019\u00AB\u00BB';

/// Trims a pasted config value (model id, base URL, API key): removes
/// zero-width / BOM / bidi marks and quotes wrapped around it.
String cleanConfigText(String s) {
  var t = s.replaceAll(_invisible, '').trim();
  while (t.isNotEmpty && _quotes.contains(t[0])) {
    t = t.substring(1).trim();
  }
  while (t.isNotEmpty && _quotes.contains(t[t.length - 1])) {
    t = t.substring(0, t.length - 1).trim();
  }
  return t;
}

/// generativelanguage.googleapis.com (AI Studio) or a Vertex AI host.
bool isGeminiHost(String host) {
  final h = host.toLowerCase();
  return h == 'generativelanguage.googleapis.com' || h.endsWith('aiplatform.googleapis.com');
}

class ProviderPreset {
  final String id, name, baseUrl, model, docs;
  final bool keyOptional;

  /// Suggested chat models (chips in the provider sheet).
  final List<String> models;
  const ProviderPreset(this.id, this.name, this.baseUrl, this.model, this.docs, {this.keyOptional = false, this.models = const []});
}

/// Google AI Studio's OpenAI-compatible endpoint. Chat models checked
/// 2026-12-23 on ai.google.dev/gemini-api/docs/models.
const kGeminiPreset = ProviderPreset(
  'gemini',
  'Gemini',
  'https://generativelanguage.googleapis.com/v1beta/openai',
  'gemini-3.8-flash',
  'https://aistudio.google.com/api-keys',
  models: ['gemini-3.8-flash', 'gemini-3.6-flash', 'gemini-3.5-flash-lite', 'gemini-helium', 'gemini-4-neon'],
);

/// The built-in keyless chat (Pollinations Classic): no sign-up, one reply
/// every 45 s per network, chat only (see neon_free.dart).
const kNeonFreePreset = ProviderPreset(
  kNeonFreePresetId,
  'Neon Free',
  kNeonFreeChatBase,
  kNeonFreeChatModel,
  'https://pollinations.ai',
  keyOptional: true,
  models: kNeonFreeChatModels,
);

/// A fresh Neon Auto entry (the base URL is only informative: Neon Auto
/// never calls it directly).
ProviderConfig neonAutoProvider() => ProviderConfig(
  name: kNeonAutoName,
  baseUrl: kAutoBuiltins.first.baseUrl,
  model: 'auto',
  presetId: kNeonAutoPresetId,
);

/// A fresh Neon Free provider entry.
ProviderConfig neonFreeProvider() =>
    ProviderConfig(name: kNeonFreePreset.name, baseUrl: kNeonFreeChatBase, model: kNeonFreeChatModel, presetId: kNeonFreePresetId);

/// Hosts that give a free API key after sign-up (checked 2026-12-27 on each
/// provider's docs). Cloudflare needs the account id in the URL.
const kFreeKeyPresets = <ProviderPreset>[
  ProviderPreset(
    'cloudflare',
    'Cloudflare Workers AI',
    'https://api.cloudflare.com/client/v4/accounts/ACCOUNT_ID/ai/v1',
    '@cf/google/gemma-4-26b-a4b-it',
    'https://developers.cloudflare.com/workers-ai/configuration/open-ai-compatibility/',
    models: ['@cf/google/gemma-4-26b-a4b-it', '@cf/openai/gpt-oss-120b', '@cf/openai/gpt-oss-20b'],
  ),
  ProviderPreset(
    'groq',
    'Groq',
    'https://api.groq.com/openai/v1',
    'openai/gpt-oss-120b',
    'https://console.groq.com/keys',
    models: ['openai/gpt-oss-120b', 'openai/gpt-oss-20b', 'llama-3.3-70b-versatile', 'qwen/qwen3.8-27b'],
  ),
  ProviderPreset(
    'openrouter',
    'OpenRouter',
    'https://openrouter.ai/api/v1',
    'openrouter/free',
    'https://openrouter.ai/settings/keys',
    models: ['openrouter/free', 'google/gemma-4-31b-it:free', 'z-ai/glm-5.3:free', 'nvidia/nemotron-3.5-super-vl:free'],
  ),
];

/// Curated suggestions on the Providers screen: real providers with a free
/// tier or very low cost, so a user without a key can start somewhere. Each
/// one is a plain OpenAI-compatible base URL + key the pool already accepts
/// (BYOK: the key never leaves the device, there is no proxy). Benefit lines
/// live in l10n, keyed by id in providers_page.
const kSuggestedPresets = <ProviderPreset>[
  ProviderPreset(
    'gemini',
    'Gemini',
    'https://generativelanguage.googleapis.com/v1beta/openai',
    'gemini-2.5-flash',
    'https://aistudio.google.com/api-keys',
    models: ['gemini-2.5-flash', 'gemini-2.5-pro', 'gemini-3.8-flash', 'gemini-3.6-flash'],
  ),
  ProviderPreset(
    'groq',
    'Groq',
    'https://api.groq.com/openai/v1',
    'llama-3.3-70b-versatile',
    'https://console.groq.com',
    models: ['llama-3.3-70b-versatile', 'llama-3.1-8b-instant'],
  ),
  ProviderPreset(
    'deepseek',
    'DeepSeek',
    'https://api.deepseek.com/v1',
    'deepseek-chat',
    'https://platform.deepseek.com',
    models: ['deepseek-chat', 'deepseek-reasoner'],
  ),
  ProviderPreset(
    'openrouter',
    'OpenRouter',
    'https://openrouter.ai/api/v1',
    'openrouter/free',
    'https://openrouter.ai/settings/keys',
    models: ['openrouter/free', 'google/gemma-4-31b-it:free', 'z-ai/glm-5.3:free', 'nvidia/nemotron-3.5-super-vl:free'],
  ),
];

/// Model ids that are image or speech models, not chat models.
bool looksLikeNonChatModel(String model) {
  final m = model.toLowerCase();
  return m.contains('-image') || m.contains('tts') || m.contains('imagen') || m.contains('embedding');
}

/// Free DeepSeek V4.1 Flash hosts. Base URLs checked 2026-12-23 against each
/// provider's free-llm.com page / own docs; all stay editable in the app.
const kPresets = <ProviderPreset>[
  ProviderPreset('inferaft', 'Inferaft', 'https://inferaft.com/v1', 'deepseek-v4.1-flash', 'https://inferaft.com/'),
  ProviderPreset(
    'fortytwo',
    'Fortytwo',
    'https://api.fortytwo.network/v1',
    'deepseek/deepseek-v4.1-flash-1017:free',
    'https://docs.fortytwo.network',
  ),
  ProviderPreset('vaaya', 'Vaaya', 'https://vaaya.ai/api/llm/v1', 'deepseek/deepseek-v4.1-flash:free', 'https://vaaya.ai/free-llm-api'),
  ProviderPreset(
    'orcarouter',
    'OrcaRouter',
    'https://api.orcarouter.ai/v1',
    'deepseek/deepseek-v4.1-flash-1214-free',
    'https://www.orcarouter.ai/',
  ),
  ProviderPreset(
    'ovh',
    'OVH AI Endpoints',
    'https://oai.endpoints.kepler.ai.cloud.ovh.net/v1',
    'DeepSeek-V4.1-Flash-1017',
    'https://endpoints.ai.cloud.ovh.net/',
    keyOptional: true,
  ),
  kGeminiPreset,
  ...kFreeKeyPresets,
];

enum ToolPolicy { allow, ask, deny }

/// Screen-access tools removed in 0.1.6+9 (no Accessibility service any
/// more). Settings saved by older versions may still name them: they are
/// dropped on load. Older chats that called them load as plain history.
const kRemovedTools = {'phone_read_screen', 'phone_tap', 'phone_swipe', 'phone_type', 'phone_key'};

/// Tools that can change state on the phone or a server.
bool isHighRisk(String tool) =>
    tool == 'shell' ||
    tool == 'ssh_run' ||
    tool == 'file_write' ||
    tool == 'clipboard_write' ||
    tool.startsWith('phone_') ||
    tool.startsWith('mcp__');

/// Pseudo-tool asked about when `fetch_url` would reach a local address.
const kFetchLocalTool = 'fetch_url_local';

/// Tools whose approval is never remembered: no "in this chat" cache and no
/// "always allow". Every call is shown to the user with its exact arguments.
/// `memory_save` writes text that later chats treat as context: a prompt
/// injection must never get it saved silently.
/// `browser_submit` is the question asked before a browser click that may
/// submit a form, pay or send: always asked, never remembered.
bool needsFreshConsent(String tool) =>
    isHighRisk(tool) || tool.startsWith('phone_') || tool == kFetchLocalTool || tool == 'memory_save' || tool == 'browser_submit';

class SshHost {
  final String id;
  String label;
  String host;
  int port;
  String user;
  bool useKey; // private key instead of password (secret in secure storage)
  String? hostKeyFingerprint; // trust on first use

  SshHost({
    String? id,
    required this.label,
    required this.host,
    this.port = 22,
    required this.user,
    this.useKey = false,
    this.hostKeyFingerprint,
  }) : id = id ?? newId();

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'host': host,
    'port': port,
    'user': user,
    'useKey': useKey,
    'fp': hostKeyFingerprint,
  };

  factory SshHost.fromJson(Map<String, dynamic> j) => SshHost(
    id: j['id'] as String,
    label: j['label'] as String? ?? '',
    host: j['host'] as String? ?? '',
    port: j['port'] as int? ?? 22,
    user: j['user'] as String? ?? '',
    useKey: j['useKey'] as bool? ?? false,
    hostKeyFingerprint: j['fp'] as String?,
  );
}

/// Settings saved by 0.1.0–0.1.3 used neon | amoled | light (neon was the
/// default). The old default now follows the system; AMOLED maps to Black
/// (true #000), and Dark is the graphite dark theme.
String normalizeThemeSetting(String? v) => switch (v) {
  'light' => 'light',
  'dark' => 'dark',
  // 0.1.x saved the true-black theme as 'amoled'; 1.0 brings it back as 'black'.
  'black' || 'amoled' => 'black',
  _ => 'system',
};

class AppSettings {
  String language; // system | fa | en
  String theme; // system | light | dark | black
  int maxSteps;
  String systemPrompt; // empty = per-language default

  /// "Custom instructions / memory": facts and preferences added to every chat.
  String customInstructions;

  /// Advanced: another Keenable proxy URL (empty = the app's own).
  String searchProxyUrl;

  /// Send searches and page reads through the Neon proxy first (disclosed in Settings).
  bool useSearchProxy;
  Map<String, ToolPolicy> policies;

  /// Approved MCP tool fingerprints (sha256) by agent tool name.
  Map<String, String> mcpPins;

  /// Image generation: which configured provider (by id) and which model. Empty = off.
  String? imageProviderId;
  String imageModel;

  /// With no image provider picked: use the free keyless image service
  /// (Neon Free, Pollinations). Default on; the user can turn it off.
  bool imageNeonFree;

  /// Video generation (OpenAI-style `/videos`): provider id, model and the
  /// default clip length / size. Empty provider or model = off.
  String? videoProviderId;
  String videoModel;
  String videoSeconds;
  String videoSize;

  /// The Android 13+ notification permission was asked once already (first run).
  bool notifAsked;

  /// Optional app lock (Settings → Security). Off by default; device-local:
  /// never exported in a backup and kept as-is when one is restored.
  bool appLock;

  /// Seconds in the background before the app locks again (0 = immediately).
  int lockTimeout;

  /// FLAG_SECURE: blank in Recents, no screenshots. Device-local like [appLock].
  bool secureScreen;

  /// Show the token / cost line under replies (Settings → Usage & cost).
  bool showUsage;

  /// Neon Auto's chain choices (order, entries off, prefer own keys, privacy).
  NeonAutoSettings neonAuto;

  /// The user's per-model prices (USD per 1M tokens). Empty by default:
  /// without a price only tokens are shown, never a guessed cost.
  List<ModelPrice> prices;

  /// Keys of the device-local settings above.
  static const deviceLocalKeys = {'appLock', 'lockTimeout', 'secureScreen'};
  static const lockTimeouts = [0, 30, 60, 300];

  AppSettings({
    this.language = 'system',
    this.theme = 'system',
    this.maxSteps = 8,
    this.systemPrompt = '',
    this.customInstructions = '',
    this.searchProxyUrl = '',
    this.useSearchProxy = true,
    Map<String, ToolPolicy>? policies,
    this.imageProviderId,
    this.imageModel = '',
    this.imageNeonFree = true,
    this.videoProviderId,
    this.videoModel = '',
    this.videoSeconds = '8',
    this.videoSize = '1280x720',
    this.notifAsked = false,
    this.appLock = false,
    this.lockTimeout = 30,
    this.secureScreen = false,
    this.showUsage = true,
    List<ModelPrice>? prices,
    Map<String, String>? mcpPins,
    NeonAutoSettings? neonAuto,
  }) : neonAuto = neonAuto ?? NeonAutoSettings(),
       policies = policies ?? {},
       prices = prices ?? [],
       mcpPins = mcpPins ?? {};

  /// Read-only tools that neither read private data nor reach arbitrary
  /// URLs (`kb_search` only reads files the user pinned for the model)
  /// run without asking unless the user changed them; everything else
  /// (including `file_read` and `fetch_url`) asks first.
  /// `skill_load` only returns the text of a skill the user imported and
  /// enabled (labelled untrusted); it changes nothing.
  static const lowRiskTools = {'web_search', 'datetime', 'file_list', 'kb_search', 'skill_load'};

  /// The policy for [tool]. A stored "allow" never applies to a tool that
  /// [needsFreshConsent] (it may predate that rule): such tools always ask.
  ToolPolicy policyFor(String tool) {
    final p = policies[tool] ?? (lowRiskTools.contains(tool) ? ToolPolicy.allow : ToolPolicy.ask);
    return p == ToolPolicy.allow && needsFreshConsent(tool) ? ToolPolicy.ask : p;
  }

  Map<String, dynamic> toJson() => {
    'language': language,
    'theme': theme,
    'maxSteps': maxSteps,
    'systemPrompt': systemPrompt,
    if (customInstructions.isNotEmpty) 'customInstructions': customInstructions,
    if (searchProxyUrl.isNotEmpty) 'searchProxyUrl': searchProxyUrl,
    'useSearchProxy': useSearchProxy,
    'policies': policies.map((k, v) => MapEntry(k, v.name)),
    if (imageProviderId != null) 'imageProviderId': imageProviderId,
    'imageModel': imageModel,
    if (!imageNeonFree) 'imageNeonFree': false,
    if (videoProviderId != null) 'videoProviderId': videoProviderId,
    'videoModel': videoModel,
    'videoSeconds': videoSeconds,
    'videoSize': videoSize,
    if (mcpPins.isNotEmpty) 'mcpPins': mcpPins,
    if (notifAsked) 'notifAsked': true,
    if (appLock) 'appLock': true,
    'lockTimeout': lockTimeout,
    if (secureScreen) 'secureScreen': true,
    if (!showUsage) 'showUsage': false,
    if (prices.isNotEmpty) 'prices': [for (final p in prices) p.toJson()],
    if (neonAuto.toJson().isNotEmpty) 'neonAuto': neonAuto.toJson(),
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    language: j['language'] as String? ?? 'system',
    theme: normalizeThemeSetting(j['theme'] as String?),
    maxSteps: j['maxSteps'] as int? ?? 8,
    systemPrompt: j['systemPrompt'] as String? ?? '',
    customInstructions: j['customInstructions'] as String? ?? '',
    searchProxyUrl: j['searchProxyUrl'] as String? ?? '',
    useSearchProxy: j['useSearchProxy'] as bool? ?? true,
    policies: {
      for (final e in (j['policies'] as Map? ?? {}).entries)
        if (!kRemovedTools.contains(e.key))
          e.key as String: ToolPolicy.values.firstWhere((p) => p.name == e.value, orElse: () => ToolPolicy.ask),
    },
    imageProviderId: j['imageProviderId'] as String?,
    notifAsked: j['notifAsked'] == true,
    imageModel: j['imageModel'] as String? ?? '',
    imageNeonFree: j['imageNeonFree'] != false,
    videoProviderId: j['videoProviderId'] as String?,
    videoModel: j['videoModel'] as String? ?? '',
    videoSeconds: j['videoSeconds'] as String? ?? '8',
    videoSize: j['videoSize'] as String? ?? '1280x720',
    mcpPins: {for (final e in (j['mcpPins'] as Map? ?? {}).entries) e.key as String: e.value.toString()},
    appLock: j['appLock'] == true,
    lockTimeout: lockTimeouts.contains(j['lockTimeout']) ? j['lockTimeout'] as int : 30,
    secureScreen: j['secureScreen'] == true,
    showUsage: j['showUsage'] != false,
    neonAuto: NeonAutoSettings.fromJson(j['neonAuto']),
    prices: [
      for (final p in (j['prices'] is List ? j['prices'] as List : const []))
        ?ModelPrice.fromJson(p),
    ],
  );
}
