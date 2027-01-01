import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' show sha256;
import 'package:http/http.dart' as http;

/// MCP OAuth 2.1 (spec 2025-03-26+): authorization-server metadata discovery
/// (`.well-known/oauth-authorization-server`, plus the protected-resource
/// metadata that points at it), RFC 7591 dynamic client registration and an
/// Authorization Code + PKCE (S256) flow that ends in the app's custom
/// scheme redirect (`neonagent://oauth/callback`). Only real endpoints the
/// server itself advertises are used — nothing is invented.
const kOAuthRedirectUri = 'neonagent://oauth/callback';

/// Secure-storage id of a connector's OAuth session (client id + refresh
/// token). The access token itself lives in the ordinary MCP token slot
/// (`mcpSecretId`) so the rest of the app sees one secret per server.
String mcpOAuthSecretId(String serverId) => 'mcp-oauth:$serverId';

/// What a server advertises about its OAuth authorization server.
class OAuthMetadata {
  final Uri authorizationEndpoint;
  final Uri tokenEndpoint;
  final Uri? registrationEndpoint;
  final List<String> scopes;
  const OAuthMetadata({
    required this.authorizationEndpoint,
    required this.tokenEndpoint,
    this.registrationEndpoint,
    this.scopes = const [],
  });
}

/// Queries the well-known OAuth metadata for an MCP endpoint's origin (and
/// its path, per the protected-resource indirection). Returns null when the
/// server does not advertise OAuth — the caller falls back to the documented
/// manual flow. Never throws.
Future<OAuthMetadata?> discoverOAuthMetadata(Uri serverUrl, {http.Client? client, Duration timeout = const Duration(seconds: 8)}) async {
  final own = client == null;
  final c = client ?? http.Client();
  final origin = Uri(scheme: serverUrl.scheme, host: serverUrl.host, port: serverUrl.hasPort ? serverUrl.port : null);
  // Path-aware candidates first (protected-resource metadata can name an
  // authorization server at another origin; spec: probe both the origin and
  // the endpoint path).
  final candidates = [
    origin.replace(path: '/.well-known/oauth-authorization-server'),
    origin.replace(path: '${serverUrl.path.isEmpty ? '' : serverUrl.path}/.well-known/oauth-authorization-server'),
  ];
  try {
    for (final u in candidates) {
      Map<String, dynamic>? j;
      try {
        final r = await c.get(u, headers: {'Accept': 'application/json'}).timeout(timeout);
        if (r.statusCode == 200) j = _jsonMap(r.body);
        if (j == null) continue;
        final m = _metadataFrom(j);
        if (m != null) return m;
      } catch (_) {
        continue;
      }
    }
    // Protected-resource metadata: the resource points at its authorization
    // server by URL (RFC 9728 / MCP 2025-06-18).
    for (final base in [origin, origin.replace(path: serverUrl.path.isEmpty ? '' : serverUrl.path)]) {
      try {
        final u = base.replace(path: '${base.path.isEmpty ? '' : base.path}/.well-known/oauth-protected-resource');
        final r = await c.get(u, headers: {'Accept': 'application/json'}).timeout(timeout);
        if (r.statusCode != 200) continue;
        final j = _jsonMap(r.body);
        final asUrl = j?['authorization_servers'] is List && (j!['authorization_servers'] as List).isNotEmpty
            ? (j['authorization_servers'] as List).first.toString()
            : null;
        if (asUrl == null || Uri.tryParse(asUrl) == null) continue;
        final asUri = Uri.parse(asUrl);
        final wellKnown = asUri.replace(
          path: '${asUri.path.isEmpty ? '' : asUri.path}/.well-known/oauth-authorization-server',
        );
        final r2 = await c.get(wellKnown, headers: {'Accept': 'application/json'}).timeout(timeout);
        if (r2.statusCode != 200) continue;
        final m = _metadataFrom(_jsonMap(r2.body) ?? const {});
        if (m != null) return m;
      } catch (_) {
        continue;
      }
    }
    return null;
  } finally {
    if (own) c.close();
  }
}

