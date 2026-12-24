package com.saeedbz.neonagent

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import java.lang.ref.WeakReference
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * Keeps the app process at foreground priority while a model or tool run is
 * in progress, so switching to another app does not cut it off. Type
 * dataSync (network transfer); started only from the app while it is open,
 * stopped as soon as no run is left. Shows one quiet "working" notification.
 */
class AgentRunService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: "Neon Agent"
        val text = intent?.getStringExtra(EXTRA_TEXT) ?: ""
        val n = RunNotifications.ongoing(this, title, text)
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(RunNotifications.ONGOING_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
            } else {
                startForeground(RunNotifications.ONGOING_ID, n)
            }
        } catch (e: Exception) {
            // Not allowed now (e.g. started from the background): the run goes on without it.
            stopSelf()
            return START_NOT_STICKY
        }
        instance = WeakReference(this)
        // stop() came in before Android delivered this start: leave right away.
        if (!wanted) finishRun()
        return START_NOT_STICKY
    }

    /** Android 15+: the daily dataSync time budget ran out. */
    override fun onTimeout(startId: Int, fgsType: Int) {
        wanted = false
        finishRun()
    }

    override fun onDestroy() {
        if (instance?.get() === this) instance = null
        super.onDestroy()
    }

    private fun finishRun() {
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    companion object {
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"
        // All calls happen on the main thread (method channel and service callbacks).
        private var wanted = false
        private var instance: WeakReference<AgentRunService>? = null

        /** Starts (or updates) the service. False when Android refuses it. */
        fun start(ctx: Context, title: String, text: String): Boolean {
            wanted = true
            return try {
                ContextCompat.startForegroundService(
                    ctx, Intent(ctx, AgentRunService::class.java).putExtra(EXTRA_TITLE, title).putExtra(EXTRA_TEXT, text)
                )
                true
            } catch (e: Exception) {
                wanted = false
                false
            }
        }

        fun stop() {
            wanted = false
            instance?.get()?.finishRun()
        }
    }
}

/** Notification channels, the ongoing "working" notice and the "reply ready" notices. */
object RunNotifications {
    const val ONGOING_ID = 7001
    private const val CH_RUNS = "runs"
    private const val CH_REPLIES = "replies"
    const val ACTION_OPEN_CHAT = "com.saeedbz.neonagent.OPEN_CHAT"
    const val EXTRA_CHAT = "neon.chat_id"

    /** Channel names come from Dart (localized); re-registering only renames them. */
    fun ensureChannels(ctx: Context, runsName: String, repliesName: String) {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = ctx.getSystemService(NotificationManager::class.java) ?: return
        nm.createNotificationChannel(NotificationChannel(CH_RUNS, runsName, NotificationManager.IMPORTANCE_LOW).apply { setShowBadge(false) })
        nm.createNotificationChannel(NotificationChannel(CH_REPLIES, repliesName, NotificationManager.IMPORTANCE_DEFAULT))
    }

    private fun openApp(ctx: Context, chatId: String?, req: Int): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (chatId != null) i.setAction(ACTION_OPEN_CHAT).putExtra(EXTRA_CHAT, chatId)
        return PendingIntent.getActivity(ctx, req, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun ongoing(ctx: Context, title: String, text: String) = NotificationCompat.Builder(ctx, CH_RUNS)
        .setSmallIcon(R.drawable.ic_stat_neon)
        .setContentTitle(title)
        .setContentText(text)
        .setOngoing(true)
        .setOnlyAlertOnce(true)
        .setSilent(true)
        .setPriority(NotificationCompat.PRIORITY_LOW)
        .setCategory(NotificationCompat.CATEGORY_PROGRESS)
        .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        .setContentIntent(openApp(ctx, null, 0))
        .build()

    /** False when notifications are off or the permission was not granted. */
    fun canPost(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        return NotificationManagerCompat.from(ctx).areNotificationsEnabled()
    }

    /** "Reply ready" / "error" / "needs you" for one chat. The text never includes the reply itself. */
    fun post(ctx: Context, chatId: String, title: String, text: String): Boolean {
        if (!canPost(ctx)) return false
        val id = 7100 + (chatId.hashCode() and 0x3ff)
        val n = NotificationCompat.Builder(ctx, CH_REPLIES)
            .setSmallIcon(R.drawable.ic_stat_neon)
            .setContentTitle(title)
            .setContentText(text)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setContentIntent(openApp(ctx, chatId, id))
            .build()
        return try {
            NotificationManagerCompat.from(ctx).notify(id, n)
            true
        } catch (e: SecurityException) {
            false
        }
    }

    fun cancel(ctx: Context, chatId: String) {
        NotificationManagerCompat.from(ctx).cancel(7100 + (chatId.hashCode() and 0x3ff))
    }
}
