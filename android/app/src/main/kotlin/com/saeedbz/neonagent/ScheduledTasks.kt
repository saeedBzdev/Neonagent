package com.saeedbz.neonagent

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.Data
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Scheduled tasks on WorkManager (no exact alarms). One unique work per task:
 * a one-time work for "once", a periodic one (15 min+, 24 h, 7 days) for the
 * rest; the first run's delay is computed in Dart from local time. The
 * reboot rescheduling (RECEIVE_BOOT_COMPLETED) is WorkManager's own.
 */
object TaskScheduler {
    const val TAG = "neon_task"
    private const val ID_TAG = "neon_task_id:"
    const val KEY_ID = "taskId"

    private fun name(id: String) = "neon_task_$id"

    fun validId(id: String?): Boolean = id != null && id.length in 1..64 && id.all { it.isLetterOrDigit() || it == '-' || it == '_' }

    fun schedule(ctx: Context, id: String, periodic: Boolean, delayMs: Long, periodMinutes: Long, network: Boolean, replace: Boolean): Boolean {
        if (!validId(id)) return false
        val wm = WorkManager.getInstance(ctx)
        val constraints = Constraints.Builder()
            .setRequiredNetworkType(if (network) NetworkType.CONNECTED else NetworkType.NOT_REQUIRED)
            .build()
        val data = Data.Builder().putString(KEY_ID, id).build()
        val delay = delayMs.coerceAtLeast(0L)
        if (periodic) {
            val req = PeriodicWorkRequestBuilder<ScheduledTaskWorker>(periodMinutes.coerceAtLeast(15L), TimeUnit.MINUTES)
                .setInitialDelay(delay, TimeUnit.MILLISECONDS)
                .setConstraints(constraints)
                .setInputData(data)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 1L, TimeUnit.MINUTES)
                .addTag(TAG)
                .addTag(ID_TAG + id)
                .build()
            wm.enqueueUniquePeriodicWork(
                name(id),
                if (replace) ExistingPeriodicWorkPolicy.CANCEL_AND_REENQUEUE else ExistingPeriodicWorkPolicy.KEEP,
                req,
            )
        } else {
            val req = OneTimeWorkRequestBuilder<ScheduledTaskWorker>()
                .setInitialDelay(delay, TimeUnit.MILLISECONDS)
                .setConstraints(constraints)
                .setInputData(data)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 1L, TimeUnit.MINUTES)
                .addTag(TAG)
                .addTag(ID_TAG + id)
                .build()
            wm.enqueueUniqueWork(name(id), if (replace) ExistingWorkPolicy.REPLACE else ExistingWorkPolicy.KEEP, req)
        }
        return true
    }

    fun cancel(ctx: Context, id: String) {
        if (validId(id)) WorkManager.getInstance(ctx).cancelUniqueWork(name(id))
    }

    /** All task works: {id, state, next (epoch ms, 0 = unknown)}; [done] is called on the main thread. */
    fun list(ctx: Context, done: (List<Map<String, Any>>) -> Unit) {
        val app = ctx.applicationContext
        val main = Handler(Looper.getMainLooper())
        Thread {
            val out = try {
                WorkManager.getInstance(app).getWorkInfosByTag(TAG).get().mapNotNull { info ->
                    val id = info.tags.firstOrNull { it.startsWith(ID_TAG) }?.removePrefix(ID_TAG) ?: return@mapNotNull null
                    mapOf<String, Any>("id" to id, "state" to info.state.name, "next" to info.nextScheduleTimeMillis)
                }
            } catch (e: Exception) {
                emptyList()
            }
            main.post { done(out) }
        }.start()
    }
}

/** WorkManager's entry: runs one task through [ScheduledRunner]; a failed run is retried once (backoff). */
class ScheduledTaskWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result {
        val id = inputData.getString(TaskScheduler.KEY_ID)
        if (!TaskScheduler.validId(id)) return Result.failure()
        val outcome = withContext(Dispatchers.Main) { ScheduledRunner.run(applicationContext, id!!) }
        if ((outcome == "failed" || outcome == "interrupted") && runAttemptCount < 1) return Result.retry()
        // The outcome is saved with the task in Dart; a periodic work goes on either way.
        return Result.success()
    }
}

/**
 * Hands a task to Dart, on the main thread, one run at a time:
 * - app open (its engine is attached): its AppState runs it;
 * - app closed: a headless FlutterEngine runs `scheduledMain` (main.dart),
 *   which opens the database, runs the task, closes it and reports back.
 * When the app opens during a headless run, [handoff] stops that run first,
 * so the database is only ever open in one isolate.
 */
object ScheduledRunner {
    private const val CHANNEL = "neonagent/scheduled"
    private const val RUN_TIMEOUT_MS = 9L * 60L * 1000L // WorkManager stops a worker at 10 min
    private const val ABORT_WAIT_MS = 5000L

    private val lock = Mutex()
    private var mainChannel: MethodChannel? = null
    private var headless: FlutterEngine? = null
    private var headlessChannel: MethodChannel? = null
    private var headlessDone: CompletableDeferred<String>? = null
    private var pendingTask: String? = null

