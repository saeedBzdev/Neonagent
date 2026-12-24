import 'dart:async';

import '../core/llm.dart';
import '../core/models.dart';
import '../core/native.dart';
import 'tool.dart';

/// NeonAgent's own package (applicationId). The agent may never read or act
/// on its own windows: that is how it could press "Allow" on its own
/// permission sheet. The native side checks the same with context.packageName.
const kSelfPackage = 'com.saeedbz.neonagent';

const kRefusedSelf = 'refused: target is NeonAgent itself';
const kRefusedUnknown = 'refused: target app unknown';
const kSelfForeground = 'NeonAgent is in the foreground; target app not visible';
const kRefusedSheetOpen = 'refused: a NeonAgent permission prompt is open; wait for the user to decide';

/// Why an action on [pkg] must be refused (fail closed): NeonAgent itself,
/// an unknown app, or an app on the deny list. Null when it may go ahead.
String? targetRefusal(String? pkg, List<String> deny, {String self = kSelfPackage}) {
  final p = pkg?.trim() ?? '';
  if (p.isEmpty || self.isEmpty) return kRefusedUnknown;
  if (p.toLowerCase() == self.toLowerCase()) return kRefusedSelf;
  if (isDenied(p, deny)) return 'refused: foreground app $p is on the deny list';
  return null;
}

/// Phone tools that act on (or read) the app in front, so it must not be
/// NeonAgent when they run. phone_open_app launches its own target.
bool needsTargetInFront(String tool) => tool.startsWith('phone_') && tool != 'phone_open_app';

/// After the user allowed a phone_* call on NeonAgent's permission sheet,
/// NeonAgent is in front. Brings the last target app back (relaunching it,
/// or moving NeonAgent's task to the back) and waits until the foreground
/// app is not NeonAgent. Returns null when it is, or an error after
/// [timeout] (fail closed: the tool does not run).
Future<String?> bringTargetForward(
  NativeBridge native,
  List<String> deny, {
  String self = kSelfPackage,
  Duration timeout = const Duration(seconds: 3),
  Duration poll = const Duration(milliseconds: 100),
  CancelToken? cancel,
}) async {
  if (!await native.a11yEnabled()) return null; // the tool reports it
  bool away(String p) => p.isNotEmpty && p.toLowerCase() != self.toLowerCase();
  if (away(await native.currentPackage())) return null;
  final last = await native.lastTargetPackage();
  var launched = false;
  if (away(last) && !isDenied(last, deny)) {
    try {
      launched = await native.launch(last);
    } catch (_) {}
  }
  if (!launched) {
    try {
      await native.moveToBack();
    } catch (_) {}
  }
  final sw = Stopwatch()..start();
  while (sw.elapsed < timeout) {
    if (cancel?.isCancelled ?? false) return 'cancelled by user';
    await Future<void>.delayed(poll);
    if (away(await native.currentPackage())) return null;
  }
  return 'refused: NeonAgent is still in the foreground after ${timeout.inMilliseconds} ms; '
      'the target app could not be brought back (open it with phone_open_app and try again)';
}

/// Builds the phone_read_screen text from a native dump, leaving out every
/// node of NeonAgent's own package or of an unknown package (second layer;
/// the native dump already skips them). Throws when nothing of the target
/// app is left.
String buildSnapshot(Map<String, dynamic> r, List<String> deny, {String self = kSelfPackage}) {
  if (r['error'] != null) throw ToolFailure(r['error'].toString());
  final pkg = r['pkg']?.toString() ?? '';
  final why = targetRefusal(pkg, const [], self: self);
  if (why == kRefusedSelf) throw ToolFailure(kSelfForeground);
  if (why != null) throw ToolFailure(why);
  if (isDenied(pkg, deny)) throw ToolFailure('refused: app is on the deny list');
  final items = r['items'];
  List<String> lines;
  if (items is List) {
    lines = [];
    var dropped = false;
    for (final e in items) {
      if (e is! Map) continue;
      final p = e['p']?.toString() ?? '';
      if (targetRefusal(p, const [], self: self) != null) {
        dropped = true;
        continue;
      }
      if (isDenied(p, deny)) {
        dropped = true;
        continue;
      }
      lines.add(e['t']?.toString() ?? '');
    }
    if (lines.isEmpty && dropped) throw ToolFailure(kSelfForeground);
  } else {
    lines = (r['text']?.toString() ?? '').split('\n');
  }
  return 'app: $pkg\n${lines.map(maskOtp).join('\n')}';
}

