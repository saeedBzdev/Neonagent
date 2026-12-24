/// Mic button for the composer and the read-aloud action on replies.
library;

import 'package:material_ui/material_ui.dart';

import '../core/voice.dart';
import '../l10n/app_localizations.dart';
import 'motion.dart';
import 'theme.dart';

/// Short, localized text for an Android SpeechRecognizer error code.
String sttErrorText(L l, int code) => switch (code) {
  6 || 7 => l.sttNoSpeech, // speech timeout, no match
  9 => l.micDenied, // insufficient permissions
  1 || 2 || 4 => l.sttNetwork, // network timeout, network, server
  12 || 13 => l.sttNoLanguage, // language not supported / unavailable
  _ => l.sttFailed,
};

/// Tap to dictate into [controller] (live), tap again to stop. The words are
/// added after what is already typed; nothing is sent.
class MicButton extends StatefulWidget {
  final SpeechInput speech;
  final TextEditingController controller;
  final bool enabled;
  const MicButton({super.key, required this.speech, required this.controller, this.enabled = true});

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton> {
  String _base = '';

  SpeechInput get sp => widget.speech;

  @override
  void initState() {
    super.initState();
    sp.partial.addListener(_onPartial);
  }

  @override
  void dispose() {
    sp.partial.removeListener(_onPartial);
    if (sp.listening.value) sp.cancel();
    sp.onFinal = null;
    sp.onError = null;
    super.dispose();
  }

  void _write(String heard) {
    final t = heard.trim();
    final text = t.isEmpty ? _base : (_base.trimRight().isEmpty ? t : '${_base.trimRight()} $t');
    widget.controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }

  void _onPartial() {
    if (sp.listening.value && sp.partial.value.isNotEmpty) _write(sp.partial.value);
  }

  Future<void> _tap() async {
    final l = L.of(context);
    Haptics.tap();
    if (sp.listening.value) {
      await sp.stop();
      return;
    }
    _base = widget.controller.text;
    sp.onFinal = _write;
    sp.onError = (code) {
      if (mounted) showToast(context, Icons.mic_off_outlined, sttErrorText(l, code));
    };
    final r = await sp.start(sttLangFor(l.localeName));
    if (!mounted) return;
    switch (r) {
      case SttResult.denied:
        showToast(context, Icons.mic_off_outlined, l.micDenied);
      case SttResult.unavailable:
        showToast(context, Icons.mic_off_outlined, l.sttUnavailable);
      case SttResult.started || SttResult.busy:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pal = context.pal;
    return ValueListenableBuilder<bool>(
      valueListenable: sp.listening,
      builder: (context, on, _) => IconButton(
        tooltip: on ? l.stopListening : l.voiceInput,
        onPressed: widget.enabled || on ? _tap : null,
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          backgroundColor: on ? pal.accentSoft : Colors.transparent,
        ),
        icon: Icon(on ? Icons.stop_rounded : Icons.mic_none_rounded, color: on ? pal.accent : pal.muted, size: 22),
      ),
    );
  }
}

/// "Read aloud" on a finished reply; turns into "Stop reading" while it plays.
class ReadAloudButton extends StatelessWidget {
  final SpeechOutput tts;
  final String messageId;
  final String text;
  const ReadAloudButton({super.key, required this.tts, required this.messageId, required this.text});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return ValueListenableBuilder<String?>(
      valueListenable: tts.speakingId,
      builder: (context, id, _) {
        final on = id == messageId;
        return IconButton(
          tooltip: on ? l.stopReading : l.readAloud,
          style: IconButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: on ? context.pal.accent : context.pal.muted),
          icon: Icon(on ? Icons.stop_circle_outlined : Icons.volume_up_outlined, size: 18),
          onPressed: () async {
            Haptics.tap();
            final r = await tts.toggle(messageId, text);
            if (!context.mounted) return;
            if (r == TtsResult.nolang) showToast(context, Icons.volume_off_outlined, l.ttsNoVoice);
            if (r == TtsResult.unavailable) showToast(context, Icons.volume_off_outlined, l.ttsUnavailable);
          },
        );
      },
    );
  }
}
