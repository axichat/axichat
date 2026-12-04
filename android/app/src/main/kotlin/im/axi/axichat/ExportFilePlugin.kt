package im.axi.axichat

import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Process
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import android.widget.Toast
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.IOException
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.Executors

class ExportFilePlugin : FlutterPlugin, ActivityAware, PluginRegistry.ActivityResultListener {
    private companion object {
        const val REQUEST_SAVE = 28505
        const val TRANSFER_CHANNEL = "axichat.transfers"
    }
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private var binding: ActivityPluginBinding? = null
    private var selection: MethodChannel.Result? = null
    private val io = Executors.newSingleThreadExecutor()
    private val destinations = mutableMapOf<String, Uri>()
    private val outputs = mutableMapOf<String, OutputStream>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "im.axi.axichat/exports")
        channel.setMethodCallHandler(::handle)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "showCompletedTransfer") {
            io.execute { showCompletedTransfer(call, result) }
            return
        }
        if (call.method == "viewDocument") {
            val activity = binding?.activity
            val uri = call.argument<String>("location")?.let(Uri::parse)
            if (activity == null || uri == null || uri.scheme != ContentResolver.SCHEME_CONTENT ||
                uri.authority.isNullOrBlank()) {
                result.success(false)
                return
            }
            io.execute {
                try {
                    val intent = documentViewIntent(uri, context.contentResolver.getType(uri))
                    activity.runOnUiThread {
                        if (binding?.activity != activity) {
                            result.success(false)
                            return@runOnUiThread
                        }
                        result.success(activity.openDocument(intent))
                    }
                } catch (_: SecurityException) {
                    result.success(false)
                } catch (_: IllegalArgumentException) {
                    result.success(false)
                }
            }
            return
        }
        if (call.method == "select") {
            val activity = binding?.activity
            val filename = call.argument<String>("filename")
            if (activity == null || selection != null || filename.isNullOrBlank() ||
                filename.contains('/') || filename.contains('\\')) {
                result.error("destination_unavailable", "Cannot select a destination", null)
                return
            }
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = documentMimeType(filename)
                putExtra(Intent.EXTRA_TITLE, filename)
            }
            selection = result
            try {
                activity.startActivityForResult(intent, REQUEST_SAVE)
            } catch (_: ActivityNotFoundException) {
                selection = null
                result.error("destination_unavailable", "Document picker unavailable", null)
            } catch (_: SecurityException) {
                selection = null
                result.error("permission_denied", "Document picker permission denied", null)
            }
            return
        }
        io.execute {
            val handle = call.argument<String>("handle")
            val uri = destinations[handle]
            if (handle == null || uri == null) {
                result.error("destination_unavailable", "Destination access expired", null)
                return@execute
            }
            try {
                when (call.method) {
                    "open" -> {
                        if (outputs.containsKey(handle)) throw IOException("Destination already open")
                        val resolver = context.contentResolver
                        val reportedSize = resolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use {
                            val index = it.getColumnIndex(OpenableColumns.SIZE)
                            if (index >= 0 && it.moveToFirst() && !it.isNull(index)) it.getLong(index) else null
                        }
                        val size = reportedSize?.takeIf { it >= 0 }
                            ?: resolver.openFileDescriptor(uri, "r")?.use { it.statSize }
                        if (size != 0L) throw IOException("Cannot confirm the destination is empty")
                        outputs[handle] = resolver.openOutputStream(uri, "wt")
                            ?: throw IOException("Destination cannot be opened")
                    }
                    "write" -> {
                        val bytes = call.argument<ByteArray>("bytes") ?: throw IOException("Missing bytes")
                        val output = outputs[handle] ?: throw IOException("Destination not open")
                        output.write(bytes)
                    }
                    "finish" -> {
                        val output = outputs.remove(handle) ?: throw IOException("Destination not open")
                        output.use { it.flush() }
                    }
                    "release" -> {
                        try {
                            outputs.remove(handle)?.close()
                        } finally {
                            destinations.remove(handle)
                        }
                    }
                    else -> { result.notImplemented(); return@execute }
                }
                result.success(null)
            } catch (_: IOException) {
                result.error("write_failed", "Unable to write the selected destination", null)
            } catch (_: SecurityException) {
                result.error("permission_denied", "Destination permission denied", null)
            } catch (_: IllegalArgumentException) {
                result.error("destination_unavailable", "Document provider cannot handle this destination", null)
            }
        }
    }

    private fun showCompletedTransfer(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<Int>("id")
        val channelName = call.argument<String>("channelName")
        val title = call.argument<String>("title")
        val filename = call.argument<String>("filename")
        val openLabel = call.argument<String>("openLabel")
        val uri = call.argument<String>("location")?.let(Uri::parse)
        if (id == null || channelName.isNullOrBlank() || title.isNullOrBlank() ||
            filename.isNullOrBlank() || openLabel.isNullOrBlank() || uri == null ||
            uri.scheme != ContentResolver.SCHEME_CONTENT || uri.authority.isNullOrBlank()) {
            result.success(false)
            return
        }
        val manager = NotificationManagerCompat.from(context)
        if (!manager.areNotificationsEnabled()) {
            result.success(false)
            return
        }
        try {
            val openDocument = Intent(context, OpenExportDocumentActivity::class.java).apply {
                setDataAndType(uri, documentMimeType(filename))
                putExtra(Intent.EXTRA_TITLE, filename)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val view = PendingIntent.getActivity(
                context, id, openDocument,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val service = context.getSystemService(NotificationManager::class.java)
                if (service?.getNotificationChannel(TRANSFER_CHANNEL) == null) {
                    service?.createNotificationChannel(NotificationChannel(
                        TRANSFER_CHANNEL, channelName, NotificationManager.IMPORTANCE_LOW,
                    ))
                }
            }
            manager.notify(id, NotificationCompat.Builder(context, TRANSFER_CHANNEL)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(filename)
                .setContentIntent(view)
                .addAction(0, openLabel, view)
                .setSilent(true)
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setAutoCancel(true)
                .build())
            result.success(true)
        } catch (_: SecurityException) {
            result.success(false)
        } catch (_: IllegalArgumentException) {
            result.success(false)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_SAVE) return false
        val result = selection ?: return true
        selection = null
        if (resultCode != Activity.RESULT_OK) { result.success(null); return true }
        val uri = data?.data
        if (uri == null) {
            result.error("destination_unavailable", "Picker returned no destination", null)
            return true
        }
        io.execute {
            try {
                val name = context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else null
                }
                if (name.isNullOrBlank()) throw IOException("Missing destination name")
                val handle = UUID.randomUUID().toString()
                destinations[handle] = uri
                result.success(mapOf("handle" to handle, "filename" to name, "location" to uri.toString()))
            } catch (_: IOException) {
                result.error("destination_unavailable", "Unable to read destination metadata", null)
            } catch (_: SecurityException) {
                result.error("permission_denied", "Destination permission denied", null)
            } catch (_: IllegalArgumentException) {
                result.error("destination_unavailable", "Unable to read destination metadata", null)
            }
        }
        return true
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        this.binding = binding
        binding.addActivityResultListener(this)
    }
    override fun onDetachedFromActivityForConfigChanges() {
        binding?.removeActivityResultListener(this)
        binding = null
    }
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)
    override fun onDetachedFromActivity() {
        onDetachedFromActivityForConfigChanges()
        selection?.error("destination_unavailable", "Activity closed", null)
        selection = null
    }
    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        io.execute {
            outputs.values.forEach { try { it.close() } catch (_: IOException) {} }
            outputs.clear()
            destinations.clear()
        }
        io.shutdown()
    }
}

