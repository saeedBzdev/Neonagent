/// Per-provider adaptation of wire messages and tool schemas.
library;

import '../models.dart';
import 'stream_parse.dart';

// ------------------------------------------------------------- per-provider wire

/// Internal marker on wire assistant messages: which provider wrote them.
/// Removed before sending.
const kWireProviderKey = '_neon_provider';

/// Gemini's documented placeholder for function calls that have no real
/// thought signature (e.g. made by another model before a failover).
const kSkipThoughtSignature = 'skip_thought_signature_validator';

/// Adapts the stored-history wire messages for one provider:
/// `extra_content` is kept for Gemini hosts and for the provider that
/// produced it, and dropped elsewhere (strict OpenAI-style hosts reject
/// unknown fields). For Gemini, an assistant tool-call turn without any
/// signature gets the documented placeholder on its first call.
List<Map<String, dynamic>> messagesForProvider(List<Map<String, dynamic>> messages, ProviderConfig p) {
  final gemini = p.isGemini;
  return [for (final m in messages) _adaptMessage(m, p.name, gemini)];
}

Map<String, dynamic> _adaptMessage(Map<String, dynamic> m, String providerName, bool gemini) {
  if (m['role'] != 'assistant') return m;
  final out = Map<String, dynamic>.from(m);
  final from = out.remove(kWireProviderKey);
  final keep = gemini || (from != null && from == providerName);
  if (!keep) out.remove('extra_content');
  final tcs = out['tool_calls'];
  if (tcs is List && tcs.isNotEmpty) {
    final calls = [
      for (final t in tcs)
        if (t is Map) Map<String, dynamic>.from(t),
    ];
    if (!keep) {
      for (final c in calls) {
        c.remove('extra_content');
      }
    }
    if (gemini && !calls.any(_hasSignature)) {
      final first = calls.first;
      first['extra_content'] = mergeExtra(first['extra_content'] is Map ? Map<String, dynamic>.from(first['extra_content'] as Map) : null, {
        'google': {'thought_signature': kSkipThoughtSignature},
      });
    }
    out['tool_calls'] = calls;
  }
  return out;
}

bool _hasSignature(Map<String, dynamic> call) {
  final ex = call['extra_content'];
  final g = ex is Map ? ex['google'] : null;
  return g is Map && g['thought_signature'] is String && (g['thought_signature'] as String).isNotEmpty;
}

// ------------------------------------------------------------- tool schemas

/// JSON-schema keywords kept in tool parameter schemas. Others (`$schema`,
/// `additionalProperties`, `default`, `examples`, `exclusiveMinimum`, …) are
/// dropped: Gemini's OpenAI-compatible endpoint rejects many of them and no
/// provider needs them to call a tool.
const _keepSchemaKeys = {
  'type',
  'description',
  'enum',
  'properties',
  'required',
  'items',
  'anyOf',
  'nullable',
  'format',
  'minimum',
  'maximum',
  'minItems',
  'maxItems',
  'minLength',
  'maxLength',
  'pattern',
  'title',
};

/// String formats Gemini accepts; others are dropped.
const _keepFormats = {'enum', 'date-time', 'int32', 'int64', 'float', 'double'};

/// Tool list adapted for a provider: every `parameters` schema is cleaned by
/// [sanitizeSchema]. For Gemini, a function with no parameters is sent
/// without `parameters` (an object with empty `properties` is rejected).
List<Map<String, dynamic>> toolsForProvider(List<Map<String, dynamic>> tools, {bool gemini = false}) {
  final out = <Map<String, dynamic>>[];
  for (final t in tools) {
    final fn = t['function'];
    if (fn is! Map) {
      out.add(t);
      continue;
    }
    final f = Map<String, dynamic>.from(fn);
    final params = f['parameters'];
    if (params is Map) {
      final clean = sanitizeSchema(Map<String, dynamic>.from(params), gemini: gemini);
      clean['type'] = 'object';
      final props = clean['properties'];
      if (gemini && (props is! Map || props.isEmpty)) {
        f.remove('parameters');
      } else {
        clean.putIfAbsent('properties', () => <String, dynamic>{});
        f['parameters'] = clean;
      }
    } else if (gemini) {
      f.remove('parameters');
    }
    out.add({...t, 'function': f});
  }
  return out;
}

/// Recursively reduces a JSON schema to the portable subset:
/// `$ref` to local `$defs`/`definitions` is inlined (depth-limited), `const`
/// becomes a one-value `enum`, `oneOf` becomes `anyOf`, `allOf` is merged,
/// unknown keywords are dropped and `required` only names real properties.
/// With [gemini], `type: [x, "null"]` becomes `type: x, nullable: true`,
/// non-string enums are dropped, and empty nested `properties` are removed.
Map<String, dynamic> sanitizeSchema(Map<String, dynamic> schema, {bool gemini = false}) {
  final defs = <String, dynamic>{};
  for (final k in const [r'$defs', 'definitions']) {
    final d = schema[k];
    if (d is Map) defs.addAll(Map<String, dynamic>.from(d));
  }
  return _clean(schema, defs, gemini, 0);
}

