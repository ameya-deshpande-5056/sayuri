package com.sayuri.sayuri

import android.Manifest
import android.app.Activity
import android.app.RecoverableSecurityException
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ContentUris
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.DocumentsContract
import android.provider.MediaStore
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
    private var pendingWriteResult: MethodChannel.Result? = null
    private var pendingWriteUri: Uri? = null
    private var pendingWriteTempPath: String? = null
    private var pendingDeleteResult: MethodChannel.Result? = null
    private var pendingDeleteUri: Uri? = null
    private var pendingBatchDeleteResult: MethodChannel.Result? = null
    private var pendingBatchDeleteCount: Int = 0
    private var pendingBatchDeleteIndices: List<Int> = emptyList()
    private var pendingBatchDeleteResults: BooleanArray? = null
    private var pendingDirectoryPickResult: MethodChannel.Result? = null
    private var volumeReceiver: BroadcastReceiver? = null
    private var volumeObserver: android.database.ContentObserver? = null
    private var lastPushedSystemVolume: Double = -1.0

    // G39: the lock-screen/notification cover can be hidden or blurred.
    private var showArtwork = true
    private var blurArtwork = false

    // State arrives on every position tick, so the cover, blur and dominant
    // colour are computed once per track rather than on every update.
    private var artworkPath: String? = null
    private var artwork: Bitmap? = null
    private var processedArtworkKey: String? = null
    private var processedArtwork: Bitmap? = null
    private var processedDominantColor: Int = 0xFF2A2635.toInt()
    private var pendingHandoff: Map<String, Any?>? = null
    private var lastNotificationPermissionGranted: Boolean = false

    private fun hasNotificationPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED

    private fun ensurePlaybackServiceStarted(playing: Boolean) {
        val intent = Intent(this, PlaybackService::class.java)
        try {
            if (playing) {
                ContextCompat.startForegroundService(this, intent)
            } else {
                startService(intent)
            }
        } catch (_: RuntimeException) {
            runCatching { startService(intent) }
        }
    }

    override fun finish() {
        // Move to background instead of destroying the FlutterEngine on back-swipe;
        // keeps playback alive and avoids media-kit#1477 FFI callback-after-delete.
        moveTaskToBack(true)
    }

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
                "scanMediaStore" -> {
                    val artworkDir = call.argument<String>("artworkDir")
                    MediaStoreScanner.scan(applicationContext, artworkDir, result)
                }
                "resolveSongArtwork" -> {
                    val songId = (call.argument<Number>("songId"))?.toLong() ?: -1L
                    val albumId = (call.argument<Number>("albumId"))?.toLong() ?: -1L
                    val songPath = call.argument<String>("songPath") ?: ""
                    val artworkDir = call.argument<String>("artworkDir")
                    MediaStoreScanner.resolveArtworkAsync(
                        applicationContext,
                        songId,
                        albumId,
                        songPath,
                        artworkDir,
                        result,
                    )
                }
                "displayOptions" -> {
                    showArtwork = call.argument<Boolean>("showArtwork") ?: true
                    blurArtwork = call.argument<Boolean>("blurArtwork") ?: false
                    artwork = null
                    artworkPath = null
                    processedArtworkKey = null
                    processedArtwork = null
                    result.success(null)
                }
                "deleteMediaFile" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrEmpty()) {
                        result.error("invalid_args", "Missing path", null)
                    } else {
                        deleteMediaFile(path, result)
                    }
                }
                "deleteMediaFiles" -> {
                    val paths = call.argument<List<String>>("paths") ?: emptyList()
                    deleteMediaFiles(paths, result)
                }
                "queryPlaylists" -> {
                    result.success(queryPlaylists())
                }
                "isWifiConnected" -> {
                    // Used by the "Only Wi-Fi" metadata-download mode (G44).
                    val manager = getSystemService(ConnectivityManager::class.java)
                    val network = manager?.activeNetwork
                    val caps = network?.let { manager.getNetworkCapabilities(it) }
                    result.success(
                        caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true ||
                            caps?.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) == true,
                    )
                }
                "requestPinWidget" -> {
                    val style = call.argument<String>("style") ?: ""
                    result.success(requestPinWidget(style))
                }
                "moveTaskToBack" -> {
                    moveTaskToBack(true)
                    result.success(null)
                }
                "writeMediaStoreFile" -> {
                    val path = call.argument<String>("path")
                    val tempPath = call.argument<String>("tempPath")
                    if (path.isNullOrEmpty() || tempPath.isNullOrEmpty()) {
                        result.error("invalid_args", "Missing path or tempPath", null)
                    } else {
                        writeMediaStoreFile(path, tempPath, result)
                    }
                }
                "consumePendingHandoff" -> {
                    result.success(pendingHandoff)
                    pendingHandoff = null
                }
                "pickDirectoryTree" -> {
                    pickDirectoryTree(result)
                }
                "getSystemVolume" -> {
                    result.success(currentSystemVolume())
                }
                "setSystemVolume" -> {
                    val vol = (call.argument<Number>("volume"))?.toDouble() ?: 1.0
                    setSystemVolume(vol)
                    result.success(currentSystemVolume())
                }
                else -> result.notImplemented()
            }
        }
        extractHandoff(intent)?.let { pendingHandoff = it }
        lastNotificationPermissionGranted = hasNotificationPermission()
        // Start the MediaBrowserService so Android Auto, Wear, Bluetooth and
        // the media notification have a live session from app start.
        ensurePlaybackServiceStarted(playing = false)
        registerVolumeReceiver()
    }

    private fun pushState(call: io.flutter.plugin.common.MethodCall) {
        val title = call.argument<String>("title") ?: ""
        val hasSong = call.argument<Boolean>("hasSong") ?: title.isNotEmpty()
        if (!hasSong) {
            artworkPath = null
            artwork = null
            processedArtworkKey = null
            processedArtwork = null
            processedDominantColor = 0xFF2A2635.toInt()
            PlaybackService.latestIsFavorite = false
            val stopped = PlaybackStateCompat.Builder()
                .setActions(ACTIONS)
                .setState(PlaybackStateCompat.STATE_STOPPED, 0L, 0f)
                .build()
            val service = PlaybackService.instance
            if (service != null) {
                service.update(stopped, null)
            } else {
                PlaybackService.pendingInitialState = stopped
                PlaybackService.pendingInitialMetadata = null
            }
            return
        }
        val artist = call.argument<String>("artist") ?: ""
        val album = call.argument<String>("album") ?: ""
        val duration = call.argument<Number>("durationMs")?.toLong() ?: 0L
        val position = call.argument<Number>("positionMs")?.toLong() ?: 0L
        val playing = call.argument<Boolean>("playing") ?: false
        val isFavorite = call.argument<Boolean>("isFavorite") ?: false
        val builder = MediaMetadataCompat.Builder()
            .putString(MediaMetadataCompat.METADATA_KEY_TITLE, title)
            .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, artist)
            .putString(MediaMetadataCompat.METADATA_KEY_ALBUM, album)
            .putLong(MediaMetadataCompat.METADATA_KEY_DURATION, duration)
        // The widget and notification show the track's own cover; the launcher
        // icon is only the fallback when a file has no artwork.
        val artPathArg = call.argument<String>("artworkPath")
        val songPathArg = call.argument<String>("songPath")
        val coverKey = if (showArtwork) {
            val baseKey = artPathArg?.takeIf { it.isNotEmpty() }
                ?: songPathArg?.takeIf { it.isNotEmpty() }
            baseKey?.let { "$it|blur=$blurArtwork" }
        } else {
            null
        }
        val cover: Bitmap?
        val dominantColor: Int
        if (!showArtwork) {
            artworkPath = null
            artwork = null
            processedArtworkKey = null
            processedArtwork = null
            processedDominantColor = 0xFF2A2635.toInt()
            cover = null
            dominantColor = 0xFF2A2635.toInt()
        } else if (coverKey != null && coverKey == processedArtworkKey) {
            cover = processedArtwork
            dominantColor = processedDominantColor
        } else {
            val raw = artworkFor(artPathArg, songPathArg)
            cover = raw?.let { if (blurArtwork) blurred(it) else it }
            dominantColor = extractDominantColor(cover)
            processedArtworkKey = coverKey
            processedArtwork = cover
            processedDominantColor = dominantColor
        }
        val effectiveCover = cover ?: if (showArtwork) fallbackNotificationArtwork() else null
        effectiveCover?.let {
            builder.putBitmap(MediaMetadataCompat.METADATA_KEY_ALBUM_ART, it)
            builder.putBitmap(MediaMetadataCompat.METADATA_KEY_ART, it)
        }
        PlaybackService.latestIsFavorite = isFavorite
        PlaybackService.latestDominantColor = dominantColor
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
        val service = PlaybackService.instance
        if (service != null) {
            service.update(state, metadata)
        } else {
            PlaybackService.pendingInitialState = state
            PlaybackService.pendingInitialMetadata = metadata
            // Restart PlaybackService if the OS killed it mid-session so the
            // persistent notification returns instead of staying lost.
            ensurePlaybackServiceStarted(playing = playing)
        }
    }

    /** Decodes [path] (or embedded/folder art from [songPath]) once, capped at 512 px. */
    private fun artworkFor(path: String?, songPath: String? = null): Bitmap? {
        val cacheKey = path?.takeIf { it.isNotEmpty() } ?: songPath?.takeIf { it.isNotEmpty() }
        if (cacheKey == null) {
            artworkPath = null
            artwork = null
            return null
        }
        if (cacheKey == artworkPath && artwork != null) return artwork
        artworkPath = cacheKey
        artwork = if (!path.isNullOrEmpty()) {
            decodeSampledFile(path)
        } else {
            null
        } ?: if (!songPath.isNullOrEmpty()) {
            decodeEmbeddedArtwork(songPath) ?: decodeFolderArtwork(songPath)
        } else {
            null
        }
        return artwork
    }

    private var cachedFallbackArtwork: Bitmap? = null

    private fun fallbackNotificationArtwork(): Bitmap? {
        cachedFallbackArtwork?.let { return it }
        return runCatching {
            val drawable = ContextCompat.getDrawable(this, R.mipmap.ic_launcher) ?: return@runCatching null
            val size = 256
            val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = android.graphics.Canvas(bmp)
            drawable.setBounds(0, 0, size, size)
            drawable.draw(canvas)
            cachedFallbackArtwork = bmp
            bmp
        }.getOrNull()
    }

    private fun decodeSampledFile(path: String): Bitmap? = runCatching {
        val maxPx = MAX_NOTIFICATION_ART_PX
        if (path.startsWith("content://")) {
            val uri = Uri.parse(path)
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return@runCatching null
            var sample = 1
            while (bounds.outWidth / sample > maxPx || bounds.outHeight / sample > maxPx) {
                sample *= 2
            }
            val decoded = contentResolver.openInputStream(uri)?.use {
                BitmapFactory.decodeStream(
                    it,
                    null,
                    BitmapFactory.Options().apply {
                        inSampleSize = sample
                        inPreferredConfig = Bitmap.Config.ARGB_8888
                    },
                )
            } ?: return@runCatching null
            return@runCatching scaleDownIfNeeded(decoded, maxPx)
        }
        val cleanPath = path.removePrefix("file://")
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(cleanPath, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return@runCatching null
        var sample = 1
        while (bounds.outWidth / sample > maxPx || bounds.outHeight / sample > maxPx) {
            sample *= 2
        }
        val decoded = BitmapFactory.decodeFile(
            cleanPath,
            BitmapFactory.Options().apply {
                inSampleSize = sample
                inPreferredConfig = Bitmap.Config.ARGB_8888
            },
        ) ?: return@runCatching null
        scaleDownIfNeeded(decoded, maxPx)
    }.getOrNull()

    private fun decodeEmbeddedArtwork(songPath: String): Bitmap? = runCatching {
        val retriever = android.media.MediaMetadataRetriever()
        try {
            if (songPath.startsWith("content://")) {
                retriever.setDataSource(applicationContext, Uri.parse(songPath))
            } else {
                retriever.setDataSource(songPath.removePrefix("file://"))
            }
            val bytes = retriever.embeddedPicture ?: return@runCatching null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return@runCatching null
            val maxPx = MAX_NOTIFICATION_ART_PX
            var sample = 1
            while (bounds.outWidth / sample > maxPx || bounds.outHeight / sample > maxPx) {
                sample *= 2
            }
            val decoded = BitmapFactory.decodeByteArray(
                bytes,
                0,
                bytes.size,
                BitmapFactory.Options().apply {
                    inSampleSize = sample
                    inPreferredConfig = Bitmap.Config.ARGB_8888
                },
            ) ?: return@runCatching null
            scaleDownIfNeeded(decoded, maxPx)
        } finally {
            retriever.release()
        }
    }.getOrNull()

    private fun decodeFolderArtwork(songPath: String): Bitmap? {
        if (songPath.startsWith("content://")) return null
        val parent = java.io.File(songPath.removePrefix("file://")).parentFile ?: return null
        if (!parent.isDirectory) return null
        val names = setOf(
            "cover.jpg", "cover.jpeg", "cover.png",
            "folder.jpg", "folder.jpeg", "folder.png",
            "album.jpg", "album.jpeg", "album.png",
            "front.jpg", "front.jpeg", "front.png",
        )
        val match = parent.listFiles()?.firstOrNull {
            it.isFile && it.name.lowercase() in names
        } ?: return null
        return decodeSampledFile(match.absolutePath)
    }

    private fun scaleDownIfNeeded(bitmap: Bitmap, maxPx: Int): Bitmap {
        val w = bitmap.width
        val h = bitmap.height
        if (w <= maxPx && h <= maxPx) return bitmap
        val ratio = minOf(maxPx.toFloat() / w, maxPx.toFloat() / h)
        val targetW = (w * ratio).toInt().coerceAtLeast(1)
        val targetH = (h * ratio).toInt().coerceAtLeast(1)
        return Bitmap.createScaledBitmap(bitmap, targetW, targetH, true)
    }

    /** Cheap box blur: downscale/upscale is enough for a lock-screen backdrop. */
    private fun blurred(source: Bitmap): Bitmap {
        val small = Bitmap.createScaledBitmap(
            source,
            (source.width / 24).coerceAtLeast(2),
            (source.height / 24).coerceAtLeast(2),
            true,
        )
        return Bitmap.createScaledBitmap(small, source.width, source.height, true)
    }

    private fun extractDominantColor(bitmap: Bitmap?): Int {
        if (bitmap == null || bitmap.width <= 0 || bitmap.height <= 0) {
            return 0xFF2A2635.toInt()
        }
        val stepX = (bitmap.width / 8).coerceAtLeast(1)
        val stepY = (bitmap.height / 8).coerceAtLeast(1)
        var rSum = 0L
        var gSum = 0L
        var bSum = 0L
        var count = 0L
        var y = 0
        while (y < bitmap.height) {
            var x = 0
            while (x < bitmap.width) {
                val px = bitmap.getPixel(x, y)
                rSum += Color.red(px)
                gSum += Color.green(px)
                bSum += Color.blue(px)
                count++
                x += stepX
            }
            y += stepY
        }
        if (count == 0L) return 0xFF2A2635.toInt()
        return Color.rgb(
            (rSum / count).toInt(),
            (gSum / count).toInt(),
            (bSum / count).toInt(),
        )
    }

    private fun requestPinWidget(style: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val manager = AppWidgetManager.getInstance(this)
        if (!manager.isRequestPinAppWidgetSupported) return false
        val className = when (style) {
            "card_colored" -> "com.sayuri.sayuri.widget.WidgetCardColoredProvider"
            "md2" -> "com.sayuri.sayuri.widget.WidgetMd2Provider"
            "md3" -> "com.sayuri.sayuri.widget.WidgetMd3Provider"
            "md4" -> "com.sayuri.sayuri.widget.WidgetMd4Provider"
            "md5" -> "com.sayuri.sayuri.widget.WidgetMd5Provider"
            "text_only" -> "com.sayuri.sayuri.widget.WidgetTextProvider"
            else -> "com.sayuri.sayuri.SayuriWidgetProvider"
        }
        return manager.requestPinAppWidget(ComponentName(this, className), null, null)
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

    private fun writeMediaStoreFile(
        path: String,
        tempPath: String,
        result: MethodChannel.Result,
    ) {
        val uri = findAudioMediaUri(path)
        if (uri == null) {
            result.error("not_found", "No MediaStore entry for $path", null)
            return
        }
        try {
            copyTempToUri(uri, tempPath)
            result.success(true)
        } catch (security: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val pendingIntent = MediaStore.createWriteRequest(contentResolver, listOf(uri))
                pendingWriteResult?.success(false)
                pendingWriteResult = result
                pendingWriteUri = uri
                pendingWriteTempPath = tempPath
                startIntentSenderForResult(
                    pendingIntent.intentSender,
                    REQUEST_WRITE_MEDIA,
                    null,
                    0,
                    0,
                    0,
                )
            } else if (Build.VERSION.SDK_INT == Build.VERSION_CODES.Q &&
                security is RecoverableSecurityException
            ) {
                pendingWriteResult?.success(false)
                pendingWriteResult = result
                pendingWriteUri = uri
                pendingWriteTempPath = tempPath
                startIntentSenderForResult(
                    security.userAction.actionIntent.intentSender,
                    REQUEST_WRITE_MEDIA,
                    null,
                    0,
                    0,
                    0,
                )
            } else {
                result.error("permission_denied", security.message, null)
            }
        } catch (error: Exception) {
            result.error("write_failed", error.message, null)
        }
    }

    private fun findAudioMediaUri(path: String): Uri? {
        val projection = arrayOf(MediaStore.Audio.Media._ID)
        val selection = "${MediaStore.Audio.Media.DATA} = ?"
        return contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            projection,
            selection,
            arrayOf(path),
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val id = cursor.getLong(cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID))
                ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id)
            } else {
                null
            }
        }
    }

    /**
     * Deletes the audio file behind [path] (G34). MediaStore owns the file on
     * scoped storage, so the delete goes through the provider and asks for the
     * system consent when the app does not own the file.
     */
    private fun deleteMediaFile(path: String, result: MethodChannel.Result) {
        val uri = findAudioMediaUri(path)
        if (uri == null) {
            val file = java.io.File(path)
            val ok = runCatching {
                !file.exists() || file.delete()
            }.getOrDefault(false)
            result.success(ok)
            return
        }
        try {
            contentResolver.delete(uri, null, null)
            result.success(true)
        } catch (security: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                pendingDeleteResult?.success(false)
                pendingDeleteResult = result
                pendingDeleteUri = uri
                startIntentSenderForResult(
                    MediaStore.createDeleteRequest(contentResolver, listOf(uri)).intentSender,
                    REQUEST_DELETE_MEDIA,
                    null,
                    0,
                    0,
                    0,
                )
            } else if (Build.VERSION.SDK_INT == Build.VERSION_CODES.Q &&
                security is RecoverableSecurityException
            ) {
                pendingDeleteResult?.success(false)
                pendingDeleteResult = result
                pendingDeleteUri = uri
                startIntentSenderForResult(
                    security.userAction.actionIntent.intentSender,
                    REQUEST_DELETE_MEDIA,
                    null,
                    0,
                    0,
                    0,
                )
            } else {
                result.error("permission_denied", security.message, null)
            }
        } catch (error: Exception) {
            result.error("delete_failed", error.message, null)
        }
    }

    private fun deleteMediaFiles(paths: List<String>, result: MethodChannel.Result) {
        if (paths.isEmpty()) {
            result.success(emptyList<Boolean>())
            return
        }
        val outcomes = BooleanArray(paths.size)
        val pendingUris = mutableListOf<Uri>()
        val pendingIndices = mutableListOf<Int>()

        for ((index, path) in paths.withIndex()) {
            val uri = findAudioMediaUri(path)
            if (uri == null) {
                val file = java.io.File(path)
                outcomes[index] = runCatching {
                    !file.exists() || file.delete()
                }.getOrDefault(false)
                continue
            }
            try {
                contentResolver.delete(uri, null, null)
                outcomes[index] = true
            } catch (security: SecurityException) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    pendingUris.add(uri)
                    pendingIndices.add(index)
                } else {
                    outcomes[index] = false
                }
            } catch (_: Exception) {
                outcomes[index] = false
            }
        }

        if (pendingUris.isEmpty()) {
            result.success(outcomes.toList())
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            pendingBatchDeleteResult?.success(List(pendingBatchDeleteCount) { false })
            pendingBatchDeleteResult = result
            pendingBatchDeleteCount = paths.size
            pendingBatchDeleteIndices = pendingIndices
            pendingBatchDeleteResults = outcomes
            startIntentSenderForResult(
                MediaStore.createDeleteRequest(contentResolver, pendingUris).intentSender,
                REQUEST_BATCH_DELETE_MEDIA,
                null,
                0,
                0,
                0,
            )
        } else {
            result.success(outcomes.toList())
        }
    }

    /** The device's MediaStore playlists, with their member file paths (G46). */
    private fun queryPlaylists(): List<Map<String, Any?>> {
        val out = mutableListOf<Map<String, Any?>>()
        val playlists = MediaStore.Audio.Playlists.EXTERNAL_CONTENT_URI
        runCatching {
            contentResolver.query(
                playlists,
                arrayOf(MediaStore.Audio.Playlists._ID, MediaStore.Audio.Playlists.NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    val id = cursor.getLong(0)
                    val name = cursor.getString(1) ?: continue
                    val members = mutableListOf<String>()
                    val memberUri = MediaStore.Audio.Playlists.Members.getContentUri(
                        "external",
                        id,
                    )
                    contentResolver.query(
                        memberUri,
                        arrayOf(MediaStore.Audio.Playlists.Members.AUDIO_ID),
                        null,
                        null,
                        null,
                    )?.use { memberCursor ->
                        while (memberCursor.moveToNext()) {
                            val audioId = memberCursor.getLong(0)
                            val trackUri = ContentUris.withAppendedId(
                                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                                audioId,
                            )
                            contentResolver.query(
                                trackUri,
                                arrayOf(MediaStore.Audio.Media.DATA),
                                null,
                                null,
                                null,
                            )?.use { trackCursor ->
                                if (trackCursor.moveToFirst()) {
                                    val data = trackCursor.getString(0)
                                    if (!data.isNullOrEmpty()) members.add(data)
                                }
                            }
                        }
                    }
                    out.add(mapOf("name" to name, "members" to members))
                }
            }
        }
        return out
    }

    private fun pickDirectoryTree(result: MethodChannel.Result) {
        if (pendingDirectoryPickResult != null) {
            result.error("busy", "Another directory picker is already open", null)
            return
        }
        pendingDirectoryPickResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION,
            )
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_PICK_DIRECTORY_TREE)
        } catch (e: Exception) {
            pendingDirectoryPickResult = null
            result.error("picker_unavailable", e.message, null)
        }
    }

    private fun resolveTreeUriPath(treeUri: Uri): String? {
        return try {
            val docId = DocumentsContract.getTreeDocumentId(treeUri) ?: return null
            val parts = docId.split(":", limit = 2)
            if (parts.isEmpty()) return null
            val volume = parts[0]
            val rel = if (parts.size > 1) parts[1].trimStart('/') else ""
            if (volume.equals("primary", ignoreCase = true)) {
                if (rel.isEmpty()) "/storage/emulated/0" else "/storage/emulated/0/$rel"
            } else if (volume.equals("home", ignoreCase = true)) {
                if (rel.isEmpty()) "/storage/emulated/0/Documents" else "/storage/emulated/0/Documents/$rel"
            } else if (volume.isNotEmpty()) {
                if (rel.isEmpty()) "/storage/$volume" else "/storage/$volume/$rel"
            } else {
                null
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun copyTempToUri(uri: Uri, tempPath: String) {
        val tempFile = java.io.File(tempPath)
        contentResolver.openOutputStream(uri, "wt")?.use { output ->
            tempFile.inputStream().use { input -> input.copyTo(output) }
        } ?: throw IllegalStateException("Could not open MediaStore output stream for $uri")
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_DELETE_MEDIA) {
            val res = pendingDeleteResult
            val uri = pendingDeleteUri
            pendingDeleteResult = null
            pendingDeleteUri = null
            if (resultCode == Activity.RESULT_OK) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    // MediaStore.createDeleteRequest already deletes the item on consent.
                    res?.success(true)
                } else {
                    res?.success(
                        runCatching {
                            uri != null && contentResolver.delete(uri, null, null) > 0
                        }.getOrDefault(false),
                    )
                }
            } else {
                res?.success(false)
            }
            return
        }
        if (requestCode == REQUEST_BATCH_DELETE_MEDIA) {
            val res = pendingBatchDeleteResult
            val outcomes = pendingBatchDeleteResults
            val indices = pendingBatchDeleteIndices
            pendingBatchDeleteResult = null
            pendingBatchDeleteResults = null
            pendingBatchDeleteIndices = emptyList()
            pendingBatchDeleteCount = 0
            if (outcomes != null) {
                if (resultCode == Activity.RESULT_OK) {
                    for (idx in indices) {
                        if (idx in outcomes.indices) outcomes[idx] = true
                    }
                }
                res?.success(outcomes.toList())
            } else {
                res?.success(emptyList<Boolean>())
            }
            return
        }
        if (requestCode == REQUEST_PICK_DIRECTORY_TREE) {
            val res = pendingDirectoryPickResult
            pendingDirectoryPickResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val treeUri = data.data!!
                try {
                    val flags = data.flags and
                        (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                    contentResolver.takePersistableUriPermission(
                        treeUri,
                        if (flags != 0) flags else Intent.FLAG_GRANT_READ_URI_PERMISSION,
                    )
                } catch (_: SecurityException) {
                    // Some providers do not support persistable permissions; still resolve path.
                }
                res?.success(resolveTreeUriPath(treeUri) ?: treeUri.toString())
            } else {
                res?.success(null)
            }
            return
        }
        if (requestCode == REQUEST_WRITE_MEDIA) {
            val res = pendingWriteResult
            val uri = pendingWriteUri
            val tempPath = pendingWriteTempPath
            pendingWriteResult = null
            pendingWriteUri = null
            pendingWriteTempPath = null
            if (resultCode == Activity.RESULT_OK && uri != null && tempPath != null) {
                try {
                    copyTempToUri(uri, tempPath)
                    res?.success(true)
                } catch (error: Exception) {
                    res?.error("write_failed", error.message, null)
                }
            } else {
                res?.success(false)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        extractHandoff(intent)?.let { handoff ->
            if (PlaybackBridge.isConnected) {
                PlaybackBridge.send("handoff", handoff)
            } else {
                pendingHandoff = handoff
            }
        }
    }

    private fun extractHandoff(intent: Intent?): Map<String, Any?>? {
        if (intent?.action != ACTION_HANDOFF) return null
        val path = intent.getStringExtra(EXTRA_HANDOFF_PATH)
        if (path.isNullOrEmpty()) return null
        val map = mapOf(
            "path" to path,
            "title" to intent.getStringExtra(EXTRA_HANDOFF_TITLE),
            "artist" to intent.getStringExtra(EXTRA_HANDOFF_ARTIST),
            "album" to intent.getStringExtra(EXTRA_HANDOFF_ALBUM),
            "positionMs" to intent.getLongExtra(EXTRA_HANDOFF_POSITION_MS, 0L),
        )
        intent.action = null
        return map
    }

    private fun currentSystemVolume(): Double {
        val am = getSystemService(AudioManager::class.java) ?: return 1.0
        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (max <= 0) return 1.0
        val current = am.getStreamVolume(AudioManager.STREAM_MUSIC)
        return (current.toDouble() / max.toDouble()).coerceIn(0.0, 1.0)
    }

    private fun setSystemVolume(volume: Double) {
        val am = getSystemService(AudioManager::class.java) ?: return
        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (max <= 0) return
        val target = Math.round(volume.coerceIn(0.0, 1.0) * max).toInt().coerceIn(0, max)
        runCatching {
            am.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
        }
    }

    private fun pushSystemVolume(force: Boolean = false) {
        val current = currentSystemVolume()
        if (!force && current == lastPushedSystemVolume) return
        lastPushedSystemVolume = current
        PlaybackBridge.channel?.invokeMethod(
            "systemVolumeChanged",
            mapOf("volume" to current),
        )
    }

    private fun registerVolumeReceiver() {
        if (volumeReceiver == null) {
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (intent?.action != "android.media.VOLUME_CHANGED_ACTION") return
                    val streamType = intent.getIntExtra("android.media.EXTRA_VOLUME_STREAM_TYPE", -1)
                    if (streamType == -1 || streamType == AudioManager.STREAM_MUSIC) {
                        pushSystemVolume(force = true)
                    }
                }
            }
            volumeReceiver = receiver
            runCatching {
                ContextCompat.registerReceiver(
                    this,
                    receiver,
                    IntentFilter("android.media.VOLUME_CHANGED_ACTION"),
                    ContextCompat.RECEIVER_EXPORTED,
                )
            }
        }
        if (volumeObserver == null) {
            val observer = object : android.database.ContentObserver(
                android.os.Handler(android.os.Looper.getMainLooper()),
            ) {
                override fun onChange(selfChange: Boolean) {
                    pushSystemVolume(force = false)
                }
            }
            volumeObserver = observer
            runCatching {
                contentResolver.registerContentObserver(
                    android.provider.Settings.System.CONTENT_URI,
                    true,
                    observer,
                )
            }
        }
        pushSystemVolume(force = true)
    }

    override fun onResume() {
        super.onResume()
        pushSystemVolume(force = true)
        val grantedNow = hasNotificationPermission()
        val permissionJustGranted = grantedNow && !lastNotificationPermissionGranted
        lastNotificationPermissionGranted = grantedNow
        val service = PlaybackService.instance
        if (service != null) {
            if (permissionJustGranted) {
                service.repostNotification()
            } else {
                service.retryForegroundIfPlaying()
            }
        } else if (PlaybackService.pendingInitialState != null) {
            val playing =
                PlaybackService.pendingInitialState?.state == PlaybackStateCompat.STATE_PLAYING
            ensurePlaybackServiceStarted(playing = playing)
        }
    }

    override fun onDestroy() {
        volumeReceiver?.let {
            runCatching { unregisterReceiver(it) }
            volumeReceiver = null
        }
        volumeObserver?.let {
            runCatching { contentResolver.unregisterContentObserver(it) }
            volumeObserver = null
        }
        if (PlaybackBridge.activity?.get() === this) {
            PlaybackBridge.channel = null
            PlaybackBridge.activity = null
        }
        super.onDestroy()
    }

    companion object {
        const val ACTION_HANDOFF = "com.sayuri.HANDOFF"
        const val EXTRA_HANDOFF_PATH = "handoff_path"
        const val EXTRA_HANDOFF_TITLE = "handoff_title"
        const val EXTRA_HANDOFF_ARTIST = "handoff_artist"
        const val EXTRA_HANDOFF_ALBUM = "handoff_album"
        const val EXTRA_HANDOFF_POSITION_MS = "handoff_position_ms"
        // MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH, kept as a literal so
        // the class does not need the MediaStore import.
        const val ACTION_MEDIA_PLAY_FROM_SEARCH =
            "android.media.action.MEDIA_PLAY_FROM_SEARCH"
        const val ACTION_SEARCH = "com.sayuri.SEARCH"
        const val ACTION_SHUFFLE = "com.sayuri.SHUFFLE"
        const val ACTION_FAVORITES = "com.sayuri.FAVORITES"
        const val ACTION_MOST_PLAYED = "com.sayuri.MOST_PLAYED"
        const val REQUEST_AUDIO_PERMISSION = 4201
        const val REQUEST_WRITE_MEDIA = 4202
        const val REQUEST_DELETE_MEDIA = 4203
        const val REQUEST_BATCH_DELETE_MEDIA = 4204
        const val REQUEST_PICK_DIRECTORY_TREE = 4205
        const val MAX_NOTIFICATION_ART_PX = 512

        const val ACTIONS = PlaybackStateCompat.ACTION_PLAY or
            PlaybackStateCompat.ACTION_PAUSE or
            PlaybackStateCompat.ACTION_PLAY_PAUSE or
            PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
            PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
            PlaybackStateCompat.ACTION_SEEK_TO or
            PlaybackStateCompat.ACTION_STOP
    }
}
