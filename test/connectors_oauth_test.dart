// Connector '+' sign-in: real OAuth 2.1 discovery → PKCE authorization in the
// external browser → code exchange → verified MCP handshake → the green
// "Connection verified" popup. Fallback (no OAuth advertised) shows the
// compact manual step; failures stay as clear errors, never green.
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/connectors_catalog.dart';
import 'package:neonagent/core/mcp.dart';
import 'package:neonagent/core/mcp_oauth.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/main.dart' show kSupportedLocales;
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/connectors_page.dart';

const _oauthConnector = {
  'id': 'oauthy', 'name': 'OAuthy', 'desc_en': 'OAuth server', 'desc_fa': 'سرور اُاوث',
  'category_id': 'dev', 'url': 'https://oauthy.example/mcp', 'header_name': 'Authorization',
  'key_required': false, 'featured_rank': 1, 'icon_key': 'code', 'docs_url': 'https://oauthy.example/docs',
};

const _manualConnector = {
  'id': 'manualy', 'name': 'Manualy', 'desc_en': 'Key server', 'desc_fa': 'سرور کلید',
  'category_id': 'dev', 'url': 'https://manualy.example/mcp', 'header_name': 'Authorization',
  'key_required': true, 'featured_rank': 2, 'icon_key': 'code', 'docs_url': 'https://manualy.example',
};

Map<String, dynamic> _catalog({List<Map<String, dynamic>> items = const [_oauthConnector, _manualConnector]}) => {
  'version': 1,
  'categories': [
    {'id': 'featured', 'name_en': 'Featured', 'name_fa': 'منتخب', 'icon': 'star'},
    {'id': 'dev', 'name_en': 'Developer', 'name_fa': 'توسعه', 'icon': 'terminal'},
  ],
  'connectors': items,
};

/// Requests the fake OAuth / MCP server saw, and URLs the app tried to open.
final List<http.Request> _oauthSeen = [];
final List<http.Request> _mcpSeen = [];
final List<String> _launched = [];
const kAccessToken = 'at-1234567890';
var _tokenEndpointStatus = 200;