/// Phone control through the app's AccessibilityService. Every action checks
/// that the service is on, that no NeonAgent permission sheet is open, and
/// that the foreground app is known, is not NeonAgent itself and is not on
/// the deny list; the native side re-checks the active window, the target
/// node and the window under the point at the moment of the action.
/// Password fields are refused natively (see AgentAccessibilityService.kt).
abstract class PhoneTool extends AgentTool {
  final NativeBridge native;
  final List<String> Function() denyList;
  final bool Function()? sheetOpen;
  PhoneTool(this.native, this.denyList, {this.sheetOpen});

  @override
  String get group => 'phone';

  Future<void> guard({bool read = false}) async {
    if (!await native.a11yEnabled()) {
      throw ToolFailure('Accessibility service is off. Ask the user to enable "Neon Agent" in Settings > Accessibility.');
    }
    if (sheetOpen?.call() ?? false) throw ToolFailure(kRefusedSheetOpen);
    final pkg = await native.currentPackage();
    final why = targetRefusal(pkg, denyList());
    if (why == kRefusedSelf && read) throw ToolFailure(kSelfForeground);
    if (why != null) throw ToolFailure(why);
  }

  String checked(String r) {
    if (r.startsWith('error:')) throw ToolFailure(r.substring(6).trim());
    return r;
  }
}

final _otpHint = RegExp(r'(code|otp|verif|passcode|pin\b|token|کد|رمز|گذرواژه)', caseSensitive: false);
final _otpDigits = RegExp(r'(?<!\d)(?:\d[ -]?){3,7}\d(?!\d)');

/// Masks 4–8 digit numbers on a screen line that mentions a code / OTP
/// (also done natively; this is the second line of defence). The node's
/// "(x,y)" coordinates are kept.
String maskOtp(String line) {
  if (!_otpHint.hasMatch(line)) return line;
  final coords = RegExp(r' \(\d+,\d+\)').firstMatch(line);
  final head = coords == null ? line : line.substring(0, coords.start);
  final tail = coords == null ? '' : line.substring(coords.start);
  return head.replaceAllMapped(_otpDigits, (m) => '•' * m[0]!.replaceAll(RegExp(r'\D'), '').length) + tail;
}

class PhoneReadScreenTool extends PhoneTool {
  PhoneReadScreenTool(super.native, super.denyList, {super.sheetOpen});
  @override
  String get name => 'phone_read_screen';
  @override
  String get description =>
      'Read the current screen as a text tree. Each line: [node id] class "text" (center x,y) flags. Use the coords for phone_tap and the node id for phone_type.';
  @override
  Map<String, dynamic> get parameters => obj({});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    await guard(read: true);
    return clip(buildSnapshot(await native.dumpScreen(), denyList()), 16000);
  }
}

class PhoneTapTool extends PhoneTool {
  PhoneTapTool(super.native, super.denyList, {super.sheetOpen});
  @override
  String get name => 'phone_tap';
  @override
  String get description => 'Tap the screen at x,y (pixels, from phone_read_screen).';
  @override
  Map<String, dynamic> get parameters => obj({'x': int_('x'), 'y': int_('y')}, ['x', 'y']);
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    await guard();
    return checked(await native.tap(argInt(args, 'x', -1), argInt(args, 'y', -1), deny: denyList()));
  }
}