Map<String, dynamic> _clean(Map<String, dynamic> s, Map<String, dynamic> defs, bool gemini, int depth) {
  if (depth > 12) return {'type': 'string'};
  var src = Map<String, dynamic>.from(s);
  final ref = src[r'$ref'];
  if (ref is String) {
    final name = ref.split('/').last;
    final target = defs[name];
    src.remove(r'$ref');
    if (target is Map) src = {...Map<String, dynamic>.from(target), ...src};
  }
  final allOf = src.remove('allOf');
  if (allOf is List) {
    for (final part in allOf) {
      if (part is! Map) continue;
      final merged = _clean(Map<String, dynamic>.from(part), defs, gemini, depth + 1);
      for (final e in merged.entries) {
        if (e.key == 'properties' && src['properties'] is Map && e.value is Map) {
          src['properties'] = {...Map<String, dynamic>.from(src['properties'] as Map), ...Map<String, dynamic>.from(e.value as Map)};
        } else if (e.key == 'required' && src['required'] is List && e.value is List) {
          src['required'] = {...(src['required'] as List), ...(e.value as List)}.toList();
        } else {
          src.putIfAbsent(e.key, () => e.value);
        }
      }
    }
  }
  if (src.containsKey('const') && !src.containsKey('enum')) src['enum'] = [src['const']];
  final oneOf = src.remove('oneOf');
  if (oneOf != null && !src.containsKey('anyOf')) src['anyOf'] = oneOf;

  final out = <String, dynamic>{};
  for (final e in src.entries) {
    if (!_keepSchemaKeys.contains(e.key)) continue;
    final v = e.value;
    switch (e.key) {
      case 'properties':
        if (v is Map) {
          out['properties'] = {
            for (final pe in v.entries)
              if (pe.value is Map) pe.key.toString(): _clean(Map<String, dynamic>.from(pe.value as Map), defs, gemini, depth + 1),
          };
        }
      case 'items':
        final it = v is List ? (v.isEmpty ? null : v.first) : v;
        if (it is Map) out['items'] = _clean(Map<String, dynamic>.from(it), defs, gemini, depth + 1);
      case 'anyOf':
        if (v is List) {
          final opts = [
            for (final o in v)
              if (o is Map) _clean(Map<String, dynamic>.from(o), defs, gemini, depth + 1),
          ];
          if (opts.isNotEmpty) out['anyOf'] = opts;
        }
      case 'required':
        if (v is List) out['required'] = [for (final r in v) r.toString()];
      case 'enum':
        if (v is List && v.isNotEmpty) out['enum'] = v;
      case 'format':
        if (v is String && _keepFormats.contains(v)) out['format'] = v;
      case 'description' || 'title' || 'pattern':
        if (v is String) out[e.key] = v;
      default:
        out[e.key] = v;
    }
  }

  // type: ["string", "null"] → "string" (+ nullable for Gemini).
  final t = out['type'];
  if (t is List) {
    final types = [for (final x in t) x.toString()];
    final nonNull = types.where((x) => x != 'null').toList();
    out['type'] = nonNull.isEmpty ? 'string' : nonNull.first;
    if (types.contains('null') && gemini) out['nullable'] = true;
  }
  if (gemini) {
    // anyOf with a {"type": "null"} branch → nullable.
    final any = out['anyOf'];
    if (any is List) {
      final rest = any.where((o) => !(o is Map && o['type'] == 'null' && o.length == 1)).toList();
      if (rest.length != any.length) out['nullable'] = true;
      if (rest.isEmpty) {
        out.remove('anyOf');
      } else if (rest.length == 1 && rest.first is Map && !out.containsKey('type')) {
        out.remove('anyOf');
        for (final e in (rest.first as Map).entries) {
          out.putIfAbsent(e.key.toString(), () => e.value);
        }
      } else {
        out['anyOf'] = rest;
      }
    }
    final en = out['enum'];
    if (en is List) {
      if (en.every((x) => x is String)) {
        out['type'] = 'string';
      } else {
        out.remove('enum');
      }
    }
    if (out['type'] == 'array' && out['items'] is! Map) out['items'] = {'type': 'string'};
    final props = out['properties'];
    if (props is Map && props.isEmpty) out.remove('properties');
  } else {
    if (out['type'] == 'array' && out['items'] is! Map) out['items'] = <String, dynamic>{};
  }
  final props = out['properties'];
  final req = out['required'];
  if (req is List) {
    final names = props is Map ? props.keys.toSet() : <dynamic>{};
    final kept = req.where(names.contains).toList();
    if (kept.isEmpty) {
      out.remove('required');
    } else {
      out['required'] = kept;
    }
  }
  if (out['nullable'] != null && out['nullable'] is! bool) out.remove('nullable');
  if (!gemini) out.remove('nullable');
  return out;
}
