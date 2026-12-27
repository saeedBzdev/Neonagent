import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../core/version.dart';
import '../l10n/app_localizations.dart';
import 'chat/dialogs.dart' show confirm;
import 'mcp_page.dart';
import 'settings/about_page.dart';
import 'settings/backup_page.dart';
import 'settings/image_gen_page.dart';
import 'settings/memory_page.dart';
import 'settings/permissions_page.dart';
import 'settings/personas_page.dart';
import 'settings/providers_page.dart';
import 'settings/scheduled_tasks_page.dart';
import 'settings/security_page.dart';
import 'settings/skills_page.dart';
import 'settings/settings_widgets.dart';
import 'settings/ssh_hosts_page.dart';
import 'settings/tool_activity_page.dart';
import 'settings/usage_page.dart';
import 'settings/web_search_page.dart';
import 'motion.dart' show showToast;
import 'theme.dart';
import 'tokens.dart';

export 'settings/backup_page.dart';
export 'settings/image_gen_page.dart';
export 'settings/memory_page.dart';
export 'settings/permissions_page.dart';
export 'settings/personas_page.dart';
export 'settings/providers_page.dart';
export 'settings/scheduled_tasks_page.dart';
export 'settings/security_page.dart';
export 'settings/skills_page.dart';
export 'settings/settings_widgets.dart';
export 'settings/ssh_hosts_page.dart';
export 'settings/usage_page.dart';
export 'settings/web_search_page.dart';

