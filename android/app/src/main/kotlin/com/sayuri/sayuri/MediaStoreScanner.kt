package com.sayuri.sayuri

import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Size
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

/**
 * Queries Android's indexed [MediaStore.Audio.Media] table on a background
 * thread so library scans finish in milliseconds rather than walking the
 * filesystem and parsing every audio file in Dart.
 */
object MediaStoreScanner {
    private val executor = Executors.newSingleThreadExecutor()
    private val artworkExecutor = Executors.newFixedThreadPool(
        Runtime.getRuntime().availableProcessors().coerceIn(2, 4),
    )
    private val mainHandler = Handler(Looper.getMainLooper())

    private val coverNames = setOf(
        "cover.jpg", "cover.jpeg", "cover.png",
        "folder.jpg", "folder.jpeg", "folder.png",
        "album.jpg", "album.jpeg", "album.png",
        "front.jpg", "front.jpeg", "front.png",
        "artwork.jpg", "artwork.jpeg", "artwork.png",
    )

    fun scan(
        context: Context,
        artworkDirPath: String?,
        result: MethodChannel.Result,
    ) {
        executor.execute {
            try {
                val songs = queryAll(context, artworkDirPath)
                mainHandler.post { result.success(songs) }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("MEDIASTORE_SCAN_ERROR", e.message, null)
                }
            }
        }
    }

    /**
     * Resolves and caches album art for a single song on-demand on a worker
     * pool so library scans never block on bitmap decoding or JPEG encoding.
     */
    fun resolveArtworkAsync(
        context: Context,
        songId: Long,
        albumId: Long,
        songPath: String,
        artworkDirPath: String?,
        result: MethodChannel.Result,
    ) {
        artworkExecutor.execute {
            try {
                val artworkDir = artworkDirPath?.let { File(it) }
                    ?: File(context.filesDir, "artwork")
                if (!artworkDir.exists()) {
                    artworkDir.mkdirs()
                }
                val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
                } else {
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                }
                val albumArtCache = HashMap<Long, String?>()
                val folderArtCache = HashMap<String, String?>()
                val path = resolveArtwork(
                    context = context,
                    artworkDir = artworkDir,
                    albumArtCache = albumArtCache,
                    folderArtCache = folderArtCache,
                    songId = songId,
                    albumId = albumId,
                    songPath = songPath,
                    collection = collection,
                )
                mainHandler.post { result.success(path) }
            } catch (_: Exception) {
                mainHandler.post { result.success(null) }
            }
        }
    }

    private fun queryAll(
        context: Context,
        artworkDirPath: String?,
    ): List<Map<String, Any?>> {
        val resolver = context.contentResolver
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }

        val projection = mutableListOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.TRACK,
            MediaStore.Audio.Media.YEAR,
            MediaStore.Audio.Media.DATE_MODIFIED,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.MIME_TYPE,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            projection.add(MediaStore.Audio.Media.ALBUM_ARTIST)
            projection.add(MediaStore.Audio.Media.GENRE)
            projection.add(MediaStore.Audio.Media.BITRATE)
        }

        val artworkDir = artworkDirPath?.let { File(it) }
            ?: File(context.filesDir, "artwork")
        if (!artworkDir.exists()) {
            artworkDir.mkdirs()
        }

        val albumArtCache = HashMap<Long, String?>()
        val songs = ArrayList<Map<String, Any?>>()

        resolver.query(
            collection,
            projection.toTypedArray(),
            "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND ${MediaStore.Audio.Media.TITLE} != '' " +
                "AND (${MediaStore.Audio.Media.MIME_TYPE} IS NULL OR ${MediaStore.Audio.Media.MIME_TYPE} NOT LIKE 'video/%')",
            null,
            "${MediaStore.Audio.Media._ID} ASC",
        )?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
            val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val durationCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
            val trackCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TRACK)
            val yearCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.YEAR)
            val modCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_MODIFIED)
            val albumIdCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
            val mimeCol = cursor.getColumnIndex(MediaStore.Audio.Media.MIME_TYPE)

            val albumArtistCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM_ARTIST)
            } else -1
            val genreCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                cursor.getColumnIndex(MediaStore.Audio.Media.GENRE)
            } else -1
            val bitrateCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                cursor.getColumnIndex(MediaStore.Audio.Media.BITRATE)
            } else -1

            while (cursor.moveToNext()) {
                val path = cursor.getString(dataCol) ?: continue
                if (path.isEmpty()) continue
                val mimeType = if (mimeCol >= 0) cursor.getString(mimeCol) else null
                if (mimeType != null && mimeType.startsWith("video/", ignoreCase = true)) {
                    continue
                }
                val id = cursor.getLong(idCol)
                val albumId = cursor.getLong(albumIdCol)

                val rawArtist = cleanUnknown(cursor.getString(artistCol))
                val rawAlbum = cleanUnknown(cursor.getString(albumCol))
                val rawAlbumArtist = if (albumArtistCol >= 0) {
                    cleanUnknown(cursor.getString(albumArtistCol))
                } else null
                val rawGenre = if (genreCol >= 0) {
                    cleanUnknown(cursor.getString(genreCol))
                } else null
                val bitrateBps = if (bitrateCol >= 0) cursor.getInt(bitrateCol) else 0
                val bitrateKbps = if (bitrateBps > 0) (bitrateBps / 1000) else null

                val rawTrack = cursor.getInt(trackCol)
                val discNumber = if (rawTrack >= 1000) rawTrack / 1000 else null
                val trackNumber = if (rawTrack > 0) {
                    val t = rawTrack % 1000
                    if (t > 0) t else null
                } else null

                val year = cursor.getInt(yearCol).let { if (it > 0) it else null }
                val durationMs = cursor.getLong(durationCol)
                val sizeBytes = cursor.getLong(sizeCol)
                val dateModifiedMs = cursor.getLong(modCol) * 1000L

                // Fast path during scan: only reuse already-cached album art on
                // disk (O(1) stat per unique albumId). Uncached covers are
                // resolved lazily on-demand via resolveArtworkAsync so multi-
                // thousand-song scans finish in seconds on entry-level phones.
                val artworkPath = if (albumId > 0) {
                    if (albumArtCache.containsKey(albumId)) {
                        albumArtCache[albumId]
                    } else {
                        val cachedFile = File(artworkDir, "ms_album_$albumId.jpg")
                        val existing = if (cachedFile.exists() && cachedFile.length() > 0) {
                            cachedFile.absolutePath
                        } else {
                            null
                        }
                        albumArtCache[albumId] = existing
                        existing
                    }
                } else {
                    null
                }

                songs.add(
                    hashMapOf(
                        "songId" to id,
                        "albumId" to albumId,
                        "path" to path,
                        "title" to cursor.getString(titleCol),
                        "artist" to rawArtist,
                        "albumArtist" to (rawAlbumArtist ?: rawArtist),
                        "album" to rawAlbum,
                        "genre" to rawGenre,
                        "year" to year,
                        "trackNumber" to trackNumber,
                        "discNumber" to discNumber,
                        "durationMs" to durationMs,
                        "sizeBytes" to sizeBytes,
                        "bitrate" to bitrateKbps,
                        "dateModifiedMs" to dateModifiedMs,
                        "artworkPath" to artworkPath,
                        "mimeType" to mimeType,
                    )
                )
            }
        }

        return songs
    }

    private fun cleanUnknown(value: String?): String? {
        if (value == null) return null
        val trimmed = value.trim()
        if (trimmed.isEmpty() || trimmed == "<unknown>") return null
        return trimmed
    }

    private fun resolveArtwork(
        context: Context,
        artworkDir: File,
        albumArtCache: HashMap<Long, String?>,
        folderArtCache: HashMap<String, String?>,
        songId: Long,
        albumId: Long,
        songPath: String,
        collection: Uri,
    ): String? {
        if (albumId > 0 && albumArtCache.containsKey(albumId)) {
            return albumArtCache[albumId] ?: findFolderCover(songPath, folderArtCache)
        }

        if (albumId > 0) {
            val cachedFile = File(artworkDir, "ms_album_$albumId.jpg")
            if (cachedFile.exists() && cachedFile.length() > 0) {
                albumArtCache[albumId] = cachedFile.absolutePath
                return cachedFile.absolutePath
            }

            val bitmap = loadAlbumBitmap(context, collection, songId, albumId)
            if (bitmap != null) {
                val saved = writeCachedBitmap(cachedFile, bitmap)
                bitmap.recycle()
                if (saved != null) {
                    albumArtCache[albumId] = saved
                    return saved
                }
            }
            albumArtCache[albumId] = null
        }

        return findFolderCover(songPath, folderArtCache)
    }

    private fun loadAlbumBitmap(
        context: Context,
        collection: Uri,
        songId: Long,
        albumId: Long,
    ): Bitmap? {
        val resolver = context.contentResolver
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val albumUri = ContentUris.withAppendedId(
                    MediaStore.Audio.Albums.EXTERNAL_CONTENT_URI,
                    albumId,
                )
                return resolver.loadThumbnail(albumUri, Size(600, 600), null)
            } catch (_: Exception) {
                // Fall through to track thumbnail.
            }
            try {
                val songUri = ContentUris.withAppendedId(collection, songId)
                return resolver.loadThumbnail(songUri, Size(600, 600), null)
            } catch (_: Exception) {
                return null
            }
        }

        val retriever = MediaMetadataRetriever()
        return try {
            val songUri = ContentUris.withAppendedId(collection, songId)
            retriever.setDataSource(context, songUri)
            val bytes = retriever.embeddedPicture ?: return null
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        } catch (_: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun writeCachedBitmap(target: File, bitmap: Bitmap): String? {
        return try {
            FileOutputStream(target).use { out ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 88, out)
            }
            target.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun findFolderCover(
        songPath: String,
        folderArtCache: HashMap<String, String?>,
    ): String? {
        val parent = File(songPath).parentFile ?: return null
        val key = parent.absolutePath
        if (folderArtCache.containsKey(key)) return folderArtCache[key]
        val found = try {
            parent.listFiles()?.firstOrNull { file ->
                file.isFile && coverNames.contains(file.name.lowercase())
            }?.absolutePath
        } catch (_: Exception) {
            null
        }
        folderArtCache[key] = found
        return found
    }
}
