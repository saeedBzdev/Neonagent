/// Settings → SSH hosts.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../core/secrets.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
import 'settings_widgets.dart' show SettingsGroup;

class SshHostsPage extends StatelessWidget {
  final AppState state;
  const SshHostsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        return Scaffold(
          appBar: AppBar(title: Text(l.sshHosts)),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(context, SshHost(label: '', host: '', user: ''), isNew: true),
            icon: const Icon(Icons.add),
            label: Text(l.addHost),
          ),
          body: state.sshHosts.isEmpty
              ? Center(
                  child: Text(l.sshEmpty, style: TextStyle(color: pal.muted)),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  children: [
                    for (final h in state.sshHosts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SettingsGroup(
                          children: [
                            ListTile(
                              leading: IconTile(h.useKey ? Icons.vpn_key_outlined : Icons.password),
                              title: Text(h.label),
                              subtitle: Text('${h.user}@${h.host}:${h.port}', textDirection: TextDirection.ltr),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: () => _edit(context, h),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }

  Future<void> _edit(BuildContext context, SshHost h, {bool isNew = false}) async {
    final l = L.of(context);
    final label = TextEditingController(text: h.label);
    final host = TextEditingController(text: h.host);
    final port = TextEditingController(text: '${h.port}');
    final user = TextEditingController(text: h.user);
    final secret = TextEditingController();
    final pass = TextEditingController();
    var useKey = h.useKey;
    final has = (await state.secrets.read(sshSecretId(h.id)))?.isNotEmpty ?? false;
    if (!context.mounted) return;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(isNew ? l.addHost : l.editHost),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: label,
                    decoration: InputDecoration(labelText: l.hostLabel),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: host,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: l.hostAddress),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: user,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(labelText: l.username),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: port,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(labelText: l.port),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  PillSwitch<bool>(
                    options: [(false, l.authPassword), (true, l.authKey)],
                    value: useKey,
                    onChanged: (v) => setD(() => useKey = v),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: secret,
                    obscureText: !useKey,
                    minLines: useKey ? 3 : 1,
                    maxLines: useKey ? 6 : 1,
                    textDirection: TextDirection.ltr,
                    style: useKey ? const TextStyle(fontFamily: 'monospace', fontSize: 11) : null,
                    decoration: InputDecoration(labelText: useKey ? l.privateKey : l.password, helperText: has ? l.secretSaved : null),
                  ),
                  if (useKey) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: pass,
                      obscureText: true,
                      decoration: InputDecoration(labelText: l.keyPassphrase),
                    ),
                  ],
                  if (h.hostKeyFingerprint != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${l.hostKey}: ${h.hostKeyFingerprint}',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(color: context.pal.muted, fontSize: 11),
                            ),
                          ),
                          TextButton(onPressed: () => Navigator.pop(ctx, 'forgetkey'), child: Text(l.forget)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            if (!isNew)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'delete'),
                child: Text(l.delete, style: TextStyle(color: context.pal.error)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text(l.save)),
          ],
        ),
      ),
    );
    if (r == 'delete') {
      await state.deleteSshHost(h);
      return;
    }
    if (r == 'forgetkey') {
      h.hostKeyFingerprint = null;
      await state.saveSshHosts();
      return;
    }
    if (r != 'save') return;
    h
      ..label = label.text.trim().isEmpty ? host.text.trim() : label.text.trim()
      ..host = host.text.trim()
      ..port = int.tryParse(port.text.trim()) ?? 22
      ..user = user.text.trim()
      ..useKey = useKey;
    if (secret.text.isNotEmpty) await state.secrets.write(sshSecretId(h.id), secret.text);
    if (useKey && pass.text.isNotEmpty) await state.secrets.write(sshPassphraseId(h.id), pass.text);
    if (isNew) state.sshHosts.add(h);
    await state.saveSshHosts();
  }
}
