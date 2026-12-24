/// Settings → Image generation.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import 'settings_widgets.dart';

/// Picks which configured provider (and image model) the generate_image tool
/// uses. The API key is that provider's key.
class ImageGenPage extends StatefulWidget {
  final AppState state;
  const ImageGenPage({super.key, required this.state});
  @override
  State<ImageGenPage> createState() => _ImageGenPageState();
}

class _ImageGenPageState extends State<ImageGenPage> {
  late final TextEditingController _model = TextEditingController(text: widget.state.settings.imageModel);

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  void _setModel(String v) {
    widget.state.settings.imageModel = cleanConfigText(v);
    widget.state.saveSettings();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final l = L.of(context);
        final pal = context.pal;
        final st = state.settings;
        final selected = state.providers.any((p) => p.id == st.imageProviderId) ? st.imageProviderId : null;
        Widget option(String? id, String title, String? subtitle) {
          final on = selected == id;
          return ListTile(
            selected: on,
            leading: Icon(on ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: on ? pal.accent : pal.muted),
            title: Text(title),
            subtitle: subtitle == null
                ? null
                : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr),
            onTap: () {
              Haptics.tap();
              st.imageProviderId = id;
              state.saveSettings();
            },
          );
        }

        return Scaffold(
          appBar: AppBar(title: Text(l.imageGen)),
          body: ListView(
            padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text(l.imageGenHint, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6)),
              ),
              SectionTitle(l.imageGenProvider),
              SettingsGroup(
                children: [option(null, l.imageGenOff, null), for (final pc in state.providers) option(pc.id, pc.name, pc.baseUrl)],
              ),
              SectionTitle(l.imageGenModel),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _model,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: l.imageGenModel, helperText: l.imageGenModelHelp),
                  onChanged: _setModel,
                ),
              ),
              if (state.providers.any((p) => p.id == selected && p.isGemini))
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: Text(l.imageGenGeminiHint, style: TextStyle(color: pal.muted, fontSize: 12.5, height: 1.6)),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final m in [
                      if (state.providers.any((p) => p.id == selected && p.isGemini)) ...const [
                        'gemini-2.5-flash-image',
                        'gemini-3-pro-image-preview',
                      ],
                      ...const ['gpt-image-1', 'dall-e-3', 'flux-schnell'],
                    ])
                      ActionChip(
                        label: Text(m, textDirection: TextDirection.ltr),
                        onPressed: () {
                          _model.text = m;
                          _setModel(m);
                        },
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
}
