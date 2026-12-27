/// "Neon Free": the built-in, keyless online defaults (Pollinations Classic).
///
/// Chat: `POST https://text.pollinations.ai/openai` (OpenAI-compatible,
/// streams SSE). Image: `GET https://image.pollinations.ai/prompt/{prompt}`
/// (model `sana`, at most 768 px). Checked 2026-12-27 from a server: one
/// reply / image every 45 s per network (HTTP 402 `FREE_LIMIT` with a
/// `Retry-After` header), and a chat request of at most 16,000 characters
/// counting messages and tools (HTTP 413 `PAYLOAD_TOO_LARGE`).
///
/// The service is an untrusted third party: it gets only the visible chat
/// text (no system prompt with memory, knowledge base or skills, no tool
/// list, no files or images, no API key). Prompts and images may be cached
/// publicly by the service.
library;

/// Preset id of the Neon Free chat provider (stored on its [ProviderConfig]).
const kNeonFreePresetId = 'neonfree';

/// Endpoint and models of the Neon Free chat provider.
const kNeonFreeChatBase = 'https://text.pollinations.ai/openai';
const kNeonFreeChatModel = 'openai-fast';
const kNeonFreeChatModels = ['openai-fast', 'openai'];
const kNeonFreeChatHost = 'text.pollinations.ai';

/// Image backend id used in Settings → Image generation for Neon Free.
const kNeonFreeImageId = 'neonfree-image';
const kNeonFreeImageHost = 'image.pollinations.ai';
const kNeonFreeImageModel = 'sana';
const kNeonFreeImageMaxSide = 768;

/// The image tool's name (the agent turns a Neon Free `[[image: …]]` line into it).
const kGenerateImageTool = 'generate_image';

/// Total characters the lean request may use (the service allows 16,000).
const kNeonFreeBudgetChars = 14000;

/// Seconds between replies the service allows per network.
const kNeonFreeIntervalSeconds = 45;

/// `ChatMessage.error` prefixes for Neon Free limits.
/// `free-limit\n<epoch ms when it may retry>\n<service text>`.
const kFreeLimitError = 'free-limit';

/// `free-too-long\n<service text>`.
const kFreeTooLongError = 'free-too-long';

/// The only system prompt Neon Free gets (never the user's memory, files,
/// knowledge base, skills or custom instructions).
const kNeonFreeSystemPrompt =
    'You are Neon Agent in free chat-only mode. You have no tools: you cannot browse, open files, run commands or act on the '
    'phone, so never claim you did. Answer helpfully and concisely in the language the user writes in. '
    'If the user asks you to create a picture, reply with exactly one line of the form [[image: <a detailed English description>]] '
    'and nothing else. If the user asks for actions that need tools (files, websites, the phone), explain briefly that this '
    'needs their own API provider (Custom in the model picker).';

/// Whether [host] is the Neon Free chat service.
bool isNeonFreeHost(String host) => host.toLowerCase() == kNeonFreeChatHost;

int _len(Object? content) {
  if (content is String) return content.length;
  if (content is List) {
    var n = 0;
    for (final p in content) {
      if (p is Map && p['text'] is String) n += (p['text'] as String).length;
    }
    return n;
  }
  return 0;
}

String _text(Object? content) {
  if (content is String) return content;
  if (content is List) {
    final b = StringBuffer();
    var images = 0;
    for (final p in content) {
      if (p is! Map) continue;
      if (p['type'] == 'text' && p['text'] is String) {
        if (b.isNotEmpty) b.write('\n');
        b.write(p['text']);
      } else if (p['type'] == 'image_url') {
        images++;
      }
    }
    if (images > 0) b.write('\n[$images image(s) not sent: the free chat cannot see images]');
    return b.toString();
  }
  return '';
}

/// Characters a wire request takes (message text only; the service counts
/// characters of messages and tools).
int wireChars(List<Map<String, dynamic>> wire) => wire.fold(0, (n, m) => n + _len(m['content']));

/// The lean request for Neon Free, from the normal wire [messages]: the
/// fixed [kNeonFreeSystemPrompt] instead of the app's system prompt, only
/// user / assistant text (tool calls, tool results and images left out,
/// provider extras dropped), oldest turns removed until it fits
/// [budgetChars]. The latest user message is always kept whole (if it
/// alone is too long, the service answers 413 and the user is told).
List<Map<String, dynamic>> neonFreeWire(List<Map<String, dynamic>> messages, {int budgetChars = kNeonFreeBudgetChars}) {
  final turns = <Map<String, dynamic>>[];
  for (final m in messages) {
    final role = m['role'];
    if (role != 'user' && role != 'assistant') continue;
    final t = _text(m['content']).trim();
    if (t.isEmpty) continue;
    turns.add({'role': role, 'content': t});
  }
  // Merge neighbours with the same role (a tool step leaves two assistant texts in a row).
  final merged = <Map<String, dynamic>>[];
  for (final t in turns) {
    if (merged.isNotEmpty && merged.last['role'] == t['role']) {
      merged.last['content'] = '${merged.last['content']}\n\n${t['content']}';
    } else {
      merged.add(t);
    }
  }
  final lastUser = merged.lastIndexWhere((m) => m['role'] == 'user');
  final kept = lastUser < 0 ? <Map<String, dynamic>>[] : merged.sublist(0, lastUser + 1);
  final system = {'role': 'system', 'content': kNeonFreeSystemPrompt};
  var total = kNeonFreeSystemPrompt.length + wireChars(kept);
  while (kept.length > 1 && total > budgetChars) {
    total -= _len(kept.first['content']);
    kept.removeAt(0);
  }
  // A conversation starts with the user.
  while (kept.length > 1 && kept.first['role'] != 'user') {
    kept.removeAt(0);
  }
  return [system, ...kept];
}

