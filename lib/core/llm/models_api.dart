/// `GET /models` listing.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models.dart';
import '../net_guard.dart';
import 'api_errors.dart';
import 'provider_pool.dart';

/// Model ids from an OpenAI-compatible `GET /models` body (`data[].id`;
/// Gemini prefixes them with `models/`, which is removed). Sorted, unique.
List<String> parseModelList(Object? j) {
  final data = j is Map ? (j['data'] ?? j['models']) : j;
  if (data is! List) return const [];
  final ids = <String>{};
  for (final m in data) {
    var id = m is Map ? (m['id'] ?? m['name']) : m;
    if (id is! String || id.trim().isEmpty) continue;
    id = id.trim();
    if (id.startsWith('models/')) id = id.substring('models/'.length);
    ids.add(id);
  }
  return ids.toList()..sort();
}

/// Lists the models a provider offers (`GET <base>/models` with its key).
/// Throws [ProviderError] with the host's own message on failure. Closes [client].
Future<List<String>> fetchModelList(
  ProviderConfig p,
  String? key, {
  http.Client? client,
  Duration timeout = const Duration(seconds: 30),
}) async {
  final insecure = insecureEndpointReason(p.modelsUri);
  if (insecure != null) throw ProviderError(insecure, failover: false);
  final c = client ?? http.Client();
  try {
    final k = key == null ? null : cleanConfigText(key);
    final http.Response res;
    try {
      res = await c
          .get(p.modelsUri, headers: {'Accept': 'application/json', if (k != null && k.isNotEmpty) 'Authorization': 'Bearer $k'})
          .timeout(timeout);
    } on TimeoutException {
      throw ProviderError('timeout', failover: false);
    } on SocketException catch (e) {
      throw ProviderError('network: ${e.message}', failover: false);
    } on http.ClientException catch (e) {
      throw ProviderError('network: ${e.message}', failover: false);
    }
    if (res.statusCode != 200) throw ProviderError(apiErrorText(res.body), status: res.statusCode, failover: false);
    try {
      return parseModelList(jsonDecode(res.body));
    } catch (_) {
      throw ProviderError('unexpected response from /models', failover: false);
    }
  } finally {
    c.close();
  }
}
