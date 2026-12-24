import '../core/llm.dart';
import '../core/models.dart';
import '../core/native.dart';
import 'tool.dart';

/// Phone control through the app's AccessibilityService. Every action checks
/// that the service is on and that the foreground app is not on the deny list;
/// password fields are refused natively (see AgentAccessibilityService.kt).
abstract class PhoneTool extends AgentTool {
  final NativeBridge native;
  final List<String> Function() denyList;
  PhoneTool(this.native, this.denyList);

  @override
  String get group => 'phone';

  Future<void> guard() async {
    if (!await native.a11yEnabled()) {
      throw ToolFailure('Accessibility service is off. Ask the user to enable "Neon Agent" in Settings > Accessibility.');
    }
    final pkg = await native.currentPackage();
    if (isDenied(pkg, denyList())) throw ToolFailure('refused: foreground app $pkg is on the deny list');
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
  PhoneReadScreenTool(super.native, super.denyList);
  @override
  String get name => 'phone_read_screen';
  @override
  String get description =>
      'Read the current screen as a text tree. Each line: [node id] class "text" (center x,y) flags. Use the coords for phone_tap and the node id for phone_type.';
  @override
  Map<String, dynamic> get parameters => obj({});
  @override
  Future<String> run(Map<String, dynamic> args, CancelToken cancel) async {
    await guard();
    final r = await native.dumpScreen();
    if (r['error'] != null) throw ToolFailure(r['error'].toString());
    if (isDenied(r['pkg']?.toString() ?? '', denyList())) throw ToolFailure('refused: app is on the deny list');
    final text = (r['text']?.toString() ?? '').split('\n').map(maskOtp).join('\n');
    return clip('app: ${r['pkg']}\n$text', 16000);
  }
}

class PhoneTapTool extends PhoneTool {
  PhoneTapTool(super.native, super.denyList);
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
  PhoneSwipeTool(super.native, super.denyList);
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
  PhoneTypeTool(super.native, super.denyList);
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
  PhoneKeyTool(super.native, super.denyList);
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
    final k = argStr(args, 'key');
    if (!const {'back', 'home', 'recents'}.contains(k)) throw ToolFailure('unknown key');
    return checked(await native.globalAction(k));
  }
}

class PhoneOpenAppTool extends PhoneTool {
  PhoneOpenAppTool(super.native, super.denyList);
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
    if (isDenied(app['pkg']!, denyList())) throw ToolFailure('refused: ${app['pkg']} is on the deny list');
    final ok = await native.launch(app['pkg']!);
    if (!ok) throw ToolFailure('could not launch ${app['pkg']}');
    return 'opened ${app['label']} (${app['pkg']})';
  }
}
