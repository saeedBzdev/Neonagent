import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../tools/file_tools.dart';
import '../tools/browser_tools.dart';
import '../tools/image_tools.dart';
import '../tools/kb_tools.dart';
import '../tools/memory_tools.dart';
import '../tools/phone_tools.dart';
import '../tools/skill_tools.dart';
import '../tools/system_tools.dart';
import '../tools/tool.dart';
import '../tools/video_tools.dart';
import '../tools/web_tools.dart';
import 'agent.dart';
import 'app_lock.dart';
import 'artifacts.dart';
import 'backup.dart';
import 'browser/browser_logic.dart';
import 'browser/browser_session.dart';
import 'background_runs.dart';
import 'export/export_files.dart';
import 'knowledge_base.dart';
import 'chat_search.dart';
import 'llm.dart';
import 'connectors_catalog.dart';
import 'mcp.dart';
import 'memory_store.dart';
import 'plan.dart';
import 'models.dart';
import 'native.dart';
import 'net_guard.dart';
import 'permissions.dart';
import 'persona.dart';
import 'scheduled_tasks.dart';
import 'tool_audit.dart';
import 'secrets.dart';
import 'skills.dart';
import 'version.dart';

/// All tool names, in the order the settings screen lists them.
const kToolNames = <String>[
  'web_search',
  'fetch_url',
  'generate_image',
  'generate_video',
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
  'phone_open_app',
  kMemorySaveTool,
  kKbSearchTool,
  kSkillLoadTool,
  kBrowserOpenTool,
  kBrowserReadTool,
  kBrowserFillTool,
  kBrowserClickTool,
];

/// App-wide state: settings, chats, providers, SSH hosts and the agent.
/// Everything is stored locally (Hive); secrets go to [SecretStore].
class AppState extends ChangeNotifier {
  final SecretStore secrets;
  final NativeBridge native;
  final http.Client Function()? httpClient;
  late Box<String> _cfg;
  late Box<String> _chats;

  /// Long-term memory items (encrypted box `memory_enc`).
  late MemoryStore memory;

  /// Per-persona pinned files (index in the encrypted box `kb_enc`, text
  /// copies in `<data>/kb`, outside the workspace the agent can write).
  late KnowledgeBase kb;

  /// Tool activity log (encrypted box `audit_enc`, device-local, not in backups).
  late ToolAuditLog audit;

  /// Scheduled tasks (encrypted box `tasks_enc`; see scheduled_tasks.dart).
  late ScheduledTaskStore tasks;

  /// Imported skills (encrypted box `skills_enc`; see skills.dart).
  late SkillStore skills;

  /// The agent's in-app browser (WebView made on first use).
  final BrowserSession browser = BrowserSession();
  late final TaskScheduler scheduler = TaskScheduler(native: native);
  late String dataDir;

  AppSettings settings = AppSettings();
  List<ProviderConfig> providers = [];
  List<SshHost> sshHosts = [];
  List<McpServerConfig> mcpServers = [];

  /// Connectors store catalog (bundled JSON, refreshed from GitHub at most weekly).
  late final ConnectorsCatalogStore connectors = ConnectorsCatalogStore(
    read: (key) async => _cfg.get(key),
    write: (key, value) async {
      if (value == null) {
        await _cfg.delete(key);
      } else {
        await _cfg.put(key, value);
      }
    },
    clientFactory: httpClient,
  );
  final Map<String, Chat> chats = {};
  String? currentId;

  /// Personas, the built-in Default first (see persona.dart).
  List<Persona> personas = [Persona.builtInDefault()];

  /// The persona a new chat (or a new temporary chat) starts with: what the
  /// user picked on the empty chat screen. Kept for the session.
  String newChatPersonaId = kDefaultPersonaId;

  /// The open temporary chat, if any. Kept only here (never in [chats],
  /// never in Hive), so it is not listed, searched, pinned or saved, and
  /// it is gone when the user leaves it or the app process dies.
  Chat? tempChat;
  final Map<String, CancelToken> running = {};

  /// Bumped when theme or language change: the only thing the app shell
  /// (MaterialApp) listens to, so streaming tokens never rebuild it.
  final ValueNotifier<int> appearance = ValueNotifier<int>(0);

  late final ProviderPool pool;
  late final PermissionGate gate;

  /// Neon Auto: the chain, its counters and resting entries (see neon_auto.dart).
  late final NeonAutoRouter autoRouter = NeonAutoRouter(
    settings: () => settings.neonAuto,
    userEntries: () => autoUserEntries,
    save: _saveAutoUsageSoon,
    onKeyOff: (_) => notifyListeners(),
  );
  late final Agent agent;
  late final McpManager mcp;

  /// Foreground service + "reply ready" notices for runs (see background_runs.dart).
  late final BackgroundRuns background = BackgroundRuns(
    native: native,
    askedBefore: () => settings.notifAsked,
    markAsked: () async {
      settings.notifAsked = true;
      // Persist quietly: no appearance bump, nothing on screen depends on it.
      if (_ready) await _cfg.put('settings', jsonEncode(settings.toJson()));
    },
  );

  AppState({required this.secrets, this.native = const NativeBridge(), this.httpClient}) {
    pool = ProviderPool(
      providers: () => providers,
      keyFor: (id) => secrets.read(apiKeyId(id)),
      clientFactory: httpClient,
      onStreamUsageRejected: _rememberNoStreamUsage,
    )..onStatusChange = notifyListeners;
    pool.autoRouter = autoRouter;
    gate = PermissionGate(policyOf: (t) => settings.policyFor(t), autoAllow: _browserAutoAllow);
    agent = Agent(
      pool: pool,
      tools: buildTools,
      gate: gate,
      workspace: () => workspaceDir,
      imageClient: httpClient,
      onToolAudit: (chat, call, d, st, took) => unawaited(recordToolCall(chat, call, d, st, took)),
    );
    mcp = McpManager(
      servers: () => mcpServers,
      secretFor: secrets.read,
      clientFactory: httpClient,
      workspace: () => _ready ? workspaceDir : null,
      pins: () => settings.mcpPins,
      savePins: () async {
        if (_ready) await saveSettings();
      },
    )..onChange = notifyListeners;
  }

  String get workspaceDir => p.join(dataDir, 'workspace');
  bool _ready = false;

  /// Optional biometric app lock (off by default).
  late final AppLock lock = AppLock(native: native, settings: () => settings, save: saveSettings);

  /// [headless]: a scheduled run in the background (no screen): the app
  /// lock and the secure-screen flag are left alone.
  Future<void> init(String dir, {bool headless = false}) async {
    dataDir = dir;
    Hive.init(p.join(dir, 'db'));
    final cipher = HiveAesCipher(await _dbKey());
    _cfg = await openEncryptedBox('config', cipher);
    _chats = await openEncryptedBox('chats', cipher);
    memory = MemoryStore(await openEncryptedBox('memory', cipher));
    kb = KnowledgeBase(await openEncryptedBox('kb', cipher), kbDir);
    audit = ToolAuditLog(await openEncryptedBox('audit', cipher));
    tasks = ScheduledTaskStore(await openEncryptedBox('tasks', cipher));
    skills = SkillStore(await openEncryptedBox('skills', cipher));
    if (_dataWasReset) await _cfg.put(kDataResetNoticeKey, '1');
    final s = _cfg.get('settings');
    if (s != null) settings = AppSettings.fromJson(jsonDecode(s) as Map<String, dynamic>);
    final pr = _cfg.get('providers');
    if (pr != null) providers = [for (final e in jsonDecode(pr) as List) ProviderConfig.fromJson(Map<String, dynamic>.from(e as Map))];
    autoRouter.loadUsage(_cfg.get(_autoUsageKey));
    final mc = _cfg.get('mcp');
    if (mc != null) mcpServers = [for (final e in jsonDecode(mc) as List) McpServerConfig.fromJson(Map<String, dynamic>.from(e as Map))];
    final pe = _cfg.get('personas');
    if (pe != null) {
      final list = <Persona>[];
      for (final e in jsonDecode(pe) as List) {
        try {
          list.add(Persona.fromJson(Map<String, dynamic>.from(e as Map)));
        } catch (_) {}
      }
      personas = normalizePersonas(list);
    } else {
      // Upgrade: the Default persona takes over the current settings (its
      // prompt is Settings → System prompt) and owns the existing memory.
      personas = [Persona.builtInDefault()];
      await _cfg.put('personas', _personasJson());
    }
    final sh = _cfg.get('ssh');
    if (sh != null) sshHosts = [for (final e in jsonDecode(sh) as List) SshHost.fromJson(Map<String, dynamic>.from(e as Map))];
    for (final v in _chats.values) {
      try {
        final c = Chat.fromJson(jsonDecode(v) as Map<String, dynamic>);
        chats[c.id] = c;
      } catch (_) {}
    }
    await Directory(workspaceDir).create(recursive: true);
    // A chat export shared just before the app was killed.
    unawaited(sweepExportTmp(dir));
    unawaited(kb.sweep());
    if (!headless) {
      // Cold start: locked (content covered) before the first frame when the lock is on.
      lock.coldStart();
      if (settings.secureScreen) unawaited(lock.applySecureScreen());
    }
    _ready = true;
  }

