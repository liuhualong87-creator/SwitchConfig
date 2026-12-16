package com.switchconfig.android

import android.content.Context
import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Index
import androidx.room.Insert
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import kotlinx.coroutines.flow.Flow

@Entity(tableName = "project")
data class ProjectEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val name: String = "",
    val country: String = "",
    val remark: String = "",
    @ColumnInfo(name = "create_time") val createTime: String = ""
)

@Entity(tableName = "site", indices = [Index("project_id")])
data class SiteEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    @ColumnInfo(name = "project_id") val projectId: Long = 0,
    val name: String = "",
    val location: String = ""
)

@Entity(tableName = "device", indices = [Index("site_id")])
data class DeviceEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    @ColumnInfo(name = "site_id") val siteId: Long = 0,
    val name: String = "",
    @ColumnInfo(name = "bluetooth_name") val bluetoothName: String = "",
    @ColumnInfo(name = "bluetooth_manufacturer_data") val bluetoothManufacturerData: String = "",
    @ColumnInfo(name = "serial_no") val serialNo: String = "",
    @ColumnInfo(name = "management_ip") val managementIp: String = "",
    @ColumnInfo(name = "vlan_id") val vlanId: Int = 0,
    val remark: String = ""
)

@Entity(tableName = "template")
data class TemplateEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val name: String = "",
    val content: String = "",
    val variables: String = "",
    val steps: String = "",
    val type: String = "custom"
)

@Entity(tableName = "config_backup", indices = [Index("device_id")])
data class BackupEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    @ColumnInfo(name = "device_id") val deviceId: Long = 0,
    @ColumnInfo(name = "file_path") val filePath: String = "",
    @ColumnInfo(name = "version_note") val versionNote: String = "",
    @ColumnInfo(name = "backup_time") val backupTime: String = ""
)

@Entity(tableName = "audit_log", indices = [Index("device_id")])
data class AuditEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    @ColumnInfo(name = "device_id") val deviceId: Long = 0,
    @ColumnInfo(name = "operate_type") val operateType: String = "",
    @ColumnInfo(name = "command_content") val commandContent: String = "",
    val operator: String = "",
    @ColumnInfo(name = "operate_time") val operateTime: String = "",
    val result: String = "",
    val remark: String = "",
    @ColumnInfo(name = "audit_hash") val auditHash: String = ""
)

@Entity(tableName = "serial_log", indices = [Index("device_id")])
data class SerialLogEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    @ColumnInfo(name = "file_path") val filePath: String = "",
    @ColumnInfo(name = "device_id") val deviceId: Long = 0,
    val time: String = "",
    val size: Long = 0
)

@Entity(tableName = "topo_node")
data class TopoEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val name: String = "",
    @ColumnInfo(name = "node_type") val nodeType: String = "switch",
    val parent: String = "",
    @ColumnInfo(name = "link_type") val linkType: String = "uplink",
    val remark: String = "",
    val x: Int = 0,
    val y: Int = 0,
    @ColumnInfo(name = "created_time") val createdTime: String = ""
)

@Entity(tableName = "asset_record")
data class AssetEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val name: String = "",
    val model: String = "",
    @ColumnInfo(name = "serial_no") val serialNo: String = "",
    val warranty: String = "",
    val remark: String = "",
    @ColumnInfo(name = "created_time") val createdTime: String = ""
)

@Entity(tableName = "license_info")
data class LicenseEntity(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    @ColumnInfo(name = "device_id") val deviceId: Long = 0,
    @ColumnInfo(name = "device_name") val deviceName: String = "",
    val total: Int = 0,
    val expired: Int = 0,
    val expiring: Int = 0,
    val notes: String = "",
    @ColumnInfo(name = "checked_time") val checkedTime: String = ""
)

@Dao
interface ProjectDao {
    @Query("SELECT * FROM project ORDER BY id DESC")
    fun observeAll(): Flow<List<ProjectEntity>>

    @Query("SELECT * FROM project ORDER BY id DESC")
    suspend fun listAll(): List<ProjectEntity>

    @Query("SELECT * FROM project WHERE id = :id LIMIT 1")
    suspend fun find(id: Long): ProjectEntity?

    @Insert
    suspend fun insert(entity: ProjectEntity): Long

    @Query("DELETE FROM project WHERE id = :id")
    suspend fun delete(id: Long)
}

@Dao
interface SiteDao {
    @Query("SELECT * FROM site ORDER BY id ASC")
    fun observeAll(): Flow<List<SiteEntity>>

