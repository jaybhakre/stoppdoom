package com.stoppdoom.stoppdoom.data

import android.content.Context
import com.stoppdoom.stoppdoom.apptime.AppDailyUsage
import com.stoppdoom.stoppdoom.apptime.AppTimeDao
import com.stoppdoom.stoppdoom.apptime.AppTracking
import com.stoppdoom.stoppdoom.apptime.AppUsageCursor
import com.stoppdoom.stoppdoom.apptime.createAppTimeTables
import androidx.room.*
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase

@Entity(tableName = "session")
internal data class Visit(@PrimaryKey val id: String, val platform: String, val startUtc: Long,
    val lastUtc: Long, val endUtc: Long? = null, val reason: String? = null, val sequence: Int = 0)

@Entity(tableName = "view_event", primaryKeys = ["sessionId", "sequence"],
    foreignKeys = [ForeignKey(entity = Visit::class, parentColumns = ["id"], childColumns = ["sessionId"])],
    indices = [Index("localDate", "platform", "hour")])
internal data class Presentation(val sessionId: String, val sequence: Int, val platform: String,
    val utc: Long, val zone: String, val localDate: String, val hour: Int)

@Entity(tableName = "active_segment",
    foreignKeys = [ForeignKey(entity = Visit::class, parentColumns = ["id"], childColumns = ["sessionId"])],
    indices = [Index("sessionId"), Index("localDate")])
internal data class Segment(@PrimaryKey(autoGenerate = true) val id: Long = 0, val sessionId: String,
    val startUtc: Long, val endUtc: Long, val zone: String, val localDate: String, val elapsedMs: Long)

@Entity(tableName = "platform_config")
internal data class PlatformConfig(@PrimaryKey val platform: String, val enabled: Boolean, val budget: Int,
    @ColumnInfo(defaultValue = "0") val pauseOnEntry: Boolean = false,
    val pauseEvery: Int? = null)

@Entity(tableName = "preferences")
internal data class Preferences(@PrimaryKey val id: Int = 1, val revision: Long = 0, val reconnectPlatform: String? = null,
    val mode: String = "awareness", val theme: String = "system", val island: Boolean = true,
    val notifications: Boolean = false, val haptics: Boolean = false, val sounds: Boolean = false,
    val pauses: Boolean = false, val breathing: Boolean = true, val quotes: Boolean = true,
    val dob: String? = null, val onboarded: Boolean = false,
    @ColumnInfo(defaultValue = "'tap'") val soundId: String = "tap",
    @ColumnInfo(defaultValue = "50") val soundVolume: Int = 50,
    @ColumnInfo(defaultValue = "0") val soundRandom: Boolean = false,
    @ColumnInfo(defaultValue = "'breathing,lookAway,stretch,grounding,reset'")
    val mindfulnessEnabled: String = "breathing,lookAway,stretch,grounding,reset",
    val mindfulnessPreferred: String? = null)

@Entity(tableName = "sound_asset")
internal data class SoundAsset(@PrimaryKey val id: String, val displayName: String, val source: String,
    val resource: String, val durationMs: Long)

@Entity(tableName = "tracking_day")
internal data class TrackingDay(@PrimaryKey val localDate: String, val withinLimits: Boolean)

internal data class ViewBin(val localDate: String, val platform: String, val hour: Int, val views: Long)
internal data class SessionTotal(val sessionId: String, val platform: String, val elapsedMs: Long)
internal data class ScrollDayTotal(val localDate: String, val elapsedMs: Long)

