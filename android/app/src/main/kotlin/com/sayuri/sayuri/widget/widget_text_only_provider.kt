package com.sayuri.sayuri.widget

import android.content.Context
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.PlaybackStateCompat
import com.sayuri.sayuri.R

/** Widget style: Text-only (no artwork) */
class WidgetTextProvider : BaseSayuriWidgetProvider(
    layoutResId = R.layout.widget_text_only,
    hasArtwork = false,
    actionToggle = ACTION_TOGGLE,
    actionPlay = ACTION_PLAY,
    actionPause = ACTION_PAUSE,
    actionNext = ACTION_NEXT,
    actionPrevious = ACTION_PREVIOUS,
) {
    companion object {
        const val ACTION_TOGGLE = "com.sayuri.widget.TOGGLE_TEXT"
        const val ACTION_PLAY = "com.sayuri.widget.PLAY_TEXT"
        const val ACTION_PAUSE = "com.sayuri.widget.PAUSE_TEXT"
        const val ACTION_NEXT = "com.sayuri.widget.NEXT_TEXT"
        const val ACTION_PREVIOUS = "com.sayuri.widget.PREVIOUS_TEXT"

        fun updateAll(
            context: Context,
            metadata: MediaMetadataCompat?,
            state: PlaybackStateCompat?,
        ) = updateProvider(context, WidgetTextProvider(), metadata, state)
    }
}
