/// Settings → Tool permissions.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../l10n/app_localizations.dart';
import '../chat/tool_card.dart';
import '../theme.dart';
import 'settings_widgets.dart';

class PermissionsPage extends StatelessWidget {
  final AppState state;
  const PermissionsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        return Scaffold(
          appBar: AppBar(title: Text(l.toolPermissions)),
          body: ListView(
            padding: EdgeInsets.only(top: 4, bottom: 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(32, 4, 24, 18),
                child: Text(l.permissionsHint, style: TextStyle(color: pal.muted, fontSize: 13.5, height: 1.7)),
              ),
              SettingsGroup(
                children: [
                  for (final t in kToolNames)
                    SettingsChoice<ToolPolicy>(
                      icon: toolIcon(t),
                      title: l.toolLabel(t),
                      dense: true,
                      options: [
                        if (!needsFreshConsent(t)) (ToolPolicy.allow, l.policyAllow),
                        (ToolPolicy.ask, l.policyAsk),
                        (ToolPolicy.deny, l.policyDeny),
                      ],
                      value: state.settings.policyFor(t),
                      onChanged: (v) {
                        state.settings.policies[t] = v;
                        state.saveSettings();
                      },
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
