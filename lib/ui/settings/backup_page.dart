/// Settings → Backup: export an encrypted `.neonbak` file (SAF "save as")
/// and import one (SAF picker), merging or replacing local data.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/app_state.dart';
import '../../core/backup.dart';
import '../../l10n/app_localizations.dart';
import '../chat/dialogs.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'settings_widgets.dart';

/// User-facing text for a backup error.
String backupErrorText(L l, BackupErrorKind k) => switch (k) {
  BackupErrorKind.notBackup => l.backupErrNotBackup,
  BackupErrorKind.newerVersion => l.backupErrNewer,
  BackupErrorKind.wrongPassword => l.backupErrWrongPassword,
  BackupErrorKind.tampered => l.backupErrTampered,
  BackupErrorKind.weakPassword => l.backupPasswordShort(kBackupMinPasswordLength),
};

class BackupPage extends StatefulWidget {
  final AppState state;
  const BackupPage({super.key, required this.state});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _includeSecrets = false;
  String? _busy; // progress label while working

  AppState get state => widget.state;

  /// Scratch folder outside the agent's workspace (the agent can't read it).
  String get _tmpDir => p.join(state.dataDir, 'backup_tmp');

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    final busy = _busy != null;
    return Scaffold(
      appBar: AppBar(title: Text(l.backup)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
            child: Text(l.backupIntro, style: TextStyle(color: pal.muted, height: 1.5)),
          ),
          if (busy)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Text(_busy!, style: TextStyle(color: pal.muted)),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 12),
            child: Text('${l.backupKbNote}\n${l.backupTasksNote}', key: const ValueKey('backup-kb-note'), style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.5)),
          ),
          SettingsGroup(
            children: [
              SwitchListTile(
                key: const ValueKey('backup-include-secrets'),
                secondary: const IconTile(Icons.key_outlined),
                title: Text(l.backupIncludeSecrets),
                subtitle: Text(_includeSecrets ? l.backupSecretsWarning : l.backupIncludeSecretsSub),
                value: _includeSecrets,
                onChanged: busy ? null : _toggleSecrets,
              ),
              ListTile(
                key: const ValueKey('backup-export'),
                enabled: !busy,
                leading: const IconTile(Icons.upload_file_outlined),
                title: Text(l.backupExport),
                trailing: const Icon(Icons.chevron_right),
                onTap: _export,
              ),
              ListTile(
                key: const ValueKey('backup-import'),
                enabled: !busy,
                leading: const IconTile(Icons.download_outlined),
                title: Text(l.backupImport),
                trailing: const Icon(Icons.chevron_right),
                onTap: _import,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _toggleSecrets(bool on) async {
    if (!on) {
      setState(() => _includeSecrets = false);
      return;
    }
    final l = L.of(context);
    final ok = await confirm(context, l.backupSecretsWarning, l.backupIncludeSecretsConfirm);
    if (ok && mounted) setState(() => _includeSecrets = true);
  }

  void _setBusy(String? label) {
    if (mounted) setState(() => _busy = label);
  }

  Future<void> _export() async {
    final l = L.of(context);
    final pw = await showDialog<String>(context: context, builder: (_) => const BackupPasswordDialog(repeat: true));
    if (pw == null || !mounted) return;
    _setBusy(l.backupEncrypting);
    File? tmp;
    try {
      final payload = await state.buildBackup(includeSecrets: _includeSecrets);
      final bytes = await encryptBackupAsync(payload, pw);
      final name = backupFileName(DateTime.now());
      await Directory(_tmpDir).create(recursive: true);
      tmp = File(p.join(_tmpDir, name));
      await tmp.writeAsBytes(bytes, flush: true);
      _setBusy(null);
      final uri = await state.native.saveFileFrom(tmp.path, name, 'application/octet-stream');
      if (uri != null && mounted) showToast(context, Icons.check_circle_outline, l.backupSaved);
    } catch (e) {
      debugPrint('NeonAgent: backup export failed (${e.runtimeType})');
      if (mounted) showToast(context, Icons.error_outline, l.backupExportFailed);
    } finally {
      _setBusy(null);
      try {
        await tmp?.delete();
      } catch (_) {}
    }
  }

  Future<Uint8List?> _pickFile() async {
    await Directory(_tmpDir).create(recursive: true);
    final picked = await state.native.pickAttachments(dir: _tmpDir, source: 'files', maxItems: 1, maxFileBytes: kBackupMaxBytes);
    Uint8List? bytes;
    for (final r in picked) {
      final path = r['path']?.toString();
      if (path == null) continue;
      final f = File(path);
      try {
        if (bytes == null && r['error'] == null) bytes = await f.readAsBytes();
      } finally {
        try {
          await f.delete();
          await File('$path.txt').delete();
        } catch (_) {}
      }
    }
    if (picked.isNotEmpty && bytes == null) throw const FileSystemException('unreadable');
    return bytes;
  }

  Future<void> _import() async {
    final l = L.of(context);
    Uint8List? bytes;
    try {
      bytes = await _pickFile();
    } catch (e) {
      debugPrint('NeonAgent: backup pick failed (${e.runtimeType})');
      if (mounted) showToast(context, Icons.error_outline, l.backupErrRead);
      return;
    }
    if (bytes == null || !mounted) return;
    BackupPayload? payload;
    while (payload == null) {
      if (!mounted) return;
      final pw = await showDialog<String>(context: context, builder: (_) => const BackupPasswordDialog(repeat: false));
      if (pw == null || !mounted) return;
      _setBusy(l.backupDecrypting);
      try {
        payload = await decryptBackupAsync(bytes, pw);
      } on BackupException catch (e) {
        if (!mounted) return;
        _setBusy(null);
        await _error(backupErrorText(l, e.kind));
        if (e.kind != BackupErrorKind.wrongPassword) return; // only a wrong password is worth retrying
      } catch (e) {
        debugPrint('NeonAgent: backup import failed (${e.runtimeType})');
        if (!mounted) return;
        _setBusy(null);
        await _error(l.backupErrTampered);
        return;
      } finally {
        _setBusy(null);
      }
    }
    if (!mounted) return;
    final replace = await showDialog<bool>(context: context, builder: (_) => _ModeDialog(payload: payload!));
    if (replace == null || !mounted) return;
    if (replace && !await confirm(context, l.backupReplaceConfirm, l.backupReplace)) return;
    if (!mounted) return;
    var withSecrets = false;
    if (payload.hasSecrets) {
      withSecrets = await confirm(context, l.backupImportSecretsAsk, l.backupImportSecretsYes);
    }
    final r = await state.applyBackup(payload, replace: replace, importSecrets: withSecrets);
    if (mounted) showToast(context, Icons.check_circle_outline, l.backupImported(r.chats, r.memory));
  }

  Future<void> _error(String text) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.error_outline),
      content: Text(text),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(MaterialLocalizations.of(ctx).okButtonLabel))],
    ),
  );
}

