package im.axi.axichat

import android.app.Activity
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.os.Handler
import android.os.Looper
import androidx.core.app.NotificationCompat
import com.dexterous.flutterlocalnotifications.FlutterLocalNotificationsPlugin
import com.pravera.flutter_foreground_task.FlutterForegroundTaskLifecycleListener
import com.pravera.flutter_foreground_task.FlutterForegroundTaskPlugin
import com.pravera.flutter_foreground_task.FlutterForegroundTaskStarter
import com.pravera.flutter_foreground_task.PreferencesKey
import com.pravera.flutter_foreground_task.models.NotificationContent
import com.pravera.flutter_foreground_task.service.ForegroundServiceManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

class AxichatApplication : Application() {
    internal lateinit var runtime: MessagingRuntime
        private set

    override fun onCreate() {
        super.onCreate()
        runtime = MessagingRuntime(this)
    }
}

internal class MessagingRuntime(private val app: Application) :
    FlutterForegroundTaskLifecycleListener {
    companion object {
        const val CHANNEL = "im.axi.axichat/messaging_runtime"
        const val NOTIFICATION_ID = 256
        private const val RESTORE_TIMEOUT_MS = 60_000L
    }

    private val handler = Handler(Looper.getMainLooper())
    private val service = ForegroundServiceManager()
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var activity: Activity? = null
    private var engineGeneration: String? = null
    private var workerGeneration: String? = null
    private var backgroundLaunch = false
    private var restoreDeadline: Runnable? = null
    private var drainingEngine: FlutterEngine? = null
    private var pendingEntrypoint: (() -> Unit)? = null

    init {
        NotificationContent.updateData(app, mapOf(
            PreferencesKey.NOTIFICATION_CONTENT_TEXT to app.getString(R.string.messaging_restoring)
        ))
        FlutterForegroundTaskPlugin.addTaskLifecycleListener(this)
    }

    fun attachActivity(owner: Activity): FlutterEngine {
        check(Looper.myLooper() == Looper.getMainLooper())
        activity = owner
        val current = ensureEngine(fromService = false)
        cancelRestoreDeadline()
        return current
    }

    fun activityCreated(owner: Activity) {
        if (activity !== owner) return
        channel?.invokeMethod("activity", true)
    }

    fun clockChanged(owner: Activity) {
        if (activity === owner) channel?.invokeMethod("clockChanged", null)
    }

    fun detachActivity(owner: Activity) {
        if (activity !== owner) return
        activity = null
        channel?.invokeMethod("activity", false)
        if (!owner.isChangingConfigurations && !service.isRunningService()) {
            requestShutdown("noBackgroundOwner")
        }
    }

    private fun ensureEngine(fromService: Boolean): FlutterEngine {
        engine?.let { return it }
        backgroundLaunch = fromService
        engineGeneration = UUID.randomUUID().toString()
        val created = FlutterEngine(app)
        created.plugins.add(ExportFilePlugin())
        engine = created
        AppContextChannels(app, created)
        migrateReservedReminder(created)
        channel = MethodChannel(created.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler(::handleCall)
        }
        if (fromService) {
            val expected = engineGeneration
            restoreDeadline = Runnable {
                if (expected == engineGeneration && activity == null) {
                    channel?.invokeMethod("cancelRestore", "timeout")
                    stopService()
                    requestShutdown("restoreTimeout")
                }
            }.also { handler.postDelayed(it, RESTORE_TIMEOUT_MS) }
        }
        val start = {
            created.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        }
        if (drainingEngine == null) start() else pendingEntrypoint = start
        return created
    }

    private fun handleCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "snapshot" -> result.success(mapOf(
                "generation" to engineGeneration,
                "workerGeneration" to workerGeneration,
                "backgroundLaunch" to backgroundLaunch,
                "restoringText" to app.getString(R.string.messaging_restoring),
                "activityAttached" to (activity != null)
            ))
            "appReady" -> {
                handler.post { requestShutdown("noBackgroundOwner") }
                result.success(null)
            }
            "takeNotificationLaunch" -> {
                val owner = activity as? MainActivity
                if (owner == null) result.success(null)
                else owner.takeNotificationLaunch(result)
            }
            "cancelReservedReminder" -> {
                val current = engine
                if (current == null) result.success(null)
                else cancelReservedReminder(current, result)
            }
            "restored" -> {
                if (call.argument<String>("generation") == engineGeneration) cancelRestoreDeadline()
                result.success(null)
            }
            "rejectRestore" -> {
                if (call.argument<String>("generation") == engineGeneration && activity == null) {
                    cancelRestoreDeadline()
                    stopService()
                    requestShutdown("restoreRejected")
                }
                result.success(null)
            }
            "status" -> {
                val worker = call.argument<String>("workerGeneration")
                val text = call.argument<String>("text")
                if (worker != null && worker == workerGeneration && text != null &&
                    call.argument<String>("generation") == engineGeneration) {
                    updateNotification(text)
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun updateNotification(text: String) {
        if (!service.isRunningService()) return
        val manager = app.getSystemService(NotificationManager::class.java)
        val active = manager.activeNotifications.firstOrNull {
            it.id == NOTIFICATION_ID && it.notification.flags and Notification.FLAG_FOREGROUND_SERVICE != 0
        } ?: return
        val notification = NotificationCompat.Builder(app, active.notification)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .build()
        manager.notify(NOTIFICATION_ID, notification)
    }

    private fun migrateReservedReminder(current: FlutterEngine) {
        val plugin = current.plugins.get(FlutterLocalNotificationsPlugin::class.java)
            as? FlutterLocalNotificationsPlugin ?: return
        plugin.onMethodCall(MethodCall("pendingNotificationRequests", null), object : MethodChannel.Result {
            override fun success(result: Any?) {
                val pending = result as? List<*> ?: return
                if (pending.any {
                    val entry = it as? Map<*, *>
                    (entry?.get("id") as? Number)?.toInt() == NOTIFICATION_ID
                }) {
                    cancelReservedReminder(current, null)
                }
            }
            override fun error(code: String, message: String?, details: Any?) = Unit
            override fun notImplemented() = Unit
        })
    }

    private fun cancelReservedReminder(current: FlutterEngine, result: MethodChannel.Result?) {
        val plugin = current.plugins.get(FlutterLocalNotificationsPlugin::class.java)
            as? FlutterLocalNotificationsPlugin
        if (plugin == null) {
            result?.error("notifications_unavailable", "Notification plugin unavailable", null)
            return
        }
        val manager = app.getSystemService(NotificationManager::class.java)
        val foreground = manager.activeNotifications.firstOrNull {
            it.id == NOTIFICATION_ID && it.notification.flags and Notification.FLAG_FOREGROUND_SERVICE != 0
        }
        val expectedWorker = workerGeneration
        plugin.onMethodCall(MethodCall("cancel", mapOf("id" to NOTIFICATION_ID)), object : MethodChannel.Result {
            override fun success(value: Any?) {
                if (foreground != null && expectedWorker == workerGeneration && service.isRunningService()) {
                    manager.notify(NOTIFICATION_ID, foreground.notification)
                }
                result?.success(null)
            }
            override fun error(code: String, message: String?, details: Any?) {
                result?.error(code, message, details)
            }
            override fun notImplemented() { result?.notImplemented() }
        })
    }

    private fun stopService() {
        if (service.isRunningService()) service.stop(app)
    }

    private fun cancelRestoreDeadline() {
        restoreDeadline?.let(handler::removeCallbacks)
        restoreDeadline = null
    }

    private fun requestShutdown(reason: String) {
        if (activity != null || service.isRunningService()) return
        val expected = engineGeneration
        channel?.invokeMethod("shutdown", reason, object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (result != true || expected != engineGeneration || activity != null || service.isRunningService()) return
                cancelRestoreDeadline()
                val stopped = engine ?: return
                val stoppedChannel = channel ?: return
                drainingEngine = stopped
                channel = null
                engine = null
                engineGeneration = null
                stoppedChannel.invokeMethod("dispose", null, object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        if (result != true) return
                        stoppedChannel.setMethodCallHandler(null)
                        stopped.destroy()
                        drainingEngine = null
                        pendingEntrypoint?.let { start ->
                            pendingEntrypoint = null
                            start()
                        }
                    }
                    override fun error(code: String, message: String?, details: Any?) {
                        throw IllegalStateException("Messaging runtime cleanup failed: $code")
                    }
                    override fun notImplemented() {
                        throw IllegalStateException("Messaging runtime cleanup is unavailable")
                    }
                })
            }
            override fun error(code: String, message: String?, details: Any?) = Unit
            override fun notImplemented() = Unit
        })
    }

    override fun onEngineCreate(flutterEngine: FlutterEngine?) {
        val generation = UUID.randomUUID().toString()
        workerGeneration = generation
        ensureEngine(fromService = true)
        flutterEngine?.let { worker ->
            MethodChannel(worker.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
                if (call.method == "workerGeneration") result.success(generation)
                else result.notImplemented()
            }
        }
        channel?.invokeMethod("worker", workerGeneration)
    }

    override fun onTaskStart(starter: FlutterForegroundTaskStarter) = Unit
    override fun onTaskRepeatEvent() = Unit
    override fun onTaskDestroy() = Unit
    override fun onEngineWillDestroy() {
        workerGeneration = null
        channel?.invokeMethod("worker", null)
        handler.post { requestShutdown("serviceStopped") }
    }
}