@Dao
internal interface HistoryDao {
    @Query("DELETE FROM view_event") fun clearViews()
    @Query("DELETE FROM active_segment") fun clearSegments()
    @Query("DELETE FROM session") fun clearVisits()
    @Query("DELETE FROM tracking_day") fun clearTrackingDays()
    @Query("""SELECT 'view' AS record_type, localDate AS local_date, platform AS source,
        utc AS start_utc_ms, NULL AS end_utc_ms, zone AS time_zone,
        NULL AS elapsed_ms, sessionId AS session_id FROM view_event
        UNION ALL SELECT 'scroll_time', active_segment.localDate, platform,
        active_segment.startUtc, active_segment.endUtc, zone, elapsedMs, sessionId
        FROM active_segment JOIN session ON sessionId = session.id
        UNION ALL SELECT 'app_time', localDate, packageId, NULL, NULL, NULL, elapsedMs, NULL
        FROM app_daily_usage ORDER BY local_date, start_utc_ms, record_type, source""")
    fun exportRows(): android.database.Cursor

    @Insert fun insert(visit: Visit)
    @Update fun update(visit: Visit)
    @Insert fun insert(view: Presentation)
    @Insert fun insert(segment: Segment): Long
    @Update fun update(segment: Segment)
    @Insert(onConflict = OnConflictStrategy.IGNORE) fun seed(config: PlatformConfig)
    @Insert(onConflict = OnConflictStrategy.IGNORE) fun seed(prefs: Preferences)
    @Query("SELECT * FROM platform_config") fun platforms(): List<PlatformConfig>
    @Insert(onConflict = OnConflictStrategy.IGNORE) fun completeDay(day: TrackingDay)
    @Query("SELECT * FROM tracking_day WHERE localDate BETWEEN :first AND :last ORDER BY localDate")
    fun completedDays(first: String, last: String): List<TrackingDay>
    @Query("SELECT localDate FROM tracking_day WHERE withinLimits = 1 AND localDate < :today ORDER BY localDate DESC")
    fun qualifiedDays(today: String): List<String>
    @Query("UPDATE platform_config SET budget = :budget WHERE platform = :platform")
    fun setBudget(platform: String, budget: Int)
    @Query("UPDATE platform_config SET enabled = :enabled WHERE platform = :platform")
    fun setEnabled(platform: String, enabled: Boolean)
    @Query("SELECT dob FROM preferences WHERE id = 1") fun dob(): String?
    @Query("UPDATE preferences SET dob = :dob WHERE id = 1") fun setDob(dob: String?)
    @Query("SELECT island FROM preferences WHERE id = 1") fun islandEnabled(): Boolean
    @Query("UPDATE preferences SET island = :enabled WHERE id = 1") fun setIsland(enabled: Boolean)
    @Query("SELECT mode FROM preferences WHERE id = 1") fun mode(): String
    @Query("UPDATE preferences SET mode = :mode WHERE id = 1") fun setMode(mode: String)
    @Query("SELECT * FROM preferences WHERE id = 1") fun preferences(): Preferences
    @Update fun update(prefs: Preferences)
    @Insert fun addSound(asset: SoundAsset)
    @Query("SELECT * FROM sound_asset WHERE id = :id AND source = 'private'") fun importedSound(id: String): SoundAsset?
    @Query("DELETE FROM sound_asset WHERE id = :id AND source = 'private'") fun removeImportedSound(id: String): Int
    @Query("SELECT * FROM sound_asset WHERE source = 'private' ORDER BY displayName, id")
    fun importedSounds(): List<SoundAsset>
    @Query("SELECT * FROM platform_config WHERE platform = :platform AND enabled = 1")
    fun enabledPlatform(platform: String): PlatformConfig?
    @Query("UPDATE platform_config SET pauseOnEntry = :entry, pauseEvery = :every WHERE platform = :platform")
    fun setScrollPause(platform: String, entry: Boolean, every: Int?)
    @Query("SELECT COUNT(*) FROM view_event WHERE localDate = :date AND platform = :platform")
    fun dailyViews(date: String, platform: String): Long
    @Query("SELECT COALESCE(SUM(elapsedMs), 0) FROM active_segment WHERE sessionId = :sessionId")
    fun sessionTime(sessionId: String): Long
    @Query("SELECT theme FROM preferences WHERE id = 1") fun theme(): String
    @Query("UPDATE preferences SET theme = :theme WHERE id = 1") fun setTheme(theme: String)
    @Query("SELECT * FROM view_event WHERE localDate = :date") fun viewsOn(date: String): List<Presentation>
    @Query("SELECT * FROM session WHERE endUtc IS NULL") fun openVisits(): List<Visit>
    @Query("UPDATE preferences SET revision = revision + 1 WHERE id = 1") fun advance()
    @Query("SELECT reconnectPlatform FROM preferences WHERE id = 1") fun reconnectPlatform(): String?
    @Query("UPDATE preferences SET reconnectPlatform = :platform WHERE id = 1") fun reconnect(platform: String?)
    @Query("SELECT revision FROM preferences WHERE id = 1") fun revision(): Long
    @Query("""SELECT localDate, platform, hour, COUNT(*) AS views FROM view_event
        WHERE localDate BETWEEN :first AND :last GROUP BY localDate, platform, hour ORDER BY localDate, platform, hour""")
    fun bins(first: String, last: String): List<ViewBin>
    @Query("""SELECT sessionId, platform, SUM(elapsedMs) AS elapsedMs FROM active_segment
        JOIN session ON session.id = sessionId WHERE localDate BETWEEN :first AND :last GROUP BY sessionId, platform ORDER BY sessionId""")
    fun durations(first: String, last: String): List<SessionTotal>
    @Query("""SELECT localDate, SUM(elapsedMs) AS elapsedMs FROM active_segment
        WHERE localDate BETWEEN :first AND :last GROUP BY localDate""")
    fun scrollingByDate(first: String, last: String): List<ScrollDayTotal>
    @Query("""SELECT SUM(elapsedMs) FROM active_segment WHERE localDate = :date GROUP BY sessionId
        ORDER BY MIN(startUtc), sessionId""")
    fun scrollingSessionsOn(date: String): List<Long>
}

