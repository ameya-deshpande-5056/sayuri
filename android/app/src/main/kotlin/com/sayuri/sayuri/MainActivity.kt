package com.sayuri.sayuri

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import android.support.v4.media.MediaDescriptionCompat
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.PlaybackStateCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/**
 * The single Sayuri activity.
 *
 * Incoming intents (audio files opened from other apps, the media button
 * broadcast and launcher shortcuts) are translated into a GoRouter location so
 * the Flutter side opens the right screen. It also wires the Flutter player to
 * [PlaybackService], which owns the MediaSession for the notification,
 * Bluetooth, Android Auto and Wear OS.
 */
class MainActivity : FlutterActivity() {
    private var pendingPermissionResult: MethodChannel.Result? = null

    // State arrives on every position tick, so the cover is decoded once per
    // track rather than on every update.
    private var artworkPath: String? = null
    private var artwork: Bitmap? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.sayuri/playback",
        )
        PlaybackBridge.channel = channel
        PlaybackBridge.activity = WeakReference(this)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "state" -> {
                    pushState(call)
                    result.success(null)
                }
                "library" -> {
                    pushLibrary(call)
                    result.success(null)
                }
                "requestStoragePermission" -> {
                    requestAudioPermission(result)
                }
                else -> result.notImplemented()
            }
        }
        // Start the MediaBrowserService so Android Auto, Wear, Bluetooth and
        // the media notification have a live session from app start.
        startService(Intent(this, PlaybackService::class.java))
    }

    private fun pushState(call: io.flutter.plugin.common.MethodCall) {
        val title = call.argument<String>("title") ?: ""
        val artist = call.argument<String>("artist") ?: ""
        val album = call.argument<String>("album") ?: ""
        val duration = call.argument<Number>("durationMs")?.toLong() ?: 0L
        val position = call.argument<Number>("positionMs")?.toLong() ?: 0L
        val playing = call.argument<Boolean>("playing") ?: false
        val builder = MediaMetadataCompat.Builder()
            .putString(MediaMetadataCompat.METADATA_KEY_TITLE, title)
            .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, artist)
            .putString(MediaMetadataCompat.METADATA_KEY_ALBUM, album)
            .putLong(MediaMetadataCompat.METADATA_KEY_DURATION, duration)
        // The widget and notification show the track's own cover; the launcher
        // icon is only the fallback when a file has no artwork.
        artworkFor(call.argument<String>("artworkPath"))?.let {
            builder.putBitmap(MediaMetadataCompat.METADATA_KEY_ALBUM_ART, it)
        }
        val metadata = builder.build()
        val state = PlaybackStateCompat.Builder()
            .setActions(ACTIONS)
            .setState(
                if (playing) PlaybackStateCompat.STATE_PLAYING
                else PlaybackStateCompat.STATE_PAUSED,
                position,
                if (playing) 1f else 0f,
            )
            .build()
        PlaybackService.instance?.update(state, metadata)
    }

    /** Decodes [path] once, capped so a RemoteViews update stays small. */
    private fun artworkFor(path: String?): Bitmap? {
        if (path.isNullOrEmpty()) {
            artworkPath = null
            artwork = null
            return null
        }
        if (path == artworkPath) return artwork
        artworkPath = path
        artwork = runCatching {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, bounds)
            var sample = 1
            while (bounds.outWidth / sample > 256 || bounds.outHeight / sample > 256) {
                sample *= 2
            }
            BitmapFactory.decodeFile(
                path,
                BitmapFactory.Options().apply { inSampleSize = sample },
            )
        }.getOrNull()
        return artwork
    }

    private fun pushLibrary(call: io.flutter.plugin.common.MethodCall) {
        val raw = call.argument<List<Map<String, Any?>>>("items") ?: emptyList()
        val items = raw.map { entry ->
            MediaDescriptionCompat.Builder()
                .setMediaId(entry["id"] as String? ?: "")
                .setTitle(entry["title"] as String?)
                .setSubtitle(entry["artist"] as String?)
                .setDescription(entry["album"] as String?)
                .build()
        }
        PlaybackService.instance?.updateLibrary(items)
    }

    override fun getInitialRoute(): String {
        val action = intent?.action
        val data: Uri? = intent?.data
        return when {
            action == Intent.ACTION_VIEW && data != null -> {
                val scheme = data.scheme ?: ""
                if (scheme == "file" || scheme == "content") {
                    "/external?path=" + Uri.encode(data.toString())
                } else {
                    "/home"
                }
            }
            action == ACTION_SEARCH -> "/songs"
            action == ACTION_SHUFFLE -> "/home"
            action == ACTION_FAVORITES -> "/playlist?id=-1"
            action == ACTION_MOST_PLAYED -> "/playlist?smart=mostPlayed"
            action == ACTION_MEDIA_PLAY_FROM_SEARCH -> "/songs"
            else -> "/home"
        }
    }

    private fun requestAudioPermission(result: MethodChannel.Result) {
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        if (ContextCompat.checkSelfPermission(this, permission) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, arrayOf(permission), REQUEST_AUDIO_PERMISSION)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_AUDIO_PERMISSION) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    private companion object {
        // MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH, kept as a literal so
        // the class does not need the MediaStore import.
        const val ACTION_MEDIA_PLAY_FROM_SEARCH =
            "android.media.action.MEDIA_PLAY_FROM_SEARCH"
        const val ACTION_SEARCH = "com.sayuri.SEARCH"
        const val ACTION_SHUFFLE = "com.sayuri.SHUFFLE"
        const val ACTION_FAVORITES = "com.sayuri.FAVORITES"
        const val ACTION_MOST_PLAYED = "com.sayuri.MOST_PLAYED"
        const val REQUEST_AUDIO_PERMISSION = 4201

        const val ACTIONS = PlaybackStateCompat.ACTION_PLAY or
            PlaybackStateCompat.ACTION_PAUSE or
            PlaybackStateCompat.ACTION_PLAY_PAUSE or
            PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
            PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
            PlaybackStateCompat.ACTION_SEEK_TO or
            PlaybackStateCompat.ACTION_STOP
    }
}
