package com.saeedbz.neonagent

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Phone control for the agent. Runs only while the user has enabled it in
 * Settings > Accessibility. It never acts on its own: every call comes from
 * the app, after the permission gate (ask-every-time by default).
 * Password fields are masked in dumps and refused for typing; numbers that
 * look like one-time codes are masked; node references from the last dump
 * are dropped after 30 seconds; the deny list is re-checked against the
 * foreground app at the moment each gesture or text is sent.
 */
class AgentAccessibilityService : AccessibilityService() {
    private var lastNodes: List<AccessibilityNodeInfo> = emptyList()
    private val handler = Handler(Looper.getMainLooper())
    private val clearNodes = Runnable { releaseNodes() }

    @Suppress("DEPRECATION")
    private fun releaseNodes() {
        val old = lastNodes
        lastNodes = emptyList()
        if (Build.VERSION.SDK_INT < 33) {
            for (n in old) {
                try {
                    n.recycle()
                } catch (_: Exception) {
                }
            }
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }

    override fun onDestroy() {
        handler.removeCallbacks(clearNodes)
        releaseNodes()
        if (instance === this) instance = null
        super.onDestroy()
    }

    override fun onUnbind(intent: android.content.Intent?): Boolean {
        if (instance === this) instance = null
        return super.onUnbind(intent)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}

    fun currentPackage(): String = rootInActiveWindow?.packageName?.toString() ?: ""

    /** Why [pkg] may not be touched, or null. Same rule as the app's isDenied(). */
    private fun deniedReason(pkg: String, deny: List<String>): String? {
        val p = pkg.lowercase()
        if (p.isEmpty()) return null
        val hit = deny.any { d -> d.isNotBlank() && p.contains(d.trim().lowercase()) }
        return if (hit) "error: refused: foreground app $pkg is on the deny list" else null
    }

    private fun isPassword(n: AccessibilityNodeInfo): Boolean {
        if (n.isPassword) return true
        val v = n.inputType and InputType.TYPE_MASK_VARIATION
        val cls = n.inputType and InputType.TYPE_MASK_CLASS
        return (cls == InputType.TYPE_CLASS_TEXT && (v == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
                v == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD || v == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD)) ||
                (cls == InputType.TYPE_CLASS_NUMBER && v == InputType.TYPE_NUMBER_VARIATION_PASSWORD)
    }

    fun dump(): Map<String, Any?> {
        val root = rootInActiveWindow ?: return mapOf("error" to "no active window")
        val nodes = ArrayList<AccessibilityNodeInfo>()
        val sb = StringBuilder()
        val r = Rect()
        fun walk(n: AccessibilityNodeInfo?, depth: Int) {
            if (n == null || nodes.size >= MAX_NODES) return
            if (!n.isVisibleToUser) return
            val text = n.text?.toString()?.replace('\n', ' ')?.take(160)?.let { maskOtp(it) }
            val desc = n.contentDescription?.toString()?.replace('\n', ' ')?.take(120)?.let { maskOtp(it) }
            val vid = n.viewIdResourceName?.substringAfter(":id/")
            val pw = isPassword(n)
            val useful = !text.isNullOrBlank() || !desc.isNullOrBlank() || n.isClickable || n.isEditable || n.isScrollable || n.isCheckable
            var childDepth = depth
            if (useful) {
                val id = nodes.size
                nodes.add(n)
                n.getBoundsInScreen(r)
                val cls = n.className?.toString()?.substringAfterLast('.') ?: "View"
                sb.append("  ".repeat(depth.coerceAtMost(12))).append('[').append(id).append("] ").append(cls)
                if (pw) sb.append(" \"[password field]\"")
                else if (!text.isNullOrBlank()) sb.append(" \"").append(text).append('"')
                if (!desc.isNullOrBlank() && desc != text) sb.append(" desc=\"").append(desc).append('"')
                if (!vid.isNullOrBlank()) sb.append(" id=").append(vid)
                sb.append(" (").append(r.centerX()).append(',').append(r.centerY()).append(')')
                val flags = ArrayList<String>()
                if (n.isClickable) flags.add("click")
                if (n.isLongClickable) flags.add("longclick")
                if (n.isEditable) flags.add("edit")
                if (n.isScrollable) flags.add("scroll")
                if (n.isCheckable) flags.add(if (n.isChecked) "checked" else "unchecked")
                if (n.isFocused) flags.add("focused")
                if (!n.isEnabled) flags.add("disabled")
                if (pw) flags.add("password")
                if (flags.isNotEmpty()) sb.append(" {").append(flags.joinToString(",")).append('}')
                sb.append('\n')
                childDepth = depth + 1
            }
            for (i in 0 until n.childCount) walk(n.getChild(i), childDepth)
        }
        walk(root, 0)
        handler.removeCallbacks(clearNodes)
        releaseNodes()
        lastNodes = nodes
        handler.postDelayed(clearNodes, NODE_TTL_MS)
        if (nodes.size >= MAX_NODES) sb.append("…(truncated at $MAX_NODES nodes)\n")
        return mapOf("pkg" to (root.packageName?.toString() ?: ""), "text" to sb.toString())
    }

    private fun gesture(path: Path, ms: Long, done: (String) -> Unit) {
        val g = GestureDescription.Builder().addStroke(GestureDescription.StrokeDescription(path, 0, ms)).build()
        val ok = dispatchGesture(g, object : GestureResultCallback() {
            override fun onCompleted(gestureDescription: GestureDescription?) = done("ok")
            override fun onCancelled(gestureDescription: GestureDescription?) = done("error: gesture cancelled")
        }, null)
        if (!ok) done("error: gesture not dispatched")
    }

    fun tap(x: Int, y: Int, deny: List<String>, done: (String) -> Unit) {
        if (x < 0 || y < 0) { done("error: bad coordinates"); return }
        deniedReason(currentPackage(), deny)?.let { done(it); return }
        gesture(Path().apply { moveTo(x.toFloat(), y.toFloat()) }, 60, done)
    }

    fun swipe(x1: Int, y1: Int, x2: Int, y2: Int, ms: Long, deny: List<String>, done: (String) -> Unit) {
        deniedReason(currentPackage(), deny)?.let { done(it); return }
        gesture(Path().apply { moveTo(x1.toFloat(), y1.toFloat()); lineTo(x2.toFloat(), y2.toFloat()) }, ms.coerceIn(50, 3000), done)
    }

    fun type(nodeId: Int, text: String, deny: List<String>): String {
        deniedReason(currentPackage(), deny)?.let { return it }
        val n = lastNodes.getOrNull(nodeId) ?: return "error: unknown node id (read the screen again)"
        if (!n.refresh()) return "error: the field is gone (read the screen again)"
        val nodePkg = n.packageName?.toString() ?: n.window?.root?.packageName?.toString() ?: ""
        deniedReason(nodePkg, deny)?.let { return it }
        if (isPassword(n)) return "error: refused: password field"
        if (!n.isEditable) return "error: node $nodeId is not editable"
        n.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
        val args = Bundle().apply { putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text) }
        return if (n.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)) "ok" else "error: could not set text"
    }

    fun global(action: String): String {
        val a = when (action) {
            "back" -> GLOBAL_ACTION_BACK
            "home" -> GLOBAL_ACTION_HOME
            "recents" -> GLOBAL_ACTION_RECENTS
            else -> return "error: unknown action"
        }
        return if (performGlobalAction(a)) "ok" else "error: action failed"
    }

    companion object {
        @Volatile
        var instance: AgentAccessibilityService? = null
        private const val MAX_NODES = 400
        private const val NODE_TTL_MS = 30_000L

        private val OTP_HINT = Regex("(?i)(code|otp|verif|passcode|pin\\b|token|کد|رمز|گذرواژه)")
        private val OTP_DIGITS = Regex("(?<![\\d])(?:\\d[ -]?){3,7}\\d(?![\\d])")

        /** Masks 4–8 digit numbers in text that mentions a code / OTP / رمز. */
        fun maskOtp(s: String): String =
            if (OTP_HINT.containsMatchIn(s)) OTP_DIGITS.replace(s) { m -> "•".repeat(m.value.count { it.isDigit() }) } else s
    }
}
