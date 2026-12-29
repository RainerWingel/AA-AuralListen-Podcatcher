package io.github.rainerwingel.aurallisten

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.TimeUnit
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

// Search for new episodes while the app is closed (off by default), see
// docs/background-search.md. Android decides the exact time of each run.
//
// JobScheduler directly, not WorkManager: that one also has a timer of its
// own inside the app. While the process was still alive, it started the search
// without Android's permission – with the network blocked (doze). 12 of 23 runs
// failed that way (measured 2026-12-26 to 29).
object BackgroundSearch {
    const val CHANNEL = "aurallisten/background"

    // WorkManager (used by background_downloader) counts its ids up from 0.
    private const val JOB_ID = 2_000_000_001
    private const val PLAN = "plan"

    // Called at every app start: an unchanged plan stays as it is, since
    // scheduling again would start the interval anew.
    fun schedule(context: Context, hours: Int, wifiOnly: Boolean) {
        val scheduler = context.getSystemService(JobScheduler::class.java)
        val plan = "$hours h, wifiOnly=$wifiOnly"
        if (scheduler.getPendingJob(JOB_ID)?.extras?.getString(PLAN) == plan) return
        val interval = TimeUnit.HOURS.toMillis(hours.coerceIn(1, 24).toLong())
        val job = JobInfo.Builder(JOB_ID, ComponentName(context, BackgroundSearchService::class.java))
            // Once per interval, in its second half: never twice in a row.
            .setPeriodic(interval, interval / 2)
            .setRequiredNetworkType(
                if (wifiOnly) JobInfo.NETWORK_TYPE_UNMETERED else JobInfo.NETWORK_TYPE_ANY,
            )
            .setPersisted(true) // also after a reboot
            .setExtras(PersistableBundle().apply { putString(PLAN, plan) })
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) job.setRequiresBatteryNotLow(true)
        scheduler.schedule(job.build())
    }

    fun cancel(context: Context) {
        context.getSystemService(JobScheduler::class.java).cancel(JOB_ID)
    }
}

// Starts the app without a screen – the same way Android Auto does, in the
// one engine audio_service shares with the activity. There is never a second
// one next to it, so nothing else writes to the database at the same time.
// Everything here runs on the main thread.
class BackgroundSearchService : JobService() {
    private var run: Run? = null

    override fun onStartJob(params: JobParameters): Boolean {
        run = Run(applicationContext) { jobFinished(params, false) }.also { it.start() }
        return true
    }

    // Network gone or time limit (10 minutes). Not again right away: the next
    // regular run is the retry – also after a failure.
    override fun onStopJob(params: JobParameters): Boolean {
        run?.end("aborted")
        return false
    }

    private class Run(private val context: Context, private val done: () -> Unit) {
        private val runs = BackgroundSearchRuns(context)
        private val startTime = System.currentTimeMillis()
        private val startedEngine =
            FlutterEngineCache.getInstance().get(AudioServicePlugin.getFlutterEngineId()) == null
        private var ended = false

        fun start() {
            runs.add(startTime)
            val showing = NewEpisodesNotification.isShowing(context)
            call("search", mapOf("showing" to showing)) {
                val answer = it as? Map<*, *>
                (answer?.get("message") as? Map<*, *>)
                    ?.let { message -> NewEpisodesNotification.show(context, message) }
                end(answer?.get("outcome") as? String ?: "failed")
            }
        }

        fun end(outcome: String) {
            if (ended) return
            ended = true
            runs.finish(startTime, outcome, System.currentTimeMillis() - startTime)
            if (startedEngine) release() else done()
        }

        // Without this the engine would stay in memory, and opening the app
        // hours later would show the state of this run instead of refreshing.
        // Kept if the app is used by now: playing (headset button) or in the
        // car; with a screen, disposeFlutterEngine does nothing by itself.
        private fun release() {
            var answered = false
            fun answer(inUse: Boolean) {
                if (answered) return
                answered = true
                if (!inUse && !CarConnection.isConnected(context)) {
                    AudioServicePlugin.disposeFlutterEngine()
                }
                done()
            }
            call("inUse") { answer(it as? Boolean ?: true) }
            Handler(Looper.getMainLooper()).postDelayed({ answer(true) }, ANSWER_MS)
        }

        // Dart may still be starting: Flutter keeps the message until its
        // handler is there (lib/data/background_search.dart).
        private fun call(method: String, arguments: Any? = null, answer: (Any?) -> Unit) {
            val engine: FlutterEngine = AudioServicePlugin.getFlutterEngine(context)
            MethodChannel(engine.dartExecutor.binaryMessenger, BackgroundSearch.CHANNEL)
                .invokeMethod(
                    method,
                    arguments,
                    object : MethodChannel.Result {
                        override fun success(result: Any?) = answer(result)
                        override fun error(code: String, message: String?, details: Any?) = answer(null)
                        override fun notImplemented() = answer(null)
                    },
                )
        }
    }

    private companion object {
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
        prefs.edit().putString(KEY, JSONArray(runs.takeLast(MAX_RUNS)).toString()).apply()
    }

    private companion object {
        const val KEY = "runs"
        const val MAX_RUNS = 40
        val LOCK = Any()
    }
}
