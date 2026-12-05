package com.stoppdoom.stoppdoom.apptime

import android.app.AppOpsManager
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Handler
import android.os.Looper
import com.stoppdoom.stoppdoom.data.HistoryDb
import java.time.Instant
import java.util.concurrent.Executors

internal data class AppTimeSnapshot(
    val supported: Boolean,
    val usageAccess: Boolean,
    val sourceReady: Boolean,
    val settings: List<AppTracking>,
    val today: List<AppDailyUsage>
)

internal class AppTimeRepository private constructor(context: Context) {
    private val context = context.applicationContext
    private val db by lazy { HistoryDb.open(this.context) }
    private val dao get() = db.appTime()
    private val source = AndroidUsageEvents(this.context)
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    var onPreferencesChanged: (() -> Unit)? = null
    val access get() = source.allowed

    init {
        if (source.supported) {
            runCatching {
                source.ops.startWatchingMode(AppOpsManager.OPSTR_GET_USAGE_STATS, this.context.packageName) { _, _ ->
                    main.post { onPreferencesChanged?.invoke() }
                    refresh { }
                }
            }
        }
    }

    fun refresh(done: (Result<AppTimeSnapshot>) -> Unit) = submit(done) {
        val snapshot = read()
        schedule(snapshot.usageAccess && snapshot.settings.any { it.selectedSince != null })
        snapshot
    }

    fun change(id: String, update: (AppTracking) -> AppTracking, done: (Result<Unit>) -> Unit) =
        submit({ result ->
            if (result.isSuccess) onPreferencesChanged?.invoke()
            done(result)
        }) {
            // Serialize accrued time under the old selection before changing the boundary.
            read()
            db.runInTransaction {
                val previous = dao.tracking(id) ?: AppTracking(id)
                val next = update(previous)
                dao.save(next)
                if (previous.selectedSince != null && next.selectedSince == null) {
                    dao.cursor()?.let {
                        val resumed = it.resumedSelected.split('\n')
                        val remaining = resumed.filter { app -> app != id }
                        dao.cursor(it.copy(resumedSelected = remaining.joinToString("\n"),
                            otherResumed = it.otherResumed || id in resumed))
                    }
                }
            }
            schedule(source.allowed && dao.tracking().any { it.selectedSince != null })
        }

    /** Fast preferences check for window events. The usage replay runs only when a rule needs it. */
    fun configuration(id: String, done: (Result<AppTracking?>) -> Unit) = submit(done) { dao.tracking(id) }

    private fun read(): AppTimeSnapshot {
        val now = source.clock()
        val allowed = source.allowed
        val (configs, cursor) = db.runInTransaction(java.util.concurrent.Callable {
            dao.tracking() to dao.cursor()
        })
        val selected = configs.mapNotNull { app -> app.selectedSince?.let { app.packageId to it } }.toMap()
        val today = Instant.ofEpochMilli(now.utc).atZone(now.zone).toLocalDate()
        var ready = allowed
        if (!allowed || selected.isEmpty()) {
            if (cursor?.readable != false) {
                commitUsage(db, cursor, UsageBatch(
                    AppUsageCursor(endUtc = now.utc, sampledUtc = now.utc, sampledElapsed = now.elapsed,
                        zone = now.zone.id, bootCount = now.bootCount, readable = false), emptyList()
                ))
            }
        } else {
            val window = usageWindow(cursor, now)
            if (window != null) {
                val events = if (window.cursor.endUtc == window.end) emptySequence()
                    else source.read(window.cursor.endUtc, window.end)
                if (events == null || !source.allowed) {
                    ready = false
                } else {
                    val batch = accountUsage(window, now, selected, events)
                    ready = commitUsage(db, cursor, batch)
                }
            }
        }
        return AppTimeSnapshot(source.supported, allowed, ready, configs, dao.usage(today.toString()))
    }

    private fun schedule(active: Boolean) {
        val scheduler = context.getSystemService(JobScheduler::class.java)
        val current = scheduler.getPendingJob(JOB_ID)
        if (!active) {
            if (current != null) scheduler.cancel(JOB_ID)
        } else if (current == null) {
            scheduler.schedule(JobInfo.Builder(JOB_ID, ComponentName(context, AppTimeJob::class.java))
                .setPeriodic(15 * 60_000L).setPersisted(true).build())
        }
    }

    private fun <T> submit(done: (Result<T>) -> Unit, work: () -> T) {
        worker.execute {
            val result = runCatching(work)
            main.post { done(result) }
        }
    }

    companion object {
        private const val JOB_ID = 731
        @Volatile private var instance: AppTimeRepository? = null
        fun get(context: Context): AppTimeRepository = instance ?: synchronized(this) {
            instance ?: AppTimeRepository(context).also { instance = it }
        }
    }
}

class AppTimeJob : JobService() {
    private var running: JobParameters? = null

    override fun onStartJob(params: JobParameters): Boolean {
        running = params
        AppTimeRepository.get(this).refresh { result ->
            if (running === params) {
                running = null
                jobFinished(params, result.isFailure)
            }
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        if (running === params) running = null
        return true
    }
}
