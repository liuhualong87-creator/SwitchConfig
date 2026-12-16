package com.switchconfig.android

import androidx.room.withTransaction
import com.switchconfig.core.Hashes
import com.switchconfig.core.Vrp
import kotlinx.coroutines.flow.Flow
import java.time.Instant

fun nowIso(): String = Instant.now().toString()

class Repo(private val db: SwitchDatabase) {
    val projects: Flow<List<ProjectEntity>> = db.projectDao().observeAll()
    val sites: Flow<List<SiteEntity>> = db.siteDao().observeAll()
    val devices: Flow<List<DeviceEntity>> = db.deviceDao().observeAll()
    val templates: Flow<List<TemplateEntity>> = db.templateDao().observeAll()
    val backups: Flow<List<BackupEntity>> = db.backupDao().observeAll()
    val auditCount: Flow<Int> = db.auditDao().observeCount()
    val topoNodes: Flow<List<TopoEntity>> = db.topoDao().observeAll()
    val assets: Flow<List<AssetEntity>> = db.assetDao().observeAll()
    val licenses: Flow<List<LicenseEntity>> = db.licenseDao().observeRecent(20)

    fun sites(projectId: Long): Flow<List<SiteEntity>> = db.siteDao().observeByProject(projectId)

    fun audits(limit: Int): Flow<List<AuditEntity>> = db.auditDao().observeRecent(limit)

    fun serialLogs(limit: Int): Flow<List<SerialLogEntity>> = db.serialLogDao().observeRecent(limit)

    suspend fun addProject(name: String, country: String, remark: String): Long {
        return db.projectDao().insert(
            ProjectEntity(
                name = name,
                country = country,
                remark = remark,
                createTime = nowIso()
            )
        )
    }

    suspend fun deleteProject(id: Long) {
        db.withTransaction {
            val projectSites = db.siteDao().listByProject(id)
            for (site in projectSites) {
                deleteSiteInternal(site.id)
            }
            db.projectDao().delete(id)
        }
    }

    suspend fun addSite(projectId: Long, name: String, location: String): Long {
        return db.siteDao().insert(
            SiteEntity(projectId = projectId, name = name, location = location)
        )
    }

    suspend fun deleteSite(id: Long) {
        db.withTransaction {
            deleteSiteInternal(id)
        }
    }

    private suspend fun deleteSiteInternal(id: Long) {
        val siteDevices = db.deviceDao().listBySite(id)
        for (device in siteDevices) {
            db.deviceDao().delete(device.id)
        }
        db.siteDao().delete(id)
    }

    suspend fun addDevice(device: DeviceEntity): Long {
        return db.deviceDao().insert(device)
    }

    suspend fun listDevices(): List<DeviceEntity> = db.deviceDao().listAll()

    suspend fun findDevice(id: Long): DeviceEntity? = db.deviceDao().find(id)

    suspend fun updateDeviceBinding(id: Long, bluetoothName: String, manufacturerData: String) {
        db.deviceDao().updateBinding(id, bluetoothName, manufacturerData)
    }

    suspend fun deleteDevice(id: Long) {
        db.deviceDao().delete(id)
    }

    suspend fun addTemplate(
        name: String,
        content: String,
        variables: String,
        steps: String,
        type: String
    ): Long {
        return db.templateDao().insert(
            TemplateEntity(
                name = name,
                content = content,
                variables = variables,
                steps = steps,
                type = type
            )
        )
    }

    suspend fun updateTemplate(
        id: Long,
        name: String,
        content: String,
        variables: String,
        steps: String,
        type: String
    ) {
        db.templateDao().update(id, name, content, variables, steps, type)
    }

    suspend fun deleteTemplate(id: Long) {
        db.templateDao().delete(id)
    }

    suspend fun addBackup(deviceId: Long, filePath: String, versionNote: String, backupTime: String): Long {
        return db.backupDao().insert(
            BackupEntity(
                deviceId = deviceId,
                filePath = filePath,
                versionNote = versionNote,
                backupTime = backupTime
            )
        )
    }

    suspend fun findBackup(id: Long): BackupEntity? = db.backupDao().find(id)

