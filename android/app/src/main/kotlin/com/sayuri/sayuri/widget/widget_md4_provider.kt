package com.sayuri.sayuri.widget

import android.content.Context
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.PlaybackStateCompat
import com.sayuri.sayuri.R

/** Widget style: MD4 */
class WidgetMd4Provider : BaseSayuriWidgetProvider(
    layoutResId = R.layout.widget_md4,
    hasArtwork = true,
    actionToggle = ACTION_TOGGLE,
    actionPlay = ACTION_PLAY,
    actionPause = ACTION_PAUSE,
    actionNext = ACTION_NEXT,
    actionPrevious = ACTION_PREVIOUS,
) {
    companion object {
        const val ACTION_TOGGLE = "com.sayuri.widget.TOGGLE_MD4"
        const val ACTION_PLAY = "com.sayuri.widget.PLAY_MD4"
        const val ACTION_PAUSE = "com.sayuri.widget.PAUSE_MD4"
        const val ACTION_NEXT = "com.sayuri.widget.NEXT_MD4"
        const val ACTION_PREVIOUS = "com.sayuri.widget.PREVIOUS_MD4"

        fun updateAll(
            context: Context,
            metadata: MediaMetadataCompat?,
            state: PlaybackStateCompat?,
        ) = updateProvider(context, WidgetMd4Provider(), metadata, state)
    }
}