class SettingsPage extends StatelessWidget {
  final AppState state;
  const SettingsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final st = state.settings;
        void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
        return Scaffold(
          appBar: AppBar(title: Text(l.settings)),
          body: ListView(
            padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              SectionTitle(l.appearance),
              SettingsGroup(
                children: [
                  SettingsChoice<String>(
                    icon: Icons.translate_rounded,
                    title: l.language,
                    options: [('system', l.langSystem), ('fa', 'فارسی'), ('en', 'English')],
                    value: st.language,
                    onChanged: (v) {
                      st.language = v;
                      state.saveSettings();
                    },
                  ),
                  SettingsChoice<String>(
                    icon: Icons.contrast_rounded,
                    title: l.theme,
                    options: [('system', l.themeSystem), ('light', l.themeLight), ('dark', l.themeDark)],
                    value: st.theme,
                    onChanged: (v) {
                      st.theme = v;
                      state.saveSettings();
                    },
                  ),
                ],
              ),
              SectionTitle(l.groupModels),
              SettingsGroup(
                children: [
                  ListTile(
                    leading: const IconTile(Icons.hub_outlined),
                    title: Text(l.providers),
                    subtitle: Text(l.providersSubtitle(state.providers.where((p) => p.enabled).length)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(ProvidersPage(state: state)),
                  ),
                  ListTile(
                    key: const ValueKey('settings-personas'),
                    leading: const IconTile(Icons.face_retouching_natural_outlined),
                    title: Text(l.personas),
                    subtitle: Text(l.personasSubtitle(state.personas.length)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(PersonasPage(state: state)),
                  ),
                  ListTile(
                    leading: const IconTile(Icons.auto_awesome_motion_outlined),
                    title: Text(l.mediaGen),
                    subtitle: Text(
                      [
                        state.imageGenConfig() == null ? '${l.imageGen}: ${l.imageGenOff}' : '${l.imageGen}: ${state.imageGenConfig()!.model}',
                        state.videoGenConfig() == null ? '${l.videoGen}: ${l.imageGenOff}' : '${l.videoGen}: ${state.videoGenConfig()!.model}',
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(ImageGenPage(state: state)),
                  ),
                  ListTile(
                    key: const ValueKey('settings-usage'),
                    leading: const IconTile(Icons.data_usage_rounded),
                    title: Text(l.usageSettings),
                    subtitle: Text(l.usageSettingsSub),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(UsagePage(state: state)),
                  ),
                ],
              ),
              SectionTitle(l.groupTools),
              SettingsGroup(
                children: [
                  ListTile(
                    leading: const IconTile(Icons.shield_outlined),
                    title: Text(l.toolPermissions),
                    subtitle: Text(l.toolPermissionsSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(PermissionsPage(state: state)),
                  ),
                  ListTile(
                    key: const ValueKey('settings-skills'),
                    leading: const IconTile(Icons.auto_stories_outlined),
                    title: Text(l.skillsTitle),
                    subtitle: Text(l.skillsSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(SkillsPage(state: state, personaId: state.activePersona.id)),
                  ),
                  ListTile(
                    key: const ValueKey('settings-scheduled-tasks'),
                    leading: const IconTile(Icons.alarm_rounded),
                    title: Text(l.scheduledTasks),
                    subtitle: Text(l.scheduledTasksSubtitle(state.tasks.items.length)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(ScheduledTasksPage(state: state)),
                  ),
                  ListTile(
                    key: const ValueKey('settings-tool-activity'),
                    leading: const IconTile(Icons.manage_history_rounded),
                    title: Text(l.toolActivity),
                    subtitle: Text(l.toolActivitySub),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(ToolActivityPage(state: state)),
                  ),
                  WebSearchRow(
                    state: state,
                    onTap: () => push(WebSearchPage(state: state)),
                  ),
                  ListTile(
                    leading: const IconTile(Icons.extension_outlined),
                    title: Text(l.mcpServers),
                    subtitle: Text(l.mcpServersSubtitle(state.mcpServers.where((m) => m.enabled).length)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(McpServersPage(state: state)),
                  ),
                  ListTile(
                    leading: const IconTile(Icons.dns_outlined),
                    title: Text(l.sshHosts),
                    subtitle: Text(l.sshHostsSubtitle(state.sshHosts.length)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(SshHostsPage(state: state)),
                  ),
                ],
              ),
              SectionTitle(l.browserSettingsTitle),
              SettingsGroup(
                children: [
                  ListTile(
                    leading: const IconTile(Icons.public),
                    title: Text(l.browserSettingsTitle),
                    subtitle: Text(l.browserSettingsNote),
                  ),
                  ListTile(
                    key: const ValueKey('settings-clear-browser'),
                    leading: const IconTile(Icons.cleaning_services_outlined),
                    title: Text(l.browserClearData),
                    onTap: () async {
                      if (!await confirm(context, l.browserClearDataQ, l.browserClearData)) return;
                      try {
                        await state.clearBrowserData();
                        if (context.mounted) showToast(context, Icons.check_circle_outline, l.browserDataCleared);
                      } catch (_) {
                        if (context.mounted) showToast(context, Icons.error_outline_rounded, l.browserClearFailed);
                      }
                    },
                  ),
                ],
              ),
              SectionTitle(l.groupPersonal),
              SettingsGroup(
                children: [
                  ListTile(
                    leading: const IconTile(Icons.bookmark_border_rounded),
                    title: Text(l.customInstructions),
                    subtitle: Text(
                      st.customInstructions.trim().isEmpty ? l.customInstructionsEmpty : st.customInstructions.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _editInstructions(context),
                  ),
                  ListTile(
                    key: const ValueKey('settings-memory'),
                    leading: const IconTile(Icons.psychology_alt_outlined),
                    title: Text(l.memory),
                    subtitle: Text(l.memorySubtitle(state.memory.items.length)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(MemoryPage(state: state)),
                  ),
                  ListTile(
                    key: const ValueKey('settings-backup'),
                    leading: const IconTile(Icons.backup_outlined),
                    title: Text(l.backup),
                    subtitle: Text(l.backupSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(BackupPage(state: state)),
                  ),
                  ListTile(
                    leading: const IconTile(Icons.notes_rounded),
                    title: Text(l.systemPrompt),
                    subtitle: Text(
                      st.systemPrompt.trim().isEmpty ? l.systemPromptDefault : st.systemPrompt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _editPrompt(context),
                  ),
                  ListTile(
                    leading: const IconTile(Icons.repeat_rounded),
                    title: Text(l.maxSteps),
                    subtitle: Slider(
                      value: st.maxSteps.toDouble(),
                      min: 1,
                      max: 30,
                      divisions: 29,
                      label: '${st.maxSteps}',
                      onChanged: (v) {
                        st.maxSteps = v.round();
                        state.saveSettings();
                      },
                    ),
                    trailing: Text(
                      '${st.maxSteps}',
                      style: TextStyle(color: pal.text, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              SectionTitle(l.securityTitle),
              SettingsGroup(
                children: [
                  ListTile(
                    key: const ValueKey('settings-security'),
                    leading: const IconTile(Icons.lock_outline_rounded),
                    title: Text(l.securityTitle),
                    subtitle: Text(l.securitySubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(SecurityPage(state: state)),
                  ),
                ],
              ),
              SectionTitle(l.about),
              SettingsGroup(
                children: [
                  ListTile(leading: const IconTile(Icons.privacy_tip_outlined), title: Text(l.privacyTitle), subtitle: Text(l.privacyBody)),
                  ListTile(
                    key: const ValueKey('settings-about'),
                    leading: const Padding(padding: EdgeInsets.all(2), child: NeonMark(size: 32, glow: 0)),
                    title: const Text(kAboutAppName),
                    subtitle: Text('${l.version(kAppVersion)} · ${l.aboutAppSubtitle}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => push(const AboutPage()),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editInstructions(BuildContext context) async {
    final l = L.of(context);
    final st = state.settings;
    final c = TextEditingController(text: st.customInstructions);
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.customInstructions),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: c,
            minLines: 5,
            maxLines: 12,
            maxLength: 4000,
            decoration: InputDecoration(hintText: l.customInstructionsHint, hintMaxLines: 4),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l.save)),
        ],
      ),
    );
    if (r == null) return;
    st.customInstructions = r.trim();
    await state.saveSettings();
  }

  Future<void> _editPrompt(BuildContext context) async {
    final l = L.of(context);
    final st = state.settings;
    final c = TextEditingController(text: st.systemPrompt.trim().isEmpty ? l.defaultSystemPrompt : st.systemPrompt);
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.systemPrompt),
        content: SizedBox(width: 520, child: TextField(controller: c, minLines: 6, maxLines: 14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(l.resetDefault)),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(l.save)),
        ],
      ),
    );
    if (r == null) return;
    // Storing the unchanged default as "custom" would pin it to one language.
    st.systemPrompt = r.trim() == l.defaultSystemPrompt.trim() ? '' : r;
    await state.saveSettings();
  }
}

// --------------------------------------------------------------------------- web search keys
// --------------------------------------------------------------------------- image generation
// --------------------------------------------------------------------------- providers
// --------------------------------------------------------------------------- permissions
// --------------------------------------------------------------------------- ssh