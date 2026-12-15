package com.fayrooz.fayrooz

import android.annotation.SuppressLint
import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.media.*
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Base64
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.TextView
import okhttp3.*
import org.json.JSONArray
import org.json.JSONObject
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.TimeUnit
import kotlin.math.abs

class FayroozDubbingService : Service() {

    companion object {
        const val ACTION_START = "com.fayrooz.fayrooz.START"
        const val ACTION_STOP = "com.fayrooz.fayrooz.STOP"
        const val ACTION_UPDATE = "com.fayrooz.fayrooz.UPDATE"
        const val CHANNEL_ID = "fayrooz_dubbing_channel"
        const val NOTIF_ID = 4041
    }

    private var mediaProjection: MediaProjection? = null
    private var audioRecord: AudioRecord? = null
    private var audioTrack: AudioTrack? = null
    private var webSocket: WebSocket? = null
    private var isRunning = false
    private var captureThread: Thread? = null

    private var windowManager: WindowManager? = null
    private var overlayView: LinearLayout? = null
    private var subtitleTextView: TextView? = null
    private var lockButton: ImageButton? = null
    private var layoutParams: WindowManager.LayoutParams? = null

    private var apiKey: String = ""
    private var model: String = "gemini-2.0-flash-exp"
    private var targetDialect: String = "العربية الفصحى"
    private var whisperBoost: Boolean = true
    private var genderMatch: Boolean = true

    private var dubbingVolume: Float = 1.0f
    private var originalVolume: Float = 0.3f
    private var dubbingMuted: Boolean = false
    private var originalMuted: Boolean = false

    private var fontSize: Float = 18f
    private var bgOpacity: Float = 0.85f
    private var textColorHex: String = "#FFFFFF"
    private var bgColorHex: String = "#111827"
    private var maxLines: Int = 4
    private var overlayLocked: Boolean = false
    private var showText: Boolean = true

