import 'dart:async';

import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../core/file_diff.dart' show FileDiff, kFileWriteTools, previewFileWrite;
import '../core/llm.dart' show CancelToken, kMaxImagesPerMessage, looksLikeAgentTask;
import '../core/models.dart';
import '../core/native.dart' show NativeEvents;
import '../core/scheduled_host.dart' show runTextsOf;
import '../core/share_inbox.dart';
import '../core/voice.dart';
import '../l10n/app_localizations.dart';
import 'chat/chat_drawer.dart';
import 'chat/chat_text.dart';
import 'chat/dialogs.dart';
import 'chat/export_sheet.dart';
import 'chat/usage_view.dart';
import 'chat/message_widgets.dart';
import 'chat/model_picker.dart';
import 'chat/persona_picker.dart';
import 'chat/welcome.dart';
import 'browser_page.dart';
import 'composer.dart';
import 'motion.dart';
import 'permission_sheet.dart';
import 'settings/knowledge_page.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'tokens.dart';
import 'voice_widgets.dart';

export 'chat/chat_drawer.dart';
export 'chat/chat_text.dart';
export 'chat/dialogs.dart';
export 'chat/message_widgets.dart';
export 'chat/model_picker.dart';
export 'chat/persona_picker.dart';
export 'chat/tool_card.dart';
export 'chat/welcome.dart';

class ChatPage extends StatefulWidget {
  final AppState state;
  const ChatPage({super.key, required this.state});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  AppState get s => widget.state;
  int _lastLen = -1;
  late final ShareInbox _share = ShareInbox(take: s.native.takeSharedText, onText: _onShared);
  late final SpeechInput _speech = SpeechInput(s.native);
  late final SpeechOutput _tts = SpeechOutput(s.native);

