package com.sayuri.sayuri

import android.app.NotificationChannel
import android.content.BroadcastReceiver
import android.content.Context
import android.content.IntentFilter
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.support.v4.media.MediaBrowserCompat
import android.support.v4.media.MediaDescriptionCompat
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import androidx.core.app.NotificationCompat
import androidx.media.MediaBrowserServiceCompat
import androidx.media.session.MediaButtonReceiver
import com.sayuri.sayuri.widget.WidgetCardColoredProvider
import com.sayuri.sayuri.widget.WidgetMd2Provider
import com.sayuri.sayuri.widget.WidgetMd3Provider
import com.sayuri.sayuri.widget.WidgetMd4Provider
import com.sayuri.sayuri.widget.WidgetMd5Provider
import com.sayuri.sayuri.widget.WidgetTextProvider
import androidx.media.app.NotificationCompat.MediaStyle

/**
 * The MediaBrowserService behind Android Auto, Wear OS, Bluetooth controls and
 * the media notification.
 *
 * Android Auto and Wear browse the library that Flutter pushes in response to
 * [PlaybackBridge.requestLibrary]; every transport command is forwarded to the
 * single Flutter player, so there is never a second playback path.
 */
class PlaybackService : MediaBrowserServiceCompat() {

    private lateinit var session: MediaSessionCompat
    private var library: List<MediaDescriptionCompat> = emptyList()
    private var widgetSignature: Triple<String?, String?, Boolean>? = null
    private val main = Handler(Looper.getMainLooper())

