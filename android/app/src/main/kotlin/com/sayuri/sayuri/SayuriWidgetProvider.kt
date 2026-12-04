package com.sayuri.sayuri

import android.content.Context
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.PlaybackStateCompat
import com.sayuri.sayuri.widget.BaseSayuriWidgetProvider

/**
 * The default now-playing widget.
 *
 * Every Sayuri style shares one RemoteViews implementation; only the layout and
 * the broadcast action names differ, so artwork, transport buttons and the
 * cold-start fallback are fixed in one place ([BaseSayuriWidgetProvider]).
 */
class SayuriWidgetProvider : BaseSayuriWidgetProvider(
    layoutResId = R.layout.sayuri_widget,
    hasArtwork = true,
    actionToggle = ACTION_TOGGLE,
    actionPlay = ACTION_PLAY,
    actionPause = ACTION_PAUSE,
    actionNext = ACTION_NEXT,
    actionPrevious = ACTION_PREVIOUS,
) {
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
        ) = BaseSayuriWidgetProvider.updateProvider(
            context,
            SayuriWidgetProvider(),
            metadata,
            state,
        )
    }
}
