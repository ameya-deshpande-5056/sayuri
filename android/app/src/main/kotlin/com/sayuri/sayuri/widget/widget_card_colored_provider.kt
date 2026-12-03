package com.sayuri.sayuri.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.PlaybackStateCompat
import android.widget.RemoteViews
import com.sayuri.sayuri.R

/** Widget style: Card Colored */
class WidgetCardColoredProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(
                id,
                widgetViews(context, RemoteViews(context.packageName, R.layout.widget_card_colored))
            )
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            -> PlaybackBridge.send("toggle")
            -> ACTION_PLAY -> PlaybackBridge.send("play")
            -> ACTION_PAUSE -> PlaybackBridge.send("pause")
            -> ACTION_NEXT -> PlaybackBridge.send("next")
            -> ACTION_PREVIOUS -> PlaybackBridge.send("previous")
            else -> super.onReceive(context, intent)
        }
    }

    companion object {
        const val ACTION_TOGGLE = "com.sayuri.widget.TOGGLE_CARD_COLORED"
        const val ACTION_PLAY = "com.sayuri.widget.PLAY_CARD_COLORED"
        const val ACTION_PAUSE = "com.sayuri.widget.PAUSE_CARD_COLORED"
        const val ACTION_NEXT = "com.sayuri.widget.NEXT_CARD_COLORED"
        const val ACTION_PREVIOUS = "com.sayuri.widget.PREVIOUS_CARD_COLORED"

        fun updateAll(
            context: Context,
            metadata: MediaMetadataCompat?,
            state: PlaybackStateCompat?,
        ) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, WidgetCardColoredProvider::class.java),
            )
            for (id in ids) {
                manager.updateAppWidget(id, widgetViews(context, metadata, state))
            }
        }

        private fun widgetViews(
            context: Context,
            metadata: MediaMetadataCompat?,
            state: PlaybackStateCompat?,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_card_colored)
            val title = metadata?.getString(MediaMetadataCompat.METADATA_KEY_TITLE)
                ?: context.getString(R.string.widget_idle)
            val artist = metadata?.getString(MediaMetadataCompat.METADATA_KEY_ARTIST)
                ?: context.getString(R.string.app_name)
            val playing = state?.state == PlaybackStateCompat.STATE_PLAYING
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
                pending(context, ACTION_PAUSE, 1),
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

        private fun pending(context: Context, action: String, code: Int): android.app.PendingIntent {
            val intent = Intent(context, WidgetCardColoredProvider::class.java)
                .setAction(action)
            return android.app.PendingIntent.getBroadcast(
                context,
                code,
                intent,
                android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }
}