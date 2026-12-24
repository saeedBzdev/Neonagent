/// Shared web constants: browser headers, search key ids, private-URL and block detection.
library;


const _ua = 'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Mobile Safari/537.36';

/// Headers a current Chrome on Android sends for a page navigation. Search
/// pages that see a bare client (no Accept-Language, no client hints) answer
/// a bot check far more often.
const Map<String, String> kBrowserHeaders = {
  'User-Agent': _ua,
  'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
  'Accept-Language': 'fa,en;q=0.8',
  'Sec-CH-UA': '"Chromium";v="143", "Google Chrome";v="143", "Not.A/Brand";v="99"',
  'Sec-CH-UA-Mobile': '?1',
  'Sec-CH-UA-Platform': '"Android"',
  'Sec-Fetch-Dest': 'document',
  'Sec-Fetch-Mode': 'navigate',
  'Sec-Fetch-Site': 'none',
  'Sec-Fetch-User': '?1',
  'Upgrade-Insecure-Requests': '1',
};

/// Secure-storage ids of the optional search API keys (Settings → Web search).
const kKeenableKeyId = 'search:keenable';
const kBraveSearchKeyId = 'search:brave';
const kTavilyKeyId = 'search:tavily';

/// Neon Agent's own Keenable proxy: keyed Keenable search/fetch for every
/// user without a key inside the APK. `?ep=search` / `?ep=fetch`, POST with
/// Keenable's own JSON body; answers are Keenable's JSON passed through.
/// Settings → Web search → Advanced can point it elsewhere.
const kKeenableProxyUrl = 'https://saeedbzdev.cv/api/keenable.php';
const kKeenableApi = 'https://api.keenable.ai';
const kNeonAppHeader = {'X-Neon-App': 'neonagent'};
const kKeenableTitle = {'X-Keenable-Title': 'Neon Agent'};

/// Query / fragment keys that usually carry credentials or private ids.
final _sensitiveKey = RegExp(
  r'(^|[_\-.])(key|sig|auth|session|sess|sid|code|pass|pwd|jwt|bearer|access|otp|nonce|ticket|credential|credentials)($|[_\-.])|'
  r'token|secret|password|signature|apikey|api_key|accesskey|access_key',
  caseSensitive: false,
);

/// True when [u]'s query or fragment looks private (credential-like names,
/// or a long opaque value). Such URLs are fetched directly, never through
/// the Neon proxy or Keenable.
bool hasSensitiveParts(Uri u) {
  if (u.fragment.isNotEmpty && (u.fragment.contains('=') || u.fragment.length > 32)) return true;
  if (!u.hasQuery) return false;
  Map<String, List<String>> qp;
  try {
    qp = u.queryParametersAll;
  } catch (_) {
    return true;
  }
  for (final e in qp.entries) {
    if (_sensitiveKey.hasMatch(e.key)) return true;
    for (final v in e.value) {
      if (v.length >= 24 && RegExp(r'^[A-Za-z0-9_\-\.~%+/=]+$').hasMatch(v) && RegExp(r'\d').hasMatch(v)) return true;
    }
  }
  return false;
}

/// True when a search engine answered with a block instead of results:
/// 403/429 (and other non-200s), DuckDuckGo's 202 anomaly page, or a 200 that
/// is really a captcha / "verifying your browser" interstitial.
bool isBlockedResponse(int status, String body) {
  if (status != 200) return true;
  final head = (body.length > 6000 ? body.substring(0, 6000) : body).toLowerCase();
  return head.contains('captcha') ||
      head.contains('anomaly-modal') ||
      head.contains('verifying your browser') ||
      head.contains('anubis_challenge') ||
      head.contains('unusual traffic') ||
      head.contains('automated queries');
}

class SearchHit {
  final String title, url, snippet;
  SearchHit(this.title, this.url, this.snippet);
}

/// Collapses whitespace runs to single spaces and trims.
String cleanSpace(String? s) => (s ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
