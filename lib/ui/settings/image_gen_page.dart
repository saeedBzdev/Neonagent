/// Settings → Image generation.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/llm/neon_free.dart' show kNeonFreeImageId;
import '../../core/models.dart';
import '../../l10n/app_localizations.dart';
import '../motion.dart';
import '../theme.dart';
import '../tokens.dart';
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
  late final TextEditingController _videoModel = TextEditingController(text: widget.state.settings.videoModel);
  late final TextEditingController _videoSeconds = TextEditingController(text: widget.state.settings.videoSeconds);

  @override
  void dispose() {
    _model.dispose();
    _videoModel.dispose();
    _videoSeconds.dispose();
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
        final selected = state.providers.any((p) => p.id == st.imageProviderId)
            ? st.imageProviderId
            : (st.imageProviderId == null && st.imageNeonFree ? kNeonFreeImageId : null);
        final ownProvider = selected != null && selected != kNeonFreeImageId;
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
              // Neon Free and "off" both mean no provider; the switch tells them apart.
              st.imageProviderId = id == kNeonFreeImageId ? null : id;
              st.imageNeonFree = id == kNeonFreeImageId;
              state.saveSettings();
            },
          );
        }

        return Scaffold(
          appBar: AppBar(title: Text(l.mediaGen)),
          body: ListView(
            padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
            children: [
              _Header(icon: Icons.image_outlined, title: l.imageGen),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text(l.imageGenHint, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6)),
              ),
              SectionTitle(l.imageGenProvider),
              SettingsGroup(
                children: [
                  option(kNeonFreeImageId, 'Neon Free', 'image.pollinations.ai · sana · ≤768 px'),
                  option(null, l.imageGenOff, null),
                  for (final pc in state.providers)
                    if (!pc.isNeonFree && !pc.isNeonAuto) option(pc.id, pc.name, pc.baseUrl),
                ],
              ),
              if (selected == kNeonFreeImageId)
                Padding(
                  key: const ValueKey('neon-free-image-notice'),
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.public_rounded, size: 16, color: pal.warning),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(l.neonFreeImageNotice, style: TextStyle(color: pal.text, fontSize: 12.5, height: 1.6)),
                      ),
                    ],
                  ),
                ),
              if (ownProvider) ...[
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
              const SizedBox(height: Space.xl),
              _Header(icon: Icons.movie_creation_outlined, title: l.videoGen),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text(l.videoGenHint, style: TextStyle(color: pal.muted, fontSize: 13, height: 1.6)),
              ),
              const SizedBox(height: Space.lg),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: DropdownButtonFormField<String?>(
                  initialValue: state.providers.any((p) => p.id == st.videoProviderId) ? st.videoProviderId : null,
                  decoration: InputDecoration(labelText: l.imageGenProvider),
                  items: [
                    DropdownMenuItem<String?>(value: null, child: Text(l.imageGenOff)),
                    for (final pc in state.providers)
                      if (!pc.isNeonAuto) DropdownMenuItem<String?>(value: pc.id, child: Text(pc.name)),
                  ],
                  onChanged: (v) {
                    st.videoProviderId = v;
                    state.saveSettings();
                  },
                ),
              ),
              const SizedBox(height: Space.md),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: TextField(
                  controller: _videoModel,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: l.videoGenModel, helperText: l.videoGenModelHelp),
                  onChanged: (v) {
                    st.videoModel = cleanConfigText(v);
                    state.saveSettings();
                  },
                ),
              ),
              const SizedBox(height: Space.md),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: TextField(
                  controller: _videoSeconds,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l.videoGenSeconds),
                  onChanged: (v) {
                    final n = int.tryParse(v.trim());
                    if (n == null || n < 1 || n > 60) return;
                    st.videoSeconds = '$n';
                    state.saveSettings();
                  },
                ),
              ),
              SettingsChoice<String>(
                icon: Icons.aspect_ratio_rounded,
                title: l.videoGenSize,
                dense: true,
                options: const [('1280x720', '16:9'), ('720x1280', '9:16'), ('1024x1024', '1:1')],
                value: st.videoSize,
                onChanged: (v) {
                  st.videoSize = v;
                  state.saveSettings();
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  final IconData icon;
  final String title;
  const _Header({required this.icon, required this.title});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(Space.gutter + 4, Space.lg, Space.gutter, 0),
    child: Row(
      children: [
        IconTile(icon),
        const SizedBox(width: Space.md),
        Text(title, style: TextStyle(fontSize: TypeScale.title, fontWeight: FontWeight.w500, color: context.pal.text)),
      ],
    ),
  );
}
