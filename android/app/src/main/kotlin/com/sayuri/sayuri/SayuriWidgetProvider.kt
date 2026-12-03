package com.sayuri.sayuri

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.PlaybackStateCompat
import android.widget.RemoteViews

/**
 * The home-screen now-playing widget.
 *
 * Buttons broadcast to this provider, which forwards them to the single Flutter
 * player through [PlaybackBridge]; the service refreshes the widget whenever the
 * player changes state.
 */
class SayuriWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(
                id,
                views(context, PlaybackService.latestMetadata, PlaybackService.latestState),
            )
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_TOGGLE -> PlaybackBridge.send("toggle")
            ACTION_PLAY -> PlaybackBridge.send("play")
            ACTION_PAUSE -> PlaybackBridge.send("pause")
            ACTION_NEXT -> PlaybackBridge.send("next")
            ACTION_PREVIOUS -> PlaybackBridge.send("previous")
            else -> super.onReceive(context, intent)
        }
    }

    companion object {
        const val ACTION_TOGGLE = "com.sayuri.widget.TOGGLE"
        const val ACTION_PLAY = "com.sayuri.widget.PLAY"
        const val ACTION_PAUSE = "com.sayuri.widget.PAUSE"
        const val ACTION_NEXT = "com.sayuri.widget.NEXT"
        const val ACTION_PREVIOUS = "com.sayuri.widget.PREVIOUS"

        fun updateAll(
            context: Context,
            metadata: MediaMetadataCompat?,
            state: PlaybackStateCompat?,
        ) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, SayuriWidgetProvider::class.java),
            )
            for (id in ids) {
                manager.updateAppWidget(id, views(context, metadata, state))
            }
        }

        private fun pending(context: Context, action: String, code: Int): PendingIntent {
            val intent = Intent(context, SayuriWidgetProvider::class.java)
                .setAction(action)
            return PendingIntent.getBroadcast(
                context,
                code,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun views(
            context: Context,
            metadata: MediaMetadataCompat?,
            state: PlaybackStateCompat?,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.sayuri_widget)
            val title = metadata?.getString(MediaMetadataCompat.METADATA_KEY_TITLE)
                ?: context.getString(R.string.widget_idle)
            val artist = metadata?.getString(MediaMetadataCompat.METADATA_KEY_ARTIST)
                ?: context.getString(R.string.app_name)
            val playing =
                state?.state == PlaybackStateCompat.STATE_PLAYING
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_artist, artist)
            views.setImageViewResource(
                R.id.widget_artwork,
                R.mipmap.ic_launcher,
            )
            views.setImageViewResource(
                R.id.widget_play,
                if (playing) R.drawable.ic_pause else R.drawable.ic_play,
            )
            views.setOnClickPendingIntent(
                R.id.widget_play,
                pending(
                    context,
                    if (playing) ACTION_PAUSE else ACTION_PLAY,
                    1,
                ),
            )
            views.setOnClickPendingIntent(
                R.id.widget_previous,
                pending(context, ACTION_PREVIOUS, 2),
            )
            views.setOnClickPendingIntent(
                R.id.widget_next,
                pending(context, ACTION_NEXT, 3),
            )
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PlaybackBridge.openAppIntent(context),
            )
            return views
        }
    }
}
