package io.github.rainerwingel.aurallisten

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Shaking the phone extends the sleep timer (docs/playback.md, research
// "I2"). Dart switches the accelerometer on only while a sleep timer runs
// and audio plays ("start"/"stop"); a shake is reported as "shake".
//
// A singleton with the application context and the engine's channel only,
// never the activity: it must keep working with the screen off after the
// activity is gone, without keeping the activity in memory
// (docs/eviction.md). The sensor is unregistered on "stop" and when the
// engine goes.
//
// Detection like Square's "seismic": the phone counts as accelerating above
// 13 m/s² (resting it shows ~9.8 = gravity); a shake is when at least 3/4
// of the samples of the last 0.5 s (spanning at least 0.25 s) accelerate.
// Afterwards 2 s pause, so one shake counts once.
object ShakeDetector : SensorEventListener {
    private const val CHANNEL = "aurallisten/shake"
    private const val THRESHOLD_SQUARED = 13.0 * 13.0
    private const val WINDOW_NS = 500_000_000L
    private const val MIN_SPAN_NS = 250_000_000L
    private const val MIN_SAMPLES = 4
    private const val COOLDOWN_NS = 2_000_000_000L

    private var sensorManager: SensorManager? = null
    private var channel: MethodChannel? = null
    private var listening = false

    // Bounded: only the samples of the last 0.5 s.
    private val samples = ArrayDeque<Pair<Long, Boolean>>()
    private var lastShakeNs = 0L

    fun attach(context: Context, flutterEngine: FlutterEngine) {
        sensorManager =
            context.applicationContext.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        channel?.setMethodCallHandler(null)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> result.success(start())
                    "stop" -> {
                        stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Each new activity attaches again: one listener, not one per activity.
        flutterEngine.removeEngineLifecycleListener(engineListener)
        flutterEngine.addEngineLifecycleListener(engineListener)
    }

    private val engineListener = object : FlutterEngine.EngineLifecycleListener {
        override fun onPreEngineRestart() = stop()

        override fun onEngineWillDestroy() {
            stop()
            channel?.setMethodCallHandler(null)
            channel = null
        }
    }

    private fun start(): Boolean {
        val manager = sensorManager ?: return false
        if (listening) return true
        val sensor = manager.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return false
        samples.clear()
        listening = manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
        return listening
    }

    private fun stop() {
        if (listening) sensorManager?.unregisterListener(this)
        listening = false
        samples.clear()
    }

    override fun onSensorChanged(event: SensorEvent) {
        val x = event.values[0].toDouble()
        val y = event.values[1].toDouble()
        val z = event.values[2].toDouble()
        val now = event.timestamp
        samples.addLast(now to (x * x + y * y + z * z > THRESHOLD_SQUARED))
        while (samples.isNotEmpty() && samples.first().first < now - WINDOW_NS) {
            samples.removeFirst()
        }
        if (samples.size < MIN_SAMPLES || now - samples.first().first < MIN_SPAN_NS) return
        val accelerating = samples.count { it.second }
        if (accelerating * 4 < samples.size * 3 || now - lastShakeNs < COOLDOWN_NS) return
        lastShakeNs = now
        samples.clear()
        channel?.invokeMethod("shake", null)
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}
