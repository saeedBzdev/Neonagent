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
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.zip.ZipFile

/**
 * Native side of `neonagent/native`: app dir, SAF/photo/camera pickers, saver, open-with/share, app launcher,
 * app lock. A FlutterFragmentActivity because androidx BiometricPrompt needs a FragmentActivity.
 */
class MainActivity : FlutterFragmentActivity() {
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
    private var cameraFile: File? = null
    // Text shared from another app, waiting for Dart to take it (see ShareIntake).
    private var pendingShare: String? = null
    // A "reply ready" notification was tapped: the chat to open.
    private var pendingOpenChat: String? = null
    private var pendingNotifPermission: MethodChannel.Result? = null
    private var pendingMic: Pair<MethodChannel.Result, String>? = null
    // Voice input / read-aloud (system SpeechRecognizer and TextToSpeech).
    private val voice by lazy { VoiceController(this) { name, args -> events?.invokeMethod(name, args) } }
    // Native -> Dart nudges ("shareReceived", "openChat").
    private var events: MethodChannel? = null
    private var scheduled: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Cold start from the share sheet. Not after a process restore, which replays the old intent.
        if (savedInstanceState == null) {
            pendingShare = ShareIntake.fromForward(intent)
            pendingOpenChat = openChatOf(intent)
        }
    }

    private fun openChatOf(i: Intent?): String? {
        if (i?.action != RunNotifications.ACTION_OPEN_CHAT) return null
        if (i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        return i.getStringExtra(RunNotifications.EXTRA_CHAT)?.takeIf { it.length in 1..64 }
    }

    override fun onDestroy() {
        voice.shutdown()
        super.onDestroy()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        ScheduledRunner.detachMain(scheduled)
        scheduled = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        openChatOf(intent)?.let {
            pendingOpenChat = it
            events?.invokeMethod("openChat", null)
        }
        // Warm start (singleTop): keep the text and tell Dart to come and take it.
        val text = ShareIntake.fromForward(intent) ?: return
        pendingShare = text
        events?.invokeMethod("shareReceived", null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        events = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "neonagent/events")
        // Scheduled tasks run in this engine while the app is open (see ScheduledRunner).
        scheduled = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "neonagent/scheduled").also { ScheduledRunner.attachMain(it) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "neonagent/native").setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("native", e.message ?: e.toString(), null)
            }
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "filesDir" -> result.success(filesDir.absolutePath)
            "lockStatus" -> result.success(AppLockAuth.status(this))
            "lockAuthenticate" -> AppLockAuth.authenticate(this, call.argument<String>("title") ?: "", call.argument<String>("subtitle") ?: "", result)
            "setSecureScreen" -> {
                AppLockAuth.setSecure(this, call.argument<Boolean>("on") == true)
                result.success(true)
            }
            "takeOpenChat" -> {
                val c = pendingOpenChat
                pendingOpenChat = null
                result.success(c)
            }
            "runStart" -> {
                RunNotifications.ensureChannels(this, call.argument<String>("runsChannel") ?: "Runs", call.argument<String>("repliesChannel") ?: "Replies")
                result.success(AgentRunService.start(applicationContext, call.argument<String>("title") ?: "", call.argument<String>("text") ?: ""))
            }
            "runStop" -> {
                AgentRunService.stop()
                result.success(true)
            }
            "notifyChat" -> {
                RunNotifications.ensureChannels(this, call.argument<String>("runsChannel") ?: "Runs", call.argument<String>("repliesChannel") ?: "Replies")
                result.success(RunNotifications.post(this, call.argument<String>("chatId") ?: "", call.argument<String>("title") ?: "", call.argument<String>("text") ?: ""))
            }
            "scheduleTask" -> result.success(
                TaskScheduler.schedule(
                    applicationContext,
                    call.argument<String>("id") ?: "",
                    call.argument<Boolean>("periodic") == true,
                    (call.argument<Number>("delayMs") ?: 0).toLong(),
                    (call.argument<Number>("periodMinutes") ?: 15).toLong(),
                    call.argument<Boolean>("network") != false,
                    call.argument<Boolean>("replace") != false,
                )
            )
            "cancelTask" -> {
                TaskScheduler.cancel(applicationContext, call.argument<String>("id") ?: "")
                result.success(true)
            }
            "listScheduled" -> TaskScheduler.list(applicationContext) { result.success(it) }
            "scheduledHandoff" -> ScheduledRunner.handoff { result.success(true) }
            "cancelChatNotice" -> {
                RunNotifications.cancel(this, call.argument<String>("chatId") ?: "")
                result.success(true)
            }
            "notificationsAllowed" -> result.success(RunNotifications.canPost(this))
            "requestNotifications" -> {
                // Android 13+ runtime permission, asked once on the first run; older versions need none.
                if (Build.VERSION.SDK_INT < 33 || RunNotifications.canPost(this)) { result.success(RunNotifications.canPost(this)); return }
                if (pendingNotifPermission != null) { result.success(false); return }
                pendingNotifPermission = result
                requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIF)
            }
            "sttStart" -> {
                val lang = call.argument<String>("lang") ?: "en-US"
                if (checkSelfPermission(android.Manifest.permission.RECORD_AUDIO) == android.content.pm.PackageManager.PERMISSION_GRANTED) {
                    result.success(voice.startListening(lang))
                    return
                }
                // Asked at runtime, only when the user taps the mic.
                if (pendingMic != null) { result.success("busy"); return }
                pendingMic = Pair(result, lang)
                requestPermissions(arrayOf(android.Manifest.permission.RECORD_AUDIO), REQ_MIC)
            }
            "sttStop" -> { voice.stopListening(); result.success(true) }
            "sttCancel" -> { voice.cancelListening(); result.success(true) }
            "ttsSpeak" -> voice.speak(call.argument<String>("text") ?: "", call.argument<String>("lang") ?: "en-US", result)
            "ttsStop" -> { voice.stopSpeaking(); result.success(true) }
            "takeSharedText" -> {
                val t = pendingShare
                pendingShare = null
                result.success(t)
            }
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
                attachDir = call.argument<String>("dir") ?: File(filesDir, "workspace/uploads").absolutePath
                attachMaxImage = call.argument<Int>("maxImageBytes") ?: (1536 * 1024)
                attachMaxDim = call.argument<Int>("maxDim") ?: 1600
                attachMaxFile = call.argument<Int>("maxFileBytes") ?: (20 shl 20)
                val source = call.argument<String>("source") ?: "files"
                val i = when (source) {
                    "gallery" -> galleryIntent(call.argument<Int>("maxItems") ?: 4)
                    "camera" -> cameraIntent() ?: run { result.error("camera", "no camera app", null); return }
                    else -> Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                        .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                }
                pendingAttach = result
                try {
                    startActivityForResult(i, if (source == "camera") REQ_CAMERA else REQ_ATTACH)
                } catch (e: Exception) {
                    pendingAttach = null
                    // No photo picker / camera app: fall back to the document picker for images.
                    if (source == "gallery") {
                        pendingAttach = result
                        startActivityForResult(
                            Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*")
                                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true), REQ_ATTACH
                        )
                    } else {
                        result.error("picker", e.message ?: "no app can handle this", null)
                    }
                }
            }
            "openFile" -> {
                val f = File(call.argument<String>("path") ?: "")
                if (!f.exists()) { result.error("missing", "file not found", null); return }
                val mime = call.argument<String>("mime")?.takeIf { it.isNotEmpty() } ?: mimeOf(f)
                val uri = FileProvider.getUriForFile(this, "$packageName.files", f)
                val share = call.argument<Boolean>("share") == true
                val i = if (share) {
                    Intent(Intent.ACTION_SEND).setType(mime).putExtra(Intent.EXTRA_STREAM, uri)
                } else {
                    Intent(Intent.ACTION_VIEW).setDataAndType(uri, mime)
                }
                i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                try {
                    startActivity(Intent.createChooser(i, call.argument<String>("title") ?: f.name))
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            }
            "openUrl" -> {
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url") ?: "")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            }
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

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = grantResults.isNotEmpty() && grantResults[0] == android.content.pm.PackageManager.PERMISSION_GRANTED
        if (requestCode == REQ_MIC) {
            val (r, lang) = pendingMic ?: return
            pendingMic = null
            r.success(if (granted) voice.startListening(lang) else "denied")
            return
        }
        if (requestCode != REQ_NOTIF) return
        val r = pendingNotifPermission ?: return
        pendingNotifPermission = null
        r.success(granted)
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
                val content = pendingSaveContent
                pendingSaveContent = ""
                // Copy off the UI thread: a large video or zip would otherwise freeze the app (ANR).
                Thread {
                    val err = try {
                        contentResolver.openOutputStream(uri, "wt")?.use { out ->
                            if (from != null) File(from).inputStream().use { it.copyTo(out) }
                            else out.write(content.toByteArray(Charsets.UTF_8))
                        }
                        null
                    } catch (e: Exception) {
                        e.message ?: e.toString()
                    }
                    runOnUiThread { if (err == null) r.success(uri.toString()) else r.error("save", err, null) }
                }.start()
            }
            REQ_CAMERA -> {
                val r = pendingAttach ?: return
                pendingAttach = null
                val shot = cameraFile
                cameraFile = null
                if (resultCode != Activity.RESULT_OK || shot == null || !shot.exists() || shot.length() == 0L) {
                    shot?.delete(); r.success(emptyList<Any>()); return
                }
                val dir = attachDir
                Thread {
                    val out = try { listOf(importAttachment(Uri.fromFile(shot), dir)) } catch (e: Throwable) {
                        listOf(mapOf("name" to "photo.jpg", "error" to (e.message ?: e.toString())))
                    }
                    shot.delete()
                    runOnUiThread { r.success(out) }
                }.start()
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
        if (uri.scheme == "file") {
            val f = File(uri.path ?: "")
            return Pair(f.name, f.length())
        }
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
        val ext = name.substringAfterLast('.', "").lowercase()
        val mime = (if (uri.scheme == "file") null else contentResolver.getType(uri))
            ?: MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: ""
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
        val office = officeText(dest, ext)
        val res = mutableMapOf<String, Any?>(
            "name" to name, "path" to dest.absolutePath, "mime" to mime, "size" to copied,
            "kind" to (if (isPdf) "pdf" else if (office != null) "doc" else "other"), "binary" to binary,
        )
        if (isPdf) res["pdfText"] = pdfText(dest)
        if (office != null) res["docText"] = office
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

    /** Android Photo Picker (multiple) on Android 13+ or where backported; GET_CONTENT for images otherwise. */
    private fun galleryIntent(max: Int): Intent {
        if (Build.VERSION.SDK_INT >= 33) {
            val limit = try { MediaStore.getPickImagesMaxLimit() } catch (e: Throwable) { max }
            val i = Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*")
            val n = minOf(max, limit)
            if (n > 1) i.putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, n)
            return i
        }
        return Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*")
            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
    }

    /** ACTION_IMAGE_CAPTURE into a private cache file shared through our FileProvider. */
    private fun cameraIntent(): Intent? {
        val dir = File(cacheDir, "camera").apply { mkdirs() }
        val f = File(dir, "photo_${System.currentTimeMillis().toString(36)}.jpg")
        val uri = FileProvider.getUriForFile(this, "$packageName.files", f)
        cameraFile = f
        return Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, uri)
            .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }

    private fun mimeOf(f: File): String {
        val ext = f.extension.lowercase()
        return when (ext) {
            "md", "markdown" -> "text/markdown"
            "dart", "kt", "py", "js", "ts", "json", "csv", "txt", "log", "yaml", "yml" -> "text/plain"
            else -> MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "*/*"
        }
    }

    /** Plain text of a .docx / .pptx / .xlsx / .odt (their XML parts, tags stripped); null for anything else. */
    private fun officeText(f: File, ext: String): String? {
        if (ext !in setOf("docx", "pptx", "xlsx", "odt", "odp", "ods")) return null
        return try {
            ZipFile(f).use { z ->
                val parts = z.entries().toList().map { it.name }.filter { n ->
                    when (ext) {
                        "docx" -> n == "word/document.xml"
                        "pptx" -> n.startsWith("ppt/slides/slide") && n.endsWith(".xml")
                        "xlsx" -> n == "xl/sharedStrings.xml" || (n.startsWith("xl/worksheets/sheet") && n.endsWith(".xml"))
                        else -> n == "content.xml"
                    }
                }.sortedWith(compareBy({ it.length }, { it }))
                val sb = StringBuilder()
                for (p in parts) {
                    if (sb.length > 400_000) break
                    val xml = z.getInputStream(z.getEntry(p)).use { it.readBytes().toString(Charsets.UTF_8) }
                    val t = xml
                        .replace(Regex("</w:p>|</a:p>|</text:p>|</text:h>|</row>|<w:br/>|<w:tab/>"), "\n")
                        .replace(Regex("</c>|</si>"), "\t")
                        .replace(Regex("<[^>]+>"), "")
                        .replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&apos;", "'").replace("&amp;", "&")
                    sb.append(t.trim()).append("\n\n")
                }
                sb.toString().replace(Regex("\n{3,}"), "\n\n").trim().ifEmpty { null }
            }
        } catch (e: Throwable) {
            null
        }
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
        private const val REQ_CAMERA = 4104
        private const val REQ_NOTIF = 4105
        private const val REQ_MIC = 4106
        private const val MAX_ATTACH = 10
    }
}