internal class OpenExportDocumentActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uri = intent.data
        val filename = intent.getStringExtra(Intent.EXTRA_TITLE)
        if (uri != null && uri.scheme == ContentResolver.SCHEME_CONTENT &&
            !uri.authority.isNullOrBlank() && !filename.isNullOrBlank()) {
            val canRead = checkUriPermission(
                uri, Process.myPid(), Process.myUid(), Intent.FLAG_GRANT_READ_URI_PERMISSION,
            ) == PackageManager.PERMISSION_GRANTED
            if (!canRead || !openDocument(documentViewIntent(uri, intent.type))) {
                Toast.makeText(
                    this, getString(R.string.export_open_in_files, filename), Toast.LENGTH_LONG,
                ).show()
            }
        }
        finish()
    }
}

private fun documentMimeType(filename: String): String =
    MimeTypeMap.getSingleton().getMimeTypeFromExtension(filename.substringAfterLast('.').lowercase())
        ?: "application/octet-stream"

private fun documentViewIntent(uri: Uri, mimeType: String?): Intent = Intent(Intent.ACTION_VIEW).apply {
    setDataAndType(uri, mimeType ?: "application/octet-stream")
    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
}

private fun Activity.openDocument(intent: Intent): Boolean = try {
    startActivity(intent)
    true
} catch (_: ActivityNotFoundException) {
    false
} catch (_: SecurityException) {
    false
} catch (_: IllegalArgumentException) {
    false
}
