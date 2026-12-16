package com.botders.bot_ders

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Android'in kendi ses tanıması (SpeechRecognizer). Zayıf tabletlerde Whisper yerine
 * kullanılır: model cihazda çalışmadığı için işlemciyi ve belleği yormaz.
 *
 * - Android 12 ve üstünde varsa cihaz içi (çevrimdışı) tanıyıcı denenir; dil desteklenmezse
 *   bu oturumda normal tanıyıcıya geçilir.
 * - Her dinlemede tanıyıcı yeniden kurulur (bazı cihazlarda "meşgul" hatası kalıcı oluyor).
 * - Tanıyıcının başlama ve bitiş "bip" sesi, istenirse sesler kısa süre kısılarak duyulmaz.
 */
class SystemStt(private val context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var recognizer: SpeechRecognizer? = null
    private var events: EventChannel.EventSink? = null
    private var onDeviceBroken = false
    private var usingOnDevice = false
    private var muteBeep = true
    private val mutedStreams = mutableListOf<Int>()
    private var session = 0

    init {
        MethodChannel(messenger, "botders/system_stt").setMethodCallHandler(this)
        EventChannel(messenger, "botders/system_stt/events").setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
        events = sink
    }

    override fun onCancel(arguments: Any?) {
        events = null
    }

    private fun emit(map: Map<String, Any?>) {
        main.post { events?.success(map) }
    }

    override fun onMethodCall(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "info" -> result.success(info())
                "start" -> {
                    val lang = call.argument<String>("lang") ?: "tr-TR"
                    val preferOffline = call.argument<Boolean>("preferOffline") ?: false
                    val onDevice = call.argument<Boolean>("onDevice") ?: true
                    muteBeep = call.argument<Boolean>("muteBeep") ?: true
                    val silenceMs = call.argument<Int>("silenceMs") ?: 0
                    result.success(start(lang, preferOffline, onDevice, silenceMs))
                }
                "stop" -> {
                    recognizer?.stopListening()
                    result.success(true)
                }
                "cancel" -> {
                    cancel()
                    result.success(true)
                }
                "unmute" -> {
                    unmute()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("SYSTEM_STT", e.message, null)
        }
    }

    private fun info(): Map<String, Any?> {
        val available = try {
            SpeechRecognizer.isRecognitionAvailable(context)
        } catch (e: Exception) {
            false
        }
        val onDevice = if (Build.VERSION.SDK_INT >= 31) {
            try {
                SpeechRecognizer.isOnDeviceRecognitionAvailable(context)
            } catch (e: Exception) {
                false
            }
        } else false
        val service = try {
            Settings.Secure.getString(context.contentResolver, "voice_recognition_service")
        } catch (e: Exception) {
            null
        }
        val pkg = service?.let { ComponentName.unflattenFromString(it)?.packageName }
        return mapOf(
            "available" to available,
            "onDevice" to onDevice,
            "sdk" to Build.VERSION.SDK_INT,
            "service" to pkg,
        )
    }

    private fun start(lang: String, preferOffline: Boolean, onDevice: Boolean, silenceMs: Int): Boolean {
        destroyRecognizer()
        val mySession = ++session
        val tryOnDevice = onDevice && !onDeviceBroken && Build.VERSION.SDK_INT >= 31 &&
            try { SpeechRecognizer.isOnDeviceRecognitionAvailable(context) } catch (e: Exception) { false }
        val rec = if (tryOnDevice && Build.VERSION.SDK_INT >= 31) {
            SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
        } else {
            if (!SpeechRecognizer.isRecognitionAvailable(context)) return false
            SpeechRecognizer.createSpeechRecognizer(context)
        }
        usingOnDevice = tryOnDevice
        recognizer = rec
        rec.setRecognitionListener(Listener(mySession))

        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, lang)
            putExtra(RecognizerIntent.EXTRA_ONLY_RETURN_LANGUAGE_PREFERENCE, true)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, context.packageName)
            if (preferOffline) putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            if (silenceMs > 0) {
                putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, silenceMs.toLong())
                putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, silenceMs.toLong())
            }
        }
        if (muteBeep) mute()
        rec.startListening(intent)
        emit(mapOf("e" to "started", "onDevice" to tryOnDevice))
        // Hazır olduğunu hiç bildirmezse sesleri yine de geri aç.
        main.postDelayed({ if (session == mySession) unmute() }, 2500)
        return true
    }

    private fun cancel() {
        session++
        try {
            recognizer?.cancel()
        } catch (e: Exception) {}
        destroyRecognizer()
        unmute()
    }

    private fun destroyRecognizer() {
        val r = recognizer ?: return
        recognizer = null
        try {
            r.destroy()
        } catch (e: Exception) {}
    }

    /** Tanıyıcının bip sesini duyurmamak için sesleri kısar (kendi kıstıklarımızı hatırlar). */
    private fun mute() {
        if (Build.VERSION.SDK_INT < 23) return
        for (s in listOf(AudioManager.STREAM_MUSIC, AudioManager.STREAM_SYSTEM, AudioManager.STREAM_NOTIFICATION)) {
            if (mutedStreams.contains(s)) continue
            try {
                if (!audio.isStreamMute(s)) {
                    audio.adjustStreamVolume(s, AudioManager.ADJUST_MUTE, 0)
                    mutedStreams.add(s)
                }
            } catch (e: Exception) {
                // Rahatsız etmeyin kipinde bildirim sesi kısılamayabilir; önemli değil.
            }
        }
    }

    private fun unmute() {
        if (mutedStreams.isEmpty()) return
        for (s in mutedStreams) {
            try {
                audio.adjustStreamVolume(s, AudioManager.ADJUST_UNMUTE, 0)
            } catch (e: Exception) {}
        }
        mutedStreams.clear()
    }

    fun dispose() {
        cancel()
    }

    private inner class Listener(private val mySession: Int) : RecognitionListener {
        private fun current() = mySession == session

        override fun onReadyForSpeech(params: Bundle?) {
            if (!current()) return
            emit(mapOf("e" to "ready"))
            main.postDelayed({ if (current()) unmute() }, 350)
        }

        override fun onBeginningOfSpeech() {
            if (current()) emit(mapOf("e" to "begin"))
        }

        override fun onRmsChanged(rmsdB: Float) {
            if (current()) emit(mapOf("e" to "rms", "v" to rmsdB.toDouble()))
        }

        override fun onBufferReceived(buffer: ByteArray?) {}

        override fun onEndOfSpeech() {
            if (!current()) return
            if (muteBeep) mute()
            emit(mapOf("e" to "end"))
        }

        override fun onError(error: Int) {
            if (!current()) return
            // Cihaz içi tanıyıcı Türkçeyi desteklemiyor ya da dil paketi yok: normal tanıyıcıya geç.
            if (usingOnDevice && (error == 12 || error == 13 || error == SpeechRecognizer.ERROR_CLIENT ||
                    error == SpeechRecognizer.ERROR_SERVER)) {
                onDeviceBroken = true
                emit(mapOf("e" to "fallback", "code" to error))
            }
            emit(mapOf("e" to "error", "code" to error))
            main.postDelayed({ if (current()) unmute() }, 400)
        }

        override fun onResults(results: Bundle?) {
            if (!current()) return
            val list = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION) ?: arrayListOf()
            val conf = results?.getFloatArray(SpeechRecognizer.CONFIDENCE_SCORES)?.map { it.toDouble() }
            emit(mapOf("e" to "result", "t" to list, "c" to conf, "onDevice" to usingOnDevice))
            main.postDelayed({ if (current()) unmute() }, 400)
        }

        override fun onPartialResults(partialResults: Bundle?) {
            if (!current()) return
            val list = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION) ?: return
            if (list.isNotEmpty()) emit(mapOf("e" to "partial", "t" to list))
        }

        override fun onEvent(eventType: Int, params: Bundle?) {}
    }
}
