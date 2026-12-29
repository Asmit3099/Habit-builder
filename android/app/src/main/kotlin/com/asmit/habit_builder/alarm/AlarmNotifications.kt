package com.asmit.habit_builder.alarm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.graphics.drawable.Icon
import android.os.Build
import android.text.format.DateFormat
import com.asmit.habit_builder.R
import com.asmit.habit_builder.widget.WidgetActions
import java.util.Date

/** What an alarm shows in the status bar, on the lock screen and after nobody answered. */
object AlarmNotifications {
    const val RINGING = 7501
    private const val MISSED = 7502
    private const val CHANNEL = "alarms"
    private const val MISSED_CHANNEL = "alarms_missed"

    private fun manager(context: Context) = context.getSystemService(NotificationManager::class.java)

    /** False when the user blocked this app's notifications, or only the alarms. */
    fun areAllowed(context: Context): Boolean {
        val manager = manager(context) ?: return false
        return manager.areNotificationsEnabled() &&
            manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
    }

    /** [alert]: something new rings, so show it on top of the open app again. */
    fun ringing(context: Context, titles: List<String>, canTick: Boolean, alert: Boolean): Notification {
        manager(context)?.createNotificationChannel(
            NotificationChannel(CHANNEL, context.getString(R.string.alarm_channel), NotificationManager.IMPORTANCE_HIGH).apply {
                description = context.getString(R.string.alarm_channel_description)
                // AlarmSound rings and vibrates, until it is stopped.
                setSound(null, null)
                enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            },
        )
        val page = PendingIntent.getActivity(
            context, 0, AlarmActivity.intent(context), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_check)
            .setContentTitle(titles.joinToString(", "))
            .setContentText(context.getString(R.string.alarm_ringing))
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setOnlyAlertOnce(!alert)
            .setContentIntent(page)
            .setFullScreenIntent(page, true)
            // From Android 14 an ongoing notification can be swiped away.
            .setDeleteIntent(Alarms.send(context, Alarms.STOP))
            .addAction(action(context, context.getString(R.string.alarm_stop), Alarms.STOP))
            .addAction(action(context, context.getString(R.string.alarm_snooze, Alarms.SNOOZE_MINUTES), Alarms.SNOOZE))
            .apply {
                if (canTick) addAction(action(context, context.getString(R.string.lock_mark_done), Alarms.DONE))
                // Android may otherwise wait 10 seconds before it shows it.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
                }
            }
            .build()
    }

    private fun action(context: Context, label: String, action: String): Notification.Action =
        Notification.Action.Builder(null as Icon?, label, Alarms.send(context, action)).build()

    fun update(context: Context, notification: Notification) {
        manager(context)?.notify(RINGING, notification)
    }

    fun clear(context: Context) {
        manager(context)?.cancel(RINGING)
    }

    fun missed(context: Context, titles: List<String>, at: Long) {
        val manager = manager(context) ?: return
        manager.createNotificationChannel(
            NotificationChannel(
                MISSED_CHANNEL, context.getString(R.string.alarm_missed_channel), NotificationManager.IMPORTANCE_DEFAULT,
            ),
        )
        val time = DateFormat.getTimeFormat(context).format(Date(at))
        manager.notify(
            MISSED,
            Notification.Builder(context, MISSED_CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_check)
                .setContentTitle(context.getString(R.string.alarm_missed, time))
                .setContentText(titles.joinToString(", "))
                .setCategory(Notification.CATEGORY_REMINDER)
                .setContentIntent(WidgetActions.openApp(context))
                .setAutoCancel(true)
                .build(),
        )
    }
}