  /// Asks the user (always, never remembered) before `fetch_url` reads a
  /// loopback / LAN / link-local address, in the chat whose run asked.
  Future<bool> _askLocalNetwork(Uri target, CancelToken cancel) async {
    if (gate.ask == null || cancel.isCancelled) return false;
    String chatId = '';
    for (final e in running.entries) {
      if (identical(e.value, cancel)) chatId = e.key;
    }
    // Nobody is there to say yes in a scheduled run.
    if (_unattended.contains(chatId)) return false;
    final call = ToolCallRec(
      id: 'net-${DateTime.now().microsecondsSinceEpoch}',
      name: kFetchLocalTool,
      args: jsonEncode({'url': target.toString(), 'network': 'local'}),
    );
    return gate.askUser(call, chatId: chatId, cancel: cancel);
  }

  /// Secure-storage id of the 32-byte Hive encryption key.
  static const kDbKeyId = 'hive:key';

  /// Config entry set when the encrypted data had to be reset (key lost);
  /// the chat screen shows a one-time notice and clears it.
  static const kDataResetNoticeKey = 'notice:dataReset';

  bool _dataWasReset = false;

  /// True until the user has seen the "local data was reset" notice.
  bool get pendingDataResetNotice => _ready && _cfg.get(kDataResetNoticeKey) == '1';

  Future<void> ackDataResetNotice() async {
    if (_ready) await _cfg.delete(kDataResetNoticeKey);
  }

  static void _dbLog(String msg) {
    developer.log(msg, name: 'NeonAgent.db', level: 900); // WARNING
    debugPrint('[NeonAgent.db] $msg');
  }