Future<http.Response> _handler(http.Request req) async {
  if (req.url.host == 'oauthy.example') {
    final body = utf8.decode(req.bodyBytes);
    if (req.url.path == '/mcp') {
      _mcpSeen.add(req);
      final call = jsonDecode(body) as Map<String, dynamic>;
      final result = switch (call['method']) {
        'initialize' => {'serverInfo': {'name': 'Fake OAuthy'}, 'capabilities': {}},
        'tools/list' => {'tools': [{'name': 'echo', 'description': 'echoes', 'inputSchema': {'type': 'object'}}]},
        _ => <String, dynamic>{},
      };
      return http.Response(
        jsonEncode({'jsonrpc': '2.0', 'id': call['id'], 'result': result}),
        200,
        headers: {'content-type': 'application/json', 'mcp-session-id': 's1'},
      );
    }
    _oauthSeen.add(req);
    switch (req.url.path) {
      case '/.well-known/oauth-authorization-server':
        return http.Response(
          jsonEncode({
            'issuer': 'https://oauthy.example',
            'authorization_endpoint': 'https://oauthy.example/authorize',
            'token_endpoint': 'https://oauthy.example/token',
            'registration_endpoint': 'https://oauthy.example/register',
            'scopes_supported': ['mcp'],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      case '/register':
        final j = jsonDecode(body) as Map<String, dynamic>;
        expect(j['redirect_uris'], [kOAuthRedirectUri]);
        expect(j['grant_types'], contains('authorization_code'));
        return http.Response(jsonEncode({'client_id': 'client-abc'}), 201, headers: {'content-type': 'application/json'});
      case '/token':
        if (_tokenEndpointStatus != 200) {
          return http.Response('{"error":"invalid_grant"}', _tokenEndpointStatus, headers: {'content-type': 'application/json'});
        }
        final form = Uri(query: body).queryParameters;
        expect(form['grant_type'], 'authorization_code');
        expect(form['client_id'], 'client-abc');
        expect(form['code'], isNotEmpty);
        expect(form['redirect_uri'], kOAuthRedirectUri);
        expect(form['code_verifier'], isNotEmpty);
        return http.Response(
          jsonEncode({'access_token': kAccessToken, 'token_type': 'Bearer', 'refresh_token': 'rt-1', 'scope': 'mcp'}),
          200,
          headers: {'content-type': 'application/json'},
        );
    }
  }
  return http.Response('not found', 404);
}

/// Created once in [main]'s real async zone: Hive / file IO cannot run
/// inside a testWidgets FakeAsync zone.
late AppState _state;
http.Client? _client;
late MockClient _mock;

Future<void> _pumpPage(WidgetTester t, AppState state) async {
    await t.pumpWidget(MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: kSupportedLocales,
    home: ConnectorsPage(state: state),
  ));
  await t.pumpAndSettle();
}

/// Lets the sheet run its async discovery/registration/exchange steps.
Future<void> _settle(WidgetTester t, {int steps = 8}) async {
  for (var i = 0; i < steps; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 30));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    AppState.persistHook = (k, v) async {}; // Hive file IO cannot run in a FakeAsync zone
    _mock = MockClient(_handler);
    _client = _mock;
    _state = AppState(secrets: MemorySecretStore(), httpClient: () => _client!);
    await _state.init(Directory.systemTemp.createTempSync('na_oauth').path);
    _state.connectors.injectCatalog(ConnectorsCatalog.fromJson(_catalog()));
  });

  setUp(() {
    _oauthSeen.clear();
    _mcpSeen.clear();
    _launched.clear();
    _tokenEndpointStatus = 200;
    _state.mcpServers.clear();
    _state.mcp.resetForTests();
    // url_launcher: record every launch and accept it.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        if (call.method == 'launch') {
          _launched.add((call.arguments as Map)['url'] as String);
          return true;
        }
        return null;
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      null,
    );
  });

  group('OAuth sign-in path', () {
    testWidgets('discovery → registration → browser → code exchange → verified popup', (t) async {
      final state = _state;
      await _pumpPage(t, state);

      await t.tap(find.text('OAuthy'));
      await _settle(t, steps: 4);

      // Discovery + dynamic registration happened against real metadata.
      expect(_oauthSeen.map((r) => r.url.path), contains('/.well-known/oauth-authorization-server'));
      expect(_oauthSeen.map((r) => r.url.path), contains('/register'));
      // The sign-in sheet is up, waiting on the browser.
      expect(find.byKey(const ValueKey('oauth-signin-title')), findsOneWidget);

      // The browser got the authorization URL with PKCE + state.
      final authUrl = Uri.parse(_launched.single);
      expect(authUrl.toString(), startsWith('https://oauthy.example/authorize'));
      expect(authUrl.queryParameters['response_type'], 'code');
      expect(authUrl.queryParameters['client_id'], 'client-abc');
      expect(authUrl.queryParameters['redirect_uri'], kOAuthRedirectUri);
      expect(authUrl.queryParameters['code_challenge_method'], 'S256');
      expect(authUrl.queryParameters['state'], isNotEmpty);

      // The redirect returns the way the app link does.
      expect(
        OAuthRedirect.deliver('neonagent://oauth/callback?code=auth-code-1&state=${authUrl.queryParameters['state']}'),
        isTrue,
      );
      await _settle(t);
      // A real handshake happened and tokens are stored as secrets.
      expect(_mcpSeen.map((r) => r.url.path), contains('/mcp'));
      expect(state.mcpServers, isNotEmpty);
      expect(await state.secrets.read(mcpSecretId(state.mcpServers.first.id)), kAccessToken);
      // The green popup only now: verified handshake → automatic dialog.
      expect(find.byKey(const ValueKey('oauth-verified-check')), findsOneWidget);
      expect(find.text('Connection verified'), findsOneWidget);
      await t.tap(find.text('Done'));
      await t.pumpAndSettle();
      // The tile itself shows the real connected state.
      expect(find.byKey(const ValueKey('connector-connected')), findsOneWidget);
    });

    testWidgets('denied authorization → clear error, never green', (t) async {
      final state = _state;
      await _pumpPage(t, state);
      await t.tap(find.text('OAuthy'));
      await _settle(t, steps: 4);
      expect(find.byKey(const ValueKey('oauth-signin-title')), findsOneWidget);
      final stateParam = Uri.parse(_launched.single).queryParameters['state']!;
      expect(OAuthRedirect.deliver('neonagent://oauth/callback?error=access_denied&error_description=denied&state=$stateParam'), isTrue);
      await _settle(t);
      expect(find.byKey(const ValueKey('connector-error-box')), findsOneWidget);
      expect(find.byKey(const ValueKey('oauth-verified-check')), findsNothing);
      expect(find.byKey(const ValueKey('connector-connected')), findsNothing);
      expect(state.mcpServers, isEmpty);
    });

    testWidgets('token exchange failure → clear error, server not left half-added', (t) async {
      _tokenEndpointStatus = 400;
      final state = _state;
      await _pumpPage(t, state);
      await t.tap(find.text('OAuthy'));
      await _settle(t, steps: 4);
      final stateParam = Uri.parse(_launched.single).queryParameters['state']!;
      expect(OAuthRedirect.deliver('neonagent://oauth/callback?code=auth-code-1&state=$stateParam'), isTrue);
      await _settle(t);
      expect(find.byKey(const ValueKey('connector-error-box')), findsOneWidget);
      expect(find.byKey(const ValueKey('oauth-verified-check')), findsNothing);
      expect(state.mcpServers, isEmpty);
    });
  });

  group('Fallback (no OAuth advertised)', () {
    testWidgets('the compact manual step with the documented site opens', (t) async {
      final state = _state;
      await _pumpPage(t, state);
      await t.tap(find.text('Manualy'));
      await _settle(t);
      // No OAuth metadata for manualy.example → the manual endpoint+key step.
      expect(find.byKey(const ValueKey('oauth-signin-title')), findsNothing);
      expect(find.byKey(const ValueKey('connector-verify')), findsOneWidget);
      expect(find.text('Open site & get key'), findsOneWidget);
      // No key stored, no green check anywhere.
      expect(find.byKey(const ValueKey('connector-connected')), findsNothing);
    });
  });
}
