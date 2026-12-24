/// Small text helpers shared by the chat widgets.
library;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../core/mcp.dart';
import '../../l10n/app_localizations.dart';

/// A tool's name for people: its translated label, or "server · tool" for MCP tools.
String toolTitle(L l, String name) {
  final mcp = splitMcpName(name);
  if (mcp != null) return '${mcp.$1} · ${mcp.$2.replaceAll('_', ' ')}';
  return l.toolLabel(name);
}

TextDirection dirOf(String s, TextDirection fallback) {
  final t = s.trim();
  if (t.isEmpty) return fallback;
  return intl.Bidi.detectRtlDirectionality(t.length > 400 ? t.substring(0, 400) : t) ? TextDirection.rtl : TextDirection.ltr;
}

/// Reading width for the conversation on tablets and landscape phones.
const double kContentWidth = 720;
