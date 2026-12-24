/// Search across chat titles and message text (pure Dart, no I/O).
library;

import 'models.dart';

/// One search hit: the chat, where the query sits in its title (if there),
/// and a short excerpt of the first message that contains it.
class ChatHit {
  final Chat chat;
  final List<(int, int)> titleRanges;
  final String? snippet;
  final List<(int, int)> snippetRanges;
  const ChatHit({required this.chat, this.titleRanges = const [], this.snippet, this.snippetRanges = const []});
}

/// Folds a string for matching while keeping every index in place (1:1 per
/// UTF-16 unit): case, and the Arabic letters that often stand in for Persian
/// ones (ي ى → ی, ك → ک, ة → ه, أ إ آ → ا, Arabic-Indic and Persian digits → ASCII).
String foldForSearch(String s) {
  final b = StringBuffer();
  for (final r in s.codeUnits) {
    final c = switch (r) {
      0x064A || 0x0649 => 0x06CC, // ي ى → ی
      0x0643 => 0x06A9, // ك → ک
      0x0629 => 0x0647, // ة → ه
      0x0623 || 0x0625 || 0x0622 => 0x0627, // أ إ آ → ا
      >= 0x0660 && <= 0x0669 => r - 0x0660 + 0x30,
      >= 0x06F0 && <= 0x06F9 => r - 0x06F0 + 0x30,
      _ => r,
    };
    final ch = String.fromCharCode(c);
    final low = ch.toLowerCase();
    b.write(low.length == ch.length ? low : ch);
  }
  return b.toString();
}

/// Every non-overlapping occurrence of [q] (already folded) in [text].
List<(int, int)> matchRanges(String text, String q) {
  if (q.isEmpty) return const [];
  final f = foldForSearch(text);
  final out = <(int, int)>[];
  var i = f.indexOf(q);
  while (i >= 0) {
    out.add((i, i + q.length));
    i = f.indexOf(q, i + q.length);
  }
  return out;
}

/// Chats whose title or any message contains [query], pinned first, then the
/// most recently updated. At most [limit] hits; the snippet is about
/// [context] characters on each side of the first match in a message.
List<ChatHit> searchChats(Iterable<Chat> chats, String query, {int limit = 50, int context = 40}) {
  final q = foldForSearch(query.trim());
  if (q.isEmpty) return const [];
  final sorted = sortChats(chats);
  final hits = <ChatHit>[];
  for (final c in sorted) {
    if (hits.length >= limit) break;
    final tr = matchRanges(c.title, q);
    String? snip;
    var sr = const <(int, int)>[];
    for (final m in c.messages) {
      final text = m.content;
      if (text.isEmpty) continue;
      final at = foldForSearch(text).indexOf(q);
      if (at < 0) continue;
      final start = (at - context).clamp(0, text.length);
      final end = (at + q.length + context).clamp(0, text.length);
      final pre = start > 0 ? '…' : '';
      final body = text.substring(start, end).replaceAll('\n', ' ');
      snip = '$pre$body${end < text.length ? '…' : ''}';
      sr = matchRanges(snip, q);
      break;
    }
    if (tr.isEmpty && snip == null) continue;
    hits.add(ChatHit(chat: c, titleRanges: tr, snippet: snip, snippetRanges: sr));
  }
  return hits;
}

/// Pinned chats first (most recently pinned on top), then the rest by last update.
List<Chat> sortChats(Iterable<Chat> chats) => chats.toList()
  ..sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    if (a.pinned) return (b.pinnedAt ?? b.updatedAt).compareTo(a.pinnedAt ?? a.updatedAt);
    return b.updatedAt.compareTo(a.updatedAt);
  });