    suspend fun deleteBackup(id: Long) {
        db.backupDao().delete(id)
    }

    suspend fun addAudit(
        deviceId: Long,
        operateType: String,
        commands: List<String>,
        result: String,
        remark: String,
        operator: String
    ) {
        addAuditContent(
            deviceId = deviceId,
            operateType = operateType,
            content = Vrp.maskSecrets(commands.joinToString("\n")),
            result = result,
            remark = remark,
            operator = operator
        )
    }

    suspend fun addAuditContent(
        deviceId: Long,
        operateType: String,
        content: String,
        result: String,
        remark: String,
        operator: String
    ) {
        val cappedContent = if (content.length > AUDIT_CONTENT_LIMIT) {
            content.take(AUDIT_CONTENT_LIMIT)
        } else {
            content
        }
        val cappedRemark = if (remark.length > AUDIT_REMARK_LIMIT) {
            remark.take(AUDIT_REMARK_LIMIT)
        } else {
            remark
        }
        val time = nowIso()
        val finalOperator = operator.ifBlank { "engineer" }
        val prev = db.auditDao().lastHash() ?: ""
        val hash = Hashes.audit(prevHash = prev, deviceId = deviceId, type = operateType,
            content = cappedContent, operator = finalOperator, time = time,
            result = result, remark = cappedRemark)
        db.auditDao().insert(
            AuditEntity(
                deviceId = deviceId,
                operateType = operateType,
                commandContent = cappedContent,
                operator = finalOperator,
                operateTime = time,
                result = result,
                remark = cappedRemark,
                auditHash = hash
            )
        )
    }

    suspend fun verifyAuditChain(): Pair<Boolean, Long> {
        val list = db.auditDao().listAllAsc()
        var prev = ""
        for (item in list) {
            if (item.auditHash.isEmpty()) {
                prev = ""
                continue
            }
            val expected = Hashes.audit(prevHash = prev, deviceId = item.deviceId,
                type = item.operateType, content = item.commandContent, operator = item.operator,
                time = item.operateTime, result = item.result, remark = item.remark)
            if (expected != item.auditHash) return false to item.id
            prev = item.auditHash
        }
        return true to 0L
    }

    suspend fun addTopo(name: String, nodeType: String, parent: String, linkType: String,
                        remark: String, x: Int, y: Int): Long =
        db.topoDao().insert(TopoEntity(name = name, nodeType = nodeType, parent = parent,
            linkType = linkType, remark = remark, x = x, y = y, createdTime = nowIso()))

    suspend fun updateTopoPosition(id: Long, x: Int, y: Int) = db.topoDao().updatePosition(id, x, y)

    suspend fun deleteTopo(id: Long) = db.topoDao().delete(id)

    suspend fun addAsset(name: String, model: String, serialNo: String, warranty: String,
                         remark: String): Long =
        db.assetDao().insert(AssetEntity(name = name, model = model, serialNo = serialNo,
            warranty = warranty, remark = remark, createdTime = nowIso()))

    suspend fun deleteAsset(id: Long) = db.assetDao().delete(id)

    suspend fun addLicense(deviceId: Long, deviceName: String, total: Int, expired: Int,
                           expiring: Int, notes: String): Long =
        db.licenseDao().insert(LicenseEntity(deviceId = deviceId, deviceName = deviceName,
            total = total, expired = expired, expiring = expiring, notes = notes,
            checkedTime = nowIso()))

    suspend fun listAudits(limit: Int): List<AuditEntity> = db.auditDao().listRecent(limit)

    suspend fun countAudits(): Int = db.auditDao().count()

    suspend fun countBackups(): Int = db.backupDao().count()

    suspend fun countSerialLogs(): Int = db.serialLogDao().count()

    suspend fun addSerialLog(filePath: String, deviceId: Long, time: String, size: Long): Long {
        return db.serialLogDao().insert(
            SerialLogEntity(filePath = filePath, deviceId = deviceId, time = time, size = size)
        )
    }

    companion object {
        private const val AUDIT_CONTENT_LIMIT = 8000
        private const val AUDIT_REMARK_LIMIT = 2000
    }
}
