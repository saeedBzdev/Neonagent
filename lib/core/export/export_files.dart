/// Where an export's file lives between "built" and "handed to the system":
/// a private folder in the app's data dir (never the agent's workspace),
/// shared through FileProvider only for the share sheet, and emptied after.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

const kExportTmpDirName = 'export_tmp';

/// How long a shared file is kept so the receiving app can read it.
const kExportShareKeep = Duration(minutes: 3);

String exportTmpDir(String dataDir) => p.join(dataDir, kExportTmpDirName);

/// Deletes leftovers older than [olderThan] (everything with zero).
Future<void> sweepExportTmp(String dataDir, {Duration olderThan = Duration.zero, DateTime Function() now = DateTime.now}) async {
  final dir = Directory(exportTmpDir(dataDir));
  try {
    if (!await dir.exists()) return;
    final limit = now().subtract(olderThan);
    await for (final e in dir.list()) {
      try {
        if (olderThan == Duration.zero || (await e.stat()).modified.isBefore(limit)) await e.delete(recursive: true);
      } catch (_) {}
    }
  } catch (_) {}
}
