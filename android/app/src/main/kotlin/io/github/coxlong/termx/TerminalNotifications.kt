package io.github.coxlong.termx

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import java.util.concurrent.atomic.AtomicInteger

internal class TerminalNotifications(private val context: Context) {
    companion object {
        const val OPEN_SESSION = "io.github.coxlong.termx.OPEN_TERMINAL_SESSION"
        private const val PROGRESS_CHANNEL = "termx_task_progress"
        private const val ALERT_CHANNEL = "termx_task_alerts"
        private const val PROGRESS_ID = 4110
        private const val PROGRESS_TIMEOUT = 120_000L
        // Public SDK constant from API 36.1. TermX compiles against API 36.
        private const val REQUEST_PROMOTION = "android.requestPromotedOngoing"
        private val alertIds = AtomicInteger(4111)
    }

    private val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    fun showProgress(
        tabId: String,
        title: String,
        text: String,
        publicText: String,
        startedAt: Long,
        progress: Int?,
        running: Boolean,
    ) {
        if (!canNotify()) return
        ensureChannel(PROGRESS_CHANNEL)
        val builder = createBuilder(PROGRESS_CHANNEL, tabId, title, text, publicText)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setWhen(startedAt)
            .setShowWhen(running)
            .setUsesChronometer(running)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder.setTimeoutAfter(PROGRESS_TIMEOUT)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA) {
            val style = if (progress != null) Notification.ProgressStyle().setProgress(progress)
            else if (running) Notification.ProgressStyle().setProgressIndeterminate(true)
            else Notification.BigTextStyle().bigText(text)
            builder.setStyle(style)
            builder.addExtras(Bundle().apply { putBoolean(REQUEST_PROMOTION, true) })
            progress?.let { builder.setShortCriticalText("${it}%") }
        } else {
            builder.setProgress(100, progress ?: 0, progress == null && running)
        }
        manager.notify(PROGRESS_ID, builder.build())
    }

    fun clearProgress() = manager.cancel(PROGRESS_ID)

    fun showAlert(tabId: String, title: String, text: String, publicText: String) {
        if (!canNotify()) return
        ensureChannel(ALERT_CHANNEL)
        val notification = createBuilder(ALERT_CHANNEL, tabId, title, text, publicText)
            .setCategory(Notification.CATEGORY_STATUS)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .build()
        manager.notify(tabId, alertIds.getAndIncrement(), notification)
    }

    private fun canNotify(): Boolean =
        (Build.VERSION.SDK_INT < 33 ||
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) &&
        manager.areNotificationsEnabled()

    private fun ensureChannel(id: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            manager.getNotificationChannel(id) != null) return
        val progress = id == PROGRESS_CHANNEL
        val label = context.getString(
            if (progress) R.string.terminal_progress_channel else R.string.terminal_alert_channel,
        )
        manager.createNotificationChannel(
            NotificationChannel(id, label, NotificationManager.IMPORTANCE_DEFAULT).apply {
                if (progress) {
                    setSound(null, null)
                    enableVibration(false)
                    setShowBadge(false)
                }
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            },
        )
    }

    @Suppress("DEPRECATION")
    private fun builder(channel: String): Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(context, channel)
        else Notification.Builder(context)

    private fun createBuilder(
        channel: String,
        tabId: String,
        title: String,
        text: String,
        publicText: String,
    ): Notification.Builder {
        val smallIcon = if (channel == PROGRESS_CHANNEL) R.drawable.ic_terminal_progress
        else R.mipmap.ic_launcher
        val intent = Intent(context, MainActivity::class.java).apply {
            action = OPEN_SESSION
            data = Uri.Builder().scheme("termx").authority("terminal").appendPath(tabId).build()
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val pending = PendingIntent.getActivity(
            context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val publicVersion = builder(channel)
            .setSmallIcon(smallIcon)
            .setContentTitle("TermX")
            .setContentText(publicText)
            .build()
        return builder(channel)
            .setSmallIcon(smallIcon)
            .setContentTitle(title)
            .setContentText(text)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion)
            .setContentIntent(pending)
    }
}
