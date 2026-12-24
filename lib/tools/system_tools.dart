import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';

import '../core/llm.dart';
import '../core/models.dart';
import '../core/secrets.dart';
import 'tool.dart';

/// Runs a command with Android's /system/bin/sh inside the app sandbox
/// (app uid, no root). Killed after the timeout.
class ShellTool extends AgentTool {
  final String Function() cwd;
  ShellTool(this.cwd);
  @override
  String get name => 'shell';
  @override
  String get description => 'Run a shell command with Android /system/bin/sh in the app sandbox (no root). cwd is the app workspace.';
  @override
  Map<String, dynamic> get parameters => obj({'command': str('command line'), 'timeout_sec': int_('1-120, default 20')}, ['command']);

  static String get shellPath => File('/system/bin/sh').existsSync() ? '/system/bin/sh' : '/bin/sh';

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final cmd = argStr(args, 'command');
    final timeout = Duration(seconds: argInt(args, 'timeout_sec', 20).clamp(1, 120));
    final dir = cwd();
    await Directory(dir).create(recursive: true);
    final proc = await Process.start(shellPath, ['-c', cmd], workingDirectory: dir);
    cancel.onCancel(() => proc.kill(ProcessSignal.sigkill));
    final out = StringBuffer(), err = StringBuffer();
    final a = proc.stdout.transform(const Utf8Decoder(allowMalformed: true)).listen(out.write);
    final b = proc.stderr.transform(const Utf8Decoder(allowMalformed: true)).listen(err.write);
    int code;
    var timedOut = false;
    try {
      code = await proc.exitCode.timeout(timeout);
    } on TimeoutException {
      timedOut = true;
      proc.kill(ProcessSignal.sigkill);
      code = await proc.exitCode.timeout(const Duration(seconds: 3), onTimeout: () => -9);
    }
    // Children of the killed shell (e.g. `sleep`) can keep the pipes open: never wait long for them.
    final drain = Duration(seconds: timedOut ? 1 : 5);
    await a.asFuture<void>().timeout(drain, onTimeout: () {}).catchError((_) {});
    await b.asFuture<void>().timeout(drain, onTimeout: () {}).catchError((_) {});
    await a.cancel();
    await b.cancel();
    final res = StringBuffer('exit: $code${timedOut ? ' (timeout ${timeout.inSeconds}s, killed)' : ''}\n');
    if (out.isNotEmpty) res.write('stdout:\n$out\n');
    if (err.isNotEmpty) res.write('stderr:\n$err\n');
    return clip(res.toString());
  }
}

/// Runs one command on a saved SSH host (password or private key from secure storage).
class SshTool extends AgentTool {
  final List<SshHost> Function() hosts;
  final SecretStore secrets;
  final Future<void> Function(SshHost) saveHost;
  SshTool(this.hosts, this.secrets, this.saveHost);

  @override
  String get name => 'ssh_run';
  @override
  String get description {
    final h = hosts();
    final names = h.isEmpty ? '(no hosts saved yet)' : h.map((e) => '"${e.label}"').join(', ');
    return 'Run a command on a saved SSH host. Saved hosts: $names';
  }

  @override
  Map<String, dynamic> get parameters =>
      obj({'host': str('saved host label'), 'command': str('command'), 'timeout_sec': int_('1-300, default 30')}, ['host', 'command']);

  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final label = argStr(args, 'host');
    final h = hosts().where((e) => e.label == label || e.host == label).firstOrNull;
    if (h == null) throw ToolFailure('unknown host "$label"');
    final secret = await secrets.read(sshSecretId(h.id));
    final timeout = Duration(seconds: argInt(args, 'timeout_sec', 30).clamp(1, 300));
    final socket = await SSHSocket.connect(h.host, h.port, timeout: const Duration(seconds: 15));
    String? mismatch;
    final client = SSHClient(
      socket,
      username: h.user,
      onPasswordRequest: h.useKey ? null : () => secret ?? '',
      identities: h.useKey && secret != null ? SSHKeyPair.fromPem(secret, await secrets.read(sshPassphraseId(h.id))) : null,
      onVerifyHostKey: (type, fp) {
        final hex = fp.map((b) => b.toRadixString(16).padLeft(2, '0')).join(':');
        final got = '$type $hex';
        if (h.hostKeyFingerprint == null) {
          h.hostKeyFingerprint = got; // trust on first use
          unawaited(saveHost(h));
          return true;
        }
        if (h.hostKeyFingerprint == got) return true;
        mismatch = got;
        return false;
      },
    );
    final offCancel = cancel.onCancel(client.close);
    try {
      final r = await client.runWithResult(argStr(args, 'command')).timeout(timeout);
      final out = utf8.decode(r.stdout, allowMalformed: true);
      final err = utf8.decode(r.stderr, allowMalformed: true);
      return clip('exit: ${r.exitCode}\n${out.isNotEmpty ? 'stdout:\n$out\n' : ''}${err.isNotEmpty ? 'stderr:\n$err' : ''}');
    } on TimeoutException {
      throw ToolFailure('timeout after ${timeout.inSeconds}s');
    } catch (e) {
      if (mismatch != null) throw ToolFailure('HOST KEY CHANGED for ${h.host} ($mismatch). Refusing to connect.');
      rethrow;
    } finally {
      offCancel();
      client.close();
    }
  }
}

class ClipboardReadTool extends AgentTool {
  @override
  String get name => 'clipboard_read';
  @override
  String get description => 'Read the text currently on the clipboard.';
  @override
  Map<String, dynamic> get parameters => obj({});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    return clip(d?.text ?? '(clipboard empty)');
  }
}

class ClipboardWriteTool extends AgentTool {
  @override
  String get name => 'clipboard_write';
  @override
  String get description => 'Put text on the clipboard.';
  @override
  Map<String, dynamic> get parameters => obj({'text': str('text')}, ['text']);
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    await Clipboard.setData(ClipboardData(text: argStr(args, 'text')));
    return 'ok';
  }
}

class DateTimeTool extends AgentTool {
  final DateTime Function() now;
  DateTimeTool({DateTime Function()? now}) : now = now ?? DateTime.now;
  @override
  String get name => 'datetime';
  @override
  String get description => 'Current local date, time, weekday and UTC offset of the phone.';
  @override
  Map<String, dynamic> get parameters => obj({});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final t = now();
    final o = t.timeZoneOffset;
    final sign = o.isNegative ? '-' : '+';
    final hh = o.inHours.abs().toString().padLeft(2, '0');
    final mm = (o.inMinutes.abs() % 60).toString().padLeft(2, '0');
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return '${t.toIso8601String()} (UTC$sign$hh:$mm, ${t.timeZoneName}), ${days[t.weekday - 1]}';
  }
}