/// Asks for the backup password; with [repeat], twice (export).
class BackupPasswordDialog extends StatefulWidget {
  final bool repeat;
  const BackupPasswordDialog({super.key, required this.repeat});

  @override
  State<BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<BackupPasswordDialog> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  bool _show = false;
  String? _err;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _submit() {
    final l = L.of(context);
    final pw = _a.text;
    if (widget.repeat && pw.length < kBackupMinPasswordLength) {
      setState(() => _err = l.backupPasswordShort(kBackupMinPasswordLength));
      return;
    }
    if (widget.repeat && pw != _b.text) {
      setState(() => _err = l.backupPasswordMismatch);
      return;
    }
    if (pw.isEmpty) return;
    Navigator.pop(context, pw);
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    InputDecoration deco(String label, {String? error}) => InputDecoration(
      labelText: label,
      errorText: error,
      suffixIcon: IconButton(
        icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
        onPressed: () => setState(() => _show = !_show),
      ),
    );
    return AlertDialog(
      title: Text(widget.repeat ? l.backupExport : l.backupImport),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('backup-password'),
              controller: _a,
              autofocus: true,
              obscureText: !_show,
              enableSuggestions: false,
              autocorrect: false,
              keyboardType: TextInputType.visiblePassword,
              decoration: deco(l.backupPassword, error: widget.repeat ? null : _err),
              onSubmitted: (_) => widget.repeat ? null : _submit(),
            ),
            if (widget.repeat) ...[
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('backup-password-repeat'),
                controller: _b,
                obscureText: !_show,
                enableSuggestions: false,
                autocorrect: false,
                keyboardType: TextInputType.visiblePassword,
                decoration: deco(l.backupPasswordRepeat, error: _err),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 12),
              Text(
                '${l.backupPasswordShort(kBackupMinPasswordLength)} · ${l.backupPasswordNote}',
                style: TextStyle(color: context.pal.muted, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(key: const ValueKey('backup-password-ok'), onPressed: _submit, child: Text(widget.repeat ? l.save : l.open)),
      ],
    );
  }
}

/// Shows what the file holds and asks Merge (false) or Replace (true).
class _ModeDialog extends StatelessWidget {
  final BackupPayload payload;
  const _ModeDialog({required this.payload});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    return AlertDialog(
      title: Text(l.backupImport),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.backupFound(payload.chats.length, payload.memory.length)),
            if (payload.hasSecrets) ...[
              const SizedBox(height: 6),
              Text(l.backupHasSecrets, style: TextStyle(color: pal.muted)),
            ],
            const SizedBox(height: 12),
            ListTile(
              key: const ValueKey('backup-merge'),
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(Icons.merge_type_rounded),
              title: Text(l.backupMerge),
              subtitle: Text(l.backupMergeSub),
              onTap: () => Navigator.pop(context, false),
            ),
            ListTile(
              key: const ValueKey('backup-replace'),
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(Icons.swap_horiz_rounded),
              title: Text(l.backupReplace),
              subtitle: Text(l.backupReplaceSub),
              onTap: () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel))],
    );
  }
}
