package im.axi.axichat

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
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
    private companion object { const val REQUEST_SAVE = 28505 }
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
                type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(filename.substringAfterLast('.'))
                    ?: "application/octet-stream"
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