class PhoneSwipeTool extends PhoneTool {
  PhoneSwipeTool(super.native, super.denyList, {super.sheetOpen});
  @override
  String get name => 'phone_swipe';
  @override
  String get description => 'Swipe from (x1,y1) to (x2,y2) in pixels over duration_ms (default 300).';
  @override
  Map<String, dynamic> get parameters => obj(
    {'x1': int_('start x'), 'y1': int_('start y'), 'x2': int_('end x'), 'y2': int_('end y'), 'duration_ms': int_('ms')},
    ['x1', 'y1', 'x2', 'y2'],
  );
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    await guard();
    return checked(
      await native.swipe(
        argInt(args, 'x1', 0),
        argInt(args, 'y1', 0),
        argInt(args, 'x2', 0),
        argInt(args, 'y2', 0),
        argInt(args, 'duration_ms', 300).clamp(50, 3000),
        deny: denyList(),
      ),
    );
  }
}

class PhoneTypeTool extends PhoneTool {
  PhoneTypeTool(super.native, super.denyList, {super.sheetOpen});
  @override
  String get name => 'phone_type';
  @override
  String get description => 'Type text into an editable field by node id (from phone_read_screen). Password fields are refused.';
  @override
  Map<String, dynamic> get parameters => obj({'node': int_('node id'), 'text': str('text')}, ['node', 'text']);
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    await guard();
    return checked(await native.typeText(argInt(args, 'node', -1), argStr(args, 'text'), deny: denyList()));
  }
}

class PhoneKeyTool extends PhoneTool {
  PhoneKeyTool(super.native, super.denyList, {super.sheetOpen});
  @override
  String get name => 'phone_key';
  @override
  String get description => 'Press a system key: back, home or recents.';
  @override
  Map<String, dynamic> get parameters => obj(
    {
      'key': {
        'type': 'string',
        'enum': ['back', 'home', 'recents'],
      },
    },
    ['key'],
  );
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    if (!await native.a11yEnabled()) throw ToolFailure('Accessibility service is off.');
    if (sheetOpen?.call() ?? false) throw ToolFailure(kRefusedSheetOpen);
    // Back would close NeonAgent's own sheet: no key while NeonAgent (or an unknown app) is in front.
    final why = targetRefusal(await native.currentPackage(), const []);
    if (why != null) throw ToolFailure(why);
    final k = argStr(args, 'key');
    if (!const {'back', 'home', 'recents'}.contains(k)) throw ToolFailure('unknown key');
    return checked(await native.globalAction(k));
  }
}

class PhoneOpenAppTool extends PhoneTool {
  PhoneOpenAppTool(super.native, super.denyList, {super.sheetOpen});
  @override
  String get name => 'phone_open_app';
  @override
  String get description => 'Open an installed app by its name (or package name).';
  @override
  Map<String, dynamic> get parameters => obj({'name': str('app name, e.g. "Chrome" or "تقویم"')}, ['name']);
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    final n = argStr(args, 'name').trim();
    final apps = await native.findApps(n);
    if (apps.isEmpty) throw ToolFailure('no installed app matches "$n"');
    final lower = n.toLowerCase();
    apps.sort((a, b) {
      int score(Map<String, String> x) => (x['label']!.toLowerCase() == lower || x['pkg'] == n) ? 0 : 1;
      return score(a).compareTo(score(b));
    });
    final app = apps.first;
    if (targetRefusal(app['pkg'], const []) == kRefusedSelf) throw ToolFailure(kRefusedSelf);
    if (isDenied(app['pkg']!, denyList())) throw ToolFailure('refused: ${app['pkg']} is on the deny list');
    final ok = await native.launch(app['pkg']!);
    if (!ok) throw ToolFailure('could not launch ${app['pkg']}');
    return 'opened ${app['label']} (${app['pkg']})';
  }
}
