package com.saeedbz.neonagent

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Text shared to Neon Agent from other apps (ACTION_SEND, text/plain).
 * Only the plain text and subject are read - no streams, files or URIs - and
 * the result is capped; Dart cleans it further and only ever puts it in the
 * composer as a draft (never sent automatically).
 */
object ShareIntake {
    const val MAX_CHARS = 20_000
    const val ACTION_SHARED = "com.saeedbz.neonagent.SHARED_TEXT"
    const val EXTRA_SHARED = "neon.shared_text"

    /** The shared text of an ACTION_SEND text/plain intent, or null. */
    fun fromSend(intent: Intent?): String? {
        if (intent == null || intent.action != Intent.ACTION_SEND) return null
        val type = intent.type ?: return null
        if (!type.startsWith("text/plain")) return null
        val text = try { intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() } catch (e: Exception) { null }
        val subject = try { intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT)?.toString() } catch (e: Exception) { null }
        val body = text?.trim().orEmpty()
        val subj = subject?.trim().orEmpty()
        val joined = when {
            body.isEmpty() && subj.isEmpty() -> return null
            subj.isEmpty() || body.contains(subj) -> body
            body.isEmpty() -> subj
            else -> "$subj\n$body"
        }
        return cap(joined)
    }

    /** The text [ShareReceiverActivity] forwarded to MainActivity, or null. */
    fun fromForward(intent: Intent?): String? {
        if (intent == null || intent.action != ACTION_SHARED) return null
        // Re-opened from Recents: Android replays the old intent; ignore it.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        val t = try { intent.getStringExtra(EXTRA_SHARED) } catch (e: Exception) { null }
        return t?.takeIf { it.isNotBlank() }?.let { cap(it) }
    }

    private fun cap(s: String) = if (s.length > MAX_CHARS) s.substring(0, MAX_CHARS) else s
}

/**
 * The share-sheet entry point. A no-UI trampoline: it reads the text and
 * hands it to the app's single MainActivity in its own task (so a share never
 * starts a second Flutter engine on the same encrypted database), then closes.
 */
class ShareReceiverActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val text = ShareIntake.fromSend(intent)
        if (text != null) {
            val i = Intent(this, MainActivity::class.java)
                .setAction(ShareIntake.ACTION_SHARED)
                .putExtra(ShareIntake.EXTRA_SHARED, text)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            try { startActivity(i) } catch (e: Exception) { /* nothing to open */ }
        }
        finish()
    }
}