    @Query("SELECT * FROM site WHERE project_id = :projectId ORDER BY id ASC")
    fun observeByProject(projectId: Long): Flow<List<SiteEntity>>

    @Query("SELECT * FROM site WHERE project_id = :projectId ORDER BY id ASC")
    suspend fun listByProject(projectId: Long): List<SiteEntity>

    @Query("SELECT * FROM site ORDER BY id ASC")
    suspend fun listAll(): List<SiteEntity>

    @Insert
    suspend fun insert(entity: SiteEntity): Long

    @Query("DELETE FROM site WHERE id = :id")
    suspend fun delete(id: Long)
}

@Dao
interface DeviceDao {
    @Query("SELECT * FROM device ORDER BY id DESC")
    fun observeAll(): Flow<List<DeviceEntity>>

    @Query("SELECT * FROM device WHERE site_id = :siteId ORDER BY id DESC")
    fun observeBySite(siteId: Long): Flow<List<DeviceEntity>>

    @Query("SELECT * FROM device ORDER BY id DESC")
    suspend fun listAll(): List<DeviceEntity>

    @Query("SELECT * FROM device WHERE site_id = :siteId ORDER BY id DESC")
    suspend fun listBySite(siteId: Long): List<DeviceEntity>

    @Query("SELECT * FROM device WHERE id = :id LIMIT 1")
    suspend fun find(id: Long): DeviceEntity?

    @Insert
    suspend fun insert(entity: DeviceEntity): Long

    @Query(
        "UPDATE device SET bluetooth_name = :bluetoothName, " +
            "bluetooth_manufacturer_data = :manufacturerData WHERE id = :id"
    )
    suspend fun updateBinding(id: Long, bluetoothName: String, manufacturerData: String)

    @Query("DELETE FROM device WHERE id = :id")
    suspend fun delete(id: Long)
}

@Dao
interface TemplateDao {
    @Query("SELECT * FROM template ORDER BY id DESC")
    fun observeAll(): Flow<List<TemplateEntity>>

    @Query("SELECT * FROM template ORDER BY id DESC")
    suspend fun listAll(): List<TemplateEntity>

    @Query("SELECT * FROM template WHERE id = :id LIMIT 1")
    suspend fun find(id: Long): TemplateEntity?

    @Insert
    suspend fun insert(entity: TemplateEntity): Long

    @Query(
        "UPDATE template SET name = :name, content = :content, variables = :variables, " +
            "steps = :steps, type = :type WHERE id = :id"
    )
    suspend fun update(
        id: Long,
        name: String,
        content: String,
        variables: String,
        steps: String,
        type: String
    )

    @Query("DELETE FROM template WHERE id = :id")
    suspend fun delete(id: Long)
}

@Dao
interface BackupDao {
    @Query("SELECT * FROM config_backup ORDER BY id DESC")
    fun observeAll(): Flow<List<BackupEntity>>

    @Query("SELECT * FROM config_backup ORDER BY id DESC")
    suspend fun listAll(): List<BackupEntity>

    @Query("SELECT * FROM config_backup WHERE id = :id LIMIT 1")
    suspend fun find(id: Long): BackupEntity?

    @Insert
    suspend fun insert(entity: BackupEntity): Long

    @Query("DELETE FROM config_backup WHERE id = :id")
    suspend fun delete(id: Long)

    @Query("SELECT COUNT(*) FROM config_backup")
    suspend fun count(): Int
}

@Dao
interface AuditDao {
    @Query("SELECT * FROM audit_log ORDER BY id DESC LIMIT :limit")
    fun observeRecent(limit: Int): Flow<List<AuditEntity>>

    @Query("SELECT * FROM audit_log ORDER BY id DESC LIMIT :limit")
    suspend fun listRecent(limit: Int): List<AuditEntity>

    @Query("SELECT COUNT(*) FROM audit_log")
    fun observeCount(): Flow<Int>

    @Insert
    suspend fun insert(entity: AuditEntity): Long

    @Query("SELECT COUNT(*) FROM audit_log")
    suspend fun count(): Int

    @Query("SELECT audit_hash FROM audit_log ORDER BY id DESC LIMIT 1")
    suspend fun lastHash(): String?

    @Query("SELECT * FROM audit_log ORDER BY id ASC")
    suspend fun listAllAsc(): List<AuditEntity>
}

