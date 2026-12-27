// 1.0.0: Neon Auto — on-device router over free providers (chain selection,
// quotas, cooldowns, error rules, sticky entry, privacy filter, failover).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:neonagent/core/app_state.dart';
import 'package:neonagent/core/llm.dart';
import 'package:neonagent/core/models.dart';
import 'package:neonagent/core/secrets.dart';
import 'package:neonagent/l10n/app_localizations.dart';
import 'package:neonagent/ui/chat/message_widgets.dart';
import 'package:neonagent/ui/chat/model_picker.dart';
import 'package:neonagent/ui/settings/neon_auto_page.dart';
import 'package:neonagent/ui/theme.dart';

Directory tempDir() {
  final d = Directory.systemTemp.createTempSync('na_p18');
  addTearDown(() async {
    await Hive.close();
    try {
      d.deleteSync(recursive: true);
    } catch (_) {}
  });
  return d;
}

http.StreamedResponse sse(List<Map<String, dynamic>> chunks, {bool done = true}) {
  final body = '${chunks.map((c) => 'data: ${jsonEncode(c)}\n\n').join()}${done ? 'data: [DONE]\n\n' : ''}';
  return http.StreamedResponse(Stream.value(utf8.encode(body)), 200, headers: {'content-type': 'text/event-stream'});
}

http.StreamedResponse err(int status, String body, {Map<String, String> headers = const {}}) =>
    http.StreamedResponse(Stream.value(utf8.encode(body)), status, headers: headers);

Map<String, dynamic> text(String t) => {
  'choices': [
    {
      'delta': {'content': t},
    },
  ],
};