/// Which Neon Free limit an HTTP error means: [kFreeLimitError] for 402 /
/// 429 (one reply per 45 s), [kFreeTooLongError] for 413 or a
/// PAYLOAD_TOO_LARGE body, null for anything else.
String? neonFreeErrorKind(int status, String body) {
  if (status == 402 || status == 429) return kFreeLimitError;
  if (status == 413 || body.contains('PAYLOAD_TOO_LARGE')) return kFreeTooLongError;
  return null;
}

/// Seconds to wait after a free-limit answer: `Retry-After`, else the
/// "Retry after 44s" text, else 45; always 1–3600.
int neonFreeRetrySeconds(String? retryAfterHeader, String body) {
  final h = int.tryParse((retryAfterHeader ?? '').trim());
  if (h != null) return h.clamp(1, 3600);
  final m = RegExp(r'[Rr]etry after (\d+)\s*s').firstMatch(body);
  if (m != null) return int.parse(m.group(1)!).clamp(1, 3600);
  return kNeonFreeIntervalSeconds;
}

/// The `ChatMessage.error` for a free-limit answer at [now] waiting [seconds].
String freeLimitErrorText(DateTime now, int seconds, String detail) =>
    '$kFreeLimitError\n${now.add(Duration(seconds: seconds)).millisecondsSinceEpoch}\n$detail';

/// When the user may retry, from a [freeLimitErrorText] (null if malformed).
DateTime? freeLimitRetryAt(String error) {
  if (!error.startsWith(kFreeLimitError)) return null;
  final parts = error.split('\n');
  if (parts.length < 2) return null;
  final ms = int.tryParse(parts[1].trim());
  return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
}

/// Whole seconds left until [at] (never negative).
int secondsLeft(DateTime at, DateTime now) {
  final ms = at.difference(now).inMilliseconds;
  return ms <= 0 ? 0 : (ms / 1000).ceil();
}

final _agentWords = RegExp(
  r'\b(open|browse|visit|go to|website|web ?site|web ?page|fill|form|click|log ?in|sign ?in|download|upload|file|folder|'
  r'write a file|create a file|execute|run the command|shell|ssh|terminal|install|search the web|search online|'
  r'remind me|schedule|clipboard)\b|https?://|www\.|'
  r'(باز کن|برو به|سایت|وب‌سایت|وبسایت|صفحه وب|فرم|پر کن|کلیک|وارد شو|دانلود|آپلود|فایل|پوشه|ذخیره کن|اجرا کن|ترمینال|نصب|جستجو کن|سرچ|یادآوری|زمان‌بندی|کلیپ‌بورد|برنامه را)',
  caseSensitive: false,
);

/// Whether [text] reads like a request that needs tools (websites, files,
/// commands, the phone), so the free chat-only mode cannot do it.
bool looksLikeAgentTask(String text) => _agentWords.hasMatch(text);

final _imageMarker = RegExp(r'\[\[\s*image\s*:\s*([^\]]{3,1500})\]\]', caseSensitive: false);

/// The image prompt of a `[[image: …]]` line in a Neon Free answer, and the
/// answer without it; null when there is none.
({String prompt, String rest})? parseImageMarker(String content) {
  final m = _imageMarker.firstMatch(content);
  if (m == null) return null;
  final prompt = m.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (prompt.isEmpty) return null;
  final rest = content.replaceRange(m.start, m.end, '').trim();
  return (prompt: prompt, rest: rest);
}

/// Width and height for the free image service: the asked size scaled to
/// fit [kNeonFreeImageMaxSide], keeping the ratio, multiples of 8, at least 64.
(int, int) neonFreeImageSize(String size) {
  final m = RegExp(r'^(\d{2,5})x(\d{2,5})$').firstMatch(size.trim().toLowerCase());
  var w = m == null ? 1024 : int.parse(m.group(1)!);
  var h = m == null ? 1024 : int.parse(m.group(2)!);
  if (w <= 0 || h <= 0) w = h = 1024;
  final scale = kNeonFreeImageMaxSide / (w > h ? w : h);
  if (scale < 1) {
    w = (w * scale).floor();
    h = (h * scale).floor();
  }
  int fit(int v) => ((v ~/ 8) * 8).clamp(64, kNeonFreeImageMaxSide);
  return (fit(w), fit(h));
}

/// The free image request URL for [prompt] (cut to 900 characters).
Uri neonFreeImageUri(String prompt, String size, {int? seed}) {
  final p = prompt.length > 900 ? prompt.substring(0, 900) : prompt;
  final (w, h) = neonFreeImageSize(size);
  return Uri(
    scheme: 'https',
    host: kNeonFreeImageHost,
    pathSegments: ['prompt', p],
    queryParameters: {
      'width': '$w',
      'height': '$h',
      'model': kNeonFreeImageModel,
      'nologo': 'true',
      'seed': ?(seed?.toString()),
    },
  );
}
