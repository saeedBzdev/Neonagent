package com.saeedbz.neonagent

import android.app.Activity
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * Voice input (Android SpeechRecognizer, on-device when the phone has it)
 * and read-aloud (Android TextToSpeech). No third-party SDK; audio never
 * passes through the app - the system services handle it. All calls on the
 * main thread; results go back to Dart as events (sttPartial, sttFinal,
 * sttError, sttEnd, ttsDone).
 */
class VoiceController(private val activity: Activity, private val emit: (String, Any?) -> Unit) {
    private var recognizer: SpeechRecognizer? = null
    private var onDevice = false
    private var lang = "en-US"
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var lastUtterance: String? = null
    private val main = Handler(Looper.getMainLooper())

    // ------------------------------------------------------------------ speech to text

    /** "started", "unavailable" or "busy". The caller has checked RECORD_AUDIO. */
    fun startListening(language: String): String {
        if (recognizer != null) return "busy"
        if (!SpeechRecognizer.isRecognitionAvailable(activity)) return "unavailable"
        lang = language
        val preferOnDevice = Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)
        return if (begin(preferOnDevice)) "started" else "unavailable"
    }

    private fun begin(useOnDevice: Boolean): Boolean {
        val r = try {
            if (useOnDevice && Build.VERSION.SDK_INT >= 31) SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
            else SpeechRecognizer.createSpeechRecognizer(activity)
        } catch (e: Exception) {
            return false
        }
        onDevice = useOnDevice
        recognizer = r
        r.setRecognitionListener(listener)
        val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, lang)
            .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            // The on-device recognizer is offline anyway; the regular one may need the network for fa-IR.
            .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, useOnDevice)
            .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            .putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, activity.packageName)
        return try {
            r.startListening(i)
            true
        } catch (e: Exception) {
            releaseRecognizer()
            false
        }
    }

    fun stopListening() {
        try { recognizer?.stopListening() } catch (e: Exception) { endListening() }
    }

    fun cancelListening() {
        try { recognizer?.cancel() } catch (e: Exception) { }
        endListening()
    }

    private fun releaseRecognizer() {
        try { recognizer?.destroy() } catch (e: Exception) { }
        recognizer = null
    }

    private fun endListening() {
        releaseRecognizer()
        emit("sttEnd", null)
    }

    private fun first(b: Bundle?): String? = b?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()

    private val listener = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onEvent(eventType: Int, params: Bundle?) {}

        override fun onPartialResults(partialResults: Bundle?) {
            first(partialResults)?.let { emit("sttPartial", it) }
        }

        override fun onResults(results: Bundle?) {
            first(results)?.let { emit("sttFinal", it) }
            endListening()
        }

        override fun onError(error: Int) {
            // The on-device model may not have this language: try the phone's regular recognizer once.
            val langMissing = error == SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED || error == SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE
            if (onDevice && langMissing) {
                releaseRecognizer()
                if (begin(false)) return
            }
            emit("sttError", error)
            endListening()
        }
    }

    // ------------------------------------------------------------------ text to speech

    /** Replies "ok", "nolang" (no voice for this language), "unavailable" or "busy". */
    fun speak(text: String, language: String, result: MethodChannel.Result) {
        val t = tts
        if (t == null) {
            var engine: TextToSpeech? = null
            engine = TextToSpeech(activity.applicationContext) { status ->
                // Deferred: some engines call back before the constructor has returned.
                main.post { onTtsInit(engine, status, text, language, result) }
            }
            tts = engine
            return
        }
        if (!ttsReady) { result.success("busy"); return }
        doSpeak(text, language, result)
    }

    private fun onTtsInit(engine: TextToSpeech?, status: Int, text: String, language: String, result: MethodChannel.Result) {
        if (status == TextToSpeech.SUCCESS && engine != null && tts === engine) {
            ttsReady = true
            engine.setOnUtteranceProgressListener(progress)
            doSpeak(text, language, result)
        } else {
            try { engine?.shutdown() } catch (e: Exception) { }
            if (tts === engine) tts = null
            result.success("unavailable")
        }
    }

    private fun doSpeak(text: String, language: String, result: MethodChannel.Result) {
        val t = tts ?: run { result.success("unavailable"); return }
        val locale = Locale.forLanguageTag(language)
        val avail = try { t.isLanguageAvailable(locale) } catch (e: Exception) { TextToSpeech.LANG_NOT_SUPPORTED }
        if (avail < TextToSpeech.LANG_AVAILABLE) { result.success("nolang"); return }
        t.setLanguage(locale)
        val parts = chunks(text, maxOf(200, TextToSpeech.getMaxSpeechInputLength() - 100))
        if (parts.isEmpty()) { result.success("ok"); emit("ttsDone", null); return }
        lastUtterance = "neon-${parts.size - 1}"
        parts.forEachIndexed { i, p ->
            t.speak(p, if (i == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD, null, "neon-$i")
        }
        result.success("ok")
    }

    fun stopSpeaking() {
        try { tts?.stop() } catch (e: Exception) { }
        lastUtterance = null
        emit("ttsDone", null)
    }

    private val progress = object : UtteranceProgressListener() {
        override fun onStart(utteranceId: String?) {}
        override fun onDone(utteranceId: String?) {
            if (utteranceId != null && utteranceId == lastUtterance) activity.runOnUiThread { emit("ttsDone", null) }
        }
        @Deprecated("Deprecated in Java")
        override fun onError(utteranceId: String?) {
            activity.runOnUiThread { emit("ttsDone", null) }
        }
        override fun onError(utteranceId: String?, errorCode: Int) {
            activity.runOnUiThread { emit("ttsDone", null) }
        }
    }

    /** Splits at sentence ends or spaces so every piece fits the engine's input limit. */
    private fun chunks(text: String, max: Int): List<String> {
        val out = ArrayList<String>()
        var rest = text.trim()
        while (rest.length > max) {
            val window = rest.substring(0, max)
            var cut = maxOf(window.lastIndexOf(". "), window.lastIndexOf("\n"), window.lastIndexOf("؟ "), window.lastIndexOf("! "), window.lastIndexOf("? "))
            if (cut < max / 2) cut = window.lastIndexOf(' ')
            if (cut <= 0) cut = max - 1
            out.add(rest.substring(0, cut + 1).trim())
            rest = rest.substring(cut + 1).trim()
        }
        if (rest.isNotEmpty()) out.add(rest)
        return out
    }

    /** Activity is going away: free the recognizer and the TTS engine (no events). */
    fun shutdown() {
        try { recognizer?.cancel() } catch (e: Exception) { }
        releaseRecognizer()
        try { tts?.stop(); tts?.shutdown() } catch (e: Exception) { }
        tts = null
        ttsReady = false
    }
}