    /**
     * Auto-play on connect (G40): a headset plug or a Bluetooth audio device
     * becoming available is forwarded to the Flutter player, which decides
     * whether the setting is on and whether to resume.
     */
    private val audioDevices = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>) {
            if (addedDevices.any { it.isSink }) {
                PlaybackBridge.send("headsetConnected")
            }
        }
    }

    private val headsetReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.getIntExtra("state", 0) == 1) {
                PlaybackBridge.send("headsetConnected")
            }
        }
    }

    private val callback = object : MediaSessionCompat.Callback() {
        override fun onPlay() = PlaybackBridge.send("play")
        override fun onPause() = PlaybackBridge.send("pause")
        override fun onSkipToNext() = PlaybackBridge.send("next")
        override fun onSkipToPrevious() = PlaybackBridge.send("previous")
        override fun onSeekTo(pos: Long) = PlaybackBridge.send("seek", pos)
        override fun onStop() = PlaybackBridge.send("pause")
        override fun onPrepare() = PlaybackBridge.send("resume")
        override fun onPlayFromMediaId(mediaId: String?, extras: Bundle?) {
            PlaybackBridge.send("playId", mediaId)
        }
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
        session = MediaSessionCompat(this, "Sayuri").apply {
            setCallback(callback)
            setFlags(MediaSessionCompat.FLAG_HANDLES_MEDIA_BUTTONS or
                MediaSessionCompat.FLAG_HANDLES_TRANSPORT_CONTROLS)
            setMediaButtonReceiver(
                PendingIntent.getBroadcast(
                    this@PlaybackService,
                    0,
                    Intent(Intent.ACTION_MEDIA_BUTTON).setComponent(
                        ComponentName(this@PlaybackService, MediaButtonReceiver::class.java),
                    ),
                    PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            isActive = true
        }
        sessionToken = session.sessionToken
        createChannel()
        runCatching {
            getSystemService(AudioManager::class.java)
                ?.registerAudioDeviceCallback(audioDevices, main)
            registerReceiver(
                headsetReceiver,
                IntentFilter(Intent.ACTION_HEADSET_PLUG),
            )
        }
    }

    override fun onGetRoot(
        clientPackageName: String,
        clientUid: Int,
        rootHints: Bundle?,
    ): BrowserRoot = BrowserRoot(ROOT_ID, null)

    override fun onLoadChildren(
        parentId: String,
        result: Result<List<MediaBrowserCompat.MediaItem>>,
    ) {
        if (parentId != ROOT_ID) {
            result.sendResult(emptyList())
            return
        }
        // Ask Flutter for its library; the answer arrives through
        // updateLibrary() and the next browse refresh.
        PlaybackBridge.requestLibrary()
        result.sendResult(
            library.map {
                MediaBrowserCompat.MediaItem(it, MediaBrowserCompat.MediaItem.FLAG_PLAYABLE)
            },
        )
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        MediaButtonReceiver.handleIntent(session, intent)
        when (intent?.action) {
            ACTION_TOGGLE -> PlaybackBridge.send("toggle")
            ACTION_PLAY -> PlaybackBridge.send("play")
            ACTION_PAUSE -> PlaybackBridge.send("pause")
            ACTION_NEXT -> PlaybackBridge.send("next")
            ACTION_PREVIOUS -> PlaybackBridge.send("previous")
            ACTION_STOP -> PlaybackBridge.send("pause")
        }
        return START_STICKY
    }

    /** Pushes the newest state and metadata into the MediaSession + widget. */
    fun update(state: PlaybackStateCompat, metadata: MediaMetadataCompat?) {
        session.setPlaybackState(state)
        if (metadata != null) {
            // The cover bitmap travels with the metadata, and the player reports
            // position four times a second, so only a real track change is
            // handed to the MediaSession.
            if (metadataChanged(metadata)) session.setMetadata(metadata)
            latestMetadata = metadata
        }
        latestState = state
        updateWidgets(metadata ?: latestMetadata, state)
        if (state.state == PlaybackStateCompat.STATE_PLAYING ||
            state.state == PlaybackStateCompat.STATE_PAUSED
        ) {
            startForeground(NOTIFICATION_ID, buildNotification(state, metadata))
        } else if (state.state == PlaybackStateCompat.STATE_STOPPED) {
            latestMetadata = null
            session.setMetadata(null)
            stopForeground(STOP_FOREGROUND_REMOVE)
            getSystemService(NotificationManager::class.java)?.cancel(NOTIFICATION_ID)
        }
    }

    private fun metadataChanged(next: MediaMetadataCompat): Boolean {
        val current = latestMetadata ?: return true
        fun same(key: String) =
            current.getString(key) == next.getString(key)
        return !same(MediaMetadataCompat.METADATA_KEY_TITLE) ||
            !same(MediaMetadataCompat.METADATA_KEY_ARTIST) ||
            !same(MediaMetadataCompat.METADATA_KEY_ALBUM) ||
            // Identity, not equality: artwork decoding is cached per path.
            current.getBitmap(MediaMetadataCompat.METADATA_KEY_ALBUM_ART) !==
            next.getBitmap(MediaMetadataCompat.METADATA_KEY_ALBUM_ART)
    }

    /**
     * Widgets show no progress, so they only need a redraw when the track or
     * the play state changes — not on every position tick.
     */
    private fun updateWidgets(metadata: MediaMetadataCompat?, state: PlaybackStateCompat) {
        val signature = Triple(
            metadata?.getString(MediaMetadataCompat.METADATA_KEY_TITLE),
            metadata?.getString(MediaMetadataCompat.METADATA_KEY_ARTIST),
            state.state == PlaybackStateCompat.STATE_PLAYING,
        )
        if (signature == widgetSignature) return
        widgetSignature = signature
        SayuriWidgetProvider.updateAll(this, metadata, state)
        WidgetCardColoredProvider.updateAll(this, metadata, state)
        WidgetMd2Provider.updateAll(this, metadata, state)
        WidgetMd3Provider.updateAll(this, metadata, state)
        WidgetMd4Provider.updateAll(this, metadata, state)
        WidgetMd5Provider.updateAll(this, metadata, state)
        WidgetTextProvider.updateAll(this, metadata, state)
    }

    fun updateLibrary(items: List<MediaDescriptionCompat>) {
        library = items
        main.post { session.sendSessionEvent("libraryChanged", null) }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Playback",
                NotificationManager.IMPORTANCE_LOW,
            ).apply { description = "Sayuri playback controls" }
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }

    private fun buildNotification(
        state: PlaybackStateCompat,
        metadata: MediaMetadataCompat?,
    ): android.app.Notification {
        val playing = state.state == PlaybackStateCompat.STATE_PLAYING
        val title = metadata?.getString(MediaMetadataCompat.METADATA_KEY_TITLE) ?: "Sayuri"
        val artist = metadata?.getString(MediaMetadataCompat.METADATA_KEY_ARTIST) ?: ""
        val toggle: PendingIntent =
            if (playing) PlaybackBridge.pendingIntent(this, "pause", 1)
            else PlaybackBridge.pendingIntent(this, "play", 2)
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_sayuri)
            .setContentTitle(title)
            .setContentText(artist)
            .setLargeIcon(metadata?.getBitmap(MediaMetadataCompat.METADATA_KEY_ALBUM_ART))
            .setContentIntent(PlaybackBridge.openAppIntent(this))
            .setOnlyAlertOnce(true)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setStyle(
                MediaStyle()
                    .setMediaSession(session.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2),
            )
            .addAction(
                R.drawable.ic_previous,
                "Previous",
                PlaybackBridge.pendingIntent(this, "previous", 3),
            )
            .addAction(
                if (playing) R.drawable.ic_pause else R.drawable.ic_play,
                if (playing) "Pause" else "Play",
                toggle,
            )
            .addAction(
                R.drawable.ic_next,
                "Next",
                PlaybackBridge.pendingIntent(this, "next", 4),
            )
            .build()
    }

    override fun onDestroy() {
        runCatching {
            getSystemService(AudioManager::class.java)
                ?.unregisterAudioDeviceCallback(audioDevices)
            unregisterReceiver(headsetReceiver)
        }
        session.release()
        instance = null
        super.onDestroy()
    }

    companion object {
        const val ROOT_ID = "sayuri_root"
        const val CHANNEL_ID = "sayuri.playback"
        const val NOTIFICATION_ID = 42
        const val ACTION_TOGGLE = "com.sayuri.action.toggle"
        const val ACTION_PLAY = "com.sayuri.action.play"
        const val ACTION_PAUSE = "com.sayuri.action.pause"
        const val ACTION_NEXT = "com.sayuri.action.next"
        const val ACTION_PREVIOUS = "com.sayuri.action.previous"
        const val ACTION_STOP = "com.sayuri.action.stop"

        var instance: PlaybackService? = null
            private set
        var latestMetadata: MediaMetadataCompat? = null
        var latestState: PlaybackStateCompat? = null
        var latestIsFavorite: Boolean = false
        var latestDominantColor: Int = 0xFF2A2635.toInt()
    }
}
