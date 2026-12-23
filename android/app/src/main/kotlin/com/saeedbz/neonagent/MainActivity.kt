package com.saeedbz.neonagent

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream

/** Native side of `neonagent/native`: app dir, SAF picker/saver, app launcher, accessibility bridge. */
class MainActivity : FlutterActivity() {
    private var pendingPick: MethodChannel.Result? = null
    private var pendingPickMax = 1 shl 20
    private var pendingSave: MethodChannel.Result? = null
    private var pendingSaveContent: String = ""
    private var pendingSaveFrom: String? = null
    private var pendingAttach: MethodChannel.Result? = null
    private var attachDir: String = ""
    private var attachMaxImage = 1536 * 1024
    private var attachMaxDim = 1600
    private var attachMaxFile = 20 shl 20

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
            "saveFileFrom" -> {
                if (pendingSave != null) { result.error("busy", "save dialog already open", null); return }
                pendingSave = result
                pendingSaveFrom = call.argument<String>("path") ?: ""
                val i = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                    .setType(call.argument<String>("mime") ?: "application/octet-stream")
                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "image.png")
                startActivityForResult(i, REQ_SAVE)
            }
            "pickAttachments" -> {
                if (pendingAttach != null) { result.error("busy", "picker already open", null); return }
                pendingAttach = result
                attachDir = call.argument<String>("dir") ?: File(filesDir, "workspace/uploads").absolutePath
                attachMaxImage = call.argument<Int>("maxImageBytes") ?: (1536 * 1024)
                attachMaxDim = call.argument<Int>("maxDim") ?: 1600
                attachMaxFile = call.argument<Int>("maxFileBytes") ?: (20 shl 20)
                val i = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                    .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                startActivityForResult(i, REQ_ATTACH)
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
                val from = pendingSaveFrom
                pendingSaveFrom = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) { r.success(null); return }
                try {
                    contentResolver.openOutputStream(uri, "wt")?.use { out ->
                        if (from != null) File(from).inputStream().use { it.copyTo(out) }
                        else out.write(pendingSaveContent.toByteArray(Charsets.UTF_8))
                    }
                    r.success(uri.toString())
                } catch (e: Exception) {
                    r.error("save", e.message, null)
                }
            }
            REQ_ATTACH -> {
                val r = pendingAttach ?: return
                pendingAttach = null
                if (resultCode != Activity.RESULT_OK || data == null) { r.success(emptyList<Any>()); return }
                val uris = mutableListOf<Uri>()
                val clip = data.clipData
                if (clip != null) {
                    for (k in 0 until clip.itemCount) clip.getItemAt(k).uri?.let { uris.add(it) }
                } else {
                    data.data?.let { uris.add(it) }
                }
                val dir = attachDir
                Thread {
                    val out = uris.take(MAX_ATTACH).map { u ->
                        try { importAttachment(u, dir) } catch (e: Throwable) { mapOf("name" to "file", "error" to (e.message ?: e.toString())) }
                    }
                    runOnUiThread { r.success(out) }
                }.start()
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

    private fun queryMeta(uri: Uri): Pair<String, Long> {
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
        return Pair(name, size)
    }

    private fun safeName(name: String): String {
        val n = name.replace(Regex("[^\\p{L}\\p{N}._-]+"), "_").trim('_', '.')
        return (if (n.isEmpty()) "file" else n).takeLast(80)
    }

    private fun uniqueFile(dir: File, name: String): File {
        val stamp = System.currentTimeMillis().toString(36)
        var f = File(dir, "${stamp}_$name")
        var k = 1
        while (f.exists()) { f = File(dir, "${stamp}_${k}_$name"); k++ }
        return f
    }

    /** Copies one picked document into [dirPath]; downscales images; extracts PDF text on Android 15+. */
    private fun importAttachment(uri: Uri, dirPath: String): Map<String, Any?> {
        val dir = File(dirPath).apply { mkdirs() }
        val (name, size) = queryMeta(uri)
        val mime = contentResolver.getType(uri) ?: ""
        val ext = name.substringAfterLast('.', "").lowercase()
        if (size > attachMaxFile) return mapOf("name" to name, "error" to "too large")
        val isImage = mime.startsWith("image/") || ext in setOf("jpg", "jpeg", "png", "webp", "heic", "heif")
        if (isImage) {
            val img = importImage(uri, dir, name, mime, ext)
            if (img != null) return img
        }
        val dest = uniqueFile(dir, safeName(name))
        var copied = 0L
        contentResolver.openInputStream(uri)?.use { input ->
            FileOutputStream(dest).use { out ->
                val buf = ByteArray(64 * 1024)
                while (true) {
                    val k = input.read(buf)
                    if (k < 0) break
                    copied += k
                    if (copied > attachMaxFile) { out.close(); dest.delete(); return mapOf("name" to name, "error" to "too large") }
                    out.write(buf, 0, k)
                }
            }
        } ?: return mapOf("name" to name, "error" to "cannot open")
        val head = ByteArray(4096)
        val n = dest.inputStream().use { it.read(head) }
        val binary = n > 0 && head.take(n).any { it.toInt() == 0 }
        val isPdf = mime == "application/pdf" || ext == "pdf"
        val res = mutableMapOf<String, Any?>(
            "name" to name, "path" to dest.absolutePath, "mime" to mime, "size" to copied,
            "kind" to (if (isPdf) "pdf" else "other"), "binary" to binary,
        )
        if (isPdf) res["pdfText"] = pdfText(dest)
        return res
    }

    /** Re-encodes an image to JPEG when it is too big, rotated or not JPEG/PNG/WebP; otherwise copies it. */
    private fun importImage(uri: Uri, dir: File, name: String, mime: String, ext: String): Map<String, Any?>? {
        val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val w = bounds.outWidth
        val h = bounds.outHeight
        if (w <= 0 || h <= 0) return null
        val orientation = try {
            ExifInterface(bytes.inputStream()).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        } catch (e: Exception) { ExifInterface.ORIENTATION_NORMAL }
        val okFormat = mime in setOf("image/jpeg", "image/png", "image/webp") || ext in setOf("jpg", "jpeg", "png", "webp")
        val rotated = orientation != ExifInterface.ORIENTATION_NORMAL && orientation != ExifInterface.ORIENTATION_UNDEFINED
        if (okFormat && !rotated && bytes.size <= attachMaxImage && maxOf(w, h) <= attachMaxDim) {
            val dest = uniqueFile(dir, safeName(name))
            dest.writeBytes(bytes)
            return mapOf("name" to name, "path" to dest.absolutePath, "mime" to mime, "size" to bytes.size.toLong(),
                "kind" to "image", "binary" to true, "width" to w, "height" to h)
        }
        var sample = 1
        while (maxOf(w, h) / (sample * 2) >= attachMaxDim) sample *= 2
        val src = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
            ?: return null
        val scale = minOf(1f, attachMaxDim.toFloat() / maxOf(src.width, src.height))
        val m = Matrix()
        if (scale < 1f) m.postScale(scale, scale)
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> m.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> m.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> m.postRotate(270f)
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.postScale(1f, -1f)
        }
        val bmp = if (m.isIdentity) src else Bitmap.createBitmap(src, 0, 0, src.width, src.height, m, true)
        // JPEG has no alpha: paint transparent images on white first.
        val flat = if (bmp.hasAlpha()) {
            val b = Bitmap.createBitmap(bmp.width, bmp.height, Bitmap.Config.ARGB_8888)
            android.graphics.Canvas(b).apply { drawColor(android.graphics.Color.WHITE); drawBitmap(bmp, 0f, 0f, null) }
            b
        } else bmp
        var q = 88
        var out = ByteArray(0)
        while (true) {
            val bos = ByteArrayOutputStream()
            flat.compress(Bitmap.CompressFormat.JPEG, q, bos)
            out = bos.toByteArray()
            if (out.size <= attachMaxImage || q <= 50) break
            q -= 10
        }
        val base = safeName(name).substringBeforeLast('.')
        val dest = uniqueFile(dir, "$base.jpg")
        dest.writeBytes(out)
        return mapOf("name" to name, "path" to dest.absolutePath, "mime" to "image/jpeg", "size" to out.size.toLong(),
            "kind" to "image", "binary" to true, "width" to flat.width, "height" to flat.height)
    }

    /** Text of a PDF via PdfRenderer (Android 15+ only); null when unavailable. */
    private fun pdfText(f: File): String? = if (Build.VERSION.SDK_INT >= 35) pdfText35(f) else null

    @android.annotation.TargetApi(35)
    private fun pdfText35(f: File): String? {
        return try {
            ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
                PdfRenderer(pfd).use { r ->
                    val sb = StringBuilder()
                    for (i in 0 until r.pageCount) {
                        if (sb.length > 400_000) break
                        r.openPage(i).use { page ->
                            for (t in page.textContents) sb.append(t.text).append('\n')
                        }
                        sb.append('\n')
                    }
                    sb.toString().trim().ifEmpty { null }
                }
            }
        } catch (e: Throwable) {
            null
        }
    }

    companion object {
        private const val REQ_PICK = 4101
        private const val REQ_SAVE = 4102
        private const val REQ_ATTACH = 4103
        private const val MAX_ATTACH = 10
    }
}
