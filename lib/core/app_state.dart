import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../tools/file_tools.dart';
import '../tools/image_tools.dart';
import '../tools/phone_tools.dart';
import '../tools/system_tools.dart';
import '../tools/tool.dart';
import '../tools/web_tools.dart';
import 'agent.dart';
import 'llm.dart';
import 'models.dart';
import 'native.dart';
import 'permissions.dart';
import 'secrets.dart';

/// All tool names, in the order the settings screen lists them.
const kToolNames = <String>[
  'web_search',
  'fetch_url',
  'generate_image',
  'file_list',
  'file_read',
  'file_write',
  'pick_file',
  'save_file',
  'shell',
  'ssh_run',
  'clipboard_read',
  'clipboard_write',
  'datetime',
  'phone_read_screen',
  'phone_tap',
  'phone_swipe',
  'phone_type',
  'phone_key',
  'phone_open_app',
];

/// App-wide state: settings, chats, providers, SSH hosts and the agent.
/// Everything is stored locally (Hive); secrets go to [SecretStore].
class AppState extends ChangeNotifier {
  final SecretStore secrets;
  final NativeBridge native;
  final http.Client Function()? httpClient;
  late Box<String> _cfg;
  late Box<String> _chats;
  late String dataDir;

  AppSettings settings = AppSettings();
  List<ProviderConfig> providers = [];
  List<SshHost> sshHosts = [];
  final Map<String, Chat> chats = {};
  String? currentId;
  final Map<String, CancelToken> running = {};

  late final ProviderPool pool;
  late final PermissionGate gate;
  late final Agent agent;

  AppState({required this.secrets, this.native = const NativeBridge(), this.httpClient}) {
    pool = ProviderPool(providers: () => providers, keyFor: (id) => secrets.read(apiKeyId(id)), clientFactory: httpClient)
      ..onStatusChange = notifyListeners;
    gate = PermissionGate(policyOf: (t) => settings.policyFor(t));
    agent = Agent(pool: pool, tools: buildTools, gate: gate, workspace: () => workspaceDir);
  }

  String get workspaceDir => p.join(dataDir, 'workspace');

  Future<void> init(String dir) async {
    dataDir = dir;
    Hive.init(p.join(dir, 'db'));
    _cfg = await Hive.openBox<String>('config');
    _chats = await Hive.openBox<String>('chats');
    final s = _cfg.get('settings');
    if (s != null) settings = AppSettings.fromJson(jsonDecode(s) as Map<String, dynamic>);
    final pr = _cfg.get('providers');
    if (pr != null) providers = [for (final e in jsonDecode(pr) as List) ProviderConfig.fromJson(Map<String, dynamic>.from(e as Map))];
    final sh = _cfg.get('ssh');
    if (sh != null) sshHosts = [for (final e in jsonDecode(sh) as List) SshHost.fromJson(Map<String, dynamic>.from(e as Map))];
    for (final v in _chats.values) {
      try {
        final c = Chat.fromJson(jsonDecode(v) as Map<String, dynamic>);
        chats[c.id] = c;
      } catch (_) {}
    }
    await Directory(workspaceDir).create(recursive: true);
  }

  List<AgentTool> buildTools() => [
    WebSearchTool(client: httpClient, keyFor: secrets.read),
    FetchUrlTool(client: httpClient),
    if (imageGenConfig() != null)
      GenerateImageTool(config: imageGenConfig, keyFor: (id) => secrets.read(apiKeyId(id)), root: () => workspaceDir, client: httpClient),
    FileListTool(() => workspaceDir),
    FileReadTool(() => workspaceDir),
    FileWriteTool(() => workspaceDir),
    PickFileTool(native),
    SaveFileTool(native),
    ShellTool(() => workspaceDir),
    SshTool(() => sshHosts, secrets, (h) => saveSshHosts()),
    ClipboardReadTool(),
    ClipboardWriteTool(),
    DateTimeTool(),
    PhoneReadScreenTool(native, () => settings.denyList),
    PhoneTapTool(native, () => settings.denyList),
    PhoneSwipeTool(native, () => settings.denyList),
    PhoneTypeTool(native, () => settings.denyList),
    PhoneKeyTool(native, () => settings.denyList),
    PhoneOpenAppTool(native, () => settings.denyList),
  ].where((t) => settings.policyFor(t.name) != ToolPolicy.deny).toList();

  /// The provider + model chosen for image generation, or null if not set up
  /// (no provider picked, it was deleted, or no model name).
  ImageGenConfig? imageGenConfig() {
    final id = settings.imageProviderId;
    final model = settings.imageModel.trim();
    if (id == null || model.isEmpty) return null;
    for (final pc in providers) {
      if (pc.id == id) return (provider: pc, model: model);
    }
    return null;
  }

  // ---------------------------------------------------------------- attachments

  String get uploadsDir => p.join(workspaceDir, 'uploads');

  /// Opens the system picker and copies the chosen files into `uploads/`.
  /// Returns the usable attachments and the names of files that were refused
  /// (unsupported type, too large, unreadable).
  Future<({List<Attachment> files, List<String> rejected})> pickAttachments() async {
    await Directory(uploadsDir).create(recursive: true);
    final raw = await native.pickAttachments(dir: uploadsDir, maxImageBytes: kMaxImageBytes);
    final files = <Attachment>[];
    final rejected = <String>[];
    for (final r in raw) {
      final name = r['name']?.toString() ?? 'file';
      final path = r['path']?.toString();
      if (r['error'] != null || path == null) {
        rejected.add(name);
        continue;
      }
      final mime = r['mime']?.toString() ?? '';
      final kind = r['kind'] == 'image' ? 'image' : attachmentKind(name, mime, binary: r['binary'] == true && r['kind'] != 'pdf');
      if (kind == null || (kind == 'image' && r['kind'] != 'image')) {
        // Unsupported (binary) file, or an image Android could not decode.
        rejected.add(name);
        try {
          await File(path).delete();
        } catch (_) {}
        continue;
      }
      String? textPath;
      final pdfText = r['pdfText'];
      if (kind == 'pdf' && pdfText is String && pdfText.trim().isNotEmpty) {
        final side = File('$path.txt');
        await side.writeAsString(pdfText);
        textPath = p.relative(side.path, from: workspaceDir);
      }
      files.add(
        Attachment(
          path: p.relative(path, from: workspaceDir),
          name: name,
          mime: mime,
          kind: kind,
          size: (r['size'] as num?)?.toInt() ?? 0,
          textPath: textPath,
        ),
      );
    }
    return (files: files, rejected: rejected);
  }