@Dao
interface SerialLogDao {
    @Query("SELECT * FROM serial_log ORDER BY id DESC LIMIT :limit")
    fun observeRecent(limit: Int): Flow<List<SerialLogEntity>>

    @Insert
    suspend fun insert(entity: SerialLogEntity): Long

    @Query("SELECT COUNT(*) FROM serial_log")
    suspend fun count(): Int
}

@Dao
interface TopoDao {
    @Query("SELECT * FROM topo_node ORDER BY id ASC")
    fun observeAll(): Flow<List<TopoEntity>>

    @Query("SELECT * FROM topo_node ORDER BY id ASC")
    suspend fun listAll(): List<TopoEntity>

    @Insert
    suspend fun insert(entity: TopoEntity): Long

    @Query("UPDATE topo_node SET x = :x, y = :y WHERE id = :id")
    suspend fun updatePosition(id: Long, x: Int, y: Int)

    @Query("DELETE FROM topo_node WHERE id = :id")
    suspend fun delete(id: Long)
}

@Dao
interface AssetDao {
    @Query("SELECT * FROM asset_record ORDER BY id DESC")
    fun observeAll(): Flow<List<AssetEntity>>

    @Insert
    suspend fun insert(entity: AssetEntity): Long

    @Query("DELETE FROM asset_record WHERE id = :id")
    suspend fun delete(id: Long)
}

@Dao
interface LicenseDao {
    @Query("SELECT * FROM license_info ORDER BY id DESC LIMIT :limit")
    fun observeRecent(limit: Int): Flow<List<LicenseEntity>>

    @Insert
    suspend fun insert(entity: LicenseEntity): Long
}

@Database(
    entities = [
        ProjectEntity::class,
        SiteEntity::class,
        DeviceEntity::class,
        TemplateEntity::class,
        BackupEntity::class,
        AuditEntity::class,
        SerialLogEntity::class,
        TopoEntity::class,
        AssetEntity::class,
        LicenseEntity::class
    ],
    version = 2,
    exportSchema = true
)
abstract class SwitchDatabase : RoomDatabase() {
    abstract fun projectDao(): ProjectDao
    abstract fun siteDao(): SiteDao
    abstract fun deviceDao(): DeviceDao
    abstract fun templateDao(): TemplateDao
    abstract fun backupDao(): BackupDao
    abstract fun auditDao(): AuditDao
    abstract fun serialLogDao(): SerialLogDao
    abstract fun topoDao(): TopoDao
    abstract fun assetDao(): AssetDao
    abstract fun licenseDao(): LicenseDao

    companion object {
        private const val DB_NAME = "switchconfig.db"

        private val MIGRATION_1_2 = object : androidx.room.migration.Migration(1, 2) {
            override fun migrate(db: androidx.sqlite.db.SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE audit_log ADD COLUMN audit_hash TEXT NOT NULL DEFAULT ''")
                db.execSQL(
                    "CREATE TABLE IF NOT EXISTS topo_node (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, " +
                        "name TEXT NOT NULL, node_type TEXT NOT NULL, parent TEXT NOT NULL, " +
                        "link_type TEXT NOT NULL, remark TEXT NOT NULL, x INTEGER NOT NULL, y INTEGER NOT NULL, " +
                        "created_time TEXT NOT NULL)"
                )
                db.execSQL(
                    "CREATE TABLE IF NOT EXISTS asset_record (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, " +
                        "name TEXT NOT NULL, model TEXT NOT NULL, serial_no TEXT NOT NULL, " +
                        "warranty TEXT NOT NULL, remark TEXT NOT NULL, created_time TEXT NOT NULL)"
                )
                db.execSQL(
                    "CREATE TABLE IF NOT EXISTS license_info (id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, " +
                        "device_id INTEGER NOT NULL, device_name TEXT NOT NULL, total INTEGER NOT NULL, " +
                        "expired INTEGER NOT NULL, expiring INTEGER NOT NULL, notes TEXT NOT NULL, " +
                        "checked_time TEXT NOT NULL)"
                )
            }
        }

        @Volatile
        private var instance: SwitchDatabase? = null

        fun closeInstance() {
            synchronized(this) {
                instance?.close()
                instance = null
            }
        }

        fun get(context: Context): SwitchDatabase {
            return instance ?: synchronized(this) {
                instance ?: Room.databaseBuilder(
                    context.applicationContext,
                    SwitchDatabase::class.java,
                    DB_NAME
                ).addMigrations(MIGRATION_1_2).build().also { instance = it }
            }
        }
    }
}