final kilo = kAutoBuiltins.firstWhere((e) => e.id == kAutoKilo);
final flm = kAutoBuiltins.firstWhere((e) => e.id == kAutoFlm);
final poll = kAutoBuiltins.firstWhere((e) => e.id == kAutoPollinations);
final groq = userAutoEntry(id: 'g', name: 'Groq', baseUrl: 'https://api.groq.com/openai/v1', model: 'm');
final gemini = userAutoEntry(id: 'gm', name: 'Gemini', baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai', model: 'm', gemini: true);

int? ms(DateTime? d) => d?.millisecondsSinceEpoch;

List<String> ids(Iterable<AutoEntry> es) => [for (final e in es) e.id];

void main() {
  final t0 = DateTime.utc(2026, 12, 27, 10);

  group('chain order', () {
    test('built-ins only by default; own keys first when they exist (prefer own on by default)', () {
      expect(ids(orderedChain([], NeonAutoSettings())), [kAutoKilo, kAutoFlm, kAutoPollinations]);
      expect(ids(orderedChain([groq], NeonAutoSettings())), ['g', kAutoKilo, kAutoFlm, kAutoPollinations]);
      expect(ids(orderedChain([groq], NeonAutoSettings(preferOwn: false))), [kAutoKilo, kAutoFlm, kAutoPollinations, 'g']);
    });

    test('a saved order wins; a new own provider still goes in front when preferring own keys', () {
      final s = NeonAutoSettings(order: [kAutoFlm, kAutoKilo, kAutoPollinations]);
      expect(ids(orderedChain([], s)), [kAutoFlm, kAutoKilo, kAutoPollinations]);
      expect(ids(orderedChain([groq], s)), ['g', kAutoFlm, kAutoKilo, kAutoPollinations]);
      s.preferOwn = false;
      expect(ids(orderedChain([groq], s)), [kAutoFlm, kAutoKilo, kAutoPollinations, 'g']);
    });

    test('settings round-trip through JSON (and AppSettings)', () {
      final s = NeonAutoSettings(order: ['a', 'b'], off: {'flm'}, preferOwn: false, privateOnly: true);
      final back = NeonAutoSettings.fromJson(jsonDecode(jsonEncode(s.toJson())));
      expect(back.order, ['a', 'b']);
      expect(back.off, {'flm'});
      expect(back.preferOwn, isFalse);
      expect(back.privateOnly, isTrue);
      final app = AppSettings(neonAuto: s);
      expect(AppSettings.fromJson(jsonDecode(jsonEncode(app.toJson())) as Map<String, dynamic>).neonAuto.privateOnly, isTrue);
      expect(AppSettings().toJson().containsKey('neonAuto'), isFalse, reason: 'defaults are not written');
    });
  });

  group('selection filters', () {
    final chain = [groq, kilo, flm, poll];

    test('plain chat: everything ready, in order', () {
      final p = pickEntries(chain: chain, usage: {}, needs: const AutoNeeds(), now: t0);
      expect(ids(p.entries), ['g', kAutoKilo, kAutoFlm, kAutoPollinations]);
      expect(p.blocked, isNull);
    });

    test('tools required: chat-only Pollinations is left out', () {
      final p = pickEntries(chain: chain, usage: {}, needs: const AutoNeeds(toolsOffered: true, toolsRequired: true), now: t0);
      expect(ids(p.entries), ['g', kAutoKilo, kAutoFlm]);
      final none = pickEntries(chain: [poll], usage: {}, needs: const AutoNeeds(toolsOffered: true, toolsRequired: true), now: t0);
      expect(none.blocked, AutoBlock.tools);
    });

    test('images: only entries that see images', () {
      final p = pickEntries(chain: chain, usage: {}, needs: const AutoNeeds(vision: true), now: t0);
      expect(ids(p.entries), ['g']);
      expect(pickEntries(chain: [kilo, flm, poll], usage: {}, needs: const AutoNeeds(vision: true), now: t0).blocked, AutoBlock.vision);
    });

    test('privacy: "may keep data" entries (keyless and Gemini free) are skipped', () {
      final p = pickEntries(chain: [gemini, ...chain], usage: {}, needs: const AutoNeeds(), now: t0, privateOnly: true);
      expect(ids(p.entries), ['g']);
      expect(pickEntries(chain: [kilo, flm, poll, gemini], usage: {}, needs: const AutoNeeds(), now: t0, privateOnly: true).blocked, AutoBlock.private);
    });

    test('entries the user turned off and refused keys are skipped; all off says so', () {
      final p = pickEntries(chain: chain, usage: {'g': AutoUsage(keyOff: true)}, needs: const AutoNeeds(), now: t0, off: {kAutoKilo});
      expect(ids(p.entries), [kAutoFlm, kAutoPollinations]);
      expect(pickEntries(chain: [kilo], usage: {}, needs: const AutoNeeds(), now: t0, off: {kAutoKilo}).blocked, AutoBlock.none);
    });

    test('resting entries are skipped; all resting = busy with the soonest time', () {
      final u = {
        kAutoKilo: AutoUsage(restUntil: t0.add(const Duration(minutes: 5)).millisecondsSinceEpoch),
        kAutoFlm: AutoUsage(restUntil: t0.add(const Duration(minutes: 2)).millisecondsSinceEpoch),
      };
      final p = pickEntries(chain: [kilo, flm], usage: u, needs: const AutoNeeds(), now: t0);
      expect(p.entries, isEmpty);
      expect(p.blocked, AutoBlock.busy);
      expect(ms(p.retryAt), ms(t0.add(const Duration(minutes: 2))));
      expect(ids(pickEntries(chain: [kilo, flm], usage: u, needs: const AutoNeeds(), now: t0.add(const Duration(minutes: 3))).entries), [kAutoFlm]);
    });

    test('sticky entry goes first while it qualifies; excluded entries are not picked again', () {
      expect(ids(pickEntries(chain: chain, usage: {}, needs: const AutoNeeds(), now: t0, sticky: kAutoFlm).entries).first, kAutoFlm);
      final resting = {kAutoFlm: AutoUsage(restUntil: t0.add(const Duration(minutes: 1)).millisecondsSinceEpoch)};
      expect(ids(pickEntries(chain: chain, usage: resting, needs: const AutoNeeds(), now: t0, sticky: kAutoFlm).entries).first, 'g');
      expect(ids(pickEntries(chain: chain, usage: {}, needs: const AutoNeeds(), now: t0, exclude: {'g', kAutoKilo}).entries), [kAutoFlm, kAutoPollinations]);
    });

    test('needs: tool loop or an agent-like request require tools; images need vision', () {
      final chat = autoNeedsFor([
        {'role': 'system', 'content': 's'},
        {'role': 'user', 'content': 'tell me a joke'},
      ], toolsOffered: true);
      expect(chat.toolsRequired, isFalse);
      final agent = autoNeedsFor([
        {'role': 'user', 'content': 'open https://example.com and fill the form'},
      ], toolsOffered: true);
      expect(agent.toolsRequired, isTrue);
      final loop = autoNeedsFor([
        {'role': 'user', 'content': 'hi'},
        {
          'role': 'assistant',
          'tool_calls': [
            {'id': '1'},
          ],
        },
        {'role': 'tool', 'content': 'r'},
      ], toolsOffered: true);
      expect(loop.toolsRequired, isTrue);
      final img = autoNeedsFor([
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': 'what is this'},
            {
              'type': 'image_url',
              'image_url': {'url': 'data:image/png;base64,AA'},
            },
          ],
        },
      ], toolsOffered: false);
      expect(img.vision, isTrue);
      expect(img.toolsRequired, isFalse);
    });
  });

  group('quota and cooldown math', () {
    test('per-minute limit: exhausted at rpm, ready when the window ends', () {
      final u = AutoUsage();
      for (var i = 0; i < flm.rpm; i++) {
        u.record(t0.add(Duration(seconds: i % 50)));
      }
      expect(ms(readyAt(flm, u, t0.add(const Duration(seconds: 50)))), ms(t0.add(const Duration(seconds: 60))));
      expect(readyAt(flm, u, t0.add(const Duration(seconds: 61))), isNull);
    });

    test('per-hour limit (Kilo ~100/h)', () {
      final u = AutoUsage();
      for (var i = 0; i < kilo.rph; i++) {
        u.record(t0.add(Duration(seconds: 61 * i ~/ 5)));
      }
      final at = readyAt(kilo, u, t0.add(const Duration(minutes: 30)));
      expect(ms(at), ms(t0.add(const Duration(hours: 1))));
    });

    test('per-day limit resets at the next UTC day; usedToday rolls over', () {
      final u = AutoUsage(day: '2026-12-27', dayCount: flm.rpd, minuteStart: 0, hourStart: 0);
      expect(ms(readyAt(flm, u, t0)), ms(DateTime.utc(2026, 12, 28)));
      expect(u.usedToday(t0), flm.rpd);
      expect(u.usedToday(DateTime.utc(2026, 12, 28, 0, 1)), 0);
      expect(readyAt(flm, u, DateTime.utc(2026, 12, 28, 0, 1)), isNull);
    });

    test('Pollinations: one request per 45 s', () {
      final u = AutoUsage()..record(t0);
      expect(ms(readyAt(poll, u, t0.add(const Duration(seconds: 10)))), ms(t0.add(const Duration(seconds: 45))));
      expect(readyAt(poll, u, t0.add(const Duration(seconds: 46))), isNull);
    });

    test('a rest is never shortened; clear() ends it; counters survive JSON', () {
      final u = AutoUsage()
        ..rest(t0.add(const Duration(minutes: 10)), 'limit')
        ..rest(t0.add(const Duration(minutes: 1)), 'error');
      expect(u.restReason, 'limit');
      expect(ms(readyAt(kilo, u, t0)), ms(t0.add(const Duration(minutes: 10))));
      u.record(t0);
      final back = AutoUsage.fromJson(jsonDecode(jsonEncode(u.toJson())));
      expect(back.restUntil, u.restUntil);
      expect(back.dayCount, 1);
      back.clear();
      expect(readyAt(kilo, back, t0), isNull);
    });

    test('duration parsing and Retry-After sources', () {
      expect(parseDurationSeconds('1m1s'), 61);
      expect(parseDurationSeconds('7h15m1s'), 26101);
      expect(parseDurationSeconds('0.5s'), 1);
      expect(parseDurationSeconds('250ms'), 1);
      expect(parseDurationSeconds('120'), 120);
      expect(parseDurationSeconds('soon'), isNull);
      expect(retryAtFrom({'Retry-After': '30'}, '', t0), t0.add(const Duration(seconds: 30)));
      expect(retryAtFrom({'retry-after': 'Sun, 27 Dec 2026 10:02:00 GMT'}, '', t0), t0.add(const Duration(minutes: 2)));
      expect(retryAtFrom({'retry-after-ms': '1500'}, '', t0), t0.add(const Duration(seconds: 2)));
      expect(retryAtFrom({'x-ratelimit-reset-requests': '1m1s'}, '', t0), t0.add(const Duration(seconds: 61)));
      final epoch = t0.millisecondsSinceEpoch ~/ 1000 + 90;
      expect(retryAtFrom({'x-ratelimit-reset': '$epoch'}, '', t0), t0.add(const Duration(seconds: 90)));
      const flmBody =
          '{"error":{"message":"rate"},"rate_limit":{"requests":{"minute":{"limit":60,"remaining":0,"reset_seconds":42},"day":{"limit":20000,"remaining":5,"reset_seconds":9000}}}}';
      expect(retryAtFrom({}, flmBody, t0), t0.add(const Duration(seconds: 42)));
      expect(retryAtFrom({}, '{"error":{"details":[{"retryDelay":"37s"}]}}', t0), t0.add(const Duration(seconds: 37)));
      expect(retryAtFrom({}, 'Rate limited. Retry after 44s', t0), t0.add(const Duration(seconds: 44)));
      expect(retryAtFrom({}, 'nothing here', t0), isNull);
      expect(retryAtFrom({'retry-after': '999999'}, '', t0), t0.add(const Duration(hours: 26)), reason: 'capped');
    });
  });

  group('error classification', () {
    AutoFailure c(int? status, {String body = '', Map<String, String> headers = const {}, bool user = false}) =>
        classifyAutoError(status: status, body: body, headers: headers, userKey: user, now: t0);

    test('429/402 rest until Retry-After, else 60 s; daily quotas until the next UTC day', () {
      expect(c(429, headers: {'retry-after': '12'}).until, t0.add(const Duration(seconds: 12)));
      expect(c(402).until, t0.add(const Duration(seconds: 60)));
      expect(c(429).verdict, AutoVerdict.rest);
      final daily = c(429, body: '{"error":{"message":"Rate limit exceeded: free-models-per-day"}}');
      expect(daily.reason, 'daily');
      expect(daily.until, DateTime.utc(2026, 12, 28));
    });

    test('5xx / timeout / network: 30 s rest', () {
      expect(c(503).until, t0.add(const Duration(seconds: 30)));
      expect(c(null).until, t0.add(const Duration(seconds: 30)));
    });

    test('401/403: a user key is turned off; a built-in rests an hour', () {
      expect(c(401, user: true).verdict, AutoVerdict.keyOff);
      expect(c(403, user: true).verdict, AutoVerdict.keyOff);
      final b = c(401);
      expect(b.verdict, AutoVerdict.rest);
      expect(b.until, t0.add(const Duration(hours: 1)));
    });

    test('404 benches an hour; 400/413/422 are the request\'s fault', () {
      expect(c(404).until, t0.add(const Duration(hours: 1)));
      for (final s in [400, 413, 422]) {
        expect(c(s).verdict, AutoVerdict.request, reason: '$s');
      }
    });

    test('auto-none error text round-trips', () {
      final at = t0.add(const Duration(minutes: 3));
      final e = autoNoneErrorText(AutoBlock.busy, at);
      final p = parseAutoNone(e)!;
      expect(p.block, AutoBlock.busy);
      expect(p.retryAt!.millisecondsSinceEpoch, at.millisecondsSinceEpoch);
      expect(parseAutoNone(autoNoneErrorText(AutoBlock.tools, null))!.retryAt, isNull);
      expect(parseAutoNone('other'), isNull);
    });

    test('keyless services get a system prompt without the user\'s private blocks', () {
      final w = withSystemPrompt([
        {'role': 'system', 'content': 'base + MEMORY: likes tea'},
        {'role': 'user', 'content': 'hi'},
      ], 'base');
      expect(w.first['content'], 'base');
      expect(w, hasLength(2));
      expect(withSystemPrompt([
        {'role': 'user', 'content': 'hi'},
      ], 'base').first['role'], 'system');
    });
  });

  group('router (pool + HTTP)', () {
    late List<ProviderConfig> providers;
    late Map<String, http.StreamedResponse Function(http.BaseRequest)> handlers;
    late List<String> hits;
    late List<http.BaseRequest> requests;
    late NeonAutoSettings settings;
    late DateTime now;
    final ownKeyed = ProviderConfig(id: 'own', name: 'Own', baseUrl: 'https://own.test/v1', model: 'om');

    (ProviderPool, NeonAutoRouter) make({List<AutoEntry> users = const []}) {
      final r = NeonAutoRouter(settings: () => settings, userEntries: () => users, now: () => now);
      final p = ProviderPool(
        providers: () => providers,
        keyFor: (id) async => 'secret-$id',
        now: () => now,
        clientFactory: () => MockClient.streaming((req, body) async {
          hits.add(req.url.host);
          requests.add(req);
          return handlers[req.url.host]!(req);
        }),
      )..autoRouter = r;
      return (p, r);
    }

    setUp(() {
      now = t0;
      hits = [];
      requests = [];
      settings = NeonAutoSettings();
      providers = [neonAutoProvider(), ownKeyed];
      handlers = {
        for (final h in ['ai-gateway.kilo.ai', 'flm.stonech.at', 'text.pollinations.ai', 'own.test']) h: (_) => sse([text('from $h')]),
      };
    });

    Future<TurnResult> run(ProviderPool p, {String chat = 'c1', List<Map<String, dynamic>>? tools, String msg = 'hello', void Function(String)? onSwitch}) =>
        p.complete(
          messages: [
            {'role': 'system', 'content': 'full prompt with MEMORY'},
            {'role': 'user', 'content': msg},
          ],
          tools: tools,
          cancel: CancelToken(),
          chatId: chat,
          keylessSystem: 'lean prompt',
          onSwitch: onSwitch,
        );

    test('Kilo answers first with no Authorization header and no private system prompt', () async {
      final (p, _) = make();
      final r = await run(p);
      expect(r.viaAuto, isTrue);
      expect(r.providerName, 'Kilo');
      expect(hits, ['ai-gateway.kilo.ai']);
      final req = requests.single as http.Request;
      expect(req.headers.keys.map((k) => k.toLowerCase()), isNot(contains('authorization')));
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['model'], 'kilo-auto/free');
      expect((body['messages'] as List).first['content'], 'lean prompt');
      expect(req.url.toString(), 'https://ai-gateway.kilo.ai/api/v1/chat/completions');
    });

    test('429 on Kilo fails over silently to flm, rests Kilo; the chat sticks to flm', () async {
      handlers['ai-gateway.kilo.ai'] = (_) => err(429, '{"error":{"message":"slow"}}', headers: {'retry-after': '120'});
      final (p, r) = make();
      String? switched;
      final res = await run(p, onSwitch: (n) => switched = n);
      expect(res.providerName, 'flm');
      expect(res.autoSwitched, isFalse, reason: 'nothing had streamed: silent');
      expect(switched, isNull);
      expect(r.usageOf(kAutoKilo).restUntil, t0.add(const Duration(seconds: 120)).millisecondsSinceEpoch);
      // Kilo is fine again later, but the chat keeps flm (sticky) while it works.
      now = t0.add(const Duration(minutes: 5));
      handlers['ai-gateway.kilo.ai'] = (_) => sse([text('kilo')]);
      hits.clear();
      expect((await run(p)).providerName, 'flm');
      expect(hits, ['flm.stonech.at']);
      // Another chat starts at the top of the chain.
      hits.clear();
      expect((await run(p, chat: 'c2')).providerName, 'Kilo');
    });

    test('a stream that breaks mid-reply is dropped and regenerated on the next entry', () async {
      handlers['ai-gateway.kilo.ai'] = (_) => sse([
        text('partial'),
        {
          'error': {'message': 'upstream died', 'code': 502},
        },
      ], done: false);
      final (p, r) = make();
      String? switched;
      final res = await run(p, onSwitch: (n) => switched = n);
      expect(res.content, 'from flm.stonech.at');
      expect(res.autoSwitched, isTrue);
      expect(switched, 'flm');
      expect(r.usageOf(kAutoKilo).restReason, 'error');
    });

    test('tool turns skip chat-only Pollinations; tools are sent to Kilo/flm', () async {
      handlers['ai-gateway.kilo.ai'] = (_) => err(503, 'down');
      handlers['flm.stonech.at'] = (_) => err(500, 'down');
      final (p, _) = make();
      final tools = [
        {
          'type': 'function',
          'function': {'name': 'file_read', 'description': 'd', 'parameters': {'type': 'object', 'properties': <String, dynamic>{}}},
        },
      ];
      await expectLater(
        run(p, tools: tools, msg: 'open the file notes.txt'),
        throwsA(isA<ProviderError>().having((e) => e.message, 'message', allOf(contains('Kilo'), contains('flm')))),
      );
      expect(hits, ['ai-gateway.kilo.ai', 'flm.stonech.at']);
      final sent = jsonDecode((requests.first as http.Request).body) as Map<String, dynamic>;
      expect(sent['tools'], isNotNull);
      // Now both rest: a new tool turn is "busy" with a retry time.
      await expectLater(
        run(p, tools: tools, msg: 'open the file notes.txt'),
        throwsA(isA<ProviderError>().having((e) => e.kind, 'kind', kAutoNoneError).having((e) => parseAutoNone(e.message)!.block, 'block', AutoBlock.busy)),
      );
    });

    test('plain chat falls through to Pollinations with the lean request (no tools, no key)', () async {
      handlers['ai-gateway.kilo.ai'] = (_) => err(503, 'down');
      handlers['flm.stonech.at'] = (_) => err(429, '{}');
      final (p, _) = make();
      final res = await run(
        p,
        tools: [
          {
            'type': 'function',
            'function': {'name': 'x', 'description': 'd', 'parameters': {'type': 'object'}},
          },
        ],
      );
      expect(res.providerName, 'Pollinations');
      expect(res.lean, isTrue);
      final req = requests.last as http.Request;
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body.containsKey('tools'), isFalse);
      expect(req.headers.keys.map((k) => k.toLowerCase()), isNot(contains('authorization')));
      expect(req.url.toString(), 'https://text.pollinations.ai/openai');
    });

    test('own key first when preferred; a refused key is turned off once and reported', () async {
      handlers['own.test'] = (_) => err(401, '{"error":{"message":"bad key"}}');
      final own = userAutoEntry(id: 'own', name: 'Own', baseUrl: 'https://own.test/v1', model: 'om');
      final offs = <String>[];
      final r = NeonAutoRouter(settings: () => settings, userEntries: () => [own], now: () => now, onKeyOff: (e) => offs.add(e.name));
      final p = ProviderPool(
        providers: () => providers,
        keyFor: (id) async => 'secret-$id',
        now: () => now,
        clientFactory: () => MockClient.streaming((req, _) async {
          hits.add(req.url.host);
          requests.add(req);
          return handlers[req.url.host]!(req);
        }),
      )..autoRouter = r;
      final res = await run(p);
      expect(hits, ['own.test', 'ai-gateway.kilo.ai']);
      expect((requests.first as http.Request).headers['Authorization'], 'Bearer secret-own');
      expect(jsonDecode((requests.first as http.Request).body)['messages'][0]['content'], 'full prompt with MEMORY', reason: 'own provider gets the full prompt');
      expect(res.keysOff, ['Own']);
      expect(offs, ['Own']);
      hits.clear();
      await run(p, chat: 'c9');
      expect(hits, ['ai-gateway.kilo.ai'], reason: 'turned off: not called again');
      expect(offs, ['Own'], reason: 'notified once');
      r.reset('own');
      expect(r.usageOf('own').keyOff, isFalse);
    });

    test('a 400 is retried once smaller on the next entry, then surfaced', () async {
      handlers['ai-gateway.kilo.ai'] = (_) => err(400, '{"error":{"message":"bad request"}}');
      handlers['flm.stonech.at'] = (_) => err(400, '{"error":{"message":"still bad"}}');
      final (p, _) = make();
      await expectLater(run(p), throwsA(isA<ProviderError>().having((e) => e.status, 'status', 400)));
      expect(hits, ['ai-gateway.kilo.ai', 'flm.stonech.at'], reason: 'two tries, not the whole chain');
    });

    test('at most 5 attempts per turn', () async {
      final users = [for (var i = 0; i < 6; i++) userAutoEntry(id: 'u$i', name: 'U$i', baseUrl: 'https://u$i.test/v1', model: 'm')];
      for (var i = 0; i < 6; i++) {
        handlers['u$i.test'] = (_) => err(503, 'down');
      }
      final (p, _) = make(users: users);
      await expectLater(run(p), throwsA(isA<ProviderError>()));
      expect(hits, hasLength(kAutoMaxAttempts));
    });

    test('privacy only + no private entries: clear blocked error, nothing sent', () async {
      settings.privateOnly = true;
      final (p, _) = make();
      await expectLater(
        run(p),
        throwsA(isA<ProviderError>().having((e) => parseAutoNone(e.message)!.block, 'block', AutoBlock.private)),
      );
      expect(hits, isEmpty);
    });

    test('Neon Auto as a mere failover entry is skipped (not first)', () async {
      providers = [ownKeyed, neonAutoProvider()];
      final (p, _) = make();
      expect(p.attemptOrder().map((e) => e.id), ['own']);
      final r = await run(p);
      expect(r.viaAuto, isFalse);
      expect(hits, ['own.test']);
    });

    test('requests are counted per entry', () async {
      final (p, r) = make();
      await run(p);
      await run(p);
      expect(r.usageOf(kAutoKilo).usedToday(now), 2);
      final back = NeonAutoRouter(settings: () => settings, userEntries: () => const [])..loadUsage(r.encodeUsage());
      expect(back.usageOf(kAutoKilo).usedToday(now), 2);
    });
  });

  group('app state', () {
    test('fresh install: Neon Auto is the default, once', () async {
      final s = AppState(secrets: MemorySecretStore());
      await s.init(tempDir().path);
      expect(await s.seedNeonAutoIfFresh(), isTrue);
      expect(s.activeChatProvider!.isNeonAuto, isTrue);
      expect(s.providers, hasLength(1));
      await s.deleteProvider(s.providers.single);
      expect(await s.seedNeonAutoIfFresh(), isFalse, reason: 'never re-added');
      expect(await s.seedNeonFreeIfFresh(), isFalse, reason: 'Neon Free is not seeded after Neon Auto');
    });

    test('0.2.2 install with only the self-added Neon Free gets Neon Auto on top; Neon Free stays', () async {
      final s = AppState(secrets: MemorySecretStore());
      await s.init(tempDir().path);
      expect(await s.seedNeonFreeIfFresh(), isTrue);
      expect(await s.seedNeonAutoIfFresh(), isTrue);
      expect(s.providers.first.isNeonAuto, isTrue);
      expect(s.providers.last.isNeonFree, isTrue);
    });

    test('an install where the user added a provider is never changed', () async {
      final s = AppState(secrets: MemorySecretStore());
      await s.init(tempDir().path);
      s.providers.add(ProviderConfig(name: 'Mine', baseUrl: 'https://mine.test/v1', model: 'm'));
      expect(await s.seedNeonAutoIfFresh(), isFalse);
      expect(s.providers.single.name, 'Mine');
      // Picking Neon Auto later adds it on top; the user's provider joins its chain.
      await s.selectChatProvider(kNeonAutoPresetId);
      expect(s.activeChatProvider!.isNeonAuto, isTrue);
      expect(s.autoUserEntries.map((e) => e.name), ['Mine']);
      expect(s.autoRouter.chain().first.name, 'Mine');
    });

    test('keyless prompt leaves out custom instructions and memory', () async {
      final s = AppState(secrets: MemorySecretStore());
      await s.init(tempDir().path);
      s.settings.customInstructions = 'My name is Sara';
      final full = s.effectiveSystemPrompt('BASE');
      final lean = s.keylessSystemPrompt('BASE');
      expect(full, contains('Sara'));
      expect(lean, isNot(contains('Sara')));
      expect(lean, startsWith('BASE'));
    });
  });

  group('ui', () {
    Widget app(String lang, Widget home) => MaterialApp(
      theme: buildTheme(Brightness.light),
      locale: Locale(lang),
      supportedLocales: L.supportedLocales,
      localizationsDelegates: const [L.delegate, ...GlobalMaterialLocalizations.delegates],
      home: home,
    );

    for (final lang in ['en', 'fa']) {
      testWidgets('Neon Auto settings page ($lang)', (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.75;
        addTearDown(tester.view.reset);
        late AppState s;
        await tester.runAsync(() async {
          s = AppState(secrets: MemorySecretStore());
          await s.init(Directory.systemTemp.createTempSync('na_p18_ui').path);
          await s.seedNeonAutoIfFresh();
          s.autoRouter.usageOf(kAutoFlm).rest(DateTime.now().add(const Duration(minutes: 3)), 'limit');
        });
        await tester.pumpWidget(app(lang, NeonAutoPage(state: s)));
        await tester.pumpAndSettle();
        // (Hive boxes stay open across widget tests, so compare with the value before.)
        final privateBefore = s.settings.neonAuto.privateOnly;
        final kiloOffBefore = s.settings.neonAuto.off.contains(kAutoKilo);
        await tester.tap(find.byKey(const ValueKey('neon-auto-private')));
        await tester.pump();
        expect(s.settings.neonAuto.privateOnly, !privateBefore);
        expect(find.byKey(const ValueKey('auto-kilo')), findsOneWidget);
        await tester.scrollUntilVisible(find.byKey(const ValueKey('auto-reset-flm')), 200);
        expect(find.byKey(const ValueKey('auto-flm')), findsOneWidget);
        await tester.scrollUntilVisible(find.byKey(const ValueKey('auto-switch-kilo')), -200);
        await tester.tap(find.byKey(const ValueKey('auto-switch-kilo')));
        await tester.pump();
        expect(s.settings.neonAuto.off.contains(kAutoKilo), !kiloOffBefore);
        expect(tester.takeException(), isNull);
      });

      testWidgets('picker lists Neon Auto; answered-by chip, switched note, key-off note, auto-none error ($lang)', (tester) async {
        late AppState s;
        await tester.runAsync(() async {
          s = AppState(secrets: MemorySecretStore());
          await s.init(Directory.systemTemp.createTempSync('na_p18_ui').path);
          await s.seedNeonAutoIfFresh();
        });
        await tester.pumpWidget(app(lang, Scaffold(appBar: AppBar(actions: [ModelButton(state: s)]))));
        await tester.tap(find.byKey(const ValueKey('model-button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('model-neon-auto')), findsOneWidget);
        expect(find.byKey(const ValueKey('model-neon-auto-settings')), findsOneWidget);
        // Close the sheet before the next screen.
        Navigator.of(tester.element(find.byKey(const ValueKey('model-neon-auto')))).pop();
        await tester.pumpAndSettle();

        final msg = ChatMessage(role: 'assistant', content: 'hi', provider: 'flm', viaAuto: true, autoSwitched: true, keysOff: ['Groq']);
        final bad = ChatMessage(role: 'assistant', error: autoNoneErrorText(AutoBlock.vision, null));
        var switched = 0;
        await tester.pumpWidget(
          app(
            lang,
            Scaffold(
              body: ListView(
                children: [
                  AssistantBlock(msg: msg, workspace: '/tmp', streaming: false, canRegenerate: true, onRegenerate: () {}),
                  AssistantBlock(
                    msg: bad,
                    workspace: '/tmp',
                    streaming: false,
                    canRegenerate: true,
                    onRegenerate: () {},
                    onSwitchModel: () => switched++,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('auto-chip-${msg.id}')), findsOneWidget);
        expect(find.byKey(ValueKey('auto-switched-${msg.id}')), findsOneWidget);
        expect(find.byIcon(Icons.key_off_rounded), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('auto-none-add-key')));
        expect(switched, 1);
        expect(tester.takeException(), isNull);
      });
    }

    test('busy text says the minutes', () async {
      final en = await L.delegate.load(const Locale('en'));
      final now = DateTime(2026, 12, 27, 10);
      expect(autoNoneText(en, autoNoneErrorText(AutoBlock.busy, now.add(const Duration(seconds: 150))), now: now), contains('3 minutes'));
      expect(autoNoneText(en, autoNoneErrorText(AutoBlock.busy, now.add(const Duration(hours: 5))), now: now), en.autoNoneBusyLong);
    });
  });
}
