package io.github.coxlong.termx

import android.Manifest
import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.view.WindowManager
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "io.github.coxlong.termx/files"
        private const val KEEPALIVE_CHANNEL = "io.github.coxlong.termx/keepalive"
        private const val TERMINAL_CHANNEL = "io.github.coxlong.termx/terminal"
        private const val REQ_PICK_FILE = 4109
        private const val REQ_NOTIFICATIONS = 4110
    }

    private var pendingPickResult: MethodChannel.Result? = null
    private var terminalChannel: MethodChannel? = null
    private var terminalReady = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        cleanupUploadCache()
        configureTerminalChannel(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickFile" -> {
                        if (pendingPickResult != null) {
                            result.error("BUSY", "File picker already active", null)
                            return@setMethodCallHandler
                        }
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        try {
                            startActivityForResult(intent, REQ_PICK_FILE)
                        } catch (e: Exception) {
                            pendingPickResult = null
                            result.error(
                                "PICK_UNAVAILABLE",
                                e.message ?: "No document picker available",
                                null,
                            )
                        }
                    }
                    "saveToDownloads" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        val fileName = call.argument<String>("fileName")
                        if (sourcePath.isNullOrEmpty() || fileName.isNullOrEmpty()) {
                            result.error("INVALID_ARGS", "Missing path or fileName", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val location = saveFileToDownloads(File(sourcePath), fileName)
                                runOnUiThread { result.success(location) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("SAVE_FAILED", e.message ?: "Failed to save", null)
                                }
                            }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, KEEPALIVE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setKeepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        runOnUiThread {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                            result.success(null)
                        }
                    }
                    "updateKeepAlive" -> {
                        val active = call.argument<Boolean>("active") ?: false
                        val title = call.argument<String>("title") ?: "TermX"
                        val body = call.argument<String>("body") ?: "Active SSH session"
                        if (active) {
                            TermxKeepAliveService.startOrUpdate(this, title, body)
                        } else {
                            TermxKeepAliveService.stop(this)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun configureTerminalChannel(engine: FlutterEngine) {
        val notifications = TerminalNotifications(applicationContext)
        terminalReady = false
        terminalChannel = MethodChannel(engine.dartExecutor.binaryMessenger, TERMINAL_CHANNEL)
            .also { channel ->
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "requestNotificationPermission" -> {
                            if (Build.VERSION.SDK_INT >= 33 &&
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                            ) {
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFICATIONS)
                            }
                            result.success(null)
                        }
                        "takeNotificationTab" -> {
                            terminalReady = true
                            result.success(takeNotificationTab())
                        }
                        "openLink" -> {
                            val uri = call.arguments<String>()?.let(Uri::parse)
                            val opened = if (uri != null && uri.scheme in setOf("http", "https") &&
                                !uri.host.isNullOrEmpty()) {
                                runCatching { startActivity(Intent(Intent.ACTION_VIEW, uri)) }.isSuccess
                            } else false
                            result.success(opened)
                        }
                        "showProgress", "showAlert" -> {
                            val tabId = call.argument<String>("tabId")
                            val title = call.argument<String>("title")
                            val text = call.argument<String>("text")
                            val publicText = call.argument<String>("publicText")
                            if (tabId == null || title == null || text == null || publicText == null) {
                                result.error("INVALID_ARGS", "Missing terminal notification data", null)
                                return@setMethodCallHandler
                            }
                            if (call.method == "showProgress") {
                                notifications.showProgress(
                                    tabId, title, text, publicText,
                                    call.argument<Number>("startedAt")?.toLong() ?: System.currentTimeMillis(),
                                    call.argument<Number>("progress")?.toInt()?.coerceIn(0, 100),
                                    call.argument<Boolean>("running") == true,
                                )
                            } else {
                                notifications.showAlert(tabId, title, text, publicText)
                            }
                            result.success(null)
                        }
                        "clearProgress" -> {
                            notifications.clearProgress()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action != TerminalNotifications.OPEN_SESSION) return
        setIntent(intent)
        if (terminalReady) {
            takeNotificationTab()?.let { terminalChannel?.invokeMethod("openTab", it) }
        }
    }

    private fun takeNotificationTab(): String? {
        val launch = intent ?: return null
        if (launch.action != TerminalNotifications.OPEN_SESSION) return null
        launch.action = null
        val data = launch.data ?: return null
        if (data.scheme != "termx" || data.authority != "terminal") return null
        return data.pathSegments.singleOrNull()
    }

    override fun onDestroy() {
        if (isFinishing) {
            TermxKeepAliveService.stop(this)
            TerminalNotifications(applicationContext).clearProgress()
        }
        super.onDestroy()
    }

    @Deprecated("Required for FlutterActivity result forwarding")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_PICK_FILE) return
        val callback = pendingPickResult ?: return
        pendingPickResult = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            callback.success(null)
            return
        }
        val uri = data.data!!
        Thread {
            try {
                val info = copyUriToCache(uri)
                runOnUiThread { callback.success(info) }
            } catch (e: Exception) {
                runOnUiThread {
                    callback.error("PICK_FAILED", e.message ?: "Failed to read file", null)
                }
            }
        }.start()
    }

    private fun cleanupUploadCache() {
        Thread {
            try {
                val dir = File(cacheDir, "termx-uploads")
                if (!dir.exists()) return@Thread
                val cutoff = System.currentTimeMillis() - 60 * 60 * 1000L
                dir.listFiles()?.forEach { file ->
                    if (file.lastModified() < cutoff) file.delete()
                }
            } catch (_: Exception) {
            }
        }.start()
    }

    private fun copyUriToCache(uri: Uri): Map<String, Any> {
        val displayName = resolveDisplayName(uri)
        val dir = File(cacheDir, "termx-uploads").apply { mkdirs() }
        val safeName = displayName.replace(Regex("[/\\\\]"), "_")
        val outFile = File(dir, "${System.currentTimeMillis()}_$safeName")
        try {
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(outFile).use { output -> input.copyTo(output, 64 * 1024) }
            } ?: throw IllegalStateException("Cannot open URI")
        } catch (e: Exception) {
            outFile.delete()
            throw e
        }
        return mapOf(
            "name" to displayName,
            "path" to outFile.absolutePath,
            "size" to outFile.length(),
        )
    }

    private fun resolveDisplayName(uri: Uri): String {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val name = cursor.getString(idx)
                        if (!name.isNullOrBlank()) return name
                    }
                }
            }
        return uri.lastPathSegment?.substringAfterLast('/')?.ifBlank { "upload.bin" }
            ?: "upload.bin"
    }

    private fun inferMimeType(fileName: String): String {
        val ext = fileName.substringAfterLast('.', "").lowercase()
        if (ext.isEmpty()) return "application/octet-stream"
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
            ?: "application/octet-stream"
    }

    private fun saveFileToDownloads(source: File, fileName: String): String {
        val safeName = fileName.replace(Regex("[/\\\\]"), "_")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, safeName)
                put(MediaStore.MediaColumns.MIME_TYPE, inferMimeType(safeName))
                put(
                    MediaStore.MediaColumns.RELATIVE_PATH,
                    "${Environment.DIRECTORY_DOWNLOADS}/TermX",
                )
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Failed to create MediaStore entry")
            try {
                contentResolver.openOutputStream(uri)?.use { output ->
                    FileInputStream(source).use { input -> input.copyTo(output, 64 * 1024) }
                } ?: throw IllegalStateException("Cannot open output stream")
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
            } catch (e: Exception) {
                contentResolver.delete(uri, null, null)
                throw e
            }
            return "Downloads/TermX"
        }

        val dir = File(
            getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: cacheDir,
            "TermX",
        ).apply { mkdirs() }
        val dest = File(dir, safeName)
        FileInputStream(source).use { input ->
            FileOutputStream(dest).use { output -> input.copyTo(output, 64 * 1024) }
        }
        return "Downloads/TermX"
    }
}
