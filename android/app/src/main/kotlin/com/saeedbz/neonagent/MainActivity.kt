package com.saeedbz.neonagent

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Native side of `neonagent/native`: app dir, SAF picker/saver, app launcher, accessibility bridge. */
class MainActivity : FlutterActivity() {
    private var pendingPick: MethodChannel.Result? = null
    private var pendingPickMax = 1 shl 20
    private var pendingSave: MethodChannel.Result? = null
    private var pendingSaveContent: String = ""

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "neonagent/native").setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("native", e.message ?: e.toString(), null)
            }
        }
    }

    private fun a11y() = AgentAccessibilityService.instance

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "filesDir" -> result.success(filesDir.absolutePath)
            "pickFile" -> {
                if (pendingPick != null) { result.error("busy", "picker already open", null); return }
                pendingPick = result
                pendingPickMax = call.argument<Int>("maxBytes") ?: (1 shl 20)
                val i = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                startActivityForResult(i, REQ_PICK)
            }
            "saveFile" -> {
                if (pendingSave != null) { result.error("busy", "save dialog already open", null); return }
                pendingSave = result
                pendingSaveContent = call.argument<String>("content") ?: ""
                val i = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("text/plain").putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "note.txt")
                startActivityForResult(i, REQ_SAVE)
            }
            "a11yEnabled" -> result.success(a11y() != null)
            "openA11ySettings" -> {
                startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                result.success(null)
            }
            "currentPackage" -> result.success(a11y()?.currentPackage() ?: "")
            "dumpScreen" -> {
                val s = a11y()
                if (s == null) result.success(mapOf("error" to "accessibility service is off")) else result.success(s.dump())
            }
            "tap" -> withService(result) { it.tap(call.argument<Int>("x") ?: -1, call.argument<Int>("y") ?: -1) { r -> result.success(r) } }
            "swipe" -> withService(result) {
                it.swipe(
                    call.argument<Int>("x1") ?: 0, call.argument<Int>("y1") ?: 0,
                    call.argument<Int>("x2") ?: 0, call.argument<Int>("y2") ?: 0,
                    (call.argument<Int>("ms") ?: 300).toLong()
                ) { r -> result.success(r) }
            }
            "type" -> withService(result) { result.success(it.type(call.argument<Int>("node") ?: -1, call.argument<String>("text") ?: "")) }
            "global" -> withService(result) { result.success(it.global(call.argument<String>("action") ?: "")) }
            "findApps" -> result.success(findApps(call.argument<String>("name") ?: ""))
            "launch" -> {
                val i = packageManager.getLaunchIntentForPackage(call.argument<String>("pkg") ?: "")
                if (i == null) result.success(false) else {
                    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(i)
                    result.success(true)
                }
            }
            else -> result.notImplemented()
        }
    }

    private inline fun withService(result: MethodChannel.Result, block: (AgentAccessibilityService) -> Unit) {
        val s = a11y()
        if (s == null) result.success("error: accessibility service is off") else block(s)
    }

    private fun findApps(name: String): List<Map<String, String>> {
        val q = name.trim().lowercase()
        if (q.isEmpty()) return emptyList()
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return packageManager.queryIntentActivities(intent, 0).mapNotNull { ri ->
            val label = ri.loadLabel(packageManager)?.toString() ?: ""
            val pkg = ri.activityInfo.packageName
            if (label.lowercase().contains(q) || pkg.lowercase().contains(q)) mapOf("label" to label, "pkg" to pkg) else null
        }.distinctBy { it["pkg"] }.take(20)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQ_PICK -> {
                val r = pendingPick ?: return
                pendingPick = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) { r.success(null); return }
                Thread {
                    val out = try { readPicked(uri, pendingPickMax) } catch (e: Exception) { mapOf("error" to (e.message ?: "read failed")) }
                    runOnUiThread { r.success(out) }
                }.start()
            }
            REQ_SAVE -> {
                val r = pendingSave ?: return
                pendingSave = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) { r.success(null); return }
                try {
                    contentResolver.openOutputStream(uri, "wt")?.use { it.write(pendingSaveContent.toByteArray(Charsets.UTF_8)) }
                    r.success(uri.toString())
                } catch (e: Exception) {
                    r.error("save", e.message, null)
                }
            }
        }
    }

    private fun readPicked(uri: Uri, max: Int): Map<String, Any?> {
        var name = "file"
        var size = -1L
        contentResolver.query(uri, null, null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val ni = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val si = c.getColumnIndex(OpenableColumns.SIZE)
                if (ni >= 0) name = c.getString(ni) ?: name
                if (si >= 0 && !c.isNull(si)) size = c.getLong(si)
            }
        }
        val bytes = contentResolver.openInputStream(uri)?.use { s ->
            val buf = ByteArray(max)
            var n = 0
            while (n < max) { val k = s.read(buf, n, max - n); if (k < 0) break; n += k }
            buf.copyOf(n)
        } ?: ByteArray(0)
        val zeros = bytes.take(4096).count { it.toInt() == 0 }
        val text = if (zeros > 0) null else String(bytes, Charsets.UTF_8)
        return mapOf("name" to name, "size" to (if (size >= 0) size else bytes.size.toLong()), "text" to text, "truncated" to (size > max))
    }

    companion object {
        private const val REQ_PICK = 4101
        private const val REQ_SAVE = 4102
    }
}
