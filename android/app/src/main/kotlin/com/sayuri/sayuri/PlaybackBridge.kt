package com.sayuri.sayuri

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/**
 * The bridge between Android's media surfaces (notification, Android Auto/Wear,
 * Bluetooth, the home-screen widget) and the Flutter player.
 *
 * Kotlin commands travel to Dart on [channel]; Dart pushes metadata and
 * playback state back into [PlaybackService], which owns the MediaSession.
 */
object PlaybackBridge {
    var channel: MethodChannel? = null
    var activity: WeakReference<Activity>? = null

    private val main = Handler(Looper.getMainLooper())

    fun send(action: String, argument: Any? = null) {
        main.post {
            channel?.invokeMethod(
                "command",
                mapOf("action" to action, "argument" to argument),
            )
        }
    }

    fun requestLibrary() {
        main.post { channel?.invokeMethod("requestLibrary", null) }
    }

    /** False once the activity (and with it the Flutter engine) is gone. */
    val isConnected: Boolean get() = channel != null

    /** Opens Sayuri from outside an activity, such as a widget tap. */
    fun launchIntent(context: Context): Intent =
        Intent(context, MainActivity::class.java).addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP,
        )

    fun pendingIntent(context: Context, action: String, code: Int): PendingIntent {
        val intent = Intent(context, PlaybackService::class.java)
            .setAction("com.sayuri.action.$action")
        return PendingIntent.getService(
            context,
            code,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun openAppIntent(context: Context): PendingIntent {
        val intent = launchIntent(context)
        return PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