@Database(entities = [Visit::class, Presentation::class, Segment::class, PlatformConfig::class,
    Preferences::class, SoundAsset::class, TrackingDay::class,
    AppTracking::class, AppDailyUsage::class, AppUsageCursor::class], version = 7)
internal abstract class HistoryDb : RoomDatabase() {
    abstract fun history(): HistoryDao
    abstract fun appTime(): AppTimeDao
    companion object {
        val migrate1To2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("CREATE TABLE IF NOT EXISTS `tracking_day` (`localDate` TEXT NOT NULL, " +
                    "`withinLimits` INTEGER NOT NULL, PRIMARY KEY(`localDate`))")
            }
        }

        val migrate2To3 = object : Migration(2, 3) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE preferences ADD COLUMN soundId TEXT NOT NULL DEFAULT 'tap'")
                db.execSQL("ALTER TABLE preferences ADD COLUMN soundVolume INTEGER NOT NULL DEFAULT 50")
                db.execSQL("ALTER TABLE preferences ADD COLUMN soundRandom INTEGER NOT NULL DEFAULT 0")
            }
        }

        val migrate3To4 = object : Migration(3, 4) {
            override fun migrate(db: SupportSQLiteDatabase) = createAppTimeTables(db)
        }

        val migrate4To5 = object : Migration(4, 5) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE platform_config ADD COLUMN pauseOnEntry INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE platform_config ADD COLUMN pauseEvery INTEGER")
            }
        }

        val migrate5To6 = object : Migration(5, 6) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE preferences ADD COLUMN mindfulnessEnabled TEXT NOT NULL " +
                    "DEFAULT 'breathing,lookAway,stretch,grounding,reset'")
                db.execSQL("ALTER TABLE preferences ADD COLUMN mindfulnessPreferred TEXT")
            }
        }

        val migrate6To7 = object : Migration(6, 7) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE app_tracking ADD COLUMN pausePointsEnabled INTEGER")
            }
        }

        @Volatile private var instance: HistoryDb? = null

        fun open(context: Context): HistoryDb = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(context.applicationContext, HistoryDb::class.java, "tracking.db")
                .addMigrations(migrate1To2, migrate2To3, migrate3To4, migrate4To5, migrate5To6, migrate6To7)
                .build().also { instance = it }
        }
    }
}