  /// Deletes the workspace copy of an attachment removed before sending.
  Future<void> discardAttachment(Attachment a) async {
    for (final rel in [a.path, if (a.textPath != null) a.textPath!]) {
      try {
        await File(p.join(workspaceDir, rel)).delete();
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------- settings

  Future<void> saveSettings() async {
    notifyListeners(); // apply instantly, then persist
    await _cfg.put('settings', jsonEncode(settings.toJson()));
  }

  Future<void> saveProviders() async {
    notifyListeners(); // apply instantly, then persist
    await _cfg.put('providers', jsonEncode(providers.map((e) => e.toJson()).toList()));
  }

  Future<void> saveSshHosts() async {
    notifyListeners(); // apply instantly, then persist
    await _cfg.put('ssh', jsonEncode(sshHosts.map((e) => e.toJson()).toList()));
  }

  Future<void> deleteProvider(ProviderConfig pc) async {
    providers.remove(pc);
    await secrets.delete(apiKeyId(pc.id));
    await saveProviders();
  }

  Future<void> deleteSshHost(SshHost h) async {
    sshHosts.remove(h);
    await secrets.delete(sshSecretId(h.id));
    await secrets.delete(sshPassphraseId(h.id));
    await saveSshHosts();
  }

  // ---------------------------------------------------------------- chats

  List<Chat> get chatList => chats.values.toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  Chat? get current => currentId == null ? null : chats[currentId];
  bool get isRunning => currentId != null && running.containsKey(currentId);

  void openChat(String? id) {
    currentId = id;
    notifyListeners();
  }

  Future<void> deleteChat(String id) async {
    running.remove(id)?.cancel();
    chats.remove(id);
    await _chats.delete(id);
    if (currentId == id) currentId = null;
    notifyListeners();
  }

  /// Puts back a chat removed with [deleteChat] (undo).
  Future<void> restoreChat(Chat c) async {
    chats[c.id] = c;
    notifyListeners();
    await _chats.put(c.id, jsonEncode(c.toJson()));
  }

  Future<void> _persist(Chat c) async {
    c.updatedAt = DateTime.now();
    await _chats.put(c.id, jsonEncode(c.toJson()));
  }

  Timer? _saveDebounce;
  void _changed(Chat c) {
    notifyListeners();
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 600), () => _persist(c));
  }

  /// Sends [text] (and any [attachments]) in the current chat (a new chat if
  /// none) and runs the agent.
  Future<void> send(String text, {required String defaultPrompt, List<Attachment> attachments = const []}) async {
    final t = text.trim();
    if ((t.isEmpty && attachments.isEmpty) || isRunning) return;
    var c = current;
    if (c == null) {
      final title = t.isNotEmpty ? t : attachments.first.name;
      c = Chat(title: title.length > 40 ? '${title.substring(0, 40)}…' : title);
      chats[c.id] = c;
      currentId = c.id;
    }
    c.messages.add(ChatMessage(role: 'user', content: t, attachments: List.of(attachments)));
    await _run(c, defaultPrompt);
  }

  /// Drops everything after the last user message and asks again.
  Future<void> regenerate({required String defaultPrompt}) async {
    final c = current;
    if (c == null || isRunning) return;
    final i = c.messages.lastIndexWhere((m) => m.role == 'user');
    if (i < 0) return;
    c.messages.removeRange(i + 1, c.messages.length);
    await _run(c, defaultPrompt);
  }

  void stop() {
    final id = currentId;
    if (id != null) running[id]?.cancel();
  }

  Future<void> _run(Chat c, String defaultPrompt) async {
    final token = CancelToken();
    running[c.id] = token;
    _changed(c);
    try {
      await agent.run(
        chat: c,
        systemPrompt: settings.systemPrompt.trim().isEmpty ? defaultPrompt : settings.systemPrompt,
        maxSteps: settings.maxSteps,
        cancel: token,
        onUpdate: () => _changed(c),
      );
    } finally {
      running.remove(c.id);
      _saveDebounce?.cancel();
      await _persist(c);
      notifyListeners();
    }
  }

  /// One tiny non-tool request to check a provider and its key.
  Future<String?> testProvider(ProviderConfig pc) async {
    final single = ProviderPool(providers: () => [pc], keyFor: (id) => secrets.read(apiKeyId(id)), clientFactory: httpClient);
    try {
      await single.complete(
        messages: [
          {'role': 'user', 'content': 'ping'},
        ],
        cancel: CancelToken(),
        timeout: const Duration(seconds: 40),
      );
      pool.statusOf(pc.id)
        ..health = ProviderHealth.ok
        ..lastError = null
        ..cooldownUntil = null
        ..lastUsed = DateTime.now();
      notifyListeners();
      return null;
    } catch (e) {
      final s = pool.statusOf(pc.id);
      s.health = ProviderHealth.error;
      s.lastError = e is ProviderError ? e.message : e.toString();
      notifyListeners();
      return s.lastError;
    }
  }
}
