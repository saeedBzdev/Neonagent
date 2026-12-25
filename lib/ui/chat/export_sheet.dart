/// Export a whole chat (chat ⋮ menu) or one message (its actions / long-press)
/// as Markdown or PDF, then save it through the system "Save as" screen or
/// hand it to the share sheet. No storage permission: the file is built in a
/// private temp folder and removed afterwards.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/app_state.dart';
import '../../core/export/chat_export.dart';
import '../../core/export/export_files.dart';
import '../../core/export/pdf_export.dart';
import '../../core/models.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';

enum ExportFormat { markdown, pdf }

/// Shows the format / destination choices, then runs the export.
Future<void> showExportSheet(BuildContext context, AppState state, Chat chat, {ChatMessage? only}) async {
  final l = L.of(context);
  final pick = await showModalBottomSheet<(ExportFormat, bool)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(only == null ? l.exportChat : l.exportMessage, style: Theme.of(ctx).textTheme.titleMedium),
            ),
            if (chat.temporary)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(l.exportTempNote, style: Theme.of(ctx).textTheme.bodySmall),
              ),
            ListTile(
              key: const ValueKey('export-save-md'),
              leading: const Icon(Icons.description_outlined),
              title: Text(l.exportSaveMarkdown),
              onTap: () => Navigator.pop(ctx, (ExportFormat.markdown, false)),
            ),
            ListTile(
              key: const ValueKey('export-save-pdf'),
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: Text(l.exportSavePdf),
              onTap: () => Navigator.pop(ctx, (ExportFormat.pdf, false)),
            ),
            ListTile(
              key: const ValueKey('export-share-md'),
              leading: const Icon(Icons.share_outlined),
              title: Text(l.exportShareMarkdown),
              onTap: () => Navigator.pop(ctx, (ExportFormat.markdown, true)),
            ),
            ListTile(
              key: const ValueKey('export-share-pdf'),
              leading: const Icon(Icons.ios_share_rounded),
              title: Text(l.exportSharePdf),
              onTap: () => Navigator.pop(ctx, (ExportFormat.pdf, true)),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
  if (pick == null || !context.mounted) return;
  await runExport(context, state, chat, format: pick.$1, share: pick.$2, only: only);
}

/// Localized labels for the export document.
ExportLabels exportLabels(L l) => ExportLabels(
  you: l.exportYou,
  assistant: l.exportAssistant,
  exportedOn: l.exportExportedOn,
  tools: l.exportTools,
  attachments: l.exportAttachments,
  files: l.exportFiles,
  error: l.exportError,
  mathNote: l.exportMathNote,
  pageTemplate: l.exportPage(kPageMark, kTotalMark),
  status: l.toolStatus,
  plan: l.exportPlan,
  planStatus: l.planStepStatus,
);

/// The PDF fonts, from the app's own assets (Vazirmatn + Fira Mono, OFL).
Future<ExportFonts> loadExportFonts() async => ExportFonts(
  regular: await rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'),
  bold: await rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'),
  mono: await rootBundle.load('assets/fonts/FiraMono-Regular.ttf'),
);

/// Builds the file bytes for [chat] (or [only]); secrets are masked.
Future<Uint8List> buildExportBytes(AppState state, Chat chat, L l, {required ExportFormat format, ChatMessage? only, required String title}) async {
  final labels = exportLabels(l);
  final doc = buildExportDoc(chat, labels, title: title, only: only, secrets: await state.secretValuesForRedaction());
  return switch (format) {
    ExportFormat.markdown => Uint8List.fromList(utf8.encode(exportToMarkdown(doc, labels))),
    ExportFormat.pdf => buildPdfAsync(doc, await loadExportFonts()),
  };
}

Future<void> runExport(BuildContext context, AppState state, Chat chat, {required ExportFormat format, required bool share, ChatMessage? only}) async {
  final l = L.of(context);
  final title = chat.temporary ? l.tempChat : (chat.title.trim().isEmpty ? l.untitled : chat.title.trim());
  final ext = format == ExportFormat.pdf ? 'pdf' : 'md';
  final mime = format == ExportFormat.pdf ? 'application/pdf' : 'text/markdown';
  final name = exportFileName(title, DateTime.now(), ext);
  showToast(context, Icons.hourglass_top_rounded, l.exportBuilding);
  Uint8List bytes;
  try {
    bytes = await buildExportBytes(state, chat, l, format: format, only: only, title: title);
  } catch (e) {
    debugPrint('NeonAgent: export failed (${e.runtimeType})');
    if (context.mounted) showToast(context, Icons.error_outline, l.exportFailed);
    return;
  }
  if (!context.mounted) return;
  await deliverExportFile(context, state, bytes, name: name, mime: mime, share: share);
}

/// Hands finished export [bytes] to the system "Save as" screen or the share
/// sheet, through a private temp file that is removed afterwards.
Future<void> deliverExportFile(BuildContext context, AppState state, Uint8List bytes, {required String name, required String mime, required bool share}) async {
  final l = L.of(context);
  File? tmp;
  var keep = false;
  try {
    // Leftovers from an earlier share are no longer needed.
    await sweepExportTmp(state.dataDir, olderThan: kExportShareKeep);
    final dir = Directory(p.join(exportTmpDir(state.dataDir), DateTime.now().microsecondsSinceEpoch.toRadixString(36)));
    await dir.create(recursive: true);
    tmp = File(p.join(dir.path, name));
    await tmp.writeAsBytes(bytes, flush: true);
    if (share) {
      // The receiving app reads the file after the share sheet closes, so it
      // stays a few minutes (then this timer, the next export or the next
      // start removes it).
      final ok = await state.native.openFile(tmp.path, mime: mime, share: true, title: name);
      if (ok) {
        keep = true;
        final d = dir;
        Timer(kExportShareKeep, () => d.delete(recursive: true).ignore());
      } else if (context.mounted) {
        showToast(context, Icons.error_outline, l.exportNoShare);
      }
    } else {
      // NativeBridge marks the "Save as" screen as external UI, so the app
      // lock does not trip on the way back.
      final uri = await state.native.saveFileFrom(tmp.path, name, mime);
      if (uri != null && context.mounted) showToast(context, Icons.check_circle_outline, l.exportSaved);
    }
  } catch (e) {
    debugPrint('NeonAgent: export failed (${e.runtimeType})');
    if (context.mounted) showToast(context, Icons.error_outline, l.exportFailed);
  } finally {
    if (!keep && tmp != null) {
      try {
        await tmp.parent.delete(recursive: true);
      } catch (_) {}
    }
  }
}
