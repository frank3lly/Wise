package com.frankelly.wise

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

class MainActivity : FlutterActivity() {
    private var readerKeysChannel: MethodChannel? = null
    private var incomingBooksChannel: MethodChannel? = null
    private val pendingIncomingFiles = mutableListOf<Map<String, String>>()
    private var readerActive = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        readerKeysChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wise/reader_keys")
                .also { channel ->
                    channel.setMethodCallHandler { call, result ->
                        if (call.method == "setReaderActive") {
                            readerActive = call.arguments as? Boolean ?: false
                            if (readerActive) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                            result.success(null)
                        } else {
                            result.notImplemented()
                        }
                    }
                }
        incomingBooksChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wise/incoming_books")
                .also { channel ->
                    channel.setMethodCallHandler { call, result ->
                        if (call.method == "takePendingFiles") {
                            val files = ArrayList(pendingIncomingFiles)
                            pendingIncomingFiles.clear()
                            result.success(files)
                        } else {
                            result.notImplemented()
                        }
                    }
                }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent == null) return
        val action = intent.action
        if (action != Intent.ACTION_SEND &&
            action != Intent.ACTION_SEND_MULTIPLE &&
            action != Intent.ACTION_VIEW
        ) {
            return
        }
        val uris = collectIncomingUris(intent)
        if (uris.isEmpty()) return
        Thread {
            val copied = mutableListOf<Map<String, String>>()
            for (uri in uris) {
                val displayName = supportedDisplayName(uri) ?: continue
                val file = copyIncomingUri(uri, displayName) ?: continue
                copied.add(mapOf("path" to file.absolutePath, "name" to displayName))
            }
            if (copied.isNotEmpty()) {
                runOnUiThread {
                    pendingIncomingFiles.addAll(copied)
                    incomingBooksChannel?.invokeMethod("incomingAvailable", null)
                }
            }
        }.start()
    }

    @Suppress("DEPRECATION")
    private fun collectIncomingUris(intent: Intent): List<Uri> {
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_SEND -> {
                val stream =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                    } else {
                        intent.getParcelableExtra(Intent.EXTRA_STREAM)
                    }
                if (stream != null) uris.add(stream)
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                val streams =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
                    } else {
                        intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
                    }
                if (streams != null) uris.addAll(streams)
            }
            Intent.ACTION_VIEW -> {
                intent.data?.let { uris.add(it) }
            }
        }
        val clip = intent.clipData
        if (clip != null) {
            for (index in 0 until clip.itemCount) {
                clip.getItemAt(index).uri?.let { uris.add(it) }
            }
        }
        return uris.distinctBy { it.toString() }
    }

    private fun supportedDisplayName(uri: Uri): String? {
        val rawName = queryDisplayName(uri)?.trim().orEmpty()
        val extension = rawName.substringAfterLast('.', "").lowercase()
        if (extension == "pdf" || extension == "epub") {
            return rawName
        }
        val mime = try {
            contentResolver.getType(uri)?.lowercase()
        } catch (_: Exception) {
            null
        }
        val resolvedExtension = when (mime) {
            "application/pdf", "application/x-pdf" -> "pdf"
            "application/epub+zip", "application/x-epub+zip" -> "epub"
            else -> null
        } ?: return null
        val base = rawName.ifBlank { "book" }
        return if (base.lowercase().endsWith(".$resolvedExtension")) {
            base
        } else {
            "$base.$resolvedExtension"
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        if (uri.scheme == "content") {
            try {
                contentResolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (index >= 0) {
                            val value = cursor.getString(index)
                            if (!value.isNullOrBlank()) return value
                        }
                    }
                }
            } catch (_: Exception) {
                // Fall back to the URI path below.
            }
        }
        return uri.lastPathSegment?.substringAfterLast('/')
    }

    private fun copyIncomingUri(uri: Uri, displayName: String): File? {
        val directory = File(cacheDir, "incoming_books")
        if (!directory.exists() && !directory.mkdirs()) return null
        val safeName = displayName
            .replace(Regex("""[\\/:*?"<>|]"""), "_")
            .ifBlank { "book" }
        val target = File(
            directory,
            "${System.currentTimeMillis()}_${UUID.randomUUID().toString().take(8)}_$safeName",
        )
        return try {
            val input = try {
                contentResolver.openInputStream(uri)
            } catch (_: Exception) {
                if (uri.scheme == "file" && uri.path != null) {
                    File(uri.path!!).inputStream()
                } else {
                    null
                }
            }
            if (input == null) {
                null
            } else {
                input.use { source ->
                    FileOutputStream(target).use { output -> source.copyTo(output) }
                }
                target
            }
        } catch (_: Exception) {
            target.delete()
            null
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val keyCode = event.keyCode
        val isVolumeKey =
            keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN
        if (readerActive && isVolumeKey) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                val direction = if (keyCode == KeyEvent.KEYCODE_VOLUME_UP) "up" else "down"
                readerKeysChannel?.invokeMethod("onVolumeKey", direction)
            }
            return true
        }
        return super.dispatchKeyEvent(event)
    }
}
