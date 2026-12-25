package com.saeedbz.neonagent

import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import android.view.WindowManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK
import androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodChannel

/**
 * Optional app lock: the phone's own biometric or screen lock (PIN / pattern / password)
 * through androidx BiometricPrompt. Nothing is stored here; Dart decides when to lock.
 * Android 11+: strong biometric or device credential. Android 9-10: weak biometric or
 * device credential (STRONG|DEVICE_CREDENTIAL is not allowed there). Below 9: unsupported.
 */
object AppLockAuth {
    private fun authenticators(): Int? = when {
        Build.VERSION.SDK_INT >= 30 -> BIOMETRIC_STRONG or DEVICE_CREDENTIAL
        Build.VERSION.SDK_INT >= 28 -> BIOMETRIC_WEAK or DEVICE_CREDENTIAL
        else -> null
    }

    /** ok | none (nothing enrolled, no screen lock) | unavailable (try later) | unsupported. */
    fun status(ctx: Context): String {
        val a = authenticators() ?: return "unsupported"
        return when (BiometricManager.from(ctx).canAuthenticate(a)) {
            BiometricManager.BIOMETRIC_SUCCESS -> "ok"
            BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED -> "none"
            BiometricManager.BIOMETRIC_ERROR_HW_UNAVAILABLE -> "unavailable"
            // Android 9-10 can't always tell; a secure keyguard still lets the credential path work.
            BiometricManager.BIOMETRIC_STATUS_UNKNOWN -> if (deviceSecure(ctx)) "ok" else "none"
            else -> "unsupported"
        }
    }

    private fun deviceSecure(ctx: Context): Boolean =
        (ctx.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager)?.isDeviceSecure == true

    /** Shows the system prompt. Answers ok | cancel | lockout | none | unavailable | busy | error, exactly once. */
    fun authenticate(activity: FragmentActivity, title: String, subtitle: String, result: MethodChannel.Result) {
        val a = authenticators() ?: run { result.success("unsupported"); return }
        // BiometricPrompt silently does nothing after onSaveInstanceState; answer instead of hanging Dart.
        if (activity.isFinishing || activity.supportFragmentManager.isStateSaved) { result.success("busy"); return }
        var done = false
        fun finish(v: String) {
            if (done) return
            done = true
            result.success(v)
        }
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) {
                finish("ok")
            }

            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                finish(
                    when (errorCode) {
                        BiometricPrompt.ERROR_USER_CANCELED, BiometricPrompt.ERROR_NEGATIVE_BUTTON,
                        BiometricPrompt.ERROR_CANCELED, BiometricPrompt.ERROR_TIMEOUT -> "cancel"
                        BiometricPrompt.ERROR_LOCKOUT, BiometricPrompt.ERROR_LOCKOUT_PERMANENT -> "lockout"
                        BiometricPrompt.ERROR_NO_BIOMETRICS, BiometricPrompt.ERROR_NO_DEVICE_CREDENTIAL -> "none"
                        BiometricPrompt.ERROR_HW_NOT_PRESENT, BiometricPrompt.ERROR_HW_UNAVAILABLE -> "unavailable"
                        else -> "error"
                    }
                )
            }
            // onAuthenticationFailed (one bad finger) keeps the prompt open for another try.
        }
        try {
            val info = BiometricPrompt.PromptInfo.Builder()
                .setTitle(title.ifEmpty { " " })
                .apply { if (subtitle.isNotEmpty()) setSubtitle(subtitle) }
                .setAllowedAuthenticators(a)
                .build()
            BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), callback).authenticate(info)
        } catch (e: Exception) {
            finish("error")
        }
    }

    /** FLAG_SECURE: blank in Recents and no screenshots / screen recording while on. */
    fun setSecure(activity: FragmentActivity, on: Boolean) {
        if (on) activity.window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        else activity.window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}
