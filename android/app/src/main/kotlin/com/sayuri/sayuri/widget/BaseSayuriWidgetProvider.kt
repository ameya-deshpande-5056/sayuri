package com.sayuri.sayuri.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.PlaybackStateCompat
import android.widget.RemoteViews
import com.sayuri.sayuri.PlaybackBridge
import com.sayuri.sayuri.PlaybackService
import com.sayuri.sayuri.R

/** Shared RemoteViews wiring for all Sayuri home-screen widget variants. */
abstract class BaseSayuriWidgetProvider(
    private val layoutResId: Int,
    private val hasArtwork: Boolean = true,
    private val actionToggle: String,
    private val actionPlay: String,
    private val actionPause: String,
    private val actionNext: String,
    private val actionPrevious: String,
) : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val views = buildViews(
            context,
            PlaybackService.latestMetadata,
            PlaybackService.latestState,
        )
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val command = when (intent.action) {
            actionToggle -> "toggle"
            actionPlay -> "play"
            actionPause -> "pause"
            actionNext -> "next"
            actionPrevious -> "previous"
            else -> null
        }
        if (command == null) {
            super.onReceive(context, intent)
            return
        }
        // The Flutter engine only exists while the app process is alive, and a
        // widget tap is often the only user gesture a killed app gets. Opening
        // the app beats a broadcast that lands nowhere.
        if (PlaybackBridge.isConnected) {
            PlaybackBridge.send(command)
        } else {
            context.startActivity(PlaybackBridge.launchIntent(context))
        }
    }

    protected fun buildViews(
        context: Context,
        metadata: MediaMetadataCompat?,
        state: PlaybackStateCompat?,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, layoutResId)
        val title = metadata?.getString(MediaMetadataCompat.METADATA_KEY_TITLE)
            ?: context.getString(R.string.widget_idle)
        val artist = metadata?.getString(MediaMetadataCompat.METADATA_KEY_ARTIST)
            ?: context.getString(R.string.app_name)
        val playing = state?.state == PlaybackStateCompat.STATE_PLAYING

        views.setTextViewText(R.id.widget_title, title)
        views.setTextViewText(R.id.widget_artist, artist)
        if (hasArtwork) {
            val artwork = metadata?.getBitmap(MediaMetadataCompat.METADATA_KEY_ALBUM_ART)
            if (artwork != null) {
                views.setImageViewBitmap(R.id.widget_artwork, artwork)
            } else {
                views.setImageViewResource(R.id.widget_artwork, R.mipmap.ic_launcher)
            }
        }
        views.setImageViewResource(
            R.id.widget_play,
            if (playing) R.drawable.ic_pause else R.drawable.ic_play,
        )
        views.setOnClickPendingIntent(
            R.id.widget_play,
            pending(context, if (playing) actionPause else actionPlay, 1),
        )
        views.setOnClickPendingIntent(
            R.id.widget_previous,
            pending(context, actionPrevious, 2),
        )
        views.setOnClickPendingIntent(
            R.id.widget_next,
            pending(context, actionNext, 3),
        )
        views.setOnClickPendingIntent(
            R.id.widget_root,
            PlaybackBridge.openAppIntent(context),
        )
        // One announcement for the whole widget on TalkBack, matching what the
        // row shows instead of reading three separate nodes.
        views.setContentDescription(R.id.widget_root, "$title, $artist")
        return views
    }

    private fun pending(context: Context, action: String, code: Int): PendingIntent {
        val intent = Intent(context, this::class.java).setAction(action)
        return PendingIntent.getBroadcast(
            context,
            code,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    companion object {
        fun updateProvider(
            context: Context,
            provider: BaseSayuriWidgetProvider,
            metadata: MediaMetadataCompat?,
            state: PlaybackStateCompat?,
        ) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, provider::class.java),
            )
            if (ids.isEmpty()) return
            val views = provider.buildViews(context, metadata, state)
            for (id in ids) {
                manager.updateAppWidget(id, views)
            }
        }
    }
}
