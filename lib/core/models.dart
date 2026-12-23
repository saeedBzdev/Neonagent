import 'dart:convert';
import 'dart:math';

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

  ToolCallRec({required this.id, required this.name, this.args = '', this.status = ToolStatus.pending, this.result});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'args': args, 'status': status.name, 'result': result};

  factory ToolCallRec.fromJson(Map<String, dynamic> j) => ToolCallRec(
    id: j['id'] as String,
    name: j['name'] as String,
    args: j['args'] as String? ?? '',
    status: ToolStatus.values.firstWhere((s) => s.name == j['status'], orElse: () => ToolStatus.error),
    result: j['result'] as String?,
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
    DateTime? at,
  }) : id = id ?? newId(),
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
    at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int? ?? 0),
  );
}

class Chat {
  final String id;
  String title;
  final DateTime createdAt;
  DateTime updatedAt;
  final List<ChatMessage> messages;

  Chat({String? id, this.title = '', DateTime? createdAt, DateTime? updatedAt, List<ChatMessage>? messages})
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
  };

  factory Chat.fromJson(Map<String, dynamic> j) => Chat(
    id: j['id'] as String,
    title: j['title'] as String? ?? '',
    createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int? ?? 0),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(j['updatedAt'] as int? ?? 0),
    messages: [for (final m in (j['messages'] as List? ?? [])) ChatMessage.fromJson(Map<String, dynamic>.from(m as Map))],
  );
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

  ProviderConfig({String? id, required this.name, required this.baseUrl, required this.model, this.enabled = true, this.presetId})
    : id = id ?? newId();

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'baseUrl': baseUrl, 'model': model, 'enabled': enabled, 'presetId': presetId};

  factory ProviderConfig.fromJson(Map<String, dynamic> j) => ProviderConfig(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    baseUrl: j['baseUrl'] as String? ?? '',
    model: j['model'] as String? ?? '',
    enabled: j['enabled'] as bool? ?? true,
    presetId: j['presetId'] as String?,
  );

  String get _trimmedBase {
    var b = baseUrl.trim();
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    return b;
  }

  /// `<base>/chat/completions`, tolerant of a trailing slash or a pasted full path.
  Uri get chatUri {
    final b = _trimmedBase;
    if (b.endsWith('/chat/completions')) return Uri.parse(b);
    return Uri.parse('$b/chat/completions');
  }

  /// `<base>/images/generations`; a pasted chat URL has its `/chat/completions` stripped first.
  Uri get imagesUri {
    var b = _trimmedBase;
    if (b.endsWith('/images/generations')) return Uri.parse(b);
    if (b.endsWith('/chat/completions')) b = b.substring(0, b.length - '/chat/completions'.length);
    return Uri.parse('$b/images/generations');
  }
}

class ProviderPreset {
  final String id, name, baseUrl, model, docs;
  final bool keyOptional;
  const ProviderPreset(this.id, this.name, this.baseUrl, this.model, this.docs, {this.keyOptional = false});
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
];

enum ToolPolicy { allow, ask, deny }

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

/// Package names (or parts of them) phone control refuses to touch.
/// Bank, wallet, 2FA/authenticator and email apps only. User-editable.
const kDefaultDenyList = <String>[
  'bank',
  'wallet',
  'authenticator',
  'authy',
  'otp',
  '2fa',
  'aegis',
  'mail',
  'com.google.android.gm',
  'com.microsoft.office.outlook',
  'io.metamask',
  'com.wallet.crypto.trustapp',
  'com.coinbase.android',
  'com.binance.dev',
  'com.paypal.android.p2pmobile',
];

bool isDenied(String pkg, List<String> deny) {
  final p = pkg.toLowerCase();
  if (p.isEmpty) return false;
  return deny.any((d) => d.trim().isNotEmpty && p.contains(d.trim().toLowerCase()));
}

/// Settings saved by 0.1.0–0.1.3 used neon | amoled | light (neon was the
/// default). The old default now follows the system; AMOLED was already
/// black, which is what Dark is now.
String normalizeThemeSetting(String? v) => switch (v) {
  'light' => 'light',
  'dark' || 'amoled' => 'dark',
  _ => 'system',
};

class AppSettings {
  String language; // system | fa | en
  String theme; // system | light | dark
  int maxSteps;
  String systemPrompt; // empty = per-language default

  /// "Custom instructions / memory": facts and preferences added to every chat.
  String customInstructions;

  /// Advanced: another Keenable proxy URL (empty = the app's own).
  String searchProxyUrl;
  Map<String, ToolPolicy> policies;
  List<String> denyList;

  /// Image generation: which configured provider (by id) and which model. Empty = off.
  String? imageProviderId;
  String imageModel;

  AppSettings({
    this.language = 'system',
    this.theme = 'system',
    this.maxSteps = 8,
    this.systemPrompt = '',
    this.customInstructions = '',
    this.searchProxyUrl = '',
    Map<String, ToolPolicy>? policies,
    List<String>? denyList,
    this.imageProviderId,
    this.imageModel = '',
  }) : policies = policies ?? {},
       denyList = denyList ?? List.of(kDefaultDenyList);

  /// Read-only tools run without asking unless the user changed them;
  /// everything else asks first.
  static const lowRiskTools = {'web_search', 'fetch_url', 'datetime', 'file_list', 'file_read'};

  ToolPolicy policyFor(String tool) => policies[tool] ?? (lowRiskTools.contains(tool) ? ToolPolicy.allow : ToolPolicy.ask);

  Map<String, dynamic> toJson() => {
    'language': language,
    'theme': theme,
    'maxSteps': maxSteps,
    'systemPrompt': systemPrompt,
    if (customInstructions.isNotEmpty) 'customInstructions': customInstructions,
    if (searchProxyUrl.isNotEmpty) 'searchProxyUrl': searchProxyUrl,
    'policies': policies.map((k, v) => MapEntry(k, v.name)),
    'denyList': denyList,
    if (imageProviderId != null) 'imageProviderId': imageProviderId,
    'imageModel': imageModel,
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    language: j['language'] as String? ?? 'system',
    theme: normalizeThemeSetting(j['theme'] as String?),
    maxSteps: j['maxSteps'] as int? ?? 8,
    systemPrompt: j['systemPrompt'] as String? ?? '',
    customInstructions: j['customInstructions'] as String? ?? '',
    searchProxyUrl: j['searchProxyUrl'] as String? ?? '',
    policies: {
      for (final e in (j['policies'] as Map? ?? {}).entries)
        e.key as String: ToolPolicy.values.firstWhere((p) => p.name == e.value, orElse: () => ToolPolicy.ask),
    },
    denyList: (j['denyList'] as List?)?.cast<String>(),
    imageProviderId: j['imageProviderId'] as String?,
    imageModel: j['imageModel'] as String? ?? '',
  );
}
