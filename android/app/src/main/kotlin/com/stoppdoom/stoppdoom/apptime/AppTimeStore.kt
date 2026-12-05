package com.stoppdoom.stoppdoom.apptime

import androidx.room.Dao
import androidx.room.Entity
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Upsert
import androidx.sqlite.db.SupportSQLiteDatabase
import com.stoppdoom.stoppdoom.data.HistoryDb
import java.util.concurrent.Callable

@Entity(tableName = "app_tracking")
internal data class AppTracking(
    @PrimaryKey val packageId: String,
    val selectedSince: Long? = null,
    val limitMinutes: Int? = null,
    val strict: Boolean = false,
    val entryPause: Boolean = false,
    val sessionPauseMinutes: Int? = null,
    val pausePointsEnabled: Boolean? = null
) {
    // Older rows have no master preference. Their existing triggers stay active.
    val pausesActive get() = pausePointsEnabled ?: (entryPause || sessionPauseMinutes != null)
    val activeEntryPause get() = pausesActive && entryPause
    val activeSessionPauseMinutes get() = sessionPauseMinutes.takeIf { pausesActive }
}

@Entity(tableName = "app_daily_usage", primaryKeys = ["packageId", "localDate"])
internal data class AppDailyUsage(val packageId: String, val localDate: String, val elapsedMs: Long)

@Entity(tableName = "app_usage_cursor")
internal data class AppUsageCursor(
    @PrimaryKey val id: Int = 1,
    val endUtc: Long,
    val sampledUtc: Long,
    val sampledElapsed: Long,
    val zone: String,
    val bootCount: Int,
    val interactive: Boolean = false,
    val locked: Boolean = false,
    val resumedSelected: String = "",
    val otherResumed: Boolean = false,
    val readable: Boolean = true
)

@Dao
internal interface AppTimeDao {
    @Query("SELECT * FROM app_tracking ORDER BY packageId") fun tracking(): List<AppTracking>
    @Query("SELECT * FROM app_tracking WHERE packageId = :id") fun tracking(id: String): AppTracking?
    @Upsert fun save(settings: AppTracking)
    @Query("SELECT * FROM app_daily_usage WHERE localDate = :date") fun usage(date: String): List<AppDailyUsage>
    @Query("SELECT elapsedMs FROM app_daily_usage WHERE packageId = :id AND localDate = :date")
    fun usage(id: String, date: String): Long?
    @Upsert fun usage(row: AppDailyUsage)
    @Query("SELECT * FROM app_usage_cursor WHERE id = 1") fun cursor(): AppUsageCursor?
    @Upsert fun cursor(cursor: AppUsageCursor)
    @Query("DELETE FROM app_usage_cursor") fun clearCursor()
    @Query("DELETE FROM app_daily_usage") fun clearUsage()
    @Query("UPDATE app_tracking SET selectedSince = :at WHERE selectedSince IS NOT NULL")
    fun rebaseSelection(at: Long)
}

internal fun commitUsage(db: HistoryDb, previous: AppUsageCursor?, batch: UsageBatch): Boolean =
    db.runInTransaction(Callable {
        val dao = db.appTime()
        if (dao.cursor() != previous) return@Callable false
        for (row in batch.usage) {
            val existing = dao.usage(row.packageId, row.localDate) ?: 0
            dao.usage(row.copy(elapsedMs = existing + row.elapsedMs))
        }
        dao.cursor(batch.cursor)
        true
    })

internal fun createAppTimeTables(db: SupportSQLiteDatabase) {
    db.execSQL("""CREATE TABLE IF NOT EXISTS app_tracking (
        packageId TEXT NOT NULL PRIMARY KEY, selectedSince INTEGER, limitMinutes INTEGER, strict INTEGER NOT NULL,
        entryPause INTEGER NOT NULL, sessionPauseMinutes INTEGER)""")
    db.execSQL("""CREATE TABLE IF NOT EXISTS app_daily_usage (
        packageId TEXT NOT NULL, localDate TEXT NOT NULL, elapsedMs INTEGER NOT NULL,
        PRIMARY KEY(packageId, localDate))""")
    db.execSQL("""CREATE TABLE IF NOT EXISTS app_usage_cursor (
        id INTEGER NOT NULL PRIMARY KEY, endUtc INTEGER NOT NULL, sampledUtc INTEGER NOT NULL,
        sampledElapsed INTEGER NOT NULL, zone TEXT NOT NULL, bootCount INTEGER NOT NULL,
        interactive INTEGER NOT NULL, locked INTEGER NOT NULL, resumedSelected TEXT NOT NULL,
        otherResumed INTEGER NOT NULL, readable INTEGER NOT NULL)""")
}
