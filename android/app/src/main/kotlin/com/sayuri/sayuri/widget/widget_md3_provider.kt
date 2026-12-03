package com.sayuri.sayuri.widget

import android.content.Context
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.PlaybackStateCompat
import com.sayuri.sayuri.R

/** Widget style: MD3 (Material Design 3) */
class WidgetMd3Provider : BaseSayuriWidgetProvider(
    layoutResId = R.layout.widget_md3,
    hasArtwork = true,
    actionToggle = ACTION_TOGGLE,
    actionPlay = ACTION_PLAY,
    actionPause = ACTION_PAUSE,
    actionNext = ACTION_NEXT,
    actionPrevious = ACTION_PREVIOUS,
) {
    companion object {
        const val ACTION_TOGGLE = "com.sayuri.widget.TOGGLE_MD3"
        const val ACTION_PLAY = "com.sayuri.widget.PLAY_MD3"
        const val ACTION_PAUSE = "com.sayuri.widget.PAUSE_MD3"
        const val ACTION_NEXT = "com.sayuri.widget.NEXT_MD3"
        const val ACTION_PREVIOUS = "com.sayuri.widget.PREVIOUS_MD3"

        fun updateAll(
            context: Context,
            metadata: MediaMetadataCompat?,
            state: PlaybackStateCompat?,
        ) = updateProvider(context, WidgetMd3Provider(), metadata, state)
    }
}
