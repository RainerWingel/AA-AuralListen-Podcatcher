package io.github.rainerwingel.aurallisten

import android.content.Context
import android.util.Log
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

// Search for new episodes while the app is closed (off by default), see
// docs/background-search.md. Android decides the exact time of each run.
object BackgroundSearch {
    const val CHANNEL = "aurallisten/background"
    private const val WORK = "background-search"

    // Safe to call at every app start: UPDATE keeps the running period.
    fun schedule(context: Context, hours: Int, wifiOnly: Boolean) {
        val interval = hours.coerceIn(1, 24).toLong()
        val constraints = Constraints.Builder()
            .setRequiredNetworkType(
                if (wifiOnly) NetworkType.UNMETERED else NetworkType.CONNECTED,
            )
            .setRequiresBatteryNotLow(true)
            .build()
        val request = PeriodicWorkRequestBuilder<BackgroundSearchWorker>(interval, TimeUnit.HOURS)
            // The app has just searched itself when it schedules this.
            .setInitialDelay(interval, TimeUnit.HOURS)
            .setConstraints(constraints)
            .build()
        WorkManager.getInstance(context)
            .enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.UPDATE, request)
    }

    fun cancel(context: Context) {
        WorkManager.getInstance(context).cancelUniqueWork(WORK)
    }
}

// Starts the app without a screen – the same way Android Auto does, in the
// one engine audio_service shares with the activity. There is never a second
// one next to it, so nothing else writes to the database at the same time.
class BackgroundSearchWorker(context: Context, params: WorkerParameters) :
    CoroutineWorker(context, params) {

    override suspend fun doWork(): Result {
        val runs = BackgroundSearchRuns(applicationContext)
        val start = System.currentTimeMillis()
        runs.add(start)
        var outcome = "aborted" // network gone, time limit
        try {
            outcome = withContext(Dispatchers.Main) { search() }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.w(TAG, "Background search failed", e)
            outcome = "failed"
        } finally {
            runs.finish(start, outcome, System.currentTimeMillis() - start)
        }
        // Also after a failure: the next regular run is the retry.
        return Result.success()
    }

    // On the main thread, like everything that touches the engine.
    private suspend fun search(): String {
        val startedHere =
            FlutterEngineCache.getInstance().get(AudioServicePlugin.getFlutterEngineId()) == null
        val engine = AudioServicePlugin.getFlutterEngine(applicationContext)
        try {
            return withTimeoutOrNull(MAX_RUN_MS) { call(engine, "search") } as? String ?: "aborted"
        } finally {
            if (startedHere) withContext(NonCancellable) { release(engine) }
        }
    }

    // Without this the engine would stay in memory, and opening the app hours
    // later would show the state of this run instead of refreshing. Kept if
    // the app is used by now: playing (headset button) or in the car; with a
    // screen, disposeFlutterEngine does nothing by itself.
    private suspend fun release(engine: FlutterEngine) {
        val inUse = withTimeoutOrNull(ANSWER_MS) { call(engine, "inUse") } as? Boolean ?: true
        if (inUse || CarConnection.isConnected(applicationContext)) return
        AudioServicePlugin.disposeFlutterEngine()
    }

    // Dart may still be starting: Flutter keeps the message until its handler
    // is there (lib/data/background_search.dart).
    private suspend fun call(engine: FlutterEngine, method: String): Any? =
        suspendCancellableCoroutine { continuation ->
            fun answer(value: Any?) {
                if (continuation.isActive) continuation.resume(value)
            }
            MethodChannel(engine.dartExecutor.binaryMessenger, BackgroundSearch.CHANNEL)
                .invokeMethod(
                    method,
                    null,
                    object : MethodChannel.Result {
                        override fun success(result: Any?) = answer(result)
                        override fun error(code: String, message: String?, details: Any?) = answer(null)
                        override fun notImplemented() = answer(null)
                    },
                )
        }

    private companion object {
        const val TAG = "BackgroundSearch"

        // Android stops a job after 10 minutes.
        const val MAX_RUN_MS = 9 * 60 * 1000L
        const val ANSWER_MS = 3000L
    }
}

// The latest runs, shown in the options: they tell whether the phone lets
// the search run at all (Samsung). Bounded, see docs/eviction.md.
class BackgroundSearchRuns(context: Context) {
    private val prefs = context.getSharedPreferences("background_search", Context.MODE_PRIVATE)

    fun json(): String = prefs.getString(KEY, null) ?: "[]"

    fun add(start: Long) = change { runs ->
        runs.add(JSONObject().put("start", start).put("outcome", "running"))
    }

    fun finish(start: Long, outcome: String, durationMs: Long) = change { runs ->
        runs.lastOrNull { it.optLong("start") == start }
            ?.put("outcome", outcome)
            ?.put("ms", durationMs)
    }

    private fun change(edit: (MutableList<JSONObject>) -> Unit) = synchronized(LOCK) {
        val stored = try {
            JSONArray(json())
        } catch (e: JSONException) {
            JSONArray()
        }
        val runs = (0 until stored.length()).mapNotNull(stored::optJSONObject).toMutableList()
        edit(runs)
        prefs.edit().putString(KEY, JSONArray(runs.takeLast(MAX_RUNS)).toString()).commit()
        Unit
    }

    private companion object {
        const val KEY = "runs"
        const val MAX_RUNS = 40
        val LOCK = Any()
    }
}
