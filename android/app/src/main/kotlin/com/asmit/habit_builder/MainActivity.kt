package com.asmit.habit_builder

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.pm.PackageInfoCompat
import com.asmit.habit_builder.widget.WidgetActions
import com.asmit.habit_builder.widget.WidgetKind
import com.asmit.habit_builder.widget.WidgetUpdater
import com.google.android.play.core.review.ReviewManagerFactory
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Hosts Flutter and answers lib/services/native_bridge.dart. */
class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "habit_builder/native")
            .also { it.setMethodCallHandler(::onCall) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeHabitId(intent)?.let { channel?.invokeMethod("openHabit", it) }
    }

    /** The habit a widget tap asked for. Handed out once. */
    private fun takeHabitId(intent: Intent): Int? {
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        val id = intent.getIntExtra(WidgetActions.EXTRA_HABIT_ID, -1)
        intent.removeExtra(WidgetActions.EXTRA_HABIT_ID)
        return id.takeIf { it >= 0 && !fromHistory }
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "refreshWidgets" -> {
                val app = applicationContext
                WidgetUpdater.inBackground(null) { WidgetUpdater.updateAll(app) }
                result.success(null)
            }
            "pinWidget" -> {
                val kind = WidgetKind.entries.first { it.key == call.argument<String>("kind") }
                result.success(WidgetActions.pin(this, kind, call.argument<Int>("habitId")))
            }
            "takeOpenHabit" -> result.success(takeHabitId(intent))
            "appInfo" -> result.success(appInfo())
            "sendEmail" -> result.success(
                sendEmail(call.argument("to")!!, call.argument("subject")!!, call.argument("body")!!),
            )
            "openStorePage" -> result.success(
                view("market://details?id=$packageName") ||
                    view("https://play.google.com/store/apps/details?id=$packageName"),
            )
            "requestReview" -> requestReview(result)
            else -> result.notImplemented()
        }
    }

    private fun appInfo(): Map<String, Any> {
        val info = packageManager.getPackageInfo(packageName, 0)
        return mapOf(
            "version" to (info.versionName ?: ""),
            "build" to PackageInfoCompat.getLongVersionCode(info),
            "android" to Build.VERSION.RELEASE,
            "phone" to "${Build.MANUFACTURER} ${Build.MODEL}",
        )
    }

    /** Opens the user's email app with the message filled in; they press send. */
    private fun sendEmail(to: String, subject: String, body: String): Boolean = start(
        Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:$to?subject=${Uri.encode(subject)}&body=${Uri.encode(body)}")),
    )

    private fun view(url: String): Boolean = start(Intent(Intent.ACTION_VIEW, Uri.parse(url)))

    private fun start(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    /** True when Play took the request. Play never says if the card was shown. */
    private fun requestReview(result: MethodChannel.Result) {
        val manager = ReviewManagerFactory.create(this)
        manager.requestReviewFlow().addOnCompleteListener { request ->
            if (request.isSuccessful) {
                manager.launchReviewFlow(this, request.result).addOnCompleteListener { result.success(true) }
            } else {
                result.success(false)
            }
        }
    }

    companion object {
        private var channel: MethodChannel? = null

        /** Tells a running app to reload. False when the app isn't running. */
        fun notifyWidgetTick(): Boolean {
            val open = channel ?: return false
            open.invokeMethod("widgetTicked", null)
            return true
        }
    }
}