  @override
  void initState() {
    super.initState();
    s.gate.ask = _ask;
    s.addListener(_autoscroll);
    s.addListener(_takeQueued);
    s.browserTaskStarted.addListener(_onBrowserTask);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _share.start();
      NativeEvents.listen('openChat', _openNotifiedChat);
      _openNotifiedChat();
    });
    if (s.pendingDataResetNotice) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L.of(context).dataResetNotice), duration: const Duration(seconds: 6)),
        );
        s.ackDataResetNotice();
      });
    }
  }

  @override
  void dispose() {
    s.removeListener(_autoscroll);
    s.removeListener(_takeQueued);
    s.browserTaskStarted.removeListener(_onBrowserTask);
    _share.dispose();
    _speech.dispose();
    _tts
      ..stop()
      ..dispose();
    NativeEvents.cancel('openChat', _openNotifiedChat);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool _scrollQueued = false;

  /// Content has scrolled under the top bar (its glass shows).
  bool _scrolled = false;

  /// The floating composer's height (measured), so the list ends above it.
  double _composerHeight = 88;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final under = n.metrics.pixels > 4;
    if (under != _scrolled) setState(() => _scrolled = under);
    return false;
  }

  /// "Ask the agent about this page": the page arrives as an attachment for
  /// the next message (the user adds their question and sends).
  void _takeQueued() {
    if (s.queuedAttachments.isEmpty) return;
    final add = List.of(s.queuedAttachments);
    s.queuedAttachments.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _pending.addAll(add.take((kMaxAttachments - _pending.length).clamp(0, kMaxAttachments))));
      showToast(context, Icons.public, L.of(context).browserPageAttached);
    });
  }

  void _openBrowser() {
    Haptics.tap();
    openBrowserPage(Navigator.of(context), s.browser, state: s);
  }

  /// The agent started using the browser: say so, with a way to watch it
  /// and to set "Submit without asking" for this task.
  void _onBrowserTask() {
    if (!mounted || s.browser.pageVisible) return;
    final l = L.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(l.browserTaskStartedNotice),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: l.browserWatch, onPressed: _openBrowser),
        ),
      );
  }

  void _ownApi() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProvidersPage(state: s, showGuide: true)));

  /// Follows the stream only while the reader is at the bottom (or just sent
  /// a message); never yanks them down while they read earlier text. One
  /// jump per frame at most.
  void _autoscroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    final near = pos.maxScrollExtent - pos.pixels < 220;
    final msgs = s.current?.messages;
    final len = msgs?.length ?? 0;
    final grew = len != _lastLen;
    _lastLen = len;
    final userSent = grew && msgs != null && msgs.isNotEmpty && msgs.last.role == 'user';
    if ((!near && !userSent) || _scrollQueued) return;
    _scrollQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollQueued = false;
      if (mounted && _scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  /// Low-risk tools the user allowed "in this chat", per chat id. Tools that
  /// [needsFreshConsent] are never cached: each call is asked again.
  final Map<String, Set<String>> _allowedInChat = {};

  Future<bool> _ask(ToolCallRec call, {required String chatId, CancelToken? cancel}) async {
    final fresh = needsFreshConsent(call.name);
    final allowed = _allowedInChat.putIfAbsent(chatId, () => <String>{});
    if (!fresh && allowed.contains(call.name)) return true;
    if (!mounted || (cancel?.isCancelled ?? false)) return false;
    // In the background the sheet waits unseen: tell the user it needs them.
    unawaited(s.background.needsAttention(chatId, s.chats[chatId]?.title ?? ''));
    // A file write shows the change it will make; a failed read just means no diff.
    FileDiff? diff;
    if (kFileWriteTools.contains(call.name)) {
      try {
        diff = await previewFileWrite(s.workspaceDir, call);
      } catch (e) {
        debugPrint('NeonAgent: diff preview failed (${e.runtimeType})');
      }
      if (!mounted || (cancel?.isCancelled ?? false)) return false;
    }
    if (!mounted) return false;
    final a = await askPermission(context, call, cancel: cancel, diff: diff);
    if (cancel?.isCancelled ?? false) return false;
    if (!fresh && a == PermissionAnswer.always) {
      s.settings.policies[call.name] = ToolPolicy.allow;
      await s.saveSettings();
    }
    if (!fresh && (a == PermissionAnswer.chat || a == PermissionAnswer.always)) allowed.add(call.name);
    return a != PermissionAnswer.deny;
  }

  /// Files picked for the next message (already copied into the workspace).
  final List<Attachment> _pending = [];

  /// The attach sheet: photos (Android photo picker), camera, or any file.
  Future<void> _attach() async {
    final source = await showAttachSheet(context);
    if (source == null || !mounted) return;
    await _pick(source);
  }

  Future<void> _pick(String source) async {
    final l = L.of(context);
    try {
      final room = kMaxImagesPerMessage - _pending.where((x) => x.isImage).length;
      final r = await s.pickAttachments(source: source, maxItems: room.clamp(1, kMaxImagesPerMessage));
      if (!mounted) return;
      var limited = false;
      for (final a in r.files) {
        final images = _pending.where((x) => x.isImage).length;
        if (_pending.length >= kMaxAttachments || (a.isImage && images >= kMaxImagesPerMessage)) {
          limited = true;
          s.discardAttachment(a);
          continue;
        }
        _pending.add(a);
      }
      setState(() {});
      if (r.rejected.isNotEmpty) {
        showToast(context, Icons.error_outline, l.attachRejected(r.rejected.join(', ')));
      } else if (limited) {
        showToast(context, Icons.info_outline, l.attachLimit);
      }
    } catch (_) {
      if (mounted) showToast(context, Icons.error_outline, l.attachFailed);
    }
  }

  void _removeAttachment(Attachment a) {
    setState(() => _pending.remove(a));
    s.discardAttachment(a);
  }

  /// Set while the composer holds an edit of the last user message.
  bool _editing = false;

  void _startEdit(ChatMessage m) {
    Haptics.tap();
    setState(() => _editing = true);
    _input.text = m.content;
    _input.selection = TextSelection.collapsed(offset: _input.text.length);
  }

  void _cancelEdit() {
    setState(() => _editing = false);
    _input.clear();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l = L.of(context);
    s.background.texts = runTextsOf(l);
  }

  /// A tapped "reply ready" notification opens its chat (if it still exists).
  Future<void> _openNotifiedChat() async {
    String? id;
    try {
      id = await s.native.takeOpenChat();
    } catch (_) {
      return; // not on Android
    }
    if (id == null || !mounted || id == s.currentId) return;
    if (!s.chats.containsKey(id) && id != s.tempChat?.id) return;
    if (!await leaveTempChatOk(context, s) || !mounted) return;
    s.openChat(id);
  }

  /// Text shared from another app: into the composer of a new chat (or the
  /// open one, if the user picks it) as a draft. It is never sent by itself.
  Future<void> _onShared(String text) async {
    if (!mounted) return;
    final l = L.of(context);
    var target = 'new';
    final cur = s.current;
    if (cur != null && cur.messages.isNotEmpty) {
      final picked = await showSharedTargetSheet(context, text);
      if (picked == null || !mounted) return;
      target = picked;
    }
    if (_editing) _cancelEdit();
    if (target == 'new') {
      if (!await leaveTempChatOk(context, s) || !mounted) return;
      s.openChat(null);
    }
    final before = _input.text.trimRight();
    _input.text = before.isEmpty ? text : '$before\n\n$text';
    _input.selection = TextSelection.collapsed(offset: _input.text.length);
    showToast(context, Icons.ios_share_rounded, l.sharedDraftReady);
  }

  void _send() {
    final t = _input.text;
    if (_editing) {
      if (t.trim().isEmpty || s.isRunning) return;
      _input.clear();
      setState(() => _editing = false);
      s.editAndResend(t, defaultPrompt: L.of(context).defaultSystemPrompt);
      return;
    }
    if ((t.trim().isEmpty && _pending.isEmpty) || s.isRunning) return;
    // Neon Free is chat only: point agent-style requests to the user's own API.
    final pc = s.activeChatProvider;
    if (pc != null && pc.isNeonFree && looksLikeAgentTask(t)) {
      final l = L.of(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            key: const ValueKey('neon-free-agent-hint'),
            content: Text(l.neonFreeAgentHint),
            duration: const Duration(seconds: 8),
            action: SnackBarAction(label: l.useOwnApi, onPressed: _ownApi),
          ),
        );
    }
    final files = List.of(_pending);
    _input.clear();
    setState(_pending.clear);
    s.send(t, defaultPrompt: L.of(context).defaultSystemPrompt, attachments: files);
  }

  /// System back in a temporary chat with messages: confirm, then discard
  /// it and stay in the app on a new chat.
  Future<void> _onBack(bool didPop, Object? _) async {
    if (didPop) return;
    if (!await leaveTempChatOk(context, s) || !mounted) return;
    s.closeTemporaryChat();
  }

  Future<void> _toggleTemp() async {
    Haptics.tap();
    if (s.inTemporaryChat) {
      if (!await leaveTempChatOk(context, s) || !mounted) return;
      s.closeTemporaryChat();
    } else {
      s.startTemporaryChat();
    }
  }

  Future<void> _newChat() async {
    Haptics.tap();
    if (!await leaveTempChatOk(context, s) || !mounted) return;
    s.openChat(null);
  }

  /// Providers and their models: the order decides which model answers.
  void _switchModel() => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => ProvidersPage(
      state: s,
      showGuide: (s.activeChatProvider?.isNeonFree ?? false) || (s.activeChatProvider?.isNeonAuto ?? false),
    )),
  );

  void _openSettings() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsPage(state: s)));

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final chat = s.current;
        final empty = chat == null || chat.messages.isEmpty;
        final temp = chat?.temporary ?? false;
        final pal = context.pal;
        return PopScope(
          canPop: !(temp && !empty),
          onPopInvokedWithResult: _onBack,
          child: Scaffold(
            // The top bar floats over the conversation: content scrolls under
            // it and shows through a blurred, tinted material once it does.
            extendBodyBehindAppBar: true,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              flexibleSpace: AnimatedOpacity(
                opacity: _scrolled ? 1 : 0,
                duration: Motion.of(context).fast,
                child: const Glass(edge: false, child: SizedBox.expand()),
              ),
              titleSpacing: 0,
              title: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ModelButton(state: s),
              ),
              actions: [
                if (s.kbActiveFor(chat))
                  IconButton(
                    key: const ValueKey('kb-indicator'),
                    tooltip: l.kbInUse(s.kb.filesFor(s.activePersona.id).where((f) => !f.missing).length),
                    icon: Icon(Icons.menu_book_outlined, color: pal.accent, size: 20),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => KnowledgePage(state: s, personaId: s.activePersona.id)),
                    ),
                  ),
                IconButton(
                  key: const ValueKey('browser-open'),
                  tooltip: l.browserTitle,
                  icon: const Icon(Icons.public),
                  onPressed: _openBrowser,
                ),
                PersonaButton(state: s),
                if (empty || temp)
                  IconButton(
                    key: const ValueKey('temp-toggle'),
                    tooltip: l.tempChat,
                    isSelected: temp,
                    icon: Icon(kTempChatIcon, color: temp ? pal.accent : null),
                    onPressed: _toggleTemp,
                  ),
                if (!empty)
                  IconButton(
                    tooltip: l.newChat,
                    icon: const Icon(Icons.add_comment_outlined),
                    onPressed: () async {
                      Haptics.tap();
                      if (!await leaveTempChatOk(context, s) || !mounted) return;
                      s.openChat(null);
                    },
                  ),
                if (!empty)
                  PopupMenuButton<String>(
                    key: const ValueKey('chat-menu'),
                    onSelected: (v) {
                      if (v == 'memory') s.setChatMemory(chat.id, !chat.useMemory);
                      if (v == 'export') showExportSheet(context, s, chat);
                      if (v == 'usage') showUsageSheet(context, s, chat);
                    },
                    itemBuilder: (ctx) => [
                      if (!temp)
                        CheckedPopupMenuItem<String>(
                          key: const ValueKey('use-memory'),
                          value: 'memory',
                          checked: chat.useMemory,
                          child: Text(l.useMemory),
                        ),
                      PopupMenuItem<String>(
                        key: const ValueKey('export-chat'),
                        value: 'export',
                        child: Text(l.exportChat),
                      ),
                      PopupMenuItem<String>(
                        key: const ValueKey('chat-usage'),
                        value: 'usage',
                        child: Text(l.usageTitle),
                      ),
                    ],
                  ),
                const SizedBox(width: 4),
              ],
            ),
            drawer: ChatDrawer(state: s, onOpenSettings: _openSettings),
            body: Builder(
              builder: (context) {
                // Room for the floating bar above and the floating composer below.
                final top = MediaQuery.paddingOf(context).top + kToolbarHeight;
                final bottom = _composerHeight + Space.sm;
                final banners = [
                  if (temp) _TempBanner(text: l.tempChatBanner),
                  if (!temp && !empty && !chat.useMemory)
                    _TempBanner(text: l.memoryOffInChat, icon: Icons.psychology_alt_outlined, quiet: true),
                ];
                final title = temp ? l.tempChat : (!empty && chat.title.isNotEmpty ? chat.title : l.appTitle);
                return NotificationListener<ScrollNotification>(
                  onNotification: _onScroll,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: empty
                            ? ChatWelcome(
                                state: s,
                                title: title,
                                temporary: temp,
                                banners: banners,
                                padding: EdgeInsets.only(top: top, bottom: bottom),
                                onPick: (t) {
                                  _input.text = t;
                                  _send();
                                },
                              )
                            : LayoutBuilder(
                                builder: (context, box) {
                                  final side = ((box.maxWidth - kContentWidth) / 2).clamp(20.0, double.infinity);
                                  return ListView.builder(
                                    controller: _scroll,
                                    padding: EdgeInsets.fromLTRB(side, top, side, bottom + Space.lg),
                                    itemCount: chat.messages.length + 1,
                                    itemBuilder: (context, j) {
                                      if (j == 0) {
                                        return Column(
                                          crossAxisAlignment: CrossAxisAlignment.stretch,
                                          children: [
                                            LargeChatTitle(text: title, temporary: temp),
                                            for (final b in banners) b,
                                          ],
                                        );
                                      }
                                      final i = j - 1;
                                      final m = chat.messages[i];
                                      final isLast = i == chat.messages.length - 1;
                                      final lastUser = m.role == 'user' && !chat.messages.skip(i + 1).any((x) => x.role == 'user');
                                      final prevUser = i > 0 && chat.messages[i - 1].role == 'user';
                                      return EnterFade(
                                        key: ValueKey(m.id),
                                        child: m.role == 'user'
                                            ? UserBubble(
                                                msg: m,
                                                workspace: s.workspaceDir,
                                                first: i == 0,
                                                onEdit: lastUser && !s.isRunning && m.content.isNotEmpty ? () => _startEdit(m) : null,
                                                onExport: () => showExportSheet(context, s, chat, only: m),
                                              )
                                            : AssistantBlock(
                                                tts: _tts,
                                                usageText: usageLineFor(context, s, chat, i),
                                                msg: m,
                                                workspace: s.workspaceDir,
                                                afterUser: prevUser,
                                                streaming: isLast && s.isRunning,
                                                planLive: s.isRunning && m.plan != null && !chat.messages.skip(i + 1).any((x) => x.role == 'user'),
                                                canRegenerate: isLast && !s.isRunning,
                                                onRegenerate: () => s.regenerate(defaultPrompt: l.defaultSystemPrompt),
                                                onExport: () => showExportSheet(context, s, chat, only: m),
                                                onNewChat: isLast && !s.isRunning ? _newChat : null,
                                                onSwitchModel: isLast && !s.isRunning ? _switchModel : null,
                                              ),
                                      );
                                    },
                                  );
                                },
                              ),
                      ),
                      // The composer floats over the end of the conversation.
                      PositionedDirectional(
                        start: 0,
                        end: 0,
                        bottom: 0,
                        child: SizeReporter(
                          onSize: (sz) {
                            if (mounted && (sz.height - _composerHeight).abs() > .5) setState(() => _composerHeight = sz.height);
                          },
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: kContentWidth + 24),
                              child: Composer(
                                editing: _editing,
                                onCancelEdit: _cancelEdit,
                                controller: _input,
                                running: s.isRunning,
                                onSend: _send,
                                onStop: s.stop,
                                onAttach: _attach,
                                attachments: _pending,
                                onRemoveAttachment: _removeAttachment,
                                workspace: s.workspaceDir,
                                voiceButton: MicButton(speech: _speech, controller: _input),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// The conversation's title at the top of the scroll, large; it slides under
/// the translucent top bar as the reader scrolls.
class LargeChatTitle extends StatelessWidget {
  final String text;
  final bool temporary;
  const LargeChatTitle({super.key, required this.text, this.temporary = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final style = Theme.of(context).textTheme.headlineMedium!.copyWith(color: pal.text);
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: Space.sm, bottom: Space.sm),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            if (temporary) ...[
              Icon(kTempChatIcon, size: 24, color: pal.accent),
              const SizedBox(width: Space.sm),
            ],
            Expanded(
              child: Text(
                text,
                key: const ValueKey('chat-large-title'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textDirection: dirOf(text, Directionality.of(context)),
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reports its child's laid-out size after each layout that changes it (the
/// floating composer's height, so the list can leave room for it).
class SizeReporter extends SingleChildRenderObjectWidget {
  final ValueChanged<Size> onSize;
  const SizeReporter({super.key, required this.onSize, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => RenderSizeReporter(onSize);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as RenderSizeReporter).onSize = onSize;
}

class RenderSizeReporter extends RenderProxyBox {
  ValueChanged<Size> onSize;
  Size? _last;
  RenderSizeReporter(this.onSize);

  @override
  void performLayout() {
    super.performLayout();
    if (size == _last) return;
    _last = size;
    final s = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => onSize(s));
  }
}

/// The strip under the app bar that marks a temporary chat (or, quieter, a
/// chat with memory off).
class _TempBanner extends StatelessWidget {
  final String text;
  final IconData icon;
  final bool quiet;
  const _TempBanner({required this.text, this.icon = kTempChatIcon, this.quiet = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: ValueKey(quiet ? 'memory-off-banner' : 'temp-banner'),
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: Space.xs),
        padding: const EdgeInsetsDirectional.fromSTEB(Space.md, Space.sm + 2, Space.md, Space.sm + 2),
        decoration: BoxDecoration(
          color: quiet ? Colors.transparent : pal.accentSoft,
          border: quiet ? Border.all(color: pal.line) : null,
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: quiet ? pal.muted : pal.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text, style: TextStyle(fontSize: 13, height: 1.4, color: quiet ? pal.muted : pal.text)),
            ),
          ],
        ),
      ),
    );
  }
}