OAuthMetadata? _metadataFrom(Map<String, dynamic> j) {
  final auth = j['authorization_endpoint']?.toString();
  final tok = j['token_endpoint']?.toString();
  if (auth == null || tok == null) return null;
  final a = Uri.tryParse(auth);
  final t = Uri.tryParse(tok);
  if (a == null || t == null || !a.isScheme('https')) return null;
  final reg = j['registration_endpoint']?.toString();
  final regUri = reg == null ? null : Uri.tryParse(reg);
  return OAuthMetadata(
    authorizationEndpoint: a,
    tokenEndpoint: t,
    registrationEndpoint: (regUri != null && regUri.isScheme('https')) ? regUri : null,
    scopes: [for (final s in (j['scopes_supported'] as List? ?? const [])) s.toString()],
  );
}

Map<String, dynamic>? _jsonMap(String body) {
  try {
    final j = jsonDecode(body);
    return j is Map ? Map<String, dynamic>.from(j) : null;
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------- PKCE

String pkceVerifier([Random? rng]) {
  final r = rng ?? Random.secure();
  final bytes = List<int>.generate(48, (_) => r.nextInt(256));
  return base64Url.encode(bytes).replaceAll('=', '');
}

String pkceChallenge(String verifier) {
  final digest = sha256.convert(utf8.encode(verifier)).bytes;
  return base64Url.encode(digest).replaceAll('=', '');
}

// ---------------------------------------------------------------- client

/// RFC 7591 dynamic client registration. Returns the issued client_id.
/// Throws [OAuthError] on rejection.
Future<String> registerClient(OAuthMetadata m, String clientName, Uri redirectUri, {http.Client? client, Duration timeout = const Duration(seconds: 10)}) async {
  final reg = m.registrationEndpoint;
  if (reg == null) throw OAuthError('the server does not allow dynamic client registration');
  final c = client ?? http.Client();
  try {
    final r = await c
        .post(
          reg,
          headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
          body: jsonEncode({
            'client_name': clientName,
            'redirect_uris': [redirectUri.toString()],
            'grant_types': ['authorization_code', 'refresh_token'],
            'response_types': ['code'],
            'token_endpoint_auth_method': 'none',
          }),
        )
        .timeout(timeout);
    if (r.statusCode < 200 || r.statusCode >= 300) throw OAuthError('client registration failed (HTTP ${r.statusCode})');
    final j = _jsonMap(r.body);
    final id = j?['client_id']?.toString();
    if (id == null || id.isEmpty) throw OAuthError('client registration returned no client_id');
    return id;
  } on TimeoutException {
    throw OAuthError('client registration timed out');
  } finally {
    if (client == null) c.close();
  }
}

/// The authorization URL to open in the external browser.
Uri authorizeUrl(OAuthMetadata m, {required String clientId, required Uri redirectUri, required String verifier, required String state, List<String> scopes = const []}) {
  final all = scopes.isEmpty ? m.scopes : scopes;
  return m.authorizationEndpoint.replace(queryParameters: {
    'response_type': 'code',
    'client_id': clientId,
    'redirect_uri': redirectUri.toString(),
    'state': state,
    'code_challenge': pkceChallenge(verifier),
    'code_challenge_method': 'S256',
    if (all.isNotEmpty) 'scope': all.join(' '),
  });
}

/// Exchanges an authorization code for tokens. Returns the token response
/// (`access_token`, `refresh_token`, `expires_in`, …).
Future<Map<String, dynamic>> exchangeCode(OAuthMetadata m, {required String clientId, required Uri redirectUri, required String verifier, required String code, http.Client? client, Duration timeout = const Duration(seconds: 15)}) async {
  final c = client ?? http.Client();
  try {
    final r = await c
        .post(
          m.tokenEndpoint,
          headers: {'Content-Type': 'application/x-www-form-urlencoded', 'Accept': 'application/json'},
          body: {
            'grant_type': 'authorization_code',
            'code': code,
            'client_id': clientId,
            'redirect_uri': redirectUri.toString(),
            'code_verifier': verifier,
          },
        )
        .timeout(timeout);
    if (r.statusCode < 200 || r.statusCode >= 300) {
      final why = _jsonMap(r.body)?['error_description'] ?? _jsonMap(r.body)?['error'];
      throw OAuthError('token exchange failed (HTTP ${r.statusCode}${why != null ? ': $why' : ''})');
    }
    final j = _jsonMap(r.body);
    final at = j?['access_token']?.toString();
    if (at == null || at.isEmpty) throw OAuthError('token exchange returned no access_token');
    return j!;
  } on TimeoutException {
    throw OAuthError('token exchange timed out');
  } finally {
    if (client == null) c.close();
  }
}

/// The access token of a token response (also stored into the MCP secret slot).
String accessTokenOf(Map<String, dynamic> tokens) => tokens['access_token']?.toString() ?? '';

/// Compact serializable OAuth session (client id, verifier-less parts the app
/// needs to refresh later). Stored under [mcpOAuthSecretId].
Map<String, dynamic> oauthSessionJson({required String clientId, Map<String, dynamic> tokens = const {}, required String serverUrl}) => {
  'client_id': clientId,
  'server_url': serverUrl,
  if (tokens['refresh_token'] != null) 'refresh_token': tokens['refresh_token'],
  if (tokens['scope'] != null) 'scope': tokens['scope'],
};

// ---------------------------------------------------------------- redirect

/// Receives the OAuth redirect into the app. The Android intent-filter for
/// `neonagent://oauth/callback` makes the engine push the URI as a route; the
/// app shell forwards it here. Tests deliver a redirect directly.
class OAuthRedirect {
  static final Map<String, Completer<String>> _pending = {};

  /// Registers a wait for [state]. Cancel with the returned handle.
  static Future<String> waitFor(String state, {Duration timeout = const Duration(minutes: 10)}) {
    final old = _pending.remove(state);
    if (old != null && !old.isCompleted) old.completeError(OAuthError('superseded'));
    final c = Completer<String>();
    _pending[state] = c;
    return c.future.timeout(timeout, onTimeout: () {
      _pending.remove(state);
      throw OAuthError('sign-in timed out — no redirect from the browser');
    });
  }

  /// Delivers a callback URI (route string or parsed Uri). Returns true when
  /// a pending flow accepted it.
  static bool deliver(String uri) {
    final u = Uri.tryParse(uri);
    if (u == null) return false;
    if (u.scheme.toLowerCase() != 'neonagent' || u.host.toLowerCase() != 'oauth' || (u.path.isNotEmpty && u.path != '/callback')) return false;
    final state = u.queryParameters['state'];
    final code = u.queryParameters['code'];
    final err = u.queryParameters['error'];
    if (state == null) return false;
    final c = _pending.remove(state);
    if (c == null || c.isCompleted) return false;
    if (err != null && err.isNotEmpty) {
      c.completeError(OAuthError('authorization failed: $err'));
    } else if (code == null || code.isEmpty) {
      c.completeError(OAuthError('the redirect carried no authorization code'));
    } else {
      c.complete(code);
    }
    return true;
  }

  /// The route name the engine pushes for the app-link intent (see main.dart).
  static bool handleRoute(String route) {
    if (!route.contains('neonagent://')) return false;
    return deliver(route);
  }

  /// Drops a pending wait (user cancelled).
  static void cancel(String state) {
    _pending.remove(state)?.completeError(OAuthError('cancelled'));
  }
}

/// An OAuth step failed; [toString] is the user-visible message.
class OAuthError implements Exception {
  final String message;
  OAuthError(this.message);
  @override
  String toString() => message;
}