    fun attachMain(ch: MethodChannel) {
        mainChannel = ch
    }

    fun detachMain(ch: MethodChannel?) {
        if (ch == null || mainChannel === ch) mainChannel = null
    }

    suspend fun run(ctx: Context, id: String): String = lock.withLock {
        // Best effort: foreground priority while it runs (Android 12+ may refuse it from the background).
        // The service's notification needs its channel (Android 8+), or startForeground fails hard.
        RunNotifications.ensureChannelsExist(ctx.applicationContext)
        AgentRunService.start(ctx.applicationContext, "Neon Agent", "", AgentRunService.HOLDER_SCHEDULED)
        try {
            val r = withTimeoutOrNull(RUN_TIMEOUT_MS) { runOnce(ctx.applicationContext, id) }
            if (r == null) cancelOnTimeout(id)
            r ?: "failed"
        } finally {
            AgentRunService.stop(AgentRunService.HOLDER_SCHEDULED)
        }
    }

    private suspend fun runOnce(ctx: Context, id: String): String {
        // The app is open: its own engine runs the task. It may still be starting (up to ~30 s).
        var tries = 0
        while (mainChannel != null) {
            val r = invokeMain(mainChannel!!, id)
            if (r != null) return r
            if (++tries >= 15) return "failed"
            delay(2000L)
        }
        return runHeadless(ctx, id)
    }

    /** "run" on the app's engine; null when Dart is not listening yet. */
    private suspend fun invokeMain(ch: MethodChannel, id: String): String? = suspendCancellableCoroutine { cont ->
        ch.invokeMethod("run", mapOf("taskId" to id), object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (cont.isActive) cont.resume(result as? String ?: "failed")
            }

            override fun error(code: String, msg: String?, details: Any?) {
                if (cont.isActive) cont.resume("failed")
            }

            override fun notImplemented() {
                if (cont.isActive) cont.resume(null)
            }
        })
    }

    private suspend fun runHeadless(ctx: Context, id: String): String {
        val done = CompletableDeferred<String>()
        val engine = try {
            FlutterEngine(ctx)
        } catch (e: Exception) {
            return "failed"
        }
        val messenger = engine.dartExecutor.binaryMessenger
        val ch = MethodChannel(messenger, CHANNEL)
        pendingTask = id
        headless = engine
        headlessChannel = ch
        headlessDone = done
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeTask" -> {
                    result.success(pendingTask)
                    pendingTask = null
                }
                "finished" -> {
                    result.success(true)
                    done.complete(call.arguments as? String ?: "failed")
                }
                else -> result.notImplemented()
            }
        }
        // The few `neonagent/native` calls a run makes without a screen.
        MethodChannel(messenger, "neonagent/native").setMethodCallHandler { call, result -> headlessNative(ctx, call, result) }
        return try {
            val loader = FlutterInjector.instance().flutterLoader()
            engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "scheduledMain"))
            done.await()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            "failed"
        } finally {
            destroyHeadless()
        }
    }

    private fun headlessNative(ctx: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "filesDir" -> result.success(ctx.filesDir.absolutePath)
            "notifyChat" -> {
                RunNotifications.ensureChannels(ctx, call.argument<String>("runsChannel") ?: "Runs", call.argument<String>("repliesChannel") ?: "Replies")
                result.success(RunNotifications.post(ctx, call.argument<String>("chatId") ?: "", call.argument<String>("title") ?: "", call.argument<String>("text") ?: ""))
            }
            "cancelChatNotice" -> {
                RunNotifications.cancel(ctx, call.argument<String>("chatId") ?: "")
                result.success(true)
            }
            // Nothing that needs a screen (pickers, dialogs, app lock) runs here.
            else -> result.success(null)
        }
    }

    private fun destroyHeadless() {
        val e = headless ?: return
        headless = null
        headlessChannel = null
        headlessDone = null
        pendingTask = null
        try {
            e.destroy()
        } catch (e: Exception) {
        }
    }

    private fun cancelOnTimeout(id: String) {
        val ch = mainChannel
        if (ch != null) {
            ch.invokeMethod("cancel", mapOf("taskId" to id))
        } else {
            headlessDone?.complete("failed")
            destroyHeadless()
        }
    }

    /**
     * The app is opening: a headless run stops, saves and closes the
     * database (or is cut off after a few seconds) before [then] lets the app
     * open it. WorkManager retries an interrupted run, then in the app.
     */
    fun handoff(then: () -> Unit) {
        val ch = headlessChannel
        if (headless == null || ch == null) {
            then()
            return
        }
        var called = false
        val finish = {
            if (!called) {
                called = true
                headlessDone?.complete("interrupted")
                destroyHeadless()
                then()
            }
        }
        val res = object : MethodChannel.Result {
            override fun success(result: Any?) = finish()
            override fun error(code: String, msg: String?, details: Any?) = finish()
            override fun notImplemented() = finish()
        }
        ch.invokeMethod("abort", null, res)
        Handler(Looper.getMainLooper()).postDelayed({ finish() }, ABORT_WAIT_MS)
    }
}
