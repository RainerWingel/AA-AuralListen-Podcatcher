package io.github.rainerwingel.aurallisten

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build

// The one notification about new episodes (off by default). What it says is
// decided in Dart (lib/data/new_episode_notifier.dart); a new one replaces the
// previous one. See docs/background-search.md.
object NewEpisodesNotification {
    const val CHANNEL = "aurallisten/notifications"
    const val PERMISSION_REQUEST = 2001
    private const val CATEGORY = "io.github.rainerwingel.aurallisten.new_episodes"
    private const val ID = 2001 // audio_service uses 1124

    fun show(context: Context, message: Map<*, *>) {
        if (!isAllowed(context)) return
        val manager = manager(context)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // Silent, since searches also run at night; the user can change
            // that in the Android settings. Again each time: new language.
            manager.createNotificationChannel(
                NotificationChannel(
                    CATEGORY,
                    message["channel"] as? String ?: "",
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
            Notification.Builder(context, CATEGORY)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
        }
        val lines = (message["lines"] as? List<*>).orEmpty().filterIsInstance<String>()
        val text = message["text"] as? String
        builder
            .setSmallIcon(R.drawable.ic_stat_podcast)
            .setContentTitle(message["title"] as? String)
            .setContentText(text)
            .setAutoCancel(true)
        if (lines.size > 1) {
            val style = Notification.InboxStyle()
            lines.forEach { style.addLine(it) }
            (message["more"] as? String)?.let { style.setSummaryText(it) }
            builder.setStyle(style)
        } else {
            builder.setStyle(Notification.BigTextStyle().bigText(text))
        }
        context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
            builder.setContentIntent(
                PendingIntent.getActivity(context, ID, it, PendingIntent.FLAG_IMMUTABLE),
            )
        }
        manager.notify(ID, builder.build())
    }

    fun isShowing(context: Context): Boolean =
        manager(context).activeNotifications.any { it.id == ID }

    // The app is open: everything in it counts as seen.
    fun cancel(context: Context) = manager(context).cancel(ID)

    // False if the permission is missing or the user switched off all
    // notifications of the app or this category.
    fun isAllowed(context: Context): Boolean {
        val manager = manager(context)
        if (!manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            manager.getNotificationChannel(CATEGORY)?.importance !=
            NotificationManager.IMPORTANCE_NONE
    }

    // Android 13+ asks the user (at most twice, then it refuses by itself).
    // False: nothing to ask, the current state counts.
    fun requestPermission(activity: Activity): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return false
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) {
            return false
        }
        activity.requestPermissions(arrayOf(permission), PERMISSION_REQUEST)
        return true
    }

    private fun manager(context: Context) =
        context.getSystemService(NotificationManager::class.java)
}
