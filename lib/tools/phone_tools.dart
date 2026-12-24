import '../core/llm.dart';
import '../core/native.dart';
import 'tool.dart';

/// NeonAgent's own package (applicationId). Opening itself is refused.
const kSelfPackage = 'com.saeedbz.neonagent';

const kRefusedSelf = 'refused: target is NeonAgent itself';

/// Opens an installed app through a launcher intent. NeonAgent has no
/// access to the phone screen: it cannot read, tap, swipe or type in the
/// app it opens.
class PhoneOpenAppTool extends AgentTool {
  final NativeBridge native;
  PhoneOpenAppTool(this.native);

  @override
  String get name => 'phone_open_app';
  @override
  String get description => 'Open an installed app by its name (or package name). You cannot see or control the app after it opens.';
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
    if (app['pkg']!.toLowerCase() == kSelfPackage) throw ToolFailure(kRefusedSelf);
    final ok = await native.launch(app['pkg']!);
    if (!ok) throw ToolFailure('could not launch ${app['pkg']}');
    return 'opened ${app['label']} (${app['pkg']})';
  }
}
