package com.loctandev.sakuraguitar.feature.learn

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.loctandev.sakuraguitar.MainActivity
import com.loctandev.sakuraguitar.R
import com.loctandev.sakuraguitar.ui.localized
import java.util.Calendar

/** Stores a daily local reminder as minutes after midnight in the device's current timezone. */
object PracticeReminder {
    private const val PREFS = "practice_reminder"
    private const val KEY_MINUTES = "minutes_after_midnight"
    private const val REQUEST_CODE = 2701
    private const val CHANNEL_ID = "daily_practice"

    /** Set a daily reminder. Pass null to disable it. Valid times are 0 through 1439. */
    fun set(context: Context, minutes: Int?) {
        require(minutes == null || minutes in 0..1439) { "minutes must be a local time from 0 to 1439" }
        val appContext = context.applicationContext
        appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().apply {
            if (minutes == null) remove(KEY_MINUTES) else putInt(KEY_MINUTES, minutes)
        }.apply()
        if (minutes == null) cancel(appContext) else schedule(appContext, minutes)
    }

    /** Returns minutes after midnight, or null when reminders are disabled. */
    fun minutes(context: Context): Int? = context.applicationContext
        .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        .takeIf { it.contains(KEY_MINUTES) }
        ?.getInt(KEY_MINUTES, 0)

    internal fun schedule(context: Context, minutes: Int) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        manager.setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP,
            nextTriggerAt(minutes),
            alarmPendingIntent(context)
        )
    }

    internal fun cancel(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        manager.cancel(alarmPendingIntent(context))
    }

    private fun alarmPendingIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        REQUEST_CODE,
        Intent(context, PracticeReminderAlarmReceiver::class.java).setAction(ACTION_REMIND),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    private fun nextTriggerAt(minutes: Int): Long {
        val now = Calendar.getInstance()
        val trigger = (now.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, minutes / 60)
            set(Calendar.MINUTE, minutes % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= now.timeInMillis) add(Calendar.DAY_OF_YEAR, 1)
        }
        return trigger.timeInMillis
    }

    internal fun showNotification(context: Context) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    localized("Nhắc luyện tập", "Practice reminders"),
                    NotificationManager.IMPORTANCE_DEFAULT
                )
            )
        }
        val openApp = PendingIntent.getActivity(
            context,
            REQUEST_CODE,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_sakura_guitar)
            .setContentTitle(localized("Giờ tập đàn", "Time to practice"))
            .setContentText(localized("Dành vài phút cho cây đàn hôm nay.", "Spend a few minutes with your guitar today."))
            .setContentIntent(openApp)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(REQUEST_CODE, notification)
        } catch (_: SecurityException) {
            // Android 13+ may deny notification access. The scheduled alarm remains harmless.
        }
    }

    internal const val ACTION_REMIND = "com.loctandev.sakuraguitar.action.PRACTICE_REMINDER"
}

class PracticeReminderAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == PracticeReminder.ACTION_REMIND) {
            val minutes = PracticeReminder.minutes(context) ?: return
            PracticeReminder.showNotification(context)
            PracticeReminder.schedule(context, minutes)
        }
    }
}

class PracticeReminderSystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                PracticeReminder.minutes(context)?.let { PracticeReminder.schedule(context, it) }
            }
        }
    }
}
