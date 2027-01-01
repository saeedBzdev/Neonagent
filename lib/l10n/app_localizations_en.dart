// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class LEn extends L {
  LEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Neon Agent';

  @override
  String get newChat => 'New chat';

  @override
  String get settings => 'Settings';

  @override
  String get noChats => 'No chats yet';

  @override
  String get untitled => 'Untitled';

  @override
  String messagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages',
      one: '1 message',
      zero: 'no messages',
    );
    return '$_temp0';
  }

  @override
  String get delete => 'Delete';

  @override
  String get deleteChatQ => 'Delete this chat?';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get add => 'Add';

  @override
  String get open => 'Open';

  @override
  String get forget => 'Forget';

  @override
  String get welcomeTitle => 'Hi! What can I do for you?';

  @override
  String get welcomeBody =>
      'Web search, files, shell and SSH — every sensitive action asks you first.';

  @override
  String get idea1 => 'Find a summary of today\'s tech news';

  @override
  String get idea2 => 'Create a notes file with this week\'s shopping list';

  @override
  String get idea3 => 'Check free disk space on my server over SSH';

  @override
  String get idea4 => 'What is the date and time right now?';

  @override
  String get noProviderTitle => 'No provider added yet';

  @override
  String get noProviderBody =>
      'Add an OpenAI-compatible endpoint and its API key.';

  @override
  String get inputHint => 'Type a message…';

  @override
  String get send => 'Send';

  @override
  String get stop => 'Stop';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get regenerate => 'Regenerate';

  @override
  String get thinking => 'Thinking';

  @override
  String get stopped => 'Stopped.';

  @override
  String get maxStepsReached =>
      'Reached the step limit. Type \"continue\" or raise the limit in Settings.';

  @override
  String get errorPrefix => 'Could not get a reply:';

  @override
  String get arguments => 'Arguments';

  @override
  String get result => 'Result';

  @override
  String toolLabel(String name) {
    String _temp0 = intl.Intl.selectLogic(name, {
      'web_search': 'Web search',
      'fetch_url': 'Read web page',
      'generate_image': 'Generate image',
      'generate_video': 'Generate video',
      'file_list': 'List files',
      'file_read': 'Read file',
      'file_write': 'Write file',
      'pick_file': 'Pick a phone file',
      'save_file': 'Save to phone',
      'shell': 'Shell command',
      'ssh_run': 'SSH command',
      'clipboard_read': 'Read clipboard',
      'clipboard_write': 'Write clipboard',
      'datetime': 'Date & time',
      'phone_open_app': 'Open app',
      'fetch_url_local': 'Local network access',
      'memory_save': 'Save to memory',
      'kb_search': 'Search knowledge',
      'plan_update': 'Plan',
      'skill_load': 'Read skill',
      'browser_open': 'Open in browser',
      'browser_read': 'Read browser page',
      'browser_fill': 'Fill a form field',
      'browser_click': 'Click in browser',
      'browser_submit': 'Submit or pay on a page',
      'other': '$name',
    });
    return '$_temp0';
  }

  @override
  String toolStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'pending': 'pending',
      'running': 'running',
      'done': 'done',
      'denied': 'denied',
      'error': 'error',
      'other': '$status',
    });
    return '$_temp0';
  }

  @override
  String confirmTitle(String tool) {
    return 'Allow “$tool”?';
  }

  @override
  String get confirmBody => 'The agent wants to run this with:';

  @override
  String get allowOnce => 'Allow once';

  @override
  String get allowAlways => 'Always allow this tool';

  @override
  String get allowInChat => 'Allow in this chat';

  @override
  String get permDetails => 'Exactly what will run';

  @override
  String get permAskEveryTime =>
      'This tool is sensitive, so it asks every time.';

  @override
  String get deny => 'Deny';

  @override
  String get language => 'Language';

  @override
  String get langSystem => 'System';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get agent => 'Agent';

  @override
  String get providers => 'Providers & key pool';

  @override
  String providersSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count active',
      one: '1 active',
      zero: 'none active',
    );
    return '$_temp0';
  }

  @override
  String get toolPermissions => 'Tool permissions';

  @override
  String get toolPermissionsSubtitle => 'Always / ask every time / never';

  @override
  String get systemPrompt => 'System prompt';

  @override
  String get systemPromptDefault => 'Default (matches the language)';

  @override
  String get defaultSystemPrompt =>
      'You are Neon Agent, a personal AI assistant running on the user\'s Android phone. Answer in clear, friendly English unless the user writes in another language. Keep answers short, accurate and practical, and use Markdown. Use the web search and page tools for anything current and cite the source. Before any risky action (shell, SSH, opening an app, writing files) briefly say what it is for. You have no access to the phone screen: you cannot see or read it, tap, swipe or type on it, so never claim you can. Never type or ask for passwords, one-time codes or banking details. If you don\'t know something, say so.';

  @override
  String get resetDefault => 'Reset to default';

  @override
  String get maxSteps => 'Max agent steps';

  @override
  String get connections => 'Connections';

  @override
  String get sshHosts => 'SSH hosts';

  @override
  String sshHostsSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hosts',
      one: '1 host',
      zero: 'none saved',
    );
    return '$_temp0';
  }

  @override
  String get about => 'About';

  @override
  String get privacyTitle => 'No analytics, no tracking';

  @override
  String get privacyBody =>
      'The app only connects to your chosen providers, the web tools and your SSH hosts. Keys are kept in the Android Keystore.';

  @override
  String version(String v) {
    return 'Version $v';
  }

  @override
  String get addProvider => 'Add provider';

  @override
  String get editProvider => 'Edit provider';

  @override
  String get providersEmpty =>
      'No providers yet.\nAdd one of the free DeepSeek V4.1 Flash presets or any OpenAI-compatible endpoint.';

  @override
  String get poolHint =>
      'Tried in priority order. On 429, 5xx, a bad key or a network error the next one is used automatically. Drag to reorder.';

  @override
  String get presetsTitle => 'Free DeepSeek V4.1 Flash presets';

  @override
  String get customProvider => 'Custom endpoint';

  @override
  String get customProviderSubtitle => 'Any OpenAI-compatible API';

  @override
  String get providerName => 'Name';

  @override
  String get baseUrl => 'Base URL';

  @override
  String get baseUrlHelp => 'e.g. https://example.com/v1';

  @override
  String get modelId => 'Model ID';

  @override
  String get apiKey => 'API key';

  @override
  String get apiKeyHelp =>
      'Stored in the Android Keystore and never shown again.';

  @override
  String get apiKeySaved => 'A key is saved. Type a new one to replace it.';

  @override
  String get apiKeyOptional =>
      'Optional: works anonymously at a lower rate limit.';

  @override
  String getKeyAt(String url) {
    return 'Get a key: $url';
  }

  @override
  String get test => 'Test';

  @override
  String get testOk => 'Connection works ✓';

  @override
  String get testFailed => 'Failed';

  @override
  String get deleteProviderQ => 'Delete this provider and its key?';

  @override
  String get statusOk => 'OK';

  @override
  String get statusRateLimited => 'Rate limited (429)';

  @override
  String get statusError => 'Error';

  @override
  String get statusUnknown => 'Not used yet';

  @override
  String get coolingDown => 'cooling down';

  @override
  String get permissionsHint =>
      'For each tool choose: always allow, ask every time (default) or never. A \"never\" tool is not offered to the model at all.';

  @override
  String get policyAllow => 'Always';

  @override
  String get policyAsk => 'Ask';

  @override
  String get policyDeny => 'Never';

  @override
  String get addHost => 'Add host';

  @override
  String get editHost => 'Edit host';

  @override
  String get sshEmpty => 'No hosts saved yet';

  @override
  String get hostLabel => 'Label';

  @override
  String get hostAddress => 'Host';

  @override
  String get username => 'Username';

  @override
  String get port => 'Port';

  @override
  String get authPassword => 'Password';

  @override
  String get authKey => 'Private key';

  @override
  String get password => 'Password';

  @override
  String get privateKey => 'Private key (PEM)';

  @override
  String get keyPassphrase => 'Key passphrase (optional)';

  @override
  String get secretSaved => 'Saved; type a new value to replace it.';

  @override
  String get hostKey => 'Host key';

  @override
  String get writing => 'Writing…';

  @override
  String get chatDeleted => 'Chat deleted';

  @override
  String get dataResetNotice =>
      'Local data couldn\'t be decrypted and was reset.';

  @override
  String get undo => 'Undo';

  @override
  String get riskHigh =>
      'Sensitive: can change things on your phone or servers';

  @override
  String get riskNormal => 'Read-only or low risk';

  @override
  String get riskMcp =>
      'External tool (MCP): this app cannot vouch for what it does';

  @override
  String get httpsRequired =>
      'Only https is allowed for non-local addresses (http would send the token unencrypted).';

  @override
  String mcpToolsChanged(int count) {
    return '$count changed tools paused';
  }

  @override
  String get mcpChangedHint =>
      'These tools changed since you approved them. They are not offered to the model until you trust them again.';

  @override
  String get mcpTrustChanges => 'Trust new versions';

  @override
  String get attach => 'Attach files or photos';

  @override
  String get removeAttachment => 'Remove attachment';

  @override
  String attachRejected(String names) {
    return 'Not supported or too large: $names';
  }

  @override
  String get attachLimit => 'Up to 4 images and 8 files per message';

  @override
  String get attachFailed => 'Could not open the file picker';

  @override
  String get noVision =>
      'This model can\'t see images. Pick a vision-capable model or provider, or send the message without photos.';

  @override
  String get imageGen => 'Image generation';

  @override
  String get imageGenOff => 'Off';

  @override
  String get imageGenProvider => 'Provider';

  @override
  String get imageGenModel => 'Image model';

  @override
  String get imageGenModelHelp => 'e.g. gpt-image-1 or dall-e-3';

  @override
  String get imageGenHint =>
      'The \"Generate image\" tool calls this provider\'s /images/generations endpoint with the same API key. Every image costs money, so by default it asks you first.';

  @override
  String get saveToPhone => 'Save to phone';

  @override
  String get saved => 'Saved';

  @override
  String get imageMissing => 'Image not found';

  @override
  String get recentChats => 'Recent';

  @override
  String get appearance => 'Appearance';

  @override
  String get webSearch => 'Web search';

  @override
  String get webSearchFree => 'Free engines, no key';

  @override
  String webSearchUsing(String name) {
    return '$name key first';
  }

  @override
  String get webSearchHint =>
      'Search and page reading use Keenable: first through Neon Agent\'s proxy (no key needed), then your own key if you add one, then free Keenable. If none answers, Brave/Tavily (with a key) and other free engines are tried. Keys stay in the Android Keystore and are only sent to that service.';

  @override
  String get searchApiKeys => 'Search API keys';

  @override
  String get searchKeyBrave => 'Brave Search API key';

  @override
  String get searchKeyTavily => 'Tavily API key';

  @override
  String get keyNotSet => 'Not set';

  @override
  String get keySet => 'Saved';

  @override
  String get removeKey => 'Remove key';

  @override
  String get attachGallery => 'Photos & gallery';

  @override
  String get attachGalleryHint => 'Pick one or more photos';

  @override
  String get attachCamera => 'Camera';

  @override
  String get attachCameraHint => 'Take a photo now';

  @override
  String get attachFiles => 'Files & documents';

  @override
  String get attachFilesHint => 'PDF, Word, text, CSV, code or any other file';

  @override
  String get artifactView => 'View';

  @override
  String get viewSource => 'View source';

  @override
  String get openWith => 'Open with…';

  @override
  String get share => 'Share';

  @override
  String get reload => 'Reload';

  @override
  String get artifactWebsite => 'Website';

  @override
  String get artifactImage => 'Image';

  @override
  String get artifactDocument => 'Document';

  @override
  String get artifactCode => 'Code';

  @override
  String get artifactFile => 'File';

  @override
  String get artifactMissing => 'This file no longer exists';

  @override
  String get noAppToOpen => 'No app on this phone can open this file';

  @override
  String get previewUnavailable =>
      'This file type can\'t be previewed in the app; open it with another app.';

  @override
  String get linkCopied => 'No browser found; link copied';

  @override
  String get copyCode => 'Copy code';

  @override
  String get editMessage => 'Edit and resend';

  @override
  String get editingMessage => 'Editing your last message';

  @override
  String get renameChat => 'Rename';

  @override
  String get chatName => 'Chat name';

  @override
  String get chatOptions => 'Chat options';

  @override
  String get customInstructions => 'Custom instructions';

  @override
  String get customInstructionsEmpty => 'Not set';

  @override
  String get customInstructionsHint =>
      'What the agent should always know about you and how you like answers. Added to every chat.';

  @override
  String get webSearchKeenable => 'Keenable (built in)';

  @override
  String get webSearchKeenableOwn => 'Keenable with your key';

  @override
  String get searchEngineKeenable => 'Search engine: Keenable';

  @override
  String get searchKeyKeenable => 'Keenable API key';

  @override
  String get recommended => 'Recommended';

  @override
  String get otherSearchKeys => 'Other search APIs (optional)';

  @override
  String get advanced => 'Advanced';

  @override
  String get searchProxy => 'Search proxy URL';

  @override
  String get useSearchProxy => 'Use the Neon proxy';

  @override
  String get useSearchProxyHint =>
      'When on, your search queries and the addresses of pages you read go first to Neon Agent\'s server (saeedbzdev.cv), which passes them to Keenable. Links carrying tokens or keys and local addresses are always opened directly. Turn off to go straight to Keenable and the other engines.';

  @override
  String get searchProxyDefault => 'Default: Neon Agent\'s proxy';

  @override
  String get searchProxyHelp =>
      'Leave empty to use the app\'s own proxy. It must answer like Keenable (?ep=search and ?ep=fetch).';

  @override
  String get connectors => 'Connectors';

  @override
  String connectorsSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count active',
      one: '1 active',
      zero: 'none active',
    );
    return '$_temp0';
  }

  @override
  String get connectorsSearch => 'Search connectors';

  @override
  String get connectorsEmpty => 'No connectors found';

  @override
  String get connectorsYourServers => 'Your servers';

  @override
  String get connectorsAddCustom => 'Add custom server';

  @override
  String get mcpServers => 'MCP servers';

  @override
  String mcpServersSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count active',
      one: '1 active',
      zero: 'none active',
    );
    return '$_temp0';
  }

  @override
  String get mcpHint =>
      'Tools from MCP (Model Context Protocol) servers are added to the agent. Streamable HTTP and SSE are supported. Every MCP tool asks you first by default; tokens stay in the Android Keystore.';

  @override
  String get mcpEmpty => 'No servers yet';

  @override
  String get mcpAdd => 'Add server';

  @override
  String get mcpEdit => 'Edit server';

  @override
  String get mcpUrl => 'Server URL';

  @override
  String get mcpUrlHelp =>
      'Streamable HTTP or SSE endpoint, e.g. https://example.com/mcp';

  @override
  String get mcpHeader => 'Auth header';

  @override
  String get mcpHeaderHelp =>
      'Authorization sends “Bearer <token>”; or a custom one such as X-API-Key';

  @override
  String get mcpToken => 'Token or API key (optional)';

  @override
  String mcpConnected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Connected · $count tools',
      one: 'Connected · 1 tool',
      zero: 'Connected · no tools',
    );
    return '$_temp0';
  }

  @override
  String get mcpConnecting => 'Connecting…';

  @override
  String get mcpNotConnected => 'Not connected yet';

  @override
  String get mcpDisabled => 'Off';

  @override
  String get mcpDeleteQ => 'Delete this server and its token?';

  @override
  String get mcpQuickAdd => 'Quick add';

  @override
  String get suggestedModels => 'Suggested models';

  @override
  String get fetchModels => 'Fetch models';

  @override
  String fetchModelsFailed(String error) {
    return 'Could not list models: $error';
  }

  @override
  String get noModelsFound => 'The provider listed no models';

  @override
  String get pickModel => 'Choose a model';

  @override
  String get filterModels => 'Filter models';

  @override
  String get geminiImageHint =>
      'Image models (e.g. gemini-3.1-flash-image) are not chat models; pick them under Settings → Image generation.';

  @override
  String get nonChatModelWarning =>
      'This looks like an image or speech model, not a chat model, so chat will fail with it. Put image models under Image generation.';

  @override
  String get imageGenGeminiHint =>
      'For Gemini: gemini-2.5-flash-image or gemini-3-pro-image-preview (the models Google documents for /images/generations).';

  @override
  String get copyError => 'Copy error';

  @override
  String get showMore => 'Show more';

  @override
  String get showLess => 'Show less';

  @override
  String get mcpKeenableHint =>
      'Web search and page reading. The built-in web search already uses Keenable, so only its extra tools are added.';

  @override
  String get videoGen => 'Video generation';

  @override
  String get mediaGen => 'Image & video generation';

  @override
  String get videoGenModel => 'Video model';

  @override
  String get videoGenModelHelp => 'A model the provider serves on /videos';

  @override
  String get videoGenSeconds => 'Default length (seconds)';

  @override
  String get videoGenSize => 'Default size';

  @override
  String get videoGenHint =>
      'The Generate video tool uses an OpenAI-style asynchronous /videos API: create a job, follow its progress (up to 10 minutes, cancelable) and download the MP4 with the same API key. Every video costs money, so it asks you each time.';

  @override
  String get artifactVideo => 'Video';

  @override
  String get play => 'Play';

  @override
  String get pause => 'Pause';

  @override
  String get mediaLoadFailed => 'This file could not be shown';

  @override
  String get videoLoading => 'Preparing video…';

  @override
  String get groupModels => 'Models';

  @override
  String get groupTools => 'Tools & access';

  @override
  String get groupPersonal => 'Personalization';

  @override
  String get chatsToday => 'Today';

  @override
  String get chatsEarlier => 'Earlier';

  @override
  String get tapToSkip => 'Tap to skip';

  @override
  String get searchChats => 'Search chats';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get noSearchResults => 'No matches';

  @override
  String get pinnedChats => 'Pinned';

  @override
  String get pinChat => 'Pin';

  @override
  String get unpinChat => 'Unpin';

  @override
  String get pinnedLabel => 'Pinned';

  @override
  String get sharedTextTitle => 'Shared text';

  @override
  String get shareToNewChat => 'New chat';

  @override
  String get shareToCurrentChat => 'Add to this chat';

  @override
  String get sharedDraftReady =>
      'The shared text is in the message box. Check it before you send.';

  @override
  String get bgWorking => 'Neon Agent is working';

  @override
  String get bgWorkingDetail => 'Keeps going if you switch apps';

  @override
  String get bgDone => 'Reply ready';

  @override
  String get bgFailed => 'The run stopped with an error';

  @override
  String get bgNeedsYou => 'Waiting for your permission';

  @override
  String get bgChannelRuns => 'Running tasks';

  @override
  String get bgChannelReplies => 'Replies';

  @override
  String get voiceInput => 'Voice input';

  @override
  String get stopListening => 'Stop listening';

  @override
  String get micDenied =>
      'Microphone access was not allowed. You can turn it on in Android Settings → Apps → Neon Agent → Permissions.';

  @override
  String get sttUnavailable =>
      'Speech recognition is not available on this phone.';

  @override
  String get sttNoSpeech => 'Didn\'t catch that. Try again.';

  @override
  String get sttNetwork =>
      'Speech recognition needed the network and couldn\'t connect.';

  @override
  String get sttNoLanguage =>
      'Speech recognition for this language isn\'t installed on the phone.';

  @override
  String get sttFailed => 'Speech recognition stopped.';

  @override
  String get readAloud => 'Read aloud';

  @override
  String get stopReading => 'Stop reading';

  @override
  String get ttsUnavailable =>
      'No text-to-speech engine is available on this phone.';

  @override
  String get ttsNoVoice =>
      'No voice for this language is installed. Add one in Android Settings → Text-to-speech.';

  @override
  String get tempChat => 'Temporary chat';

  @override
  String get tempChatBanner =>
      'Temporary chat: not saved, not listed or searchable, and it neither reads nor changes memory.';

  @override
  String get tempLeaveTitle => 'Discard this temporary chat?';

  @override
  String get tempLeaveBody =>
      'Temporary chats aren\'t saved. Leaving deletes all of its messages for good.';

  @override
  String get discard => 'Discard';

  @override
  String get memory => 'Memory';

  @override
  String memorySubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'Empty',
    );
    return '$_temp0';
  }

  @override
  String get memoryIntro =>
      'Notes the agent remembers across normal chats. Temporary chats, and chats with memory turned off, neither read nor add to it.';

  @override
  String get memoryEmpty => 'Nothing in memory yet.';

  @override
  String get memoryAdd => 'Add to memory';

  @override
  String get memoryEdit => 'Edit memory';

  @override
  String get memoryHint => 'e.g. I prefer short answers.';

  @override
  String get memoryDeleted => 'Removed from memory';

  @override
  String get memoryDeleteAll => 'Delete all memory';

  @override
  String memoryDeleteAllBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'All $count memory items will be deleted for good.',
      one: 'The 1 memory item will be deleted for good.',
    );
    return '$_temp0';
  }

  @override
  String get memoryNotAdded =>
      'Not added: empty, a duplicate, or memory is full.';

  @override
  String get useMemory => 'Use memory in this chat';

  @override
  String get memoryOffInChat => 'Memory is off in this chat';

  @override
  String get backup => 'Backup';

  @override
  String get backupSubtitle => 'Encrypted export of chats, memory and settings';

  @override
  String get backupIntro =>
      'Saved chats (with pins), memory and settings go into one .neonbak file, encrypted with a password you choose. Temporary chats are never included, and attached files stay on this phone.';

  @override
  String get backupExport => 'Export backup';

  @override
  String get backupImport => 'Import backup';

  @override
  String get backupIncludeSecrets => 'Include API keys and passwords';

  @override
  String get backupIncludeSecretsSub =>
      'Off: API keys, MCP tokens and SSH credentials stay on this phone.';

  @override
  String get backupSecretsWarning =>
      'The file will contain your API keys, MCP tokens and SSH passwords and keys. Anyone who learns its password can use them. Keep the file and its password safe.';

  @override
  String get backupIncludeSecretsConfirm => 'Include them';

  @override
  String get backupPassword => 'Password';

  @override
  String get backupPasswordRepeat => 'Repeat password';

  @override
  String backupPasswordShort(int min) {
    return 'At least $min characters';
  }

  @override
  String get backupPasswordMismatch => 'The passwords don’t match';

  @override
  String get backupPasswordNote => 'A forgotten password cannot be recovered.';

  @override
  String get backupEncrypting => 'Encrypting…';

  @override
  String get backupDecrypting => 'Decrypting…';

  @override
  String get backupSaved => 'Backup saved';

  @override
  String get backupExportFailed => 'Could not save the backup';

  @override
  String get backupErrNotBackup => 'This is not a Neon Agent backup file.';

  @override
  String get backupErrNewer =>
      'This backup was made by a newer version of Neon Agent. Update the app and try again.';

  @override
  String get backupErrWrongPassword => 'Wrong password.';

  @override
  String get backupErrTampered =>
      'The backup file is damaged or was changed, so it cannot be trusted.';

  @override
  String get backupErrRead => 'Could not read the file.';

  @override
  String backupFound(int chats, int memory) {
    return 'Chats: $chats · Memory items: $memory';
  }

  @override
  String get backupHasSecrets =>
      'This file also contains API keys and passwords.';

  @override
  String get backupMerge => 'Merge';

  @override
  String get backupMergeSub =>
      'Adds what is missing and skips anything already here.';

  @override
  String get backupReplace => 'Replace';

  @override
  String get backupReplaceSub =>
      'Deletes the current chats, memory and settings and uses the backup’s.';

  @override
  String get backupReplaceConfirm =>
      'Replace all chats, memory and settings on this phone with the backup? This cannot be undone.';

  @override
  String get backupImportSecretsAsk =>
      'Also import the API keys and passwords in this file? They overwrite matching ones saved on this phone.';

  @override
  String get backupImportSecretsYes => 'Import keys';

  @override
  String get backupImportSecretsNo => 'Skip keys';

  @override
  String backupImported(int chats, int memory) {
    return 'Imported: $chats chats, $memory memory items';
  }

  @override
  String get securityTitle => 'Security';

  @override
  String get securitySubtitle => 'App lock and screen privacy';

  @override
  String get appLock => 'App lock';

  @override
  String get appLockSub =>
      'Ask for fingerprint, face or the phone’s screen lock to open Neon Agent.';

  @override
  String get appLockTimeout => 'Lock after';

  @override
  String get lockImmediately => 'Immediately';

  @override
  String get lock30s => '30 s';

  @override
  String get lock1m => '1 min';

  @override
  String get lock5m => '5 min';

  @override
  String get secureScreen => 'Hide in recent apps';

  @override
  String get secureScreenSub =>
      'The app shows blank in the app switcher, and screenshots are blocked.';

  @override
  String get lockPromptTitle => 'Unlock Neon Agent';

  @override
  String get lockPromptEnable => 'Confirm it’s you to turn on app lock';

  @override
  String get lockPromptDisable => 'Confirm it’s you to turn off app lock';

  @override
  String get lockedTitle => 'Neon Agent is locked';

  @override
  String get unlock => 'Unlock';

  @override
  String get lockNotEnrolled =>
      'This phone has no fingerprint, face or screen lock set up. Set one up in the phone’s Settings to use app lock.';

  @override
  String get lockUnsupported =>
      'App lock needs Android 9 or newer with a fingerprint, face or screen lock.';

  @override
  String get lockUnavailable =>
      'The fingerprint or face sensor isn’t available right now. Try again in a moment.';

  @override
  String get lockLockout =>
      'Too many attempts. Try again later, or use the phone’s PIN, pattern or password.';

  @override
  String get lockFailed => 'Couldn’t verify it’s you. Try again.';

  @override
  String get lockStaysOff => 'App lock is still off.';

  @override
  String get lockStaysOn => 'App lock is still on.';

  @override
  String get lockEnabled => 'App lock is on';

  @override
  String get secureScreenFailed => 'Couldn’t change this setting';

  @override
  String get exportChat => 'Export chat';

  @override
  String get exportMessage => 'Export message';

  @override
  String get exportSaveMarkdown => 'Save as Markdown';

  @override
  String get exportSavePdf => 'Save as PDF';

  @override
  String get exportShareMarkdown => 'Share as Markdown';

  @override
  String get exportSharePdf => 'Share as PDF';

  @override
  String get exportBuilding => 'Preparing the file…';

  @override
  String get exportSaved => 'File saved';

  @override
  String get exportFailed => 'Could not export the file';

  @override
  String get exportNoShare => 'No app can receive this file';

  @override
  String get exportTempNote =>
      'This chat is temporary. The file is only kept where you choose to put it.';

  @override
  String get exportYou => 'You';

  @override
  String get exportAssistant => 'Assistant';

  @override
  String get exportExportedOn => 'Exported';

  @override
  String get exportTools => 'Tools';

  @override
  String get exportAttachments => 'Attachments';

  @override
  String get exportFiles => 'Files made';

  @override
  String get exportError => 'Error';

  @override
  String exportPage(int page, int total) {
    return 'Page $page of $total';
  }

  @override
  String get exportMathNote => 'Math is shown as its LaTeX source.';

  @override
  String usageIn(String n) {
    return '$n in';
  }

  @override
  String usageOut(String n) {
    return '$n out';
  }

  @override
  String usageCost(String cost) {
    return '\$$cost';
  }

  @override
  String get usageK => 'k';

  @override
  String get usageM => 'M';

  @override
  String get usageTitle => 'Usage';

  @override
  String get usageInput => 'Input tokens';

  @override
  String get usageOutput => 'Output tokens';

  @override
  String get usageCached => 'Cached (part of input)';

  @override
  String get usageReasoning => 'Reasoning (part of output)';

  @override
  String get usageTotal => 'Total tokens';

  @override
  String get usageCostLabel => 'Cost';

  @override
  String usageReplies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count replies',
      one: '1 reply',
      zero: 'No replies',
    );
    return '$_temp0 with usage';
  }

  @override
  String get usageByModel => 'By model';

  @override
  String get usageNone =>
      'No token usage recorded in this chat yet. Some providers don’t report it.';

  @override
  String usageNoPrice(String models) {
    return 'No price set for $models, so only tokens are shown.';
  }

  @override
  String get usageUnknownCost => 'Unknown';

  @override
  String get usageSettings => 'Usage & cost';

  @override
  String get usageSettingsSub => 'Tokens and cost of replies, model prices';

  @override
  String get showUsage => 'Show usage under replies';

  @override
  String get showUsageSub =>
      'A small line with the tokens, and the cost when the model has a price.';

  @override
  String get pricesTitle => 'Model prices (USD per 1M tokens)';

  @override
  String get pricesEmpty =>
      'No prices yet. Without a price only tokens are shown; a cost is never guessed.';

  @override
  String get pricesNote =>
      'Models are matched by their exact id. Cached tokens are counted at the input price.';

  @override
  String get addPrice => 'Add price';

  @override
  String get editPrice => 'Edit price';

  @override
  String get addPricePreset => 'Add from presets';

  @override
  String get pricePresetsNote =>
      'DeepSeek prices are peak rates checked in December 2026 (off-peak is half). The :free models cost nothing. Check your provider’s page for current prices.';

  @override
  String get pricePresetsAllAdded => 'All presets are already added';

  @override
  String get priceModel => 'Model id';

  @override
  String get priceInput => 'Input (USD / 1M)';

  @override
  String get priceOutput => 'Output (USD / 1M)';

  @override
  String get priceInvalid => 'Enter a number, 0 or more';

  @override
  String get priceModelRequired => 'Enter the model id';

  @override
  String pricePerM(String inp, String out) {
    return 'in $inp · out $out';
  }

  @override
  String get toolActivity => 'Tool activity';

  @override
  String get toolActivitySub =>
      'A log of every tool call, without file contents or output';

  @override
  String get toolActivityEmpty => 'No tool calls yet.';

  @override
  String get toolActivityNone => 'Nothing matches this filter.';

  @override
  String toolActivityNote(int count) {
    return 'Kept encrypted on this device only, the last $count calls. Not included in backups. Temporary chats log only the tool and outcome.';
  }

  @override
  String get auditAllTools => 'All tools';

  @override
  String get auditAllStatus => 'Any status';

  @override
  String get auditStatusOk => 'OK';

  @override
  String get auditStatusError => 'Error';

  @override
  String get auditStatusNotRun => 'Not run';

  @override
  String get auditDecisionAllow => 'Allowed';

  @override
  String get auditDecisionDeny => 'Denied';

  @override
  String get auditDecisionAuto => 'Auto';

  @override
  String get auditTime => 'Time';

  @override
  String get auditTool => 'Tool';

  @override
  String get auditDecision => 'Permission';

  @override
  String get auditStatus => 'Outcome';

  @override
  String get auditDuration => 'Duration';

  @override
  String get auditChat => 'Chat';

  @override
  String get auditArgs => 'Arguments (summary)';

  @override
  String get auditTemporary => 'Temporary chat';

  @override
  String auditMs(String ms) {
    return '$ms ms';
  }

  @override
  String get auditClear => 'Clear all';

  @override
  String get auditClearQ => 'Clear the whole tool activity log?';

  @override
  String get auditCleared => 'Log cleared';

  @override
  String get auditExport => 'Export as Markdown';

  @override
  String get auditFilter => 'Filter';

  @override
  String get diffTitle => 'File changes';

  @override
  String get diffNewFile => 'New file';

  @override
  String get diffAppend => 'Append';

  @override
  String diffCounts(int added, int removed) {
    return '+$added −$removed';
  }

  @override
  String diffSizes(String old, String now) {
    return 'Size: $old → $now';
  }

  @override
  String get diffBinary => 'Binary or large file; only sizes are shown.';

  @override
  String diffTruncated(int count) {
    return '$count more lines not shown';
  }

  @override
  String get diffUnchanged => 'The content does not change.';

  @override
  String get diffShow => 'Show changes';

  @override
  String get diffHide => 'Hide changes';

  @override
  String get planTitle => 'Plan';

  @override
  String planProgress(int done, int total) {
    return '$done/$total';
  }

  @override
  String planProgressA11y(int done, int total) {
    return 'Plan: $done of $total steps finished';
  }

  @override
  String planStepStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'pending': 'Pending',
      'in_progress': 'In progress',
      'done': 'Done',
      'failed': 'Failed',
      'skipped': 'Skipped',
      'stopped': 'Stopped',
      'other': '$status',
    });
    return '$_temp0';
  }

  @override
  String get planShowSteps => 'Show steps';

  @override
  String get planHideSteps => 'Hide steps';

  @override
  String get exportPlan => 'Plan';

  @override
  String get personas => 'Personas';

  @override
  String personasSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personas',
      one: '1 persona',
    );
    return '$_temp0';
  }

  @override
  String get personasIntro =>
      'Each persona has its own model, system prompt, tools and memory. The Default persona keeps your earlier settings and cannot be deleted.';

  @override
  String get personaDefaultName => 'Default';

  @override
  String get personaAdd => 'New persona';

  @override
  String get personaEdit => 'Edit persona';

  @override
  String get personaName => 'Name';

  @override
  String get personaNameRequired => 'Enter a name';

  @override
  String get personaEmoji => 'Emoji';

  @override
  String get personaProvider => 'Default provider';

  @override
  String get personaProviderAuto => 'Usual provider order';

  @override
  String get personaProviderHint =>
      'If this provider is unavailable, the others are tried in order.';

  @override
  String get personaModel => 'Model';

  @override
  String get personaModelHint => 'Empty = the provider\'s own model';

  @override
  String get personaPrompt => 'System prompt';

  @override
  String get personaPromptHint => 'Empty = the app\'s default prompt';

  @override
  String get personaTemperature => 'Temperature';

  @override
  String get personaTemperatureDefault => 'Provider default';

  @override
  String get personaTools => 'Allowed tools';

  @override
  String get personaToolsHint =>
      'Only these tools are offered to the model. Risky tools still ask for permission every time.';

  @override
  String get personaAllTools => 'All tools';

  @override
  String personaToolsCount(int count, int total) {
    return '$count of $total tools';
  }

  @override
  String get personaDelete => 'Delete persona';

  @override
  String personaDeleteQ(String name) {
    return 'Delete “$name”? Its memory is deleted too and its chats move to the Default persona.';
  }

  @override
  String get personaPick => 'Persona';

  @override
  String get personaSwitchTitle => 'Switch persona?';

  @override
  String personaSwitchBody(String name) {
    return 'From your next message this chat uses “$name”. Earlier messages stay as they are.';
  }

  @override
  String get personaSwitch => 'Switch';

  @override
  String get personaManage => 'Manage personas';

  @override
  String get memoryPersonaHint => 'Each persona has its own memory.';

  @override
  String get kbTitle => 'Knowledge';

  @override
  String kbSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pinned files',
      one: '1 pinned file',
      zero: 'No pinned files',
    );
    return '$_temp0';
  }

  @override
  String get kbIntro =>
      'Files you pin here (text, Markdown, code, CSV, JSON and PDF text) are searched only for this persona, and the relevant parts are given to the model as untrusted reference material. A copy is kept in the app\'s private folder, outside the workspace.';

  @override
  String kbUsage(String used, String total, int files, int maxFiles) {
    return '$used of $total · $files of $maxFiles files';
  }

  @override
  String get kbAdd => 'Add file';

  @override
  String get kbFromPhone => 'From the phone';

  @override
  String get kbFromWorkspace => 'From the workspace';

  @override
  String get kbWorkspaceEmpty =>
      'There are no text, code or PDF files in the workspace.';

  @override
  String get kbEmpty => 'No files pinned yet.';

  @override
  String get kbAlways => 'Always include';

  @override
  String get kbAlwaysHint =>
      '“Always include” adds the whole file to every chat (only files up to 8,000 characters). The others are used only when they match the question.';

  @override
  String get kbAlwaysTooBig => 'too large to always include';

  @override
  String get kbRemove => 'Remove from knowledge';

  @override
  String kbRemoveQ(String name) {
    return 'Remove “$name” from knowledge?';
  }

  @override
  String get kbMissing =>
      'This file’s text was not in the backup; add it again.';

  @override
  String kbAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files added',
      one: '1 file added',
      zero: 'No files added',
    );
    return '$_temp0';
  }

  @override
  String kbAddFailed(String name, String reason) {
    return '$name: $reason';
  }

  @override
  String kbReason(String reason) {
    String _temp0 = intl.Intl.selectLogic(reason, {
      'unsupported': 'this file type is not supported',
      'pdfNoText': 'no text could be read from this PDF; skipped',
      'notText': 'not a text file, or it could not be read',
      'empty': 'the file is empty',
      'tooLarge': 'more than 1 MB of text',
      'quotaFull': 'this persona’s 5 MB limit is full',
      'tooMany': 'the 50-file limit is reached',
      'duplicate': 'already added',
      'other': '$reason',
    });
    return '$_temp0';
  }

  @override
  String get kbSaveFirst => 'Save the persona first to pin files.';

  @override
  String kbInUse(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Knowledge on: $count files',
      one: 'Knowledge on: 1 file',
    );
    return '$_temp0';
  }

  @override
  String get kbReferenced => 'Referenced files';

  @override
  String get backupKbNote =>
      'Knowledge files are saved with their text up to 8 MB in total; beyond that only their names are saved, and you add them again after restoring.';

  @override
  String get scheduledTasks => 'Scheduled tasks';

  @override
  String scheduledTasksSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '1 task',
      zero: 'None yet',
    );
    return '$_temp0';
  }

  @override
  String get tasksIntro =>
      'Run a prompt at a set time without you, with the persona you choose. Each task has its own chat and every run is added to it. Nothing is approved on its own in these runs: a tool that needs your permission is not run, and a notification asks you to continue in the chat. Android decides the exact moment, so a run may start a few minutes late.';

  @override
  String get tasksEmpty => 'No scheduled tasks yet.';

  @override
  String get taskAdd => 'New task';

  @override
  String get taskEdit => 'Edit task';

  @override
  String get taskName => 'Name';

  @override
  String get taskNameRequired => 'Enter a name';

  @override
  String get taskPrompt => 'Prompt';

  @override
  String get taskPromptHint => 'e.g. Summarise today\'s tech news';

  @override
  String get taskPromptRequired => 'Write what the agent should do';

  @override
  String get taskSchedule => 'Schedule';

  @override
  String taskKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'once': 'Once',
      'interval': 'Repeat',
      'daily': 'Daily',
      'weekly': 'Weekly',
      'other': '$kind',
    });
    return '$_temp0';
  }

  @override
  String get taskDate => 'Date';

  @override
  String get taskTime => 'Time';

  @override
  String get taskEvery => 'Every';

  @override
  String get taskDay => 'Day';

  @override
  String taskMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String taskHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String taskWeekday(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      'd1': 'Monday',
      'd2': 'Tuesday',
      'd3': 'Wednesday',
      'd4': 'Thursday',
      'd5': 'Friday',
      'd6': 'Saturday',
      'd7': 'Sunday',
      'other': '$day',
    });
    return '$_temp0';
  }

  @override
  String taskSummaryOnce(String when) {
    return 'Once, $when';
  }

  @override
  String taskSummaryInterval(String every) {
    return 'Every $every';
  }

  @override
  String taskSummaryDaily(String time) {
    return 'Daily at $time';
  }

  @override
  String taskSummaryWeekly(String day, String time) {
    return 'Every $day at $time';
  }

  @override
  String get taskNetwork => 'Only with an internet connection';

  @override
  String get taskNetworkHint => 'Waits until the phone is online.';

  @override
  String get taskUnattendedNote =>
      'Runs without you: only tools allowed to run without asking are used; the rest are refused.';

  @override
  String get taskPastTime => 'Pick a time in the future';

  @override
  String get taskScheduleFailed =>
      'This task could not be scheduled; it was saved switched off.';

  @override
  String get taskRunNow => 'Run now';

  @override
  String get taskRunStarted => 'Started; the result goes to this task\'s chat.';

  @override
  String get taskRunning => 'Running…';

  @override
  String get taskOpenChat => 'Result chat';

  @override
  String get taskDelete => 'Delete task';

  @override
  String taskDeleteQ(String name) {
    return 'Delete “$name”? Its result chat stays.';
  }

  @override
  String get taskNeverRun => 'Not run yet';

  @override
  String taskLastRun(String when, String status) {
    return 'Last run: $when · $status';
  }

  @override
  String taskStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'ok': 'Done',
      'failed': 'Failed',
      'needsApproval': 'Needs your approval',
      'interrupted': 'Interrupted',
      'other': '$status',
    });
    return '$_temp0';
  }

  @override
  String get taskNeedsApprovalNotice =>
      'Needs your approval: open the chat to continue';

  @override
  String get taskEnabled => 'On';

  @override
  String get backupTasksNote =>
      'Scheduled tasks are included; after restoring they are switched off until you turn them on.';

  @override
  String get contextTooLong =>
      'This chat has grown too long for this model (or its free tier). Start a new chat, or switch to a model with a larger context window.';

  @override
  String get switchModel => 'Switch model';

  @override
  String get riskBrowserSubmit =>
      'This click may submit a form, pay or send something. Allow it only if you are sure.';

  @override
  String get skillsTitle => 'Skills';

  @override
  String get skillsSubtitle => 'SKILL.md instruction packs for the agent';

  @override
  String get skillsIntro =>
      'A skill is a SKILL.md file (a name, a short description and instructions). Import one from a file, a .zip or an https URL and turn it on per persona. Only the name and description of the skills that are on are given to the model; it reads the full text when it needs it.';

  @override
  String get skillsForPersona => 'Skills turned on for persona';

  @override
  String get skillsEmpty => 'No skills imported yet.';

  @override
  String get skillImport => 'Import';

  @override
  String get skillFromFile => 'From a file';

  @override
  String get skillFromFileHint => 'SKILL.md, or a .zip that contains one';

  @override
  String get skillFromUrl => 'From a URL (https)';

  @override
  String skillImported(String name) {
    return 'Skill “$name” imported and turned on';
  }

  @override
  String get skillImportFailed => 'The skill could not be imported';

  @override
  String skillImportError(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'notSkill': 'This is not a valid SKILL.md (it needs YAML front matter with name and description)',
      'badName': 'The skill has no valid name',
      'noDescription': 'The skill has no description',
      'tooLarge':
          'The file is too large (SKILL.md up to 256 KB, .zip up to 2 MB)',
      'badZip': 'The .zip could not be read or is not safe',
      'noSkillInZip': 'No SKILL.md was found in the .zip',
      'badUrl': 'Only an https URL of a public site is accepted',
      'network': 'The file could not be downloaded',
      'limit': 'The 50-skill limit is reached',
      'other': 'Unknown error',
    });
    return '$_temp0';
  }

  @override
  String get skillUntrustedNote =>
      'Skill text comes from outside and is treated as untrusted: it cannot grant tool permissions or change settings.';

  @override
  String get skillEnabled => 'On for this persona';

  @override
  String get skillDelete => 'Delete skill';

  @override
  String skillDeleteQ(String name) {
    return 'Delete the skill “$name” from all personas?';
  }

  @override
  String get skillsSecurityNote =>
      'Skills are stored on this phone and included in backups. The model sees a skill’s text only through the read-only skill_load tool, marked as untrusted; no skill can grant tool permissions or skip your approval.';

  @override
  String get browserTitle => 'Agent browser';

  @override
  String get browserBack => 'Back';

  @override
  String get browserForward => 'Forward';

  @override
  String get browserReload => 'Reload';

  @override
  String get browserAgentControl =>
      'The agent is using this browser and you are watching. Take over to log in or solve a captcha.';

  @override
  String get browserUserControl =>
      'You are in control; the agent waits. Type passwords and card numbers yourself only: their values are never sent to the model.';

  @override
  String get browserEmpty =>
      'Type an address or a search in the bar above, or ask the agent to open a page.';

  @override
  String get browserTakeOver => 'Take over';

  @override
  String get browserHandBack => 'Hand back to the agent';

  @override
  String get browserYouHaveControl => 'You are in control';

  @override
  String get browserAgentControlShort => 'The agent is browsing';

  @override
  String get browserWatch => 'Watch';

  @override
  String get browserClose => 'Close page';

  @override
  String get browserSettingsTitle => 'Agent browser';

  @override
  String get browserSettingsNote =>
      'Pages the agent opens run in the app’s own WebView. Their cookies and site data stay in this app’s private storage on the phone, out of reach of other apps; Neon Agent adds no extra encryption to them.';

  @override
  String get browserClearData => 'Clear browser data';

  @override
  String get browserClearDataQ =>
      'Delete all cookies, cache and site data of the agent browser? You will be signed out of sites you logged in to there.';

  @override
  String get browserDataCleared => 'Browser data cleared';

  @override
  String get browserClearFailed => 'Browser data could not be cleared';

  @override
  String get ok => 'OK';

  @override
  String get retry => 'Try again';

  @override
  String get useOwnApi => 'Use my own API';

  @override
  String get freeTooLong =>
      'This message is too long for Neon Free (about 16,000 characters at most, including the chat). Shorten it, start a new chat or add your own API.';

  @override
  String freeLimitWait(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other:
          'Neon Free answers once every 45 seconds. Try again in $seconds seconds.',
      one: 'Neon Free answers once every 45 seconds. Try again in 1 second.',
    );
    return '$_temp0';
  }

  @override
  String get freeLimitReady => 'You can try again now.';

  @override
  String get freeLimitAutoRetry => 'Retry automatically when ready';

  @override
  String freeLimitRetryIn(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: 'Try again ($seconds)',
    );
    return '$_temp0';
  }

  @override
  String get modelPickerTitle => 'Model';

  @override
  String get neonFreeSubtitle =>
      'Free, no key · chat only · one reply every 45 s';

  @override
  String get neonFreeAbout => 'About Neon Free';

  @override
  String get neonFreeInfo =>
      'Neon Free uses the free public Pollinations service (text.pollinations.ai): no sign-up, no key.\n\n• Chat only: tools (files, browser, commands) are not available. For agent work, add your own API under Custom.\n• Limits: one reply every 45 seconds per network and about 16,000 characters per request; long chats are shortened from the oldest messages.\n• Privacy: the service is treated as an untrusted third party. Only the text of this chat is sent; never your memory, knowledge base, skills, custom instructions, files, images or any key. Do not write private or sensitive information.\n• Image generation (image.pollinations.ai) may cache prompts and images publicly.\n• It is free and best-effort, with no guarantee it stays available.';

  @override
  String get modelOff => 'off';

  @override
  String get modelCustom => 'Custom: my own API';

  @override
  String get modelCustomSubtitle =>
      'Groq, OpenRouter, Gemini, Cloudflare or any OpenAI-compatible API — for agent work';

  @override
  String get ownApiGuideTitle => 'Add your own API';

  @override
  String get ownApiGuide =>
      '1. Get a free key: Groq (console.groq.com/keys), OpenRouter (openrouter.ai/settings/keys), Gemini (aistudio.google.com/api-keys) or Cloudflare Workers AI (replace ACCOUNT_ID in the URL with your account id).\n2. Tap Add provider, pick one (or Custom for any OpenAI-compatible base URL), paste the key and tap Test.\n3. Pick it in the chat\'s model menu. Keys stay encrypted on this phone only.';

  @override
  String get neonFreeImageNotice =>
      'Prompts and images may be cached publicly by the service: do not use private content.';

  @override
  String get neonFreeAgentHint =>
      'Neon Free is chat only and has no tools. For websites, files or the phone, add your own API.';

  @override
  String get browserMinimize => 'Minimize';

  @override
  String get browserAddressHint => 'Address or search';

  @override
  String get browserAddressBlocked =>
      'This address can\'t be opened here (only public http and https sites).';

  @override
  String get browserNothingToAsk => 'No page is open.';

  @override
  String get browserReadFailed => 'Could not read this page.';

  @override
  String get browserAskAgent => 'Ask the agent';

  @override
  String get browserPageAttached =>
      'The page is attached to your next message; type your question.';

  @override
  String get browserSubmitWithoutAsking => 'Submit without asking';

  @override
  String get browserSubmitWithoutAskingHint =>
      'This task only, ordinary forms only. Payments, orders, sending money and deleting always ask.';

  @override
  String get browserNeedsYou => 'The browser needs you: confirm, or take over.';

  @override
  String browserLoading(int percent) {
    String _temp0 = intl.Intl.pluralLogic(
      percent,
      locale: localeName,
      other: 'Loading $percent%',
    );
    return '$_temp0';
  }

  @override
  String get browserTaskDone => 'Task finished';

  @override
  String get browserTaskFailed => 'Task stopped with an error';

  @override
  String get browserOpenPage => 'Open page';

  @override
  String get browserStop => 'Stop and close the browser';

  @override
  String get browserTaskStartedNotice =>
      'The agent is using the browser. Forms are sent only after you confirm; you can change that in the browser.';

  @override
  String get browserNoticeDone => 'Browser task finished';

  @override
  String get browserNoticeTakeOver =>
      'The browser needs you: take over and fill the field yourself';

  @override
  String get neonAutoName => 'Neon Auto';

  @override
  String get neonAutoSubtitle =>
      'Free, no key · picks a provider that works right now';

  @override
  String get neonAutoRecommended => 'Recommended';

  @override
  String get neonAutoAbout => 'About Neon Auto';

  @override
  String get neonAutoInfo =>
      'Neon Auto sends each message to the first free provider that answers right now, and if it hits a limit or an error it quietly resends the same message to the next one.\n\n• Chain: your own keys (when \"Prefer my own keys\" is on), then Kilo Gateway, then flm, then Pollinations. Change the order in Neon Auto settings.\n• Tools: Kilo and flm support tools (browser, files, phone, MCP); Pollinations is chat only. None of the keyless services can see images; for images add your own key (for example Gemini).\n• Limits: each service has its own quota (flm: 60 a minute, 20,000 a day). Neon Auto counts use on your phone and skips a service that has run out.\n• Privacy: the keyless services are untrusted third parties and may keep what you send. Only the text of this chat and the needed instructions are sent; never your memory, knowledge base, skills, custom instructions or any key. Do not write sensitive information, or turn on \"Only providers that don\'t keep data\".\n• They are free and best-effort, with no guarantee they stay available.';

  @override
  String get neonAutoSettings => 'Neon Auto settings';

  @override
  String get neonAutoIntro =>
      'Neon Auto tries the providers below in this order and quietly moves on when one hits a limit or an error. Drag to change the order.';

  @override
  String get neonAutoPreferOwn => 'Prefer my own keys';

  @override
  String get neonAutoPreferOwnSub =>
      'Providers you added with your own key are tried before the keyless free ones.';

  @override
  String get neonAutoPrivateOnly => 'Only providers that don\'t keep data';

  @override
  String get neonAutoPrivateOnlySub =>
      'Providers marked \"may keep data\" are skipped.';

  @override
  String get neonAutoPrivacyInfo =>
      'Kilo Gateway, flm and Pollinations are public keyless services: we cannot tell which model is behind them, and some of their routes may log prompts. Gemini\'s free tier may use prompts for training. These are marked \"may keep data\".\n\nWith this on, Neon Auto only uses your own keys that are not marked (for example Groq, OpenRouter, Cloudflare or a custom API). Check each provider\'s own privacy policy too.';

  @override
  String get neonAutoOrder => 'Try order';

  @override
  String get neonAutoBuiltIn => 'Built in · no key';

  @override
  String get neonAutoYourKey => 'Your key';

  @override
  String get neonAutoTagTools => 'Tools';

  @override
  String get neonAutoTagChatOnly => 'Chat only';

  @override
  String get neonAutoTagVision => 'Images';

  @override
  String get neonAutoTagMayLog => 'May keep data';

  @override
  String get neonAutoReady => 'Ready';

  @override
  String neonAutoResting(String time) {
    return 'Resting until $time';
  }

  @override
  String get neonAutoKeyRefused => 'Key refused · turned off';

  @override
  String get neonAutoTurnOnAgain => 'Turn on again';

  @override
  String neonAutoUsedToday(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests today',
      one: '1 request today',
    );
    return '$_temp0';
  }

  @override
  String get neonAutoAddKey => 'Add my own key';

  @override
  String get neonAutoNoOwn =>
      'You have not added a key yet. A free key (Gemini, Groq, OpenRouter, Cloudflare) gives more quota and image input.';

  @override
  String neonAutoAnsweredBy(String name) {
    return 'Answered by $name';
  }

  @override
  String neonAutoSwitched(String name) {
    return 'Switched to $name';
  }

  @override
  String neonAutoKeyOffNote(String name) {
    return 'The key for $name was refused, so Neon Auto turned it off. Fix the key in Providers.';
  }

  @override
  String get autoNoneTools =>
      'No free provider with tools is turned on. For agent work (browser, files, phone) add your own key, or turn Kilo / flm back on in Neon Auto settings.';

  @override
  String get autoNoneVision =>
      'None of the Neon Auto providers can see images. Add a provider that can (for example Gemini) with your own key, or remove the image.';

  @override
  String get autoNonePrivate =>
      'No provider without \"may keep data\" is turned on. Add your own key, or turn off \"Only providers that don\'t keep data\".';

  @override
  String get autoNoneOff =>
      'Every Neon Auto provider is turned off. Turn one on in Neon Auto settings, or add your own key.';

  @override
  String autoNoneBusy(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other:
          'All free providers have reached their limits for now. Try again in about $minutes minutes, or add your own key.',
      one: 'All free providers have reached their limits for now. Try again in about a minute, or add your own key.',
    );
    return '$_temp0';
  }

  @override
  String get autoNoneBusyLong =>
      'All free providers have reached their limits for now. Try again later, or add your own key.';

  @override
  String get aboutAppSubtitle =>
      'Version, Telegram channel, GitHub and licenses';

  @override
  String get aboutDescription =>
      'A lightweight personal AI agent for Android that works on your phone.';

  @override
  String aboutVersionBuild(String v, String build) {
    return 'Version $v (build $build)';
  }

  @override
  String get aboutTelegram => 'Telegram channel';

  @override
  String get aboutTelegramSub => 'News and new versions';

  @override
  String get aboutGithub => 'GitHub';

  @override
  String get aboutGithubSub => 'Source code and issue reports';

  @override
  String get aboutLicenses => 'Open-source licenses';

  @override
  String get aboutOpenFailed => 'Could not open it. The link was copied.';

  @override
  String get themeBlack => 'Black';

  @override
  String get themeBlackNote =>
      'Black is true black for OLED screens: easier on the battery and calmer in the dark.';

  @override
  String answeredByAuto(String name) {
    return 'Answered by Neon Auto, $name';
  }

  @override
  String get permAction => 'Action';

  @override
  String get permSite => 'Site';

  @override
  String neonAutoUsedOf(int used, int limit) {
    return '$used of $limit today';
  }

  @override
  String get suggestedHint =>
      'Real providers you can start with today: add your own key, it stays on this device.';

  @override
  String get benefitGemini => 'Free tier, generous limits';

  @override
  String get benefitGroq => 'Free tier, very fast';

  @override
  String get benefitDeepseek => 'Very cheap, strong reasoning';

  @override
  String get benefitOpenrouter => 'Free models and cheap ones';

  @override
  String get getKey => 'Get key';

  @override
  String get connectorsStore => 'Store';

  @override
  String get connectorsSetup => 'Set up connector';

  @override
  String get connectorsSetupHint =>
      'Enter the address and key first, then open the connector\'s site to sign in and grant access. The green check appears only after the connection is verified.';

  @override
  String get connectorsOpenSite => 'Open site & get key';

  @override
  String get connectorsNeedsKey => 'Needs a key';

  @override
  String get connectorsVerifyFailed => 'Verification failed';

  @override
  String get connectorsVerifyBtn => 'Verify & connect';

  @override
  String connectorsSignInTitle(String name) {
    return 'Sign in to $name';
  }

  @override
  String get connectorsCheckingOAuth => 'Checking sign-in support…';

  @override
  String connectorsOAuthHint(String name) {
    return 'NeonAgent opens $name in your browser. Sign in there and approve access — the connection is registered through that authorization. Nothing to type.';
  }

  @override
  String get connectorsOpeningBrowser => 'Opening your browser…';

  @override
  String get connectorsManualToggle => 'Advanced: manual setup';

  @override
  String get connectorsVerifiedTitle => 'Connection verified';

  @override
  String connectorsVerifiedBody(String name) {
    return '$name is connected and its tools are ready.';
  }

  @override
  String get connectorsDone => 'Done';

  @override
  String get connectorsSignInFailed => 'Sign-in failed';
}
