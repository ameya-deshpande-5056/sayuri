package com.sayuri.sayuri.widget

import android.content.Context
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.PlaybackStateCompat
import com.sayuri.sayuri.R

/** Widget style: MD2 (Material Design 2) */
class WidgetMd2Provider : BaseSayuriWidgetProvider(
    layoutResId = R.layout.widget_md2,
    hasArtwork = true,
    actionToggle = ACTION_TOGGLE,
    actionPlay = ACTION_PLAY,
    actionPause = ACTION_PAUSE,
    actionNext = ACTION_NEXT,
    actionPrevious = ACTION_PREVIOUS,
) {
    companion object {
        const val ACTION_TOGGLE = "com.sayuri.widget.TOGGLE_MD2"
        const val ACTION_PLAY = "com.sayuri.widget.PLAY_MD2"
        const val ACTION_PAUSE = "com.sayuri.widget.PAUSE_MD2"
        const val ACTION_NEXT = "com.sayuri.widget.NEXT_MD2"
        const val ACTION_PREVIOUS = "com.sayuri.widget.PREVIOUS_MD2"

        fun updateAll(
            context: Context,
            metadata: MediaMetadataCompat?,
            state: PlaybackStateCompat?,
        ) = updateProvider(context, WidgetMd2Provider(), metadata, state)
    }
}
