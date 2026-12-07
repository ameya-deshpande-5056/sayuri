package com.sayuri.sayuri

import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import java.io.File

/**
 * Standalone task for external `ACTION_VIEW` audio intents (G24).
 *
 * Uses its own `taskAffinity` and `excludeFromRecents="true"` so opening an
 * audio file from a file manager or another app does not bring up or clobber
 * the main library task.
 */
class ExternalPlayerActivity : FlutterActivity() {
    override fun getInitialRoute(): String = routeFor(intent)

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        flutterEngine?.navigationChannel?.pushRoute(routeFor(intent))
    }

    private fun routeFor(intent: Intent?): String {
        val data = intent?.data ?: return "/external"
        val resolved = resolveAudioUri(data)
        val encodedPath = Uri.encode(resolved.path)
        val title = resolved.title
        return if (title != null && title.isNotEmpty()) {
            "/external?path=$encodedPath&title=${Uri.encode(title)}"
        } else {
            "/external?path=$encodedPath"
        }
    }

    private data class ResolvedAudio(val path: String, val title: String?)

    private fun resolveAudioUri(uri: Uri): ResolvedAudio {
        if (uri.scheme == "file") {
            return ResolvedAudio(uri.path ?: uri.toString(), null)
        }
        if (uri.scheme != "content") {
            return ResolvedAudio(uri.toString(), null)
        }
        val displayName = queryDisplayName(uri)
        val extension = displayName?.substringAfterLast('.', "")
            ?.takeIf { it.isNotEmpty() && it.length <= 8 }
        val cacheDir = File(cacheDir, "external_audio").apply { mkdirs() }
        // Clean up older cached external files so repeated opens don't accumulate.
        cacheDir.listFiles()?.forEach { file ->
            if (System.currentTimeMillis() - file.lastModified() > 24 * 60 * 60 * 1000L) {
                file.delete()
            }
        }
        val safeName = "ext_${uri.toString().hashCode().toUInt()}" +
            (if (extension != null) ".$extension" else "")
        val target = File(cacheDir, safeName)
        return try {
            contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use { output -> input.copyTo(output) }
            }
            ResolvedAudio(target.absolutePath, displayName)
        } catch (_: Exception) {
            ResolvedAudio(uri.toString(), displayName)
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        return runCatching {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) cursor.getString(idx) else null
                    } else {
                        null
                    }
                }
        }.getOrNull()
    }
}