  /// The database key from secure storage (Android Keystore); made on first
  /// launch. When encrypted boxes exist but the key is missing or unreadable
  /// (Keystore reset, restore to another device), the old data cannot be
  /// decrypted: it is deleted, a new key is saved (and read back to verify),
  /// and the user gets a one-time notice.
  Future<List<int>> _dbKey() async {
    String? saved;
    try {
      saved = await secrets.read(kDbKeyId);
    } catch (e) {
      _dbLog('reading the database key failed (${e.runtimeType})');
    }
    if (saved != null) {
      try {
        final k = base64Decode(saved);
        if (k.length == 32) return k;
      } catch (_) {}
      _dbLog('the saved database key is malformed');
    }
    final hadData = await Hive.boxExists('config_enc') || await Hive.boxExists('chats_enc') || await Hive.boxExists('memory_enc') || await Hive.boxExists('audit_enc') || await Hive.boxExists('kb_enc') || await Hive.boxExists('tasks_enc') || await Hive.boxExists('skills_enc');
    if (hadData) {
      _dbLog('encrypted boxes exist but their key is missing or unreadable; resetting local data with a new key');
      await Hive.deleteBoxFromDisk('config_enc');
      await Hive.deleteBoxFromDisk('chats_enc');
      await Hive.deleteBoxFromDisk('memory_enc');
      await Hive.deleteBoxFromDisk('audit_enc');
      await Hive.deleteBoxFromDisk('kb_enc');
      await Hive.deleteBoxFromDisk('tasks_enc');
      await Hive.deleteBoxFromDisk('skills_enc');
      _dataWasReset = true;
    }
    final k = Hive.generateSecureKey();
    final encoded = base64Encode(k);
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await secrets.delete(kDbKeyId); // drop a corrupt or unreadable entry first
        await secrets.write(kDbKeyId, encoded);
        if (await secrets.read(kDbKeyId) == encoded) return k;
      } catch (e) {
        _dbLog('saving the database key failed (${e.runtimeType})');
      }
    }
    _dbLog('the new database key could not be verified in secure storage; data may not survive a restart');
    return k;
  }

  /// Opens the encrypted box `<name>_enc`. A plain box `<name>` left by an
  /// older version is copied into it and then deleted (one-time migration;
  /// if the app dies half-way the plain box is still there and the copy
  /// simply runs again). An encrypted box that cannot be opened with the
  /// key (the key was lost) is unreadable anyway and starts empty.
  static Future<Box<String>> openEncryptedBox(String name, HiveCipher cipher) async {
    final encName = '${name}_enc';
    Box<String> box;
    try {
      box = await Hive.openBox<String>(encName, encryptionCipher: cipher);
    } catch (e) {
      debugPrint('NeonAgent: encrypted box $encName unreadable ($e); starting it empty');
      await Hive.deleteBoxFromDisk(encName);
      box = await Hive.openBox<String>(encName, encryptionCipher: cipher);
    }
    if (await Hive.boxExists(name)) {
      final old = await Hive.openBox<String>(name);
      final data = <String, String>{
        for (final k in old.keys)
          if (old.get(k) != null) k.toString(): old.get(k)!,
      };
      await box.putAll(data);
      await box.flush();
      await old.deleteFromDisk();
    }
    return box;
  }

  List<AgentTool> buildTools() {
    final own = _ownTools();
    return [
      ...own,
      ...mcp.tools(builtIn: {for (final t in own) t.name}).where((t) => settings.policyFor(t.name) != ToolPolicy.deny),
    ];
  }

  List<AgentTool> _ownTools() => [
    WebSearchTool(client: httpClient, keyFor: secrets.read, proxyUrl: () => settings.searchProxyUrl, useProxy: () => settings.useSearchProxy),
    FetchUrlTool(
      client: httpClient,
      keyFor: secrets.read,
      proxyUrl: () => settings.searchProxyUrl,
      useProxy: () => settings.useSearchProxy,
      allowLocal: _askLocalNetwork,
    ),
    if (imageGenConfig() != null)
      GenerateImageTool(config: imageGenConfig, keyFor: (id) => secrets.read(apiKeyId(id)), root: () => workspaceDir, client: httpClient),
    if (videoGenConfig() != null)
      GenerateVideoTool(config: videoGenConfig, keyFor: (id) => secrets.read(apiKeyId(id)), root: () => workspaceDir, client: httpClient),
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
    PhoneOpenAppTool(native),
    MemorySaveTool(_saveMemoryFromAgent),
    KbSearchTool(_kbSearchFromAgent),
    SkillLoadTool(load: _skillLoadFromAgent, available: _skillNamesForRun),
    BrowserOpenTool(browser, onUse: _browserUsed),
    BrowserReadTool(browser, onUse: _browserUsed),
    BrowserFillTool(browser, onUse: _browserUsed, onNeedsUser: _browserNeedsUser),
    BrowserClickTool(browser, confirm: _confirmBrowserClick, onUse: _browserUsed, submitWithoutAsking: _submitWithoutAsking),
  ].where((t) => settings.policyFor(t.name) != ToolPolicy.deny).toList();

  /// The provider + model chosen for image generation, or null if not set up
  /// (no provider picked, it was deleted, or no model name).
  /// With no provider picked, the free keyless image service (Neon Free)
  /// unless the user turned it off.
  ImageGenConfig? imageGenConfig() {
    final id = settings.imageProviderId;
    final model = cleanConfigText(settings.imageModel);
    if (id == null) return settings.imageNeonFree ? (provider: neonFreeImageProvider, model: kNeonFreeImageModel) : null;
    if (model.isEmpty) return null;
    for (final pc in providers) {
      if (pc.id == id) return (provider: pc, model: model);
    }
    return null;
  }

  /// The pseudo-provider of the free image service (never stored, no key).
  static final neonFreeImageProvider = ProviderConfig(
    id: kNeonFreeImageId,
    name: 'Neon Free',
    baseUrl: 'https://$kNeonFreeImageHost',
    model: kNeonFreeImageModel,
    presetId: kNeonFreeImageId,
  );

  // ---------------------------------------------------------------- Neon Free / model picker

  /// Key in the config box: Neon Free was added once by itself (so it is not
  /// added again after the user removes it).
  static const _neonFreeSeededKey = 'neonFreeSeeded';

  /// First start with no provider configured: Neon Free becomes the
  /// default. Never touches an install that already has providers or that
  /// had Neon Free added (and maybe removed) before. Returns true if added.
  Future<bool> seedNeonFreeIfFresh() async {
    if (!_ready || providers.isNotEmpty || _cfg.get(_neonFreeSeededKey) != null) return false;
    providers.add(neonFreeProvider());
    await _cfg.put(_neonFreeSeededKey, '1');
    await saveProviders();
    return true;
  }

  /// Key in the config box: Neon Auto was added once by itself (first start or upgrade).
  static const _neonAutoSeededKey = 'neonAutoSeeded';

  /// Key in the config box: Neon Auto's per-entry counters and resting state.
  static const _autoUsageKey = 'neonAutoUsage';

  /// Neon Auto becomes the default where the user never chose a provider:
  /// a fresh install (no providers), or an install whose only provider is
  /// the Neon Free entry the app added by itself (0.2.2). Neon Free stays
  /// in the list. An install where the user added or picked providers is
  /// never changed. Runs once. Returns true if Neon Auto was added.
  Future<bool> seedNeonAutoIfFresh() async {
    if (!_ready || _cfg.get(_neonAutoSeededKey) != null) return false;
    final fresh = providers.isEmpty && _cfg.get(_neonFreeSeededKey) == null;
    final onlySeededFree = providers.length == 1 && providers.first.isNeonFree && _cfg.get(_neonFreeSeededKey) != null;
    await _cfg.put(_neonAutoSeededKey, '1');
    if (!fresh && !onlySeededFree) return false;
    if (providers.any((p) => p.isNeonAuto)) return false;
    providers.insert(0, neonAutoProvider());
    if (fresh) await _cfg.put(_neonFreeSeededKey, '1');
    await saveProviders();
    return true;
  }

  /// The Neon Auto entry, if the user has one.
  ProviderConfig? get neonAutoEntry => providers.where((p) => p.isNeonAuto).firstOrNull;

  /// The user's own providers as Neon Auto entries (enabled ones, in their
  /// order; Neon Free is the Pollinations built-in already).
  List<AutoEntry> get autoUserEntries => [
    for (final p in providers)
      if (p.enabled && !p.isNeonAuto && !p.isNeonFree)
        userAutoEntry(id: p.id, name: p.name.trim().isEmpty ? (Uri.tryParse(p.baseUrl)?.host ?? p.baseUrl) : p.name.trim(), baseUrl: p.baseUrl, model: p.model, gemini: p.isGemini),
  ];

  /// Saves Neon Auto's counters (a small write, a few per turn).
  void _saveAutoUsageSoon() {
    if (_ready) unawaited(_cfg.put(_autoUsageKey, autoRouter.encodeUsage()));
  }

  /// Saves the Neon Auto choices (order, entries off, prefer own keys, privacy).
  Future<void> saveNeonAuto() => saveSettings();

  /// The Neon Free provider entry, if the user has one.
  ProviderConfig? get neonFreeEntry => providers.where((p) => p.isNeonFree).firstOrNull;

  /// The provider that answers the next message of the open chat (or a new
  /// one): the persona's provider when it has one and it is on, else the
  /// first enabled provider. Null when none is enabled.
  ProviderConfig? get activeChatProvider {
    final pe = personaById(current?.personaId ?? newChatPersonaId);
    final en = providers.where((p) => p.enabled).toList();
    if (pe.providerId != null) {
      final pref = en.where((p) => p.id == pe.providerId).firstOrNull;
      if (pref != null) return pref;
    }
    return en.firstOrNull;
  }

  /// The model picker on the chat screen: [providerId] answers from the next
  /// message. It is turned on and moved to the top of the provider order
  /// (the others stay as failover); a persona with its own provider is
  /// pointed at it. [kNeonFreePresetId] adds Neon Free first if missing.
  Future<void> selectChatProvider(String providerId) async {
    var pc = switch (providerId) {
      kNeonFreePresetId => neonFreeEntry,
      kNeonAutoPresetId => neonAutoEntry,
      _ => providers.where((p) => p.id == providerId).firstOrNull,
    };
    if (pc == null && providerId == kNeonFreePresetId) {
      pc = neonFreeProvider();
      providers.add(pc);
    }
    if (pc == null && providerId == kNeonAutoPresetId) {
      pc = neonAutoProvider();
      providers.add(pc);
    }
    if (pc == null) return;
    pc.enabled = true;
    providers
      ..remove(pc)
      ..insert(0, pc);
    // The pick is the user's selection: it is saved on the persona (which is
    // per chat), not just in the provider order, so the run's model choice
    // is the picked provider even when the persona had none before.
    final pe = personaById(current?.personaId ?? newChatPersonaId);
    if (pe.providerId != pc.id || pe.model.isNotEmpty) {
      pe
        ..providerId = pc.id
        ..model = '';
      await savePersonas();
    }
    await saveProviders();
  }

  /// The provider + model chosen for video generation, or null if not set up.
  VideoGenConfig? videoGenConfig() {
    final id = settings.videoProviderId;
    final model = cleanConfigText(settings.videoModel);
    if (id == null || model.isEmpty) return null;
    for (final pc in providers) {
      if (pc.id == id) return (provider: pc, model: model, seconds: settings.videoSeconds.trim(), size: settings.videoSize.trim());
    }
    return null;
  }

  // ---------------------------------------------------------------- attachments

  String get uploadsDir => p.join(workspaceDir, 'uploads');

  /// Opens a picker and copies the chosen files into `uploads/`.
  /// [source]: `gallery` (photo picker), `camera` or `files` (any document).
  /// Returns the usable attachments and the names of files that were refused
  /// (too large, unreadable, or an image Android could not decode).
  Future<({List<Attachment> files, List<String> rejected})> pickAttachments({String source = 'files', int maxItems = 4}) async {
    await Directory(uploadsDir).create(recursive: true);
    final raw = await native.pickAttachments(dir: uploadsDir, source: source, maxItems: maxItems, maxImageBytes: kMaxImageBytes);
    return importPicked(raw);
  }

  /// Turns the native picker's per-file maps into [Attachment]s (testable without a device).
  Future<({List<Attachment> files, List<String> rejected})> importPicked(List<Map<String, dynamic>> raw) async {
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
      final nativeKind = r['kind']?.toString();
      final binary = r['binary'] == true && nativeKind != 'pdf' && nativeKind != 'doc';
      var kind = nativeKind == 'image'
          ? 'image'
          : nativeKind == 'doc'
          ? 'doc'
          : attachmentKind(name, mime, binary: binary);
      if (kind == 'image' && nativeKind != 'image') {
        // An image Android could not decode.
        rejected.add(name);
        try {
          await File(path).delete();
        } catch (_) {}
        continue;
      }
      // Any other binary (zip, apk, audio…) still goes into the workspace; the model gets its path.
      kind ??= 'file';
      String? textPath;
      final extracted = r['pdfText'] ?? r['docText'];
      if ((kind == 'pdf' || kind == 'doc') && extracted is String && extracted.trim().isNotEmpty) {
        final side = File('$path.txt');
        await side.writeAsString(extracted);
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
    appearance.value++;
    notifyListeners(); // apply instantly, then persist
    await _persistConfig('settings', jsonEncode(settings.toJson()));
  }

  /// A provider rejected `stream_options` (see [ProviderPool]): stop sending it there.
  void _rememberNoStreamUsage(ProviderConfig p) {
    for (final x in providers) {
      if (x.id == p.id) x.noStreamUsage = true;
    }
    if (_ready) unawaited(saveProviders());
  }

  Future<void> saveProviders() async {
    notifyListeners(); // apply instantly, then persist
    await _cfg.put('providers', jsonEncode(providers.map((e) => e.toJson()).toList()));
  }

  Future<void> saveSshHosts() async {
    notifyListeners(); // apply instantly, then persist
    await _cfg.put('ssh', jsonEncode(sshHosts.map((e) => e.toJson()).toList()));
  }

  Future<void> saveMcpServers() async {
    notifyListeners();
    await _persistConfig('mcp', jsonEncode(mcpServers.map((e) => e.toJson()).toList()));
  }

  /// Persistence seam: when set (tests), config values are stored here
  /// instead of Hive — its file IO cannot complete inside a widget-test
  /// FakeAsync zone, which would hang any flow that awaits a save.
  @visibleForTesting
  static Future<void> Function(String key, String value)? persistHook;

  Future<void> _persistConfig(String key, String value) async {
    final h = persistHook;
    if (h != null) return h(key, value);
    await _cfg.put(key, value);
  }

  Future<void> deleteMcpServer(McpServerConfig s) async {
    mcpServers.remove(s);
    mcp.forget(s.id);
    await secrets.delete(mcpSecretId(s.id));
    await saveMcpServers();
  }

  /// Built-in tool names in use (for MCP de-duplication in Settings).
  Set<String> get builtInToolNames => {for (final t in _ownTools()) t.name};

  Future<void> deleteProvider(ProviderConfig pc) async {
    providers.remove(pc);
    autoRouter.usage.remove(pc.id);
    _saveAutoUsageSoon();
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

  /// Pinned chats first, then by last update (see [sortChats]).
  List<Chat> get chatList => sortChats(chats.values);
  Chat? get current {
    final id = currentId;
    if (id == null) return null;
    final t = tempChat;
    if (t != null && t.id == id) return t;
    return chats[id];
  }

  bool get isRunning => currentId != null && running.containsKey(currentId);

  /// True while the open chat is temporary.
  bool get inTemporaryChat => current?.temporary ?? false;

  /// Opens a chat (null = a new, empty one). Leaving a temporary chat
  /// discards it (its run is stopped, its attachments deleted).
  void openChat(String? id) {
    final t = tempChat;
    if (t != null && t.id != id) _discardTemp(t);
    currentId = id;
    notifyListeners();
  }

  /// Starts a fresh temporary chat (discarding any open one).
  void startTemporaryChat() {
    final old = tempChat;
    if (old != null) _discardTemp(old);
    final c = Chat(temporary: true, useMemory: false, personaId: personaById(newChatPersonaId).id);
    tempChat = c;
    currentId = c.id;
    notifyListeners();
  }

  /// Discards the open temporary chat, if any, without opening another.
  void closeTemporaryChat() {
    final t = tempChat;
    if (t == null) return;
    _discardTemp(t);
    if (currentId == t.id) currentId = null;
    notifyListeners();
  }

  void _discardTemp(Chat t) {
    running.remove(t.id)?.cancel();
    _saveTimers.remove(t.id)?.cancel();
    tempChat = null;
    for (final m in t.messages) {
      for (final a in m.attachments) {
        unawaited(discardAttachment(a));
      }
    }
  }

  /// Turns long-term memory on or off for one saved chat.
  Future<void> setChatMemory(String id, bool on) async {
    final c = chats[id];
    if (c == null || c.useMemory == on) return;
    c.useMemory = on;
    notifyListeners();
    await _chats.put(c.id, jsonEncode(c.toJson()));
  }

  // ---------------------------------------------------------------- personas

  String _personasJson() => jsonEncode([for (final p in personas) p.toJson()]);

  Persona get defaultPersona => personas.firstWhere((p) => p.isDefault, orElse: Persona.builtInDefault);

  /// The persona with [id]; the Default one for null or an unknown id (a
  /// deleted persona, or data from another device).
  Persona personaById(String? id) {
    for (final p in personas) {
      if (p.id == id) return p;
    }
    return defaultPersona;
  }

  /// The open chat's persona, or the one picked for a new chat.
  Persona get activePersona {
    final c = current;
    return personaById(c == null ? newChatPersonaId : c.personaId);
  }

  /// The persona's system prompt as typed (Default: Settings → System prompt).
  String personaPrompt(Persona p) => p.isDefault ? settings.systemPrompt : p.systemPrompt;

  Future<void> savePersonas() async {
    personas = normalizePersonas(personas);
    notifyListeners();
    if (_ready) await _cfg.put('personas', _personasJson());
  }

  /// Adds [p] or replaces the persona with its id. For the Default persona
  /// [prompt] goes to Settings → System prompt (its one home).
  Future<void> upsertPersona(Persona p, {String? prompt}) async {
    p.sanitize();
    if (p.name.isEmpty && !p.isDefault) p.name = '…';
    if (prompt != null) {
      if (p.isDefault) {
        settings.systemPrompt = prompt;
      } else {
        p.systemPrompt = prompt.length > kMaxPersonaPromptChars ? prompt.substring(0, kMaxPersonaPromptChars) : prompt;
      }
    }
    final i = personas.indexWhere((x) => x.id == p.id);
    if (i >= 0) {
      personas[i] = p;
    } else {
      personas.add(p);
    }
    if (p.isDefault && prompt != null) await saveSettings();
    await savePersonas();
  }

  /// Deletes a persona (never the Default one) and its memory. Its chats
  /// move to the Default persona.
  Future<bool> deletePersona(String id) async {
    if (id == kDefaultPersonaId || !personas.any((p) => p.id == id)) return false;
    personas.removeWhere((p) => p.id == id);
    await memory.clear(personaId: id);
    await kb.clear(personaId: id);
    if (newChatPersonaId == id) newChatPersonaId = kDefaultPersonaId;
    final t = tempChat;
    if (t != null && t.personaId == id) t.personaId = kDefaultPersonaId;
    for (final c in chats.values) {
      if (c.personaId != id) continue;
      c.personaId = kDefaultPersonaId;
      if (_ready) await _chats.put(c.id, jsonEncode(c.toJson()));
    }
    await savePersonas();
    return true;
  }

  /// Sets the persona of chat [chatId] (saved or temporary). A run already
  /// going keeps the persona it started with: the change applies from the
  /// next message. Null [chatId] = the persona for the next new chat.
  Future<void> setChatPersona(String? chatId, String personaId) async {
    final pid = personaById(personaId).id;
    if (chatId == null) {
      newChatPersonaId = pid;
      notifyListeners();
      return;
    }
    final t = tempChat;
    final c = t != null && t.id == chatId ? t : chats[chatId];
    if (c == null || c.personaId == pid) return;
    c.personaId = pid;
    notifyListeners();
    if (!c.temporary && _ready && identical(chats[c.id], c)) await _chats.put(c.id, jsonEncode(c.toJson()));
  }

  /// Every tool a persona can allow: the built-in ones and the MCP tools
  /// connected now, plus MCP tools a persona already names.
  List<String> personaToolChoices() {
    final out = <String>[...kToolNames];
    final seen = out.toSet();
    for (final t in mcp.tools(builtIn: seen)) {
      if (seen.add(t.name)) out.add(t.name);
    }
    for (final p in personas) {
      for (final t in p.allowedTools ?? const <String>{}) {
        if (seen.add(t)) out.add(t);
      }
    }
    return out;
  }

  // ---------------------------------------------------------------- memory

  /// Adds a memory item to [personaId]'s namespace (Default when omitted).
  Future<MemoryItem?> addMemory(String text, {String personaId = kDefaultPersonaId}) async {
    final m = await memory.add(text, personaId: personaById(personaId).id);
    notifyListeners();
    return m;
  }

  Future<void> updateMemory(String id, String text) async {
    await memory.update(id, text);
    notifyListeners();
  }

  Future<void> deleteMemory(String id) async {
    await memory.remove(id);
    notifyListeners();
  }

  /// Deletes all memory, or only [personaId]'s.
  Future<void> clearMemory({String? personaId}) async {
    await memory.clear(personaId: personaId);
    notifyListeners();
  }

  /// Called by `memory_save`, which is only offered in runs where memory is
  /// on. Saves into the persona the run started with ([_runPersona]).
  Future<bool> _saveMemoryFromAgent(String text, CancelToken cancel) async {
    String? chatId;
    for (final e in running.entries) {
      if (identical(e.value, cancel)) chatId = e.key;
    }
    final run = chatId == null ? null : _runPersona[chatId];
    final t = tempChat;
    final c = chatId == null ? null : (t != null && t.id == chatId ? t : chats[chatId]);
    if (c != null && !c.memoryOn) return false; // never into memory from a temporary / memory-off chat
    return (await addMemory(text, personaId: run ?? c?.personaId ?? kDefaultPersonaId)) != null;
  }

  /// The persona id each running chat's run started with.
  final Map<String, String> _runPersona = {};

  /// Knowledge-base files each running chat's run has quoted so far.
  final Map<String, Set<String>> _runKbRefs = {};

  String? _chatIdOf(CancelToken cancel) {
    for (final e in running.entries) {
      if (identical(e.value, cancel)) return e.key;
    }
    return null;
  }

  // ---------------------------------------------------------------- knowledge base

  /// Private folder for knowledge-base text copies (not under [workspaceDir]).
  String get kbDir => p.join(dataDir, 'kb');

  /// Called by `kb_search` (read-only): searches the knowledge base of the
  /// persona the run started with. Works in temporary chats too; it never writes.
  Future<List<KbHit>> _kbSearchFromAgent(String query, int k, CancelToken cancel) async {
    final chatId = _chatIdOf(cancel);
    final pid = (chatId == null ? null : _runPersona[chatId]) ?? kDefaultPersonaId;
    final hits = await kb.search(pid, query, k: k, includeAlways: true);
    if (chatId != null) _runKbRefs.putIfAbsent(chatId, () => {}).addAll(hits.map((h) => h.file.name));
    return hits;
  }

  /// Whether the open chat's persona has pinned files (chat header mark).
  bool kbActiveFor(Chat? c) => _ready && kb.hasFiles(personaById(c == null ? newChatPersonaId : c.personaId).id);

  /// Pins phone files (system picker) to [personaId]. PDFs need their text
  /// extracted by the picker; files are copied into the private kb folder
  /// and the picker's temporary copy is deleted.
  Future<List<(String, KbAddError?)>> pickKbFiles(String personaId) async {
    final tmp = p.join(dataDir, 'kb_tmp');
    await Directory(tmp).create(recursive: true);
    final out = <(String, KbAddError?)>[];
    try {
      final raw = await native.pickAttachments(dir: tmp, source: 'files', maxItems: 10, maxFileBytes: 20 << 20);
      for (final r in raw) {
        final name = r['name']?.toString() ?? 'file';
        final path = r['path']?.toString();
        if (r['error'] != null || path == null) {
          out.add((name, KbAddError.notText));
          continue;
        }
        final pdf = r['pdfText'];
        final res = await kb.addFile(personaById(personaId).id, path, name: name, pdfText: pdf is String ? pdf : null);
        out.add((name, res.error));
      }
    } finally {
      try {
        await Directory(tmp).delete(recursive: true);
      } catch (_) {}
    }
    notifyListeners();
    return out;
  }

  /// Workspace files that can be pinned (text, code, PDF), relative paths.
  Future<List<String>> kbWorkspaceCandidates({int max = 300}) async {
    final out = <String>[];
    final root = Directory(workspaceDir);
    if (!await root.exists()) return out;
    try {
      await for (final e in root.list(recursive: true, followLinks: false)) {
        if (e is! File || !kbAccepts(e.path)) continue;
        out.add(p.relative(e.path, from: workspaceDir));
        if (out.length >= max) break;
      }
    } catch (_) {}
    out.sort();
    return out;
  }

  /// Pins a workspace file ([rel]) to [personaId]. A PDF uses the text the
  /// attachment import saved beside it (`<file>.pdf.txt`), if any.
  Future<KbAddError?> addKbFromWorkspace(String personaId, String rel) async {
    String full;
    try {
      full = safeJoin(workspaceDir, rel);
    } catch (_) {
      return KbAddError.unsupported;
    }
    String? pdfText;
    if (kbIsPdf(full)) {
      final side = File('$full.txt');
      if (await side.exists() && await side.length() <= kKbMaxFileBytes) {
        try {
          pdfText = await side.readAsString();
        } catch (_) {}
      }
    }
    final r = await kb.addFile(personaById(personaId).id, full, pdfText: pdfText);
    notifyListeners();
    return r.error;
  }

  Future<void> removeKbFile(String id) async {
    await kb.remove(id);
    notifyListeners();
  }

  Future<bool> setKbAlwaysInclude(String id, bool on) async {
    final ok = await kb.setAlwaysInclude(id, on);
    notifyListeners();
    return ok;
  }

  // ---------------------------------------------------------------- scheduled tasks

  /// Chats whose current run is unattended (a scheduled task).
  final Set<String> _unattended = {};

  /// Saves [t] (new or edited) and schedules or cancels its work. False when
  /// it is enabled but cannot be scheduled (a one-time task in the past, or
  /// Android refused): it is then saved disabled.
  Future<bool> saveTask(ScheduledTask t) async {
    t.sanitize();
    t.personaId = personaById(t.personaId).id;
    var ok = true;
    if (t.enabled) {
      ok = await scheduler.apply(t);
      if (!ok) t.enabled = false;
    } else {
      await scheduler.cancel(t.id);
    }
    await tasks.put(t);
    notifyListeners();
    return ok;
  }

  Future<bool> setTaskEnabled(String id, bool on) async {
    final t = tasks.byId(id);
    if (t == null) return false;
    t.enabled = on;
    return saveTask(t);
  }

  /// Deletes a task and cancels its work. Its chat stays.
  Future<void> deleteTask(String id) async {
    await scheduler.cancel(id);
    await tasks.remove(id);
    notifyListeners();
  }

  /// Brings WorkManager in line with the saved tasks (app start, import).
  Future<void> syncSchedules() => scheduler.sync(tasks.items);

  /// Whether task [id]'s chat has a run going now.
  bool taskRunning(String id) {
    final c = tasks.byId(id)?.chatId;
    return c != null && running.containsKey(c);
  }

  /// Stops task [id]'s run, if one is going.
  void cancelTaskRun(String id) {
    final c = tasks.byId(id)?.chatId;
    if (c != null) running[c]?.cancel();
  }

  /// Runs task [id] unattended in its own chat (made on the first run; each
  /// run appends to it). Tools that would ask are refused, never approved.
  /// Null when the task is gone or its chat is already running.
  Future<TaskRunStatus?> runScheduledTask(String id, {required String defaultPrompt}) async {
    final t = tasks.byId(id);
    if (t == null || !_ready) return null;
    final pid = personaById(t.personaId).id;
    var c = t.chatId == null ? null : chats[t.chatId];
    if (c != null && running.containsKey(c.id)) return null;
    if (c == null) {
      final title = t.name.isEmpty ? '⏰' : '⏰ ${t.name}';
      c = Chat(title: title.length > 60 ? title.substring(0, 60) : title, personaId: pid);
      chats[c.id] = c;
      t.chatId = c.id;
    }
    c.personaId = pid;
    final from = c.messages.length;
    c.messages.add(ChatMessage(role: 'user', content: t.prompt));
    _unattended.add(c.id);
    try {
      await _run(c, defaultPrompt, unattended: true);
    } finally {
      _unattended.remove(c.id);
    }
    final added = c.messages.length > from ? c.messages.sublist(from) : const <ChatMessage>[];
    final refused = added.any((m) => m.toolCalls.any((x) => x.result == kUnattendedRefusal));
    final last = added.isEmpty ? null : added.last;
    final err = last != null && last.role == 'assistant' ? last.error : null;
    final status = err == 'stopped'
        ? TaskRunStatus.interrupted
        : err != null
        ? TaskRunStatus.failed
        : refused
        ? TaskRunStatus.needsApproval
        : TaskRunStatus.ok;
    t
      ..lastRunAt = DateTime.now()
      ..lastStatus = status;
    // A one-time task is done after its run (a failed one is retried once by WorkManager first).
    if (t.kind == ScheduleKind.once && status != TaskRunStatus.failed && status != TaskRunStatus.interrupted) t.enabled = false;
    if (identical(tasks.byId(t.id), t)) await tasks.put(t);
    notifyListeners();
    if (status != TaskRunStatus.interrupted) {
      await background.notifyScheduled(
        c.id,
        t.name,
        ok: status == TaskRunStatus.ok,
        needsApproval: status == TaskRunStatus.needsApproval,
      );
    }
    return status;
  }

  // ---------------------------------------------------------------- skills

  /// Skills enabled for [p], in name order.
  List<Skill> enabledSkillsFor(Persona p) => [
    for (final s in skills.items)
      if (p.skills.contains(s.id)) s,
  ];

  String _runPersonaId(CancelToken cancel) {
    final chatId = _chatIdOf(cancel);
    return (chatId == null ? null : _runPersona[chatId]) ?? kDefaultPersonaId;
  }

  /// Called by `skill_load` (read-only): the skill only when it is enabled
  /// for the persona the run started with.
  Future<Skill?> _skillLoadFromAgent(String name, CancelToken cancel) async {
    final s = skills.byName(name);
    if (s == null || !personaById(_runPersonaId(cancel)).skills.contains(s.id)) return null;
    return s;
  }

  List<String> _skillNamesForRun(CancelToken cancel) => [for (final s in enabledSkillsFor(personaById(_runPersonaId(cancel)))) s.name];

  /// Stores [s] (a skill of the same name is updated in place) and enables
  /// it for [personaId].
  Future<Skill> addSkill(Skill s, {required String personaId}) async {
    final stored = await skills.put(s);
    final p = personaById(personaId);
    if (p.skills.length < kMaxPersonaSkills) p.skills.add(stored.id);
    await savePersonas();
    return stored;
  }

  Future<void> deleteSkill(String id) async {
    await skills.remove(id);
    for (final p in personas) {
      p.skills.remove(id);
    }
    await savePersonas();
  }

  Future<void> setSkillEnabled(String personaId, String skillId, bool on) async {
    final p = personaById(personaId);
    if (on) {
      if (skills.byId(skillId) == null || p.skills.length >= kMaxPersonaSkills) return;
      p.skills.add(skillId);
    } else {
      p.skills.remove(skillId);
    }
    await savePersonas();
  }

  /// Imports a SKILL.md or a .zip holding one, picked with the system file
  /// picker. Null when the user cancelled. Throws [SkillImportException].
  Future<Skill?> importSkillFromPhone(String personaId) async {
    final tmp = p.join(dataDir, 'skill_tmp');
    await Directory(tmp).create(recursive: true);
    try {
      final raw = await native.pickAttachments(dir: tmp, source: 'files', maxItems: 1, maxFileBytes: kMaxSkillZipBytes);
      if (raw.isEmpty) return null;
      final r = raw.first;
      final path = r['path']?.toString();
      if (r['error'] != null || path == null) throw const SkillImportException(SkillImportError.tooLarge);
      final f = File(path);
      if (await f.length() > kMaxSkillZipBytes) throw const SkillImportException(SkillImportError.tooLarge);
      final s = parseSkillBytes(await f.readAsBytes(), source: r['name']?.toString() ?? '');
      return await addSkill(s, personaId: personaId);
    } finally {
      try {
        await Directory(tmp).delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Imports a skill from an https URL (a SKILL.md or a .zip). Every hop
  /// must be https to a public host (net_guard), the body is capped at
  /// [kMaxSkillZipBytes]. Throws [SkillImportException].
  Future<Skill> importSkillFromUrl(String raw, {required String personaId}) async {
    const badUrl = SkillImportException(SkillImportError.badUrl);
    final first = Uri.tryParse(raw.trim());
    if (first == null || first.scheme != 'https' || first.host.isEmpty) throw badUrl;
    var u = rawSkillUrl(first);
    final client = httpClient?.call() ?? http.Client();
    try {
      for (var hop = 0; ; hop++) {
        if (u.scheme != 'https' || u.host.isEmpty || insecureEndpointReason(u) != null || await isLocalHost(u.host)) throw badUrl;
        final req = http.Request('GET', u)
          ..followRedirects = false
          ..headers['Accept'] = 'text/markdown, text/plain, application/zip;q=0.9, */*;q=0.5';
        final res = await client.send(req).timeout(const Duration(seconds: 30));
        final loc = res.headers['location'];
        if (res.statusCode >= 300 && res.statusCode < 400 && loc != null && loc.isNotEmpty) {
          unawaited(res.stream.drain<void>().catchError((_) {}));
          if (hop >= 4) throw const SkillImportException(SkillImportError.network, 'too many redirects');
          u = u.resolve(loc);
          continue;
        }
        if (res.statusCode != 200) {
          unawaited(res.stream.drain<void>().catchError((_) {}));
          throw SkillImportException(SkillImportError.network, 'HTTP ${res.statusCode}');
        }
        final (bytes, cut) = await readCapped(res.stream, max: kMaxSkillZipBytes).timeout(const Duration(seconds: 60));
        if (cut) throw const SkillImportException(SkillImportError.tooLarge);
        final s = parseSkillBytes(Uint8List.fromList(bytes), source: u.toString());
        return await addSkill(s, personaId: personaId);
      }
    } on TimeoutException {
      throw const SkillImportException(SkillImportError.network, 'timeout');
    } on SocketException {
      throw const SkillImportException(SkillImportError.network);
    } on HandshakeException {
      throw const SkillImportException(SkillImportError.network);
    } on http.ClientException {
      throw const SkillImportException(SkillImportError.network);
    } finally {
      client.close();
    }
  }

  // ---------------------------------------------------------------- agent browser

  /// Asked (always, never remembered) before a browser click that may
  /// submit a form, pay or send, in the chat whose run asked.
  Future<bool> _confirmBrowserClick(Map<String, dynamic> info, String url, CancelToken cancel) async {
    if (gate.ask == null || cancel.isCancelled) return false;
    final chatId = _chatIdOf(cancel) ?? '';
    if (_unattended.contains(chatId)) return false;
    browser.needsUser(chatId);
    _browserNotice(chatId, background.texts.needsYou);
    final href = info['href'];
    final call = ToolCallRec(
      id: 'click-${DateTime.now().microsecondsSinceEpoch}',
      name: kBrowserSubmitTool,
      args: jsonEncode({
        'page': url,
        'element': '${info['text'] ?? ''}',
        'kind': isPaymentClick(info)
            ? 'payment / order / money (always asked)'
            : (info['submit'] == true ? 'form submit' : '${info['tag'] ?? ''}'),
        if (href is String && href.isNotEmpty) 'link': href,
      }),
    );
    final ok = await gate.askUser(call, chatId: chatId, cancel: cancel);
    browser.agentUsed(chatId, _chatTitle(chatId)); // back to "working"
    return ok;
  }

  /// Bumped when an agent run starts using the browser (the chat screen
  /// offers the browser and its "Submit without asking" switch then).
  final ValueNotifier<int> browserTaskStarted = ValueNotifier<int>(0);

  String _chatTitle(String chatId) {
    final t = tempChat;
    if (t != null && t.id == chatId) return '';
    return chats[chatId]?.title ?? '';
  }

  /// A browser tool ran in the run behind [cancel]: that chat's browser task
  /// starts (or goes on). Unattended runs never get here (the tools are refused).
  void _browserUsed(CancelToken cancel) {
    final chatId = _chatIdOf(cancel);
    if (chatId == null || _unattended.contains(chatId)) return;
    if (browser.agentUsed(chatId, _chatTitle(chatId))) browserTaskStarted.value++;
  }

  /// The agent asked for a field only the user may fill (password, card, code).
  void _browserNeedsUser(CancelToken cancel) {
    final chatId = _chatIdOf(cancel);
    if (chatId == null) return;
    browser.needsUser(chatId);
    _browserNotice(chatId, background.texts.browserTakeOver);
  }

  bool _submitWithoutAsking(CancelToken cancel) {
    final t = browser.task;
    final chatId = _chatIdOf(cancel);
    return t != null && chatId != null && t.chatId == chatId && t.running && t.submitWithoutAsking;
  }

  /// Autonomous browser task: once the agent has used the browser in a run
  /// (the user allowed that first step), the other browser steps of the same
  /// run go on without a question each. Clicks that may submit, pay or send
  /// keep their own question ([_confirmBrowserClick]).
  bool _browserAutoAllow(String tool, String chatId) {
    if (!kBrowserTools.contains(tool) || _unattended.contains(chatId)) return false;
    final t = browser.task;
    return t != null && t.chatId == chatId && t.running && running.containsKey(chatId);
  }

  /// A local notice about the browser task in [chatId], unless the user is
  /// looking at it (the browser screen, or that chat with the app open).
  void _browserNotice(String chatId, String text) {
    final front = background.isForeground();
    if (front && (browser.pageVisible || currentId == chatId)) return;
    unawaited(background.notifyBrowser(chatId, _chatTitle(chatId), text));
  }

  /// The pill's ✕: stops the run using the browser and closes the page.
  Future<void> stopBrowserTask() async {
    final t = browser.task;
    if (t != null) running[t.chatId]?.cancel();
    await browser.close();
    notifyListeners();
  }

  /// Attachments waiting to go into the composer (from "Ask the agent about
  /// this page"); the chat screen takes them.
  final List<Attachment> queuedAttachments = [];

  /// "Ask the agent about this page": the open page's text and fields,
  /// trimmed and marked untrusted, saved as a text file in `uploads/` and
  /// queued for the composer of the open chat. Null when no page is open.
  Future<Attachment?> attachBrowserPage() async {
    if (!browser.active) return null;
    final snap = await browser.evalJson(browserSnapshotScript(kAskPageChars));
    final text = formatBrowserSnapshot(snap, maxChars: kAskPageChars);
    await Directory(uploadsDir).create(recursive: true);
    final host = (Uri.tryParse(browser.url)?.host ?? 'page').replaceAll(RegExp(r'[^A-Za-z0-9.-]'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final f = File(p.join(uploadsDir, 'page_${host}_$stamp.txt'));
    await f.writeAsString(text);
    final a = Attachment(
      path: p.relative(f.path, from: workspaceDir),
      name: 'page_$host.txt',
      mime: 'text/plain',
      kind: 'text',
      size: await f.length(),
    );
    queuedAttachments.add(a);
    notifyListeners();
    return a;
  }

  /// Settings → Agent browser → Clear browser data.
  Future<void> clearBrowserData() async {
    await browser.clearData();
    notifyListeners();
  }

  // ---------------------------------------------------------------- backup

  /// Secret ids that belong to the current configuration (never `hive:key`).
  List<String> _backupSecretIds() => [
    for (final pc in providers) apiKeyId(pc.id),
    for (final s in mcpServers) mcpSecretId(s.id),
    for (final h in sshHosts) ...[sshSecretId(h.id), sshPassphraseId(h.id)],
    kKeenableKeyId,
    kBraveSearchKeyId,
    kTavilyKeyId,
  ];

  /// Every secret value saved for the current configuration, so a chat
  /// export can mask any that ended up in a message.
  Future<List<String>> secretValuesForRedaction() async {
    final out = <String>[];
    for (final id in _backupSecretIds()) {
      try {
        final v = await secrets.read(id);
        if (v != null && v.trim().isNotEmpty) out.add(v);
      } catch (_) {}
    }
    return out;
  }

  /// Adds one tool call to the activity log. A temporary chat's call keeps
  /// only the tool, decision, outcome and timing (no chat id, no arguments).
  Future<void> recordToolCall(Chat chat, ToolCallRec call, AuditDecision decision, AuditStatus status, Duration took) async {
    if (!_ready) return;
    final at = DateTime.now();
    var summary = '';
    if (!chat.temporary) {
      try {
        summary = summarizeToolArgs(call.argMap, secrets: await secretValuesForRedaction());
      } catch (_) {
        summary = '';
      }
    }
    try {
      await audit.add(
        AuditEntry(
          at: at,
          chatId: chat.temporary ? '' : chat.id,
          tool: call.name,
          decision: decision,
          status: status,
          durationMs: took.inMilliseconds,
          summary: summary,
          temporary: chat.temporary,
        ),
      );
    } catch (e) {
      debugPrint('NeonAgent: audit log write failed (${e.runtimeType})');
    }
  }

  /// What an export holds: saved chats (never the temporary one), pins,
  /// memory items and settings. Secrets only when [includeSecrets].
  Future<BackupPayload> buildBackup({bool includeSecrets = false}) async {
    final secretValues = <String, String>{};
    if (includeSecrets) {
      for (final id in _backupSecretIds()) {
        if (!isBackupSecretId(id)) continue;
        final v = await secrets.read(id);
        if (v != null && v.isNotEmpty) secretValues[id] = v;
      }
    }
    return BackupPayload(
      appVersion: kAppVersion,
      chats: [
        for (final c in chats.values)
          if (!c.temporary) c.toJson(),
      ],
      memory: [for (final m in memory.items) m.toJson()],
      personas: [for (final p in personas) p.toJson()],
      // File text only while the total stays under kKbBackupMaxBytes; the rest as metadata.
      kb: [for (final e in await kb.exportEntries()) e.toJson()],
      tasks: [for (final t in tasks.items) t.toJson()],
      skills: [for (final s in skills.items) s.toJson()],
      settings: settings.toJson()
        ..remove('notifAsked')
        ..removeWhere((k, _) => AppSettings.deviceLocalKeys.contains(k)),
      providers: [for (final e in providers) e.toJson()],
      mcpServers: [for (final e in mcpServers) e.toJson()],
      sshHosts: [for (final e in sshHosts) e.toJson()],
      secrets: secretValues,
    );
  }

  /// Applies a decrypted backup. Merge adds chats, memory items and
  /// providers / MCP servers / SSH hosts whose id is not here yet and keeps
  /// the current settings. Replace swaps all of them for the backup's (the
  /// open temporary chat is left alone). Secrets are written only when
  /// [importSecrets] and the file has them.
  Future<({int chats, int memory, int secrets, int kb})> applyBackup(BackupPayload b, {required bool replace, bool importSecrets = false}) async {
    var addedChats = 0;
    final incoming = <Chat>[];
    for (final j in b.chats) {
      try {
        incoming.add(Chat.fromJson(j));
      } catch (_) {}
    }
    List<T> parse<T>(List<Map<String, dynamic>> src, T Function(Map<String, dynamic>) f) {
      final out = <T>[];
      for (final j in src) {
        try {
          out.add(f(j));
        } catch (_) {}
      }
      return out;
    }

    final inProviders = parse(b.providers, ProviderConfig.fromJson);
    final inMcp = parse(b.mcpServers, McpServerConfig.fromJson);
    final inSsh = parse(b.sshHosts, SshHost.fromJson);
    final inPersonas = parse(b.personas, Persona.fromJson);
    final inTasks = parse(b.tasks, ScheduledTask.fromJson);

    if (replace) {
      for (final id in chats.keys.toList()) {
        running.remove(id)?.cancel();
        _saveTimers.remove(id)?.cancel();
      }
      chats.clear();
      await _chats.clear();
      if (currentId != null && currentId != tempChat?.id) currentId = null;
      final oldSecretIds = _backupSecretIds().toSet();
      for (final s in mcpServers) {
        mcp.forget(s.id);
      }
      providers = inProviders;
      // A backup from before personas has only the Default one.
      personas = normalizePersonas(inPersonas);
      if (!personas.any((p) => p.id == newChatPersonaId)) newChatPersonaId = kDefaultPersonaId;
      final t = tempChat;
      if (t != null && !personas.any((p) => p.id == t.personaId)) t.personaId = kDefaultPersonaId;
      mcpServers = inMcp;
      sshHosts = inSsh;
      for (final id in oldSecretIds.difference(_backupSecretIds().toSet())) {
        await secrets.delete(id);
      }
      final old = settings;
      try {
        // The app lock stays as set on this phone: a backup must neither turn it
        // off nor turn it on (a lock this phone can't open would lock the user out).
        settings = AppSettings.fromJson(b.settings)
          ..notifAsked = old.notifAsked
          ..appLock = old.appLock
          ..lockTimeout = old.lockTimeout
          ..secureScreen = old.secureScreen;
      } catch (_) {}
    } else {
      bool has<T>(List<T> l, String id, String Function(T) idOf) => l.any((e) => idOf(e) == id);
      providers = [...providers, for (final e in inProviders) if (!has(providers, e.id, (x) => x.id)) e];
      // The Default persona here is kept as it is; new personas are added.
      personas = normalizePersonas([...personas, for (final e in inPersonas) if (!e.isDefault && !has(personas, e.id, (x) => x.id)) e]);
      mcpServers = [...mcpServers, for (final e in inMcp) if (!has(mcpServers, e.id, (x) => x.id)) e];
      sshHosts = [...sshHosts, for (final e in inSsh) if (!has(sshHosts, e.id, (x) => x.id)) e];
    }
    final known = {for (final p in personas) p.id};
    // Skills: replace swaps them; merge keeps the ones here and adds new names.
    // Personas' enabled skills follow the skill they name, dangling ids go.
    final skillIdMap = <String, String>{};
    if (replace) await skills.clear();
    for (final sk in parse(b.skills, Skill.fromJson)) {
      final same = skills.byName(sk.name) ?? skills.byId(sk.id);
      if (same != null) {
        skillIdMap[sk.id] = same.id;
        continue;
      }
      if (skills.items.length >= kMaxSkills) continue;
      await skills.put(sk);
    }
    final skillIds = {for (final s in skills.items) s.id};
    for (final p in personas) {
      p.skills = {
        for (final id in p.skills)
          if (skillIds.contains(skillIdMap[id] ?? id)) skillIdMap[id] ?? id,
      };
    }
    for (final c in incoming) {
      if (chats.containsKey(c.id)) continue;
      if (!known.contains(c.personaId)) c.personaId = kDefaultPersonaId;
      chats[c.id] = c;
      await _chats.put(c.id, jsonEncode(c.toJson()));
      addedChats++;
    }
    final mem = <MemoryItem>[];
    for (final j in b.memory) {
      try {
        final m = MemoryItem.fromJson(j);
        // An item whose persona is not here (old backup: none) goes to Default.
        if (!known.contains(m.personaId)) m.personaId = kDefaultPersonaId;
        mem.add(m);
      } catch (_) {}
    }
    final addedMemory = await memory.importItems(mem, replace: replace);
    final addedKb = await kb.importEntries(
      [
        for (final j in b.kb) ?KbBackupEntry.fromJson(j),
      ],
      personas: known,
      replace: replace,
    );
    // Scheduled tasks come back switched off: nothing runs on its own until
    // the user turns a task on here (which schedules it again).
    if (replace) {
      for (final t in tasks.items) {
        await scheduler.cancel(t.id);
      }
      await tasks.clear();
    }
    for (final t in inTasks) {
      if (tasks.byId(t.id) != null || tasks.items.length >= kMaxTasks) continue;
      t
        ..enabled = false
        ..personaId = known.contains(t.personaId) ? t.personaId : kDefaultPersonaId
        ..chatId = chats.containsKey(t.chatId) ? t.chatId : null;
      await tasks.put(t);
    }
    unawaited(syncSchedules());
    var addedSecrets = 0;
    if (importSecrets) {
      for (final e in b.secrets.entries) {
        if (!isBackupSecretId(e.key) || e.key == kDbKeyId) continue;
        await secrets.write(e.key, e.value);
        addedSecrets++;
      }
    }
    await _cfg.put('providers', jsonEncode(providers.map((e) => e.toJson()).toList()));
    await _cfg.put('mcp', jsonEncode(mcpServers.map((e) => e.toJson()).toList()));
    await _cfg.put('ssh', jsonEncode(sshHosts.map((e) => e.toJson()).toList()));
    await _cfg.put('personas', _personasJson());
    await saveSettings();
    return (chats: addedChats, memory: addedMemory, secrets: addedSecrets, kb: addedKb);
  }

  Future<void> deleteChat(String id) async {
    running.remove(id)?.cancel();
    chats.remove(id);
    _saveTimers.remove(id)?.cancel();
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

  /// Saves [c], unless it was deleted meanwhile (a run that ends after the
  /// user deleted its chat must not write it back; [restoreChat] re-adds it).
  Future<void> _persist(Chat c) async {
    if (c.temporary || !identical(chats[c.id], c)) return;
    c.updatedAt = DateTime.now();
    await _chats.put(c.id, jsonEncode(c.toJson()));
  }

  /// Periodic saves while a chat changes, one timer per chat so two running
  /// chats never cancel each other's save. Streaming re-arms nothing: the
  /// first change starts the timer, later ones ride on it (≤ 1 save / 600 ms).
  final Map<String, Timer> _saveTimers = {};
  void _changed(Chat c) {
    _notifyThrottled();
    if (c.temporary) return; // RAM only
    _saveTimers[c.id] ??= Timer(const Duration(milliseconds: 600), () {
      _saveTimers.remove(c.id);
      unawaited(_persist(c));
    });
  }

  /// Notifies at most once per frame window (~20 fps) while tokens stream:
  /// the first change notifies at once, the rest coalesce into one trailing
  /// notify, so a 2000-token answer is ~100 rebuilds and one timer at a time.
  Timer? _frame;
  bool _framePending = false;
  void _notifyThrottled() {
    if (_frame != null) {
      _framePending = true;
      return;
    }
    notifyListeners();
    _frame = Timer(const Duration(milliseconds: 50), () {
      _frame = null;
      if (_framePending) {
        _framePending = false;
        _notifyThrottled();
      }
    });
  }

  void _flushFrame() {
    _frame?.cancel();
    _frame = null;
    _framePending = false;
  }

  /// Sends [text] (and any [attachments]) in the current chat (a new chat if
  /// none) and runs the agent.
  Future<void> send(String text, {required String defaultPrompt, List<Attachment> attachments = const []}) async {
    final t = text.trim();
    if ((t.isEmpty && attachments.isEmpty) || isRunning) return;
    var c = current;
    if (c == null) {
      final title = t.isNotEmpty ? t : attachments.first.name;
      c = Chat(title: title.length > 40 ? '${title.substring(0, 40)}…' : title, personaId: personaById(newChatPersonaId).id);
      chats[c.id] = c;
      currentId = c.id;
    }
    c.messages.add(ChatMessage(role: 'user', content: t, attachments: List.of(attachments)));
    await _run(c, defaultPrompt);
  }

  /// Replaces the last user message with [text] (same attachments), drops
  /// the replies after it and runs the agent again.
  Future<void> editAndResend(String text, {required String defaultPrompt}) async {
    final c = current;
    final t = text.trim();
    if (c == null || isRunning || t.isEmpty) return;
    final i = c.messages.lastIndexWhere((m) => m.role == 'user');
    if (i < 0) return;
    final old = c.messages[i];
    c.messages.removeRange(i, c.messages.length);
    c.messages.add(ChatMessage(role: 'user', content: t, attachments: old.attachments));
    await _run(c, defaultPrompt);
  }

  /// Renames a chat (empty keeps the old title).
  Future<void> renameChat(String id, String title) async {
    final c = chats[id];
    final t = title.trim();
    if (c == null || t.isEmpty) return;
    c.title = t.length > 80 ? t.substring(0, 80) : t;
    notifyListeners();
    await _chats.put(c.id, jsonEncode(c.toJson()));
  }

  /// Pins or unpins a chat (kept in the encrypted chats box; the chat's
  /// last-update time is left alone so it keeps its place when unpinned).
  Future<void> setPinned(String id, bool pinned) async {
    final c = chats[id];
    if (c == null || c.pinned == pinned) return;
    c
      ..pinned = pinned
      ..pinnedAt = pinned ? DateTime.now() : null;
    notifyListeners();
    await _chats.put(c.id, jsonEncode(c.toJson()));
  }

  /// The system prompt sent to the model: the persona's prompt (Default:
  /// the user's own system prompt; empty = the app default), their custom
  /// instructions, and the persona's memory items when [withMemory] (off
  /// for temporary chats and chats with memory off).
  String effectiveSystemPrompt(String defaultPrompt, {bool withMemory = true, Persona? persona, String kbBlock = '', String skillsBlock = ''}) {
    final pe = persona ?? defaultPersona;
    final own = personaPrompt(pe);
    final base = own.trim().isEmpty ? defaultPrompt : own;
    final ci = settings.customInstructions.trim();
    var out = ci.isEmpty ? base : '$base\n\n## About the user and how they want answers (their own words; follow it):\n$ci';
    final mem = withMemory && _ready ? memory.promptBlock(personaId: pe.id) : '';
    if (mem.isNotEmpty) out = '$out\n\n$mem';
    if (kbBlock.isNotEmpty) out = '$out\n\n$kbBlock';
    if (skillsBlock.isNotEmpty) out = '$out\n\n$skillsBlock';
    return '$out\n\n$kPlanRule\n\n$kUntrustedToolOutputRule';
  }

  /// The system prompt Neon Auto's keyless services get: the persona's
  /// instructions and the safety rules only, never the user's custom
  /// instructions, memory, knowledge base or skills.
  String keylessSystemPrompt(String defaultPrompt, {Persona? persona}) {
    final own = personaPrompt(persona ?? defaultPersona);
    final base = own.trim().isEmpty ? defaultPrompt : own;
    return '$base\n\n$kPlanRule\n\n$kUntrustedToolOutputRule';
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

  Future<void> _run(Chat c, String defaultPrompt, {bool unattended = false}) async {
    final token = CancelToken();
    running[c.id] = token;
    final started = DateTime.now();
    _changed(c);
    // A scheduled run asks for nothing (no permission dialog) and says how it ended itself.
    if (!unattended) unawaited(background.started(c.id));
    final withMemory = c.memoryOn;
    // The persona is read once: switching mid-run applies from the next message.
    final persona = personaById(c.personaId).copy();
    _runPersona[c.id] = persona.id;
    _runKbRefs.remove(c.id);
    final kbOn = kb.hasFiles(persona.id);
    final runSkills = _ready ? enabledSkillsFor(persona) : const <Skill>[];
    var kbCtx = KbContext.empty;
    try {
      if (kbOn) {
        // Read-only, also in temporary chats: the latest user message picks the excerpts.
        final last = c.messages.lastWhere((m) => m.role == 'user', orElse: () => ChatMessage(role: 'user'));
        try {
          kbCtx = await kb.promptContext(persona.id, last.content);
        } catch (_) {}
      }
      await mcp.ensureConnected(timeout: const Duration(seconds: 8));
      await agent.run(
        chat: c,
        systemPrompt: effectiveSystemPrompt(
          defaultPrompt,
          withMemory: withMemory,
          persona: persona,
          kbBlock: kbCtx.block,
          skillsBlock: skillsPromptBlock(runSkills),
        ),
        maxSteps: settings.maxSteps,
        cancel: token,
        onUpdate: () => _changed(c),
        // The persona only narrows the list; an allowed tool still meets the
        // normal permission policy and sheet in the agent loop.
        allowTool: (t) =>
            (withMemory || t.name != kMemorySaveTool) &&
            (kbOn || t.name != kKbSearchTool) &&
            (runSkills.isNotEmpty || t.name != kSkillLoadTool) &&
            persona.allows(t.name),
        model: ModelChoice(
          providerId: persona.providerId,
          model: persona.providerId == null ? '' : persona.model,
          temperature: persona.temperature,
        ),
        unattended: unattended,
        keylessSystemPrompt: keylessSystemPrompt(defaultPrompt, persona: persona),
      );
    } finally {
      final refs = <String>{...kbCtx.files, ...?_runKbRefs[c.id]};
      if (identical(running[c.id], token)) {
        running.remove(c.id);
        _runPersona.remove(c.id);
        _runKbRefs.remove(c.id);
      }
      if (refs.isNotEmpty && c.messages.isNotEmpty && c.messages.last.role == 'assistant') {
        c.messages.last.kbRefs
          ..clear()
          ..addAll(refs);
      }
      try {
        final found = artifactsForTurn(c, workspaceDir, started);
        if (found.isNotEmpty && c.messages.isNotEmpty && c.messages.last.role == 'assistant') {
          c.messages.last.artifacts
            ..clear()
            ..addAll(found);
        }
      } catch (_) {}
      _saveTimers.remove(c.id)?.cancel();
      await _persist(c);
      _flushFrame();
      notifyListeners();
      final last = c.messages.isEmpty ? null : c.messages.last;
      final err = last?.role == 'assistant' ? last!.error : null;
      final bt = unattended
          ? null
          : browser.endTask(
              c.id,
              token.isCancelled || err == 'stopped'
                  ? BrowserTaskStatus.stopped
                  : (err == null ? BrowserTaskStatus.done : BrowserTaskStatus.failed),
            );
      if (bt != null && bt.status != BrowserTaskStatus.stopped) {
        _browserNotice(c.id, bt.status == BrowserTaskStatus.done ? background.texts.browserDone : background.texts.failed);
      }
      if (!unattended) {
        unawaited(background.finished(
          c.id,
          title: c.temporary ? '' : c.title, // a temporary chat's words never reach the lock screen
          outcome: token.isCancelled || err == 'stopped' ? RunOutcome.stopped : (err == null ? RunOutcome.done : RunOutcome.failed),
        ));
      }
    }
  }

  /// Model ids offered by [pc] (`GET <base>/models` with its saved key).
  Future<List<String>> fetchModels(ProviderConfig pc) async => fetchModelList(pc, await secrets.read(apiKeyId(pc.id)), client: httpClient?.call());

  /// One tiny non-tool request to check a provider and its key.
  Future<String?> testProvider(ProviderConfig pc) async {
    final single = ProviderPool(
      providers: () => [pc],
      keyFor: (id) => secrets.read(apiKeyId(id)),
      clientFactory: httpClient,
      onStreamUsageRejected: _rememberNoStreamUsage,
    );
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
