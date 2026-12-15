package com.fayrooz.fayrooz

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.fayrooz.app/control"
    private val EVENT_CHANNEL = "com.fayrooz.app/events"
    private val REQUEST_MEDIA_PROJECTION = 1001
    private val REQUEST_OVERLAY = 1002

    private var pendingConfig: Map<String, Any>? = null
    private var pendingResult: MethodChannel.Result? = null
    private var eventSink: EventChannel.EventSink? = null

    private val serviceReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            val type = intent?.getStringExtra("type") ?: return
            val data = intent.getStringExtra("data") ?: ""
            eventSink?.success(mapOf("type" to type, "data" to data))
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val filter = IntentFilter("com.fayrooz.app.EVENT")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(serviceReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(serviceReceiver, filter)
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }
                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkOverlayPermission" -> {
                    result.success(Settings.canDrawOverlays(this))
                }
                "requestOverlayPermission" -> {
                    if (!Settings.canDrawOverlays(this)) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        )
                        startActivityForResult(intent, REQUEST_OVERLAY)
                    }
                    result.success(true)
                }
                "startSession" -> {
                    val args = call.arguments as? Map<String, Any> ?: emptyMap()
                    if (!Settings.canDrawOverlays(this)) {
                        result.error("NO_OVERLAY", "يرجى تفعيل صلاحية الظهور فوق التطبيقات أولاً", null)
                        return@setMethodCallHandler
                    }
                    pendingConfig = args
                    pendingResult = result
                    val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                    startActivityForResult(mpm.createScreenCaptureIntent(), REQUEST_MEDIA_PROJECTION)
                }
                "stopSession" -> {
                    val stopIntent = Intent(this, FayroozDubbingService::class.java).apply {
                        action = FayroozDubbingService.ACTION_STOP
                    }
                    startService(stopIntent)
                    result.success(true)
                }
                "updateSettings" -> {
                    val args = call.arguments as? Map<String, Any> ?: emptyMap()
                    val updateIntent = Intent(this, FayroozDubbingService::class.java).apply {
                        action = FayroozDubbingService.ACTION_UPDATE
                        putExtra("dubbingVolume", (args["dubbingVolume"] as? Number)?.toFloat() ?: 1.0f)
                        putExtra("originalVolume", (args["originalVolume"] as? Number)?.toFloat() ?: 0.3f)
                        putExtra("dubbingMuted", args["dubbingMuted"] as? Boolean ?: false)
                        putExtra("originalMuted", args["originalMuted"] as? Boolean ?: false)
                        putExtra("fontSize", (args["fontSize"] as? Number)?.toFloat() ?: 18f)
                        putExtra("bgOpacity", (args["bgOpacity"] as? Number)?.toFloat() ?: 0.85f)
                        putExtra("textColor", args["textColor"] as? String ?: "#FFFFFF")
                        putExtra("bgColor", args["bgColor"] as? String ?: "#111827")
                        putExtra("maxLines", (args["maxLines"] as? Number)?.toInt() ?: 4)
                        putExtra("overlayLocked", args["overlayLocked"] as? Boolean ?: false)
                        putExtra("showText", args["showText"] as? Boolean ?: true)
                    }
                    startService(updateIntent)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_MEDIA_PROJECTION) {
            if (resultCode == Activity.RESULT_OK && data != null) {
                val cfg = pendingConfig ?: emptyMap()
                val serviceIntent = Intent(this, FayroozDubbingService::class.java).apply {
                    action = FayroozDubbingService.ACTION_START
                    putExtra("resultCode", resultCode)
                    putExtra("resultData", data)
                    putExtra("apiKey", cfg["apiKey"] as? String ?: "")
                    putExtra("model", cfg["model"] as? String ?: "gemini-2.0-flash-exp")
                    putExtra("targetDialect", cfg["targetDialect"] as? String ?: "العربية الفصحى")
                    putExtra("whisperBoost", cfg["whisperBoost"] as? Boolean ?: true)
                    putExtra("genderMatch", cfg["genderMatch"] as? Boolean ?: true)
                    putExtra("dubbingVolume", (cfg["dubbingVolume"] as? Number)?.toFloat() ?: 1.0f)
                    putExtra("originalVolume", (cfg["originalVolume"] as? Number)?.toFloat() ?: 0.3f)
                    putExtra("dubbingMuted", cfg["dubbingMuted"] as? Boolean ?: false)
                    putExtra("originalMuted", cfg["originalMuted"] as? Boolean ?: false)
                    putExtra("fontSize", (cfg["fontSize"] as? Number)?.toFloat() ?: 18f)
                    putExtra("bgOpacity", (cfg["bgOpacity"] as? Number)?.toFloat() ?: 0.85f)
                    putExtra("textColor", cfg["textColor"] as? String ?: "#FFFFFF")
                    putExtra("bgColor", cfg["bgColor"] as? String ?: "#111827")
                    putExtra("maxLines", (cfg["maxLines"] as? Number)?.toInt() ?: 4)
                    putExtra("overlayLocked", cfg["overlayLocked"] as? Boolean ?: false)
                    putExtra("showText", cfg["showText"] as? Boolean ?: true)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(serviceIntent)
                } else {
                    startService(serviceIntent)
                }
                pendingResult?.success(true)
            } else {
                pendingResult?.error("DENIED", "تم رفض إذن التقاط الصوت الداخلي", null)
            }
            pendingResult = null
            pendingConfig = null
        }
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(serviceReceiver)
        } catch (_: Exception) {}
        super.onDestroy()
    }
}
