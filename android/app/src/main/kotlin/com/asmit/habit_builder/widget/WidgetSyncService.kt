package com.asmit.habit_builder.widget

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Handler
import android.os.Looper
import com.asmit.habit_builder.MainActivity
import com.dexterous.flutterlocalnotifications.FlutterLocalNotificationsPlugin
import com.tekartik.sqflite.SqflitePlugin
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import net.wolverinebeach.flutter_timezone.FlutterTimezonePlugin

/**
 * After a tick on a widget, brings reminders up to date: a finished to-do must
 * not remind any more and the evening nudge must count right. When the app is
 * open it is told to reload; otherwise `syncAfterWidgetTick` in lib/main.dart
 * runs for a moment without any screen.
 */
class WidgetSyncService : JobService() {
    private val handler = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null

    override fun onStartJob(params: JobParameters): Boolean {
        if (MainActivity.notifyWidgetTick()) return false
        // Only the plugins the sync needs, so nothing else starts up.
        val engine = FlutterEngine(applicationContext, null, false)
        this.engine = engine
        engine.plugins.add(SqflitePlugin())
        engine.plugins.add(FlutterLocalNotificationsPlugin())
        engine.plugins.add(FlutterTimezonePlugin())
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { _, result ->
            result.success(null)
            handler.post { finish(params) }
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(
                FlutterInjector.instance().flutterLoader().findAppBundlePath(), "syncAfterWidgetTick",
            ),
        )
        handler.postDelayed({ finish(params) }, TIMEOUT_MS)
        return true
    }

    private fun finish(params: JobParameters) {
        if (engine == null) return
        destroyEngine()
        jobFinished(params, false)
    }

    override fun onStopJob(params: JobParameters): Boolean {
        destroyEngine()
        return true
    }

    private fun destroyEngine() {
        handler.removeCallbacksAndMessages(null)
        engine?.destroy()
        engine = null
    }

    companion object {
        private const val CHANNEL = "habit_builder/widget_sync"
        private const val JOB_ID = 7301
        private const val TIMEOUT_MS = 30_000L

        /** Waits a moment so several quick ticks cause one sync. */
        fun schedule(context: Context) {
            val job = JobInfo.Builder(JOB_ID, ComponentName(context, WidgetSyncService::class.java))
                .setMinimumLatency(1_500)
                .setOverrideDeadline(5_000)
                .build()
            context.getSystemService(JobScheduler::class.java)?.schedule(job)
        }
    }
}
