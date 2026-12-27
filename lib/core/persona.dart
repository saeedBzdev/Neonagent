/// Personas (workspaces): a name and emoji, an optional preferred provider
/// and model, a system prompt, the tools the agent may be offered, its own
/// memory namespace and an optional temperature.
///
/// The built-in [kDefaultPersonaId] persona always exists and cannot be
/// deleted. It owns the memory saved before personas existed and its system
/// prompt is `AppSettings.systemPrompt` (Settings → System prompt), so
/// upgrading changes nothing for the user.
library;

import 'models.dart';

/// Id of the built-in persona. Chats, memory items and backups without a
/// persona id belong to it.
const kDefaultPersonaId = 'default';

/// Longest persona system prompt kept (characters).
const kMaxPersonaPromptChars = 8000;

/// Longest persona name kept (characters).
const kMaxPersonaNameChars = 40;

/// Most skills one persona can have enabled.
const kMaxPersonaSkills = 50;

class Persona {
  final String id;
  String name;
  String emoji;

  /// Preferred provider (by id). Null = the normal provider order. The
  /// other enabled providers still serve as failover.
  String? providerId;

  /// Model sent to [providerId] instead of its own. Empty = the provider's model.
  String model;

  /// The persona's system prompt. Empty = the app's default prompt. Not used
  /// for the Default persona (its prompt is `AppSettings.systemPrompt`).
  String systemPrompt;

  /// Tools this persona may be offered. Null = every tool (including ones
  /// added later). It only narrows the list: allowed tools still go through
  /// the normal permission policy and sheet.
  Set<String>? allowedTools;

  /// Sampling temperature (0–2). Null = the provider's default.
  double? temperature;

  /// Ids of the imported skills enabled for this persona (see skills.dart).
  /// Only their names and descriptions reach the system prompt.
  Set<String> skills;

  Persona({
    String? id,
    required this.name,
    this.emoji = '',
    this.providerId,
    this.model = '',
    this.systemPrompt = '',
    this.allowedTools,
    this.temperature,
    Set<String>? skills,
  }) : id = id ?? newId(),
       skills = skills ?? <String>{};

  bool get isDefault => id == kDefaultPersonaId;

  /// Whether [tool] may be offered to the model in this persona's runs.
  bool allows(String tool) => allowedTools == null || allowedTools!.contains(tool);

  /// [emoji] or a fallback mark.
  String get mark => emoji.trim().isEmpty ? '🤖' : emoji.trim();

  Persona copy() => Persona(
    id: id,
    name: name,
    emoji: emoji,
    providerId: providerId,
    model: model,
    systemPrompt: systemPrompt,
    allowedTools: allowedTools == null ? null : {...allowedTools!},
    temperature: temperature,
    skills: {...skills},
  );

  /// Trims the user-typed fields and clamps the numbers (called on save).
  void sanitize() {
    name = name.trim();
    if (name.length > kMaxPersonaNameChars) name = name.substring(0, kMaxPersonaNameChars);
    final e = emoji.trim();
    emoji = e.runes.length > 4 ? String.fromCharCodes(e.runes.take(4)) : e;
    model = cleanConfigText(model);
    if (systemPrompt.length > kMaxPersonaPromptChars) systemPrompt = systemPrompt.substring(0, kMaxPersonaPromptChars);
    if (providerId != null && providerId!.isEmpty) providerId = null;
    final t = temperature;
    if (t != null) temperature = t.isNaN ? null : t.clamp(0.0, 2.0).toDouble();
    if (skills.length > kMaxPersonaSkills) skills = skills.take(kMaxPersonaSkills).toSet();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (emoji.isNotEmpty) 'emoji': emoji,
    if (providerId != null) 'providerId': providerId,
    if (model.isNotEmpty) 'model': model,
    if (systemPrompt.isNotEmpty) 'systemPrompt': systemPrompt,
    if (allowedTools != null) 'allowedTools': (allowedTools!.toList()..sort()),
    if (temperature != null) 'temperature': temperature,
    if (skills.isNotEmpty) 'skills': (skills.toList()..sort()),
  };

  factory Persona.fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    if (id is! String || id.isEmpty) throw const FormatException('persona id');
    final tools = j['allowedTools'];
    final temp = j['temperature'];
    final sk = j['skills'];
    return Persona(
      id: id,
      name: j['name'] as String? ?? '',
      emoji: j['emoji'] as String? ?? '',
      providerId: j['providerId'] as String?,
      model: j['model'] as String? ?? '',
      systemPrompt: j['systemPrompt'] as String? ?? '',
      allowedTools: tools is List ? {for (final t in tools) t.toString()} : null,
      temperature: temp is num ? temp.toDouble() : null,
      skills: sk is List ? {for (final e in sk) if (e is String && e.isNotEmpty) e} : null,
    )..sanitize();
  }

  /// The built-in persona made from the current settings (upgrade path): no
  /// preferred provider, every tool, no temperature. Its prompt is read from
  /// the settings, so nothing is copied.
  factory Persona.builtInDefault() => Persona(id: kDefaultPersonaId, name: 'Default', emoji: '🤖');
}

/// [list] with exactly one Default persona first (made if missing) and no
/// duplicate ids.
List<Persona> normalizePersonas(Iterable<Persona> list) {
  final seen = <String>{};
  final out = <Persona>[];
  Persona? def;
  for (final p in list) {
    if (!seen.add(p.id)) continue;
    if (p.isDefault) {
      def = p;
    } else {
      out.add(p);
    }
  }
  return [def ?? Persona.builtInDefault(), ...out];
}