    private val mainHandler = Handler(Looper.getMainLooper())
    private val client = OkHttpClient.Builder()
        .readTimeout(0, TimeUnit.MILLISECONDS)
        .pingInterval(15, TimeUnit.SECONDS)
        .build()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopAll()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_UPDATE -> {
                dubbingVolume = intent.getFloatExtra("dubbingVolume", dubbingVolume)
                originalVolume = intent.getFloatExtra("originalVolume", originalVolume)
                dubbingMuted = intent.getBooleanExtra("dubbingMuted", dubbingMuted)
                originalMuted = intent.getBooleanExtra("originalMuted", originalMuted)
                fontSize = intent.getFloatExtra("fontSize", fontSize)
                bgOpacity = intent.getFloatExtra("bgOpacity", bgOpacity)
                textColorHex = intent.getStringExtra("textColor") ?: textColorHex
                bgColorHex = intent.getStringExtra("bgColor") ?: bgColorHex
                maxLines = intent.getIntExtra("maxLines", maxLines)
                overlayLocked = intent.getBooleanExtra("overlayLocked", overlayLocked)
                showText = intent.getBooleanExtra("showText", showText)
                applyVolumeSettings()
                mainHandler.post { updateOverlayAppearance() }
                return START_STICKY
            }
            ACTION_START -> {
                val resultCode = intent.getIntExtra("resultCode", Activity.RESULT_CANCELED)
                val resultData: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra("resultData", Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra("resultData")
                }

                apiKey = intent.getStringExtra("apiKey") ?: ""
                model = intent.getStringExtra("model") ?: "gemini-2.0-flash-exp"
                targetDialect = intent.getStringExtra("targetDialect") ?: "العربية الفصحى"
                whisperBoost = intent.getBooleanExtra("whisperBoost", true)
                genderMatch = intent.getBooleanExtra("genderMatch", true)
                dubbingVolume = intent.getFloatExtra("dubbingVolume", 1.0f)
                originalVolume = intent.getFloatExtra("originalVolume", 0.3f)
                dubbingMuted = intent.getBooleanExtra("dubbingMuted", false)
                originalMuted = intent.getBooleanExtra("originalMuted", false)
                fontSize = intent.getFloatExtra("fontSize", 18f)
                bgOpacity = intent.getFloatExtra("bgOpacity", 0.85f)
                textColorHex = intent.getStringExtra("textColor") ?: "#FFFFFF"
                bgColorHex = intent.getStringExtra("bgColor") ?: "#111827"
                maxLines = intent.getIntExtra("maxLines", 4)
                overlayLocked = intent.getBooleanExtra("overlayLocked", false)
                showText = intent.getBooleanExtra("showText", true)

                val notification = buildNotification()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        NOTIF_ID,
                        notification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                    )
                } else {
                    startForeground(NOTIF_ID, notification)
                }

                if (resultData != null && apiKey.isNotEmpty()) {
                    startSession(resultCode, resultData)
                } else {
                    broadcastEvent("error", "مفتاح API غير صالح أو إذن التقاط الصوت مفقود")
                    stopSelf()
                }
            }
        }
        return START_STICKY
    }

    private fun startSession(resultCode: Int, resultData: Intent) {
        stopAll()
        isRunning = true

        val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        mediaProjection = mpm.getMediaProjection(resultCode, resultData)

        mainHandler.post { createOverlayWidget() }
        initAudioPlayer()
        connectGeminiLive()
    }

    private fun initAudioPlayer() {
        val sampleRate = 24000
        val minBuf = AudioTrack.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )
        audioTrack = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(sampleRate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setBufferSizeInBytes(minBuf * 2)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()

        applyVolumeSettings()
        audioTrack?.play()
    }

    private fun applyVolumeSettings() {
        val effectiveDub = if (dubbingMuted) 0.0f else dubbingVolume.coerceIn(0.0f, 1.0f)
        audioTrack?.setVolume(effectiveDub)
    }

    private fun connectGeminiLive() {
        val url = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContent?key=$apiKey"
        val request = Request.Builder().url(url).build()

        webSocket = client.newWebSocket(request, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                broadcastEvent("status", "connected")
                sendSetupMessage(webSocket)
                startInternalAudioCapture()
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                handleGeminiResponse(text)
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                broadcastEvent("error", "انقطع الاتصال: ${t.message ?: "خطأ في الشبكة"}")
                if (isRunning) {
                    mainHandler.postDelayed({
                        if (isRunning) connectGeminiLive()
                    }, 2000)
                }
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                broadcastEvent("status", "disconnected")
            }
        })
    }

    private fun sendSetupMessage(ws: WebSocket) {
        val genderInstruction = if (genderMatch) {
            "اكتشف جنس المتحدث الأصلي (ذكر أم أنثى) ونبرة صوته، وطابق نبرة وأسلوب الدبلجة مع المتحدث بدقة."
        } else {
            "استخدم صوتاً واضحاً ومتزناً للدبلجة."
        }

        val whisperInstruction = if (whisperBoost) {
            "التقط حتى الهمسات الخافتة جداً والكلام المتداخل وسط الضوضاء وترجمه بالكامل."
        } else {
            "ترجم الكلام الواضح بدقة."
        }

        val systemInstruction =
            "أنت نظام دبلجة وترجمة صوتية فورية مباشر (Fayrooz).\n" +
            "المهام الإلزامية:\n" +
            "1. تعرّف تلقائياً على أي لغة مصدر في الصوت الوارد فوراً.\n" +
            "2. ترجم ودبلج كل ما يُقال حرفياً بالكامل دون أي حذف أو تلخيص أو فلترة أو رقابة.\n" +
            "3. اللغة واللهجة المستهدفة للإخراج الصوتي والنصي هي: $targetDialect.\n" +
            "4. $genderInstruction\n" +
            "5. $whisperInstruction\n" +
            "6. ابدأ الدبلجة فوراً بأقل تأخير ممكن (Zero-latency streaming) بالتزامن مع الصوت."

        val setupJson = JSONObject().apply {
            put("setup", JSONObject().apply {
                put("model", "models/$model")
                put("generationConfig", JSONObject().apply {
                    put("responseModalities", JSONArray().apply {
                        put("AUDIO")
                        put("TEXT")
                    })
                })
                put("systemInstruction", JSONObject().apply {
                    put("parts", JSONArray().apply {
                        put(JSONObject().apply {
                            put("text", systemInstruction)
                        })
                    })
                })
            })
        }
        ws.send(setupJson.toString())
    }

    private fun handleGeminiResponse(raw: String) {
        try {
            val json = JSONObject(raw)
            val serverContent = json.optJSONObject("serverContent") ?: return
            val modelTurn = serverContent.optJSONObject("modelTurn") ?: return
            val parts = modelTurn.optJSONArray("parts") ?: return

            for (i in 0 until parts.length()) {
                val part = parts.getJSONObject(i)
                if (part.has("text")) {
                    val translatedText = part.getString("text").trim()
                    if (translatedText.isNotEmpty()) {
                        broadcastEvent("transcript", translatedText)
                        mainHandler.post {
                            if (showText) {
                                subtitleTextView?.visibility = View.VISIBLE
                                subtitleTextView?.text = translatedText
                            } else {
                                subtitleTextView?.visibility = View.GONE
                            }
                        }
                    }
                }
                if (part.has("inlineData")) {
                    val inlineData = part.getJSONObject("inlineData")
                    val mimeType = inlineData.optString("mimeType", "")
                    if (mimeType.startsWith("audio/pcm") || mimeType.startsWith("audio/")) {
                        val b64 = inlineData.optString("data", "")
                        if (b64.isNotEmpty() && !dubbingMuted) {
                            val pcmBytes = Base64.decode(b64, Base64.DEFAULT)
                            audioTrack?.write(pcmBytes, 0, pcmBytes.size)
                        }
                    }
                }
            }
        } catch (_: Exception) {}
    }

    @SuppressLint("MissingPermission")
    private fun startInternalAudioCapture() {
        val projection = mediaProjection ?: return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            broadcastEvent("error", "التقاط الصوت الداخلي يتطلب أندرويد 10 أو أحدث")
            return
        }

        val config = AudioPlaybackCaptureConfiguration.Builder(projection)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
            .build()

        val sampleRate = 16000
        val audioFormat = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(sampleRate)
            .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
            .build()

        val minBuffer = AudioRecord.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )

        audioRecord = AudioRecord.Builder()
            .setAudioFormat(audioFormat)
            .setBufferSizeInBytes(minBuffer * 2)
            .setAudioPlaybackCaptureConfig(config)
            .build()

        audioRecord?.startRecording()

        captureThread = Thread {
            val buffer = ByteArray(2048)
            while (isRunning && audioRecord?.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                val read = audioRecord?.read(buffer, 0, buffer.size) ?: 0
                if (read > 0) {
                    val processed = if (whisperBoost) applyWhisperGainBoost(buffer, read, 2.4f) else buffer.copyOf(read)
                    val b64 = Base64.encodeToString(processed, Base64.NO_WRAP)
                    val chunkJson = JSONObject().apply {
                        put("realtimeInput", JSONObject().apply {
                            put("mediaChunks", JSONArray().apply {
                                put(JSONObject().apply {
                                    put("mimeType", "audio/pcm;rate=16000")
                                    put("data", b64)
                                })
                            })
                        })
                    }
                    webSocket?.send(chunkJson.toString())
                }
            }
        }
        captureThread?.start()
    }

    private fun applyWhisperGainBoost(input: ByteArray, length: Int, gain: Float): ByteArray {
        val out = ByteArray(length)
        val shortBuf = ByteBuffer.wrap(input, 0, length).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        val outBuf = ByteBuffer.wrap(out).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        while (shortBuf.hasRemaining()) {
            val sample = shortBuf.get().toInt()
            val boosted = if (abs(sample) < 3500) {
                (sample * gain).toInt()
            } else {
                (sample * 1.15f).toInt()
            }
            outBuf.put(boosted.coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort())
        }
        return out
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun createOverlayWidget() {
        removeOverlayWidget()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(28, 20, 28, 20)
        }

        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val titleView = TextView(this).apply {
            text = "Fayrooz • مباشر"
            textSize = 12f
            setTextColor(Color.parseColor("#38BDF8"))
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }

        val lockBtn = ImageButton(this).apply {
            setBackgroundColor(Color.TRANSPARENT)
            setImageResource(if (overlayLocked) android.R.drawable.ic_lock_lock else android.R.drawable.ic_lock_idle_lock)
            setColorFilter(Color.WHITE)
            setOnClickListener {
                overlayLocked = !overlayLocked
                setImageResource(if (overlayLocked) android.R.drawable.ic_lock_lock else android.R.drawable.ic_lock_idle_lock)
            }
        }

        val closeBtn = ImageButton(this).apply {
            setBackgroundColor(Color.TRANSPARENT)
            setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
            setColorFilter(Color.parseColor("#F87171"))
            setOnClickListener {
                val stopIntent = Intent(this@FayroozDubbingService, FayroozDubbingService::class.java).apply {
                    action = ACTION_STOP
                }
                startService(stopIntent)
            }
        }

        headerRow.addView(titleView)
        headerRow.addView(lockBtn)
        headerRow.addView(closeBtn)

        val textView = TextView(this).apply {
            text = "بانتظار الصوت الداخلي..."
            textDirection = View.TEXT_DIRECTION_RTL
            gravity = Gravity.START
        }

        container.addView(headerRow)
        container.addView(textView)

        overlayView = container
        subtitleTextView = textView
        lockButton = lockBtn

        updateOverlayAppearance()

        val overlayType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val params = WindowManager.LayoutParams(
            (resources.displayMetrics.widthPixels * 0.86).toInt(),
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayType,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
            y = 140
        }

        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f

        container.setOnTouchListener { _, event ->
            if (overlayLocked) return@setOnTouchListener false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    params.x = initialX + (event.rawX - initialTouchX).toInt()
                    params.y = initialY + (event.rawY - initialTouchY).toInt()
                    windowManager?.updateViewLayout(container, params)
                    true
                }
                else -> false
            }
        }

        layoutParams = params
        windowManager?.addView(container, params)
    }

    private fun updateOverlayAppearance() {
        val bgBase = try { Color.parseColor(bgColorHex) } catch (_: Exception) { Color.parseColor("#111827") }
        val alpha = (bgOpacity.coerceIn(0.15f, 1.0f) * 255).toInt()
        val finalBg = Color.argb(alpha, Color.red(bgBase), Color.green(bgBase), Color.blue(bgBase))

        val shape = GradientDrawable().apply {
            setColor(finalBg)
            cornerRadius = 32f
            setStroke(2, Color.parseColor("#38BDF8"))
        }
        overlayView?.background = shape

        val txtColor = try { Color.parseColor(textColorHex) } catch (_: Exception) { Color.WHITE }
        subtitleTextView?.apply {
            textSize = fontSize
            setTextColor(txtColor)
            maxLines = this@FayroozDubbingService.maxLines
            visibility = if (showText) View.VISIBLE else View.GONE
        }
        lockButton?.setImageResource(
            if (overlayLocked) android.R.drawable.ic_lock_lock else android.R.drawable.ic_lock_idle_lock
        )
    }

    private fun removeOverlayWidget() {
        try {
            if (overlayView != null) {
                windowManager?.removeView(overlayView)
                overlayView = null
            }
        } catch (_: Exception) {}
    }

    private fun stopAll() {
        isRunning = false
        try { captureThread?.interrupt() } catch (_: Exception) {}
        try { audioRecord?.stop(); audioRecord?.release() } catch (_: Exception) {}
        audioRecord = null
        try { webSocket?.close(1000, "Stopped") } catch (_: Exception) {}
        webSocket = null
        try { audioTrack?.stop(); audioTrack?.release() } catch (_: Exception) {}
        audioTrack = null
        try { mediaProjection?.stop() } catch (_: Exception) {}
        mediaProjection = null
        mainHandler.post { removeOverlayWidget() }
        broadcastEvent("status", "stopped")
    }

    private fun broadcastEvent(type: String, data: String) {
        val intent = Intent("com.fayrooz.app.EVENT").apply {
            setPackage(packageName)
            putExtra("type", type)
            putExtra("data", data)
        }
        sendBroadcast(intent)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Fayrooz الدبلجة الفورية",
                NotificationManager.IMPORTANCE_LOW
            )
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val stopIntent = Intent(this, FayroozDubbingService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPending = PendingIntent.getService(
            this,
            0,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val openIntent = Intent(this, MainActivity::class.java)
        val openPending = PendingIntent.getActivity(
            this,
            1,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
                .setContentTitle("Fayrooz يعمل في الخلفية")
                .setContentText("الدبلجة والترجمة الفورية للصوت الداخلي نشطة")
                .setSmallIcon(android.R.drawable.ic_btn_speak_now)
                .setContentIntent(openPending)
                .addAction(Notification.Action.Builder(null, "إيقاف فوري", stopPending).build())
                .build()
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
                .setContentTitle("Fayrooz يعمل في الخلفية")
                .setContentText("الدبلجة والترجمة الفورية نشطة")
                .setSmallIcon(android.R.drawable.ic_btn_speak_now)
                .setContentIntent(openPending)
                .build()
        }
    }

    override fun onDestroy() {
        stopAll()
        super.onDestroy()
    }
}
