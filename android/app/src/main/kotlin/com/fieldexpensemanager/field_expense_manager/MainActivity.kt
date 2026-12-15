package com.fieldexpensemanager.field_expense_manager

import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val PDF_RENDERER_CHANNEL = "com.fieldexpensemanager/pdf_renderer"
    private val APP_UPDATE_CHANNEL = "com.fieldexpensemanager/app_update"
    private val SHARE_CHANNEL = "com.fieldexpensemanager/share"
    private val STORAGE_CHANNEL = "com.fieldexpensemanager/storage"

    /** Saved state flag: the launch intent's share was already taken or ignored. */
    private val KEY_LAUNCH_SHARE_HANDLED = "launch_share_handled"

    /**
     * Share inbox. A shared file is kept here until the Flutter side asks for it
     * ("takePendingShare"). Flutter asks at startup and every time the app comes
     * to the foreground, so a share can't be lost when it arrives while Flutter
     * is still starting (e.g. after Android killed the sleeping app).
     */
    private var pendingShare: Intent? = null
    private var shareChannel: MethodChannel? = null

    /** File copying and PDF rendering run here, never on the main thread. */
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        val launchIntent = intent
        // Android replays the ORIGINAL launch intent when the activity is reopened
        // from Recents or recreated after process death. Only a fresh launch counts.
        val fromHistory = launchIntent != null &&
            (launchIntent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        val alreadyHandled = savedInstanceState?.getBoolean(KEY_LAUNCH_SHARE_HANDLED) == true
        if (isShareIntent(launchIntent) && !fromHistory && !alreadyHandled) {
            pendingShare = Intent(launchIntent)
        }
        super.onCreate(savedInstanceState)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean(KEY_LAUNCH_SHARE_HANDLED, true)
        super.onSaveInstanceState(outState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (isShareIntent(intent)) {
            pendingShare = Intent(intent)
            // Nudge Flutter if it is already running; if not, it collects the
            // share itself as soon as it starts or resumes.
            shareChannel?.invokeMethod("shareReceived", null)
        }
    }

    override fun onDestroy() {
        shareChannel?.setMethodCallHandler(null)
        shareChannel = null
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // Device ABIs in order of preference, used to pick the right split APK
        // from a GitHub release (e.g. app-arm64-v8a-release.apk).
        MethodChannel(messenger, APP_UPDATE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getSupportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                // Material You: the wallpaper's main accent colour (Android 12+).
                "wallpaperAccent" -> result.success(
                    if (Build.VERSION.SDK_INT >= 31) {
                        getColor(android.R.color.system_accent1_500)
                    } else {
                        null
                    },
                )
                else -> result.notImplemented()
            }
        }

        // Shared folders (Documents, Download) for backups and reports, and
        // opening those files in other apps. Neither needs a storage
        // permission on Android 11+: apps may create files there and read
        // their own, and FileProvider grants the viewer read access.
        MethodChannel(messenger, STORAGE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "sharedFolders" -> {
                    @Suppress("DEPRECATION")
                    result.success(
                        mapOf(
                            "sdkInt" to Build.VERSION.SDK_INT,
                            "documents" to Environment.getExternalStoragePublicDirectory(
                                Environment.DIRECTORY_DOCUMENTS,
                            ).absolutePath,
                            "downloads" to Environment.getExternalStoragePublicDirectory(
                                Environment.DIRECTORY_DOWNLOADS,
                            ).absolutePath,
                        ),
                    )
                }
                "openFile" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("INVALID_ARGS", "path must not be null", null)
                    } else {
                        result.success(openFile(File(path), call.argument<String>("mimeType")))
                    }
                }
                else -> result.notImplemented()
            }
        }

        shareChannel = MethodChannel(messenger, SHARE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takePendingShare" -> {
                        val share = pendingShare
                        pendingShare = null
                        if (share == null) {
                            result.success(emptyList<Map<String, Any?>>())
                        } else {
                            runInBackground(result) { copySharedFiles(share) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(messenger, PDF_RENDERER_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getPdfPageCount" -> {
                    val pdfPath = call.argument<String>("pdfPath")
                    if (pdfPath == null) {
                        result.error("INVALID_ARGS", "pdfPath must not be null", null)
                    } else {
                        runInBackground(result) { pdfPageCount(File(pdfPath)) }
                    }
                }
                "renderPdfPage" -> {
                    val pdfPath = call.argument<String>("pdfPath")
                    val outputDir = call.argument<String>("outputDir")
                    val pageIndex = call.argument<Int>("pageIndex")
                    if (pdfPath == null || outputDir == null || pageIndex == null) {
                        result.error("INVALID_ARGS", "pdfPath, outputDir and pageIndex are required", null)
                    } else {
                        runInBackground(result) {
                            renderPdfPage(File(pdfPath), File(outputDir), pageIndex)
                        }
                    }
                }
                "renderPdfPages" -> {
                    val pdfPath = call.argument<String>("pdfPath")
                    val outputDir = call.argument<String>("outputDir")
                    val maxPages = call.argument<Int>("maxPages")
                    if (pdfPath == null || outputDir == null) {
                        result.error("INVALID_ARGS", "pdfPath and outputDir must not be null", null)
                    } else {
                        runInBackground(result) {
                            val file = File(pdfPath)
                            if (!file.exists()) throw IllegalArgumentException("PDF file does not exist at $pdfPath")
                            renderPdfFile(file, outputDir, maxPages)
                        }
                    }
                }
                "renderPdfData" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val outputDir = call.argument<String>("outputDir")
                    val maxPages = call.argument<Int>("maxPages")
                    if (bytes == null || outputDir == null) {
                        result.error("INVALID_ARGS", "bytes and outputDir must not be null", null)
                    } else {
                        runInBackground(result) {
                            val tempFile = File.createTempFile("temp_render_", ".pdf", cacheDir)
                            try {
                                tempFile.writeBytes(bytes)
                                renderPdfFile(tempFile, outputDir, maxPages)
                            } finally {
                                tempFile.delete()
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Runs [work] off the main thread and replies on the main thread. */
    private fun runInBackground(result: MethodChannel.Result, work: () -> Any?) {
        ioExecutor.execute {
            try {
                val value = work()
                mainHandler.post { result.success(value) }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("NATIVE_ERROR", e.localizedMessage ?: e.toString(), null)
                }
            }
        }
    }

    // ---------------------------------------------------------------- storage

    /** Opens [file] in an app that can show it. False if none can, or it's missing. */
    private fun openFile(file: File, mimeType: String?): Boolean {
        if (!file.exists()) return false
        val type = mimeType
            ?: MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension.lowercase())
            ?: "*/*"
        return try {
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val view = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, type)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(view)
            true
        } catch (e: ActivityNotFoundException) {
            false
        } catch (e: IllegalArgumentException) {
            // Not inside a folder FileProvider shares.
            android.util.Log.w("MainActivity", "Can't open ${file.path}", e)
            false
        }
    }

    // ---------------------------------------------------------------- sharing

    private fun isShareIntent(intent: Intent?): Boolean =
        intent?.action == Intent.ACTION_SEND || intent?.action == Intent.ACTION_SEND_MULTIPLE

    @Suppress("DEPRECATION")
    private fun sharedUris(intent: Intent): List<Uri> {
        val uris = mutableListOf<Uri>()
        if (intent.action == Intent.ACTION_SEND) {
            val uri: Uri? = if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }
            if (uri != null) uris.add(uri)
        } else {
            val list: List<Uri>? = if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM)
            }
            if (list != null) uris.addAll(list)
        }
        // Some apps only put the files in ClipData.
        if (uris.isEmpty()) {
            val clip = intent.clipData
            if (clip != null) {
                for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let { uris.add(it) }
            }
        }
        return uris
    }

    /** Copies each shared file into the app cache and describes it for Flutter. */
    private fun copySharedFiles(intent: Intent): List<Map<String, Any?>> {
        val dir = File(cacheDir, "shared").apply { mkdirs() }
        // Drop copies from earlier shares that are older than a day.
        val cutoff = System.currentTimeMillis() - 24L * 60 * 60 * 1000
        dir.listFiles()?.forEach { if (it.lastModified() < cutoff) it.delete() }

        val files = mutableListOf<Map<String, Any?>>()
        for (uri in sharedUris(intent)) {
            try {
                val mimeType = contentResolver.getType(uri) ?: intent.type
                val name = safeFileName(displayName(uri), mimeType)
                val target = File(dir, "${System.currentTimeMillis()}_${files.size}_$name")
                val input = if (uri.scheme == "file") {
                    File(uri.path ?: continue).inputStream()
                } else {
                    contentResolver.openInputStream(uri) ?: continue
                }
                input.use { inp -> FileOutputStream(target).use { out -> inp.copyTo(out) } }
                files.add(mapOf("path" to target.absolutePath, "mimeType" to mimeType, "name" to name))
            } catch (e: Exception) {
                android.util.Log.w("MainActivity", "Could not read shared file $uri", e)
            }
        }
        return files
    }

    private fun displayName(uri: Uri): String? {
        if (uri.scheme == "file") return uri.lastPathSegment
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
        } catch (e: Exception) {
            null
        }
    }

    private fun safeFileName(name: String?, mimeType: String?): String {
        var base = (name ?: "shared_file").replace(Regex("[\\\\/:*?\"<>|]"), "_")
        if (!base.contains('.')) {
            val ext = mimeType?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) }
            if (ext != null) base = "$base.$ext"
        }
        return base
    }

    // -------------------------------------------------------------------- PDF

    private fun pdfPageCount(file: File): Int {
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
            PdfRenderer(pfd).use { renderer -> return renderer.pageCount }
        }
    }

    /** Renders one page (0-based) to a JPEG in [outputDir]; returns its path. */
    private fun renderPdfPage(file: File, outputDir: File, pageIndex: Int): String {
        if (!outputDir.exists()) outputDir.mkdirs()
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
            PdfRenderer(pfd).use { renderer ->
                renderer.openPage(pageIndex).use { page -> return writePage(page, outputDir, pageIndex) }
            }
        }
    }

    private fun renderPdfFile(file: File, outputDirPath: String, maxPages: Int?): List<String> {
        val targetDir = File(outputDirPath)
        if (!targetDir.exists()) targetDir.mkdirs()
        val imagePaths = mutableListOf<String>()
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
            PdfRenderer(pfd).use { renderer ->
                val count = if (maxPages != null && maxPages > 0) {
                    minOf(renderer.pageCount, maxPages)
                } else {
                    renderer.pageCount
                }
                for (i in 0 until count) {
                    renderer.openPage(i).use { page -> imagePaths.add(writePage(page, targetDir, i)) }
                }
            }
        }
        return imagePaths
    }

    private fun writePage(page: PdfRenderer.Page, targetDir: File, index: Int): String {
        val bitmap = Bitmap.createBitmap(page.width * 2, page.height * 2, Bitmap.Config.ARGB_8888)
        try {
            bitmap.eraseColor(Color.WHITE)
            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
            val outFile = File(targetDir, "pdf_page_${UUID.randomUUID()}_${index + 1}.jpg")
            FileOutputStream(outFile).use { fos -> bitmap.compress(Bitmap.CompressFormat.JPEG, 85, fos) }
            return outFile.absolutePath
        } finally {
            bitmap.recycle()
        }
    }
}
