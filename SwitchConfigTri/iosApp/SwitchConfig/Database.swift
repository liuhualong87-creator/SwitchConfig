import Foundation
import SharedCore
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

struct SQLiteError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct ProjectRecord: Identifiable, Equatable {
    var id: Int64
    var name: String
    var country: String
    var remark: String
    var createTime: String
}

struct SiteRecord: Identifiable, Equatable {
    var id: Int64
    var projectId: Int64
    var name: String
    var location: String
}

struct DeviceRecord: Identifiable, Equatable {
    var id: Int64
    var siteId: Int64
    var name: String
    var bluetoothName: String
    var bluetoothManufacturerData: String
    var serialNo: String
    var managementIp: String
    var vlanId: Int64
    var remark: String
}

struct TemplateRecord: Identifiable, Equatable {
    var id: Int64
    var name: String
    var content: String
    var variables: String
    var steps: String
    var type: String
}

struct BackupRecord: Identifiable, Equatable {
    var id: Int64
    var deviceId: Int64
    var filePath: String
    var versionNote: String
    var backupTime: String
}

struct AuditRecord: Identifiable, Equatable {
    var id: Int64
    var deviceId: Int64
    var operateType: String
    var commandContent: String
    var operatorName: String
    var operateTime: String
    var result: String
    var remark: String
    var auditHash: String = ""
}

struct TopoRecord: Identifiable, Equatable {
    var id: Int64
    var name: String
    var nodeType: String
    var parent: String
    var linkType: String
    var remark: String
    var x: Int64
    var y: Int64
    var createdTime: String
}

struct AssetRecord: Identifiable, Equatable {
    var id: Int64
    var name: String
    var model: String
    var serialNo: String
    var warranty: String
    var remark: String
    var createdTime: String
}

struct LicenseRecord: Identifiable, Equatable {
    var id: Int64
    var deviceId: Int64
    var deviceName: String
    var total: Int64
    var expired: Int64
    var expiring: Int64
    var notes: String
    var checkedTime: String
}

struct SerialLogRecord: Identifiable, Equatable {
    var id: Int64
    var filePath: String
    var deviceId: Int64
    var time: String
    var size: Int64
}

final class Database {
    static let shared = Database()

    private let queue = DispatchQueue(label: "com.switchconfig.database")
    private var handle: OpaquePointer?
    private var openError: SQLiteError?
    private let dbURL: URL

    private init() {
        dbURL = FileStore.appSupportDirectory.appendingPathComponent("switchconfig.db")
    }

    private func ensureOpen() throws -> OpaquePointer {
        if let handle { return handle }
        if let openError { throw openError }
        do {
            try FileStore.makeDirectory(FileStore.appSupportDirectory)
        } catch {
            let failure = SQLiteError(message: error.localizedDescription)
            openError = failure
            throw failure
        }
        var opened: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(dbURL.path, &opened, flags, nil) == SQLITE_OK, let opened else {
            let message = opened.map { String(cString: sqlite3_errmsg($0)) } ?? "sqlite open failed"
            if let opened { sqlite3_close(opened) }
            let failure = SQLiteError(message: message)
            openError = failure
            throw failure
        }
        handle = opened
        try createSchema(opened)
        return opened
    }

    private func createSchema(_ db: OpaquePointer) throws {
        let statements = [
            "CREATE TABLE IF NOT EXISTS project (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, country TEXT, remark TEXT, create_time TEXT)",
            "CREATE TABLE IF NOT EXISTS site (id INTEGER PRIMARY KEY AUTOINCREMENT, project_id INTEGER, name TEXT, location TEXT)",
            "CREATE TABLE IF NOT EXISTS device (id INTEGER PRIMARY KEY AUTOINCREMENT, site_id INTEGER, name TEXT, bluetooth_name TEXT, bluetooth_manufacturer_data TEXT, serial_no TEXT, management_ip TEXT, vlan_id INTEGER, remark TEXT)",
            "CREATE TABLE IF NOT EXISTS template (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, content TEXT, variables TEXT, steps TEXT, type TEXT)",
            "CREATE TABLE IF NOT EXISTS config_backup (id INTEGER PRIMARY KEY AUTOINCREMENT, device_id INTEGER, file_path TEXT, version_note TEXT, backup_time TEXT)",
            "CREATE TABLE IF NOT EXISTS audit_log (id INTEGER PRIMARY KEY AUTOINCREMENT, device_id INTEGER, operate_type TEXT, command_content TEXT, operator TEXT, operate_time TEXT, result TEXT, remark TEXT)",
            "CREATE TABLE IF NOT EXISTS serial_log (id INTEGER PRIMARY KEY AUTOINCREMENT, file_path TEXT, device_id INTEGER, time TEXT, size INTEGER)",
            "CREATE TABLE IF NOT EXISTS topo_node (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, node_type TEXT, parent TEXT, link_type TEXT, remark TEXT, x INTEGER, y INTEGER, created_time TEXT)",
            "CREATE TABLE IF NOT EXISTS asset_record (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, model TEXT, serial_no TEXT, warranty TEXT, remark TEXT, created_time TEXT)",
            "CREATE TABLE IF NOT EXISTS license_info (id INTEGER PRIMARY KEY AUTOINCREMENT, device_id INTEGER, device_name TEXT, total INTEGER, expired INTEGER, expiring INTEGER, notes TEXT, checked_time TEXT)",
            "CREATE INDEX IF NOT EXISTS idx_site_project ON site(project_id)",
            "CREATE INDEX IF NOT EXISTS idx_device_site ON device(site_id)",
            "CREATE INDEX IF NOT EXISTS idx_backup_device ON config_backup(device_id)",
            "CREATE INDEX IF NOT EXISTS idx_audit_time ON audit_log(operate_time)"
        ]
        for sql in statements {
            try exec(sql)
        }
        try? exec("ALTER TABLE audit_log ADD COLUMN audit_hash TEXT")
    }

    private func exec(_ sql: String, bind: ((OpaquePointer) -> Void)? = nil) throws {
        let db = try ensureOpen()
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw SQLiteError(message: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        bind?(stmt)
        let result = sqlite3_step(stmt)
        guard result == SQLITE_DONE || result == SQLITE_ROW else {
            throw SQLiteError(message: String(cString: sqlite3_errmsg(db)))
        }
    }

    private func insert(_ sql: String, bind: (OpaquePointer) -> Void) throws -> Int64 {
        let db = try ensureOpen()
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw SQLiteError(message: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        bind(stmt)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw SQLiteError(message: String(cString: sqlite3_errmsg(db)))
        }
        return sqlite3_last_insert_rowid(db)
    }

    private func rows<T>(_ sql: String,
                         map: (OpaquePointer) -> T,
                         bind: ((OpaquePointer) -> Void)? = nil) throws -> [T] {
        let db = try ensureOpen()
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw SQLiteError(message: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        bind?(stmt)
        var list: [T] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            list.append(map(stmt))
        }
        return list
    }

    private func text(_ stmt: OpaquePointer, _ column: Int32) -> String {
        guard let c = sqlite3_column_text(stmt, column) else { return "" }
        return String(cString: c)
    }

    private func bindText(_ stmt: OpaquePointer, _ index: Int32, _ value: String) {
        sqlite3_bind_text(stmt, index, value, -1, SQLITE_TRANSIENT)
    }

    private func now() -> String {
        Support.isoNow()
    }

    // MARK: - Projects

    @discardableResult
    func addProject(name: String, country: String, remark: String, createTime: String? = nil) throws -> Int64 {
        try queue.sync {
            try insert("INSERT INTO project (name, country, remark, create_time) VALUES (?, ?, ?, ?)") { stmt in
                self.bindText(stmt, 1, name)
                self.bindText(stmt, 2, country)
                self.bindText(stmt, 3, remark)
                self.bindText(stmt, 4, createTime ?? now())
            }
        }
    }

    func listProjects() throws -> [ProjectRecord] {
        try queue.sync {
            try rows("SELECT id, name, country, remark, create_time FROM project ORDER BY id DESC") { stmt in
                ProjectRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    name: text(stmt, 1),
                    country: text(stmt, 2),
                    remark: text(stmt, 3),
                    createTime: text(stmt, 4)
                )
            }
        }
    }

    func updateProject(id: Int64, name: String, country: String, remark: String) throws {
        try queue.sync {
            try exec("UPDATE project SET name = ?, country = ?, remark = ? WHERE id = ?") { stmt in
                self.bindText(stmt, 1, name)
                self.bindText(stmt, 2, country)
                self.bindText(stmt, 3, remark)
                sqlite3_bind_int64(stmt, 4, id)
            }
        }
    }

    func deleteProject(_ id: Int64) throws {
        try queue.sync {
            try exec("DELETE FROM project WHERE id = ?") { stmt in
                sqlite3_bind_int64(stmt, 1, id)
            }
        }
    }

    // MARK: - Sites

    @discardableResult
    func addSite(projectId: Int64, name: String, location: String) throws -> Int64 {
        try queue.sync {
            try insert("INSERT INTO site (project_id, name, location) VALUES (?, ?, ?)") { stmt in
                sqlite3_bind_int64(stmt, 1, projectId)
                self.bindText(stmt, 2, name)
                self.bindText(stmt, 3, location)
            }
        }
    }

    func listSites(projectId: Int64) throws -> [SiteRecord] {
        try queue.sync {
            try rows("SELECT id, project_id, name, location FROM site WHERE project_id = ? ORDER BY id ASC", map: { stmt in
                SiteRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    projectId: sqlite3_column_int64(stmt, 1),
                    name: text(stmt, 2),
                    location: text(stmt, 3)
                )
            }, bind: { stmt in
                sqlite3_bind_int64(stmt, 1, projectId)
            })
        }
    }

    func listAllSites() throws -> [SiteRecord] {
        try queue.sync {
            try rows("SELECT id, project_id, name, location FROM site ORDER BY id ASC") { stmt in
                SiteRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    projectId: sqlite3_column_int64(stmt, 1),
                    name: text(stmt, 2),
                    location: text(stmt, 3)
                )
            }
        }
    }

    func updateSite(id: Int64, name: String, location: String) throws {
        try queue.sync {
            try exec("UPDATE site SET name = ?, location = ? WHERE id = ?") { stmt in
                self.bindText(stmt, 1, name)
                self.bindText(stmt, 2, location)
                sqlite3_bind_int64(stmt, 3, id)
            }
        }
    }

    func deleteSite(_ id: Int64) throws {
        try queue.sync {
            try exec("DELETE FROM site WHERE id = ?") { stmt in
                sqlite3_bind_int64(stmt, 1, id)
            }
        }
    }

    // MARK: - Devices

    @discardableResult
    func addDevice(_ device: DeviceRecord) throws -> Int64 {
        try queue.sync {
            try insert("""
            INSERT INTO device (site_id, name, bluetooth_name, bluetooth_manufacturer_data,
                                serial_no, management_ip, vlan_id, remark)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """) { stmt in
                sqlite3_bind_int64(stmt, 1, device.siteId)
                self.bindText(stmt, 2, device.name)
                self.bindText(stmt, 3, device.bluetoothName)
                self.bindText(stmt, 4, device.bluetoothManufacturerData)
                self.bindText(stmt, 5, device.serialNo)
                self.bindText(stmt, 6, device.managementIp)
                sqlite3_bind_int64(stmt, 7, device.vlanId)
                self.bindText(stmt, 8, device.remark)
            }
        }
    }

    func updateDevice(_ device: DeviceRecord) throws {
        try queue.sync {
            try exec("""
            UPDATE device SET site_id = ?, name = ?, bluetooth_name = ?,
                              bluetooth_manufacturer_data = ?, serial_no = ?,
                              management_ip = ?, vlan_id = ?, remark = ?
            WHERE id = ?
            """) { stmt in
                sqlite3_bind_int64(stmt, 1, device.siteId)
                self.bindText(stmt, 2, device.name)
                self.bindText(stmt, 3, device.bluetoothName)
                self.bindText(stmt, 4, device.bluetoothManufacturerData)
                self.bindText(stmt, 5, device.serialNo)
                self.bindText(stmt, 6, device.managementIp)
                sqlite3_bind_int64(stmt, 7, device.vlanId)
                self.bindText(stmt, 8, device.remark)
                sqlite3_bind_int64(stmt, 9, device.id)
            }
        }
    }

    func updateDeviceBinding(id: Int64, bluetoothName: String, manufacturerData: String) throws {
        try queue.sync {
            try exec("""
            UPDATE device SET bluetooth_name = ?, bluetooth_manufacturer_data = ? WHERE id = ?
            """) { stmt in
                self.bindText(stmt, 1, bluetoothName)
                self.bindText(stmt, 2, manufacturerData)
                sqlite3_bind_int64(stmt, 3, id)
            }
        }
    }

    func listDevices() throws -> [DeviceRecord] {
        try queue.sync {
            try rows("""
            SELECT id, site_id, name, bluetooth_name, bluetooth_manufacturer_data,
                   serial_no, management_ip, vlan_id, remark
            FROM device ORDER BY id DESC
            """) { stmt in
                DeviceRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    siteId: sqlite3_column_int64(stmt, 1),
                    name: text(stmt, 2),
                    bluetoothName: text(stmt, 3),
                    bluetoothManufacturerData: text(stmt, 4),
                    serialNo: text(stmt, 5),
                    managementIp: text(stmt, 6),
                    vlanId: sqlite3_column_int64(stmt, 7),
                    remark: text(stmt, 8)
                )
            }
        }
    }

    func listDevicesBySite(_ siteId: Int64) throws -> [DeviceRecord] {
        try listDevices().filter { $0.siteId == siteId }
    }

    func deleteDevice(_ id: Int64) throws {
        try queue.sync {
            try exec("DELETE FROM device WHERE id = ?") { stmt in
                sqlite3_bind_int64(stmt, 1, id)
            }
        }
    }

    // MARK: - Templates

    @discardableResult
    func addTemplate(name: String, content: String, variables: String, steps: String, type: String) throws -> Int64 {
        try queue.sync {
            try insert("INSERT INTO template (name, content, variables, steps, type) VALUES (?, ?, ?, ?, ?)") { stmt in
                self.bindText(stmt, 1, name)
                self.bindText(stmt, 2, content)
                self.bindText(stmt, 3, variables)
                self.bindText(stmt, 4, steps)
                self.bindText(stmt, 5, type)
            }
        }
    }

    func updateTemplate(id: Int64, name: String, content: String, variables: String,
                        steps: String, type: String) throws {
        try queue.sync {
            try exec("""
            UPDATE template SET name = ?, content = ?, variables = ?, steps = ?, type = ? WHERE id = ?
            """) { stmt in
                self.bindText(stmt, 1, name)
                self.bindText(stmt, 2, content)
                self.bindText(stmt, 3, variables)
                self.bindText(stmt, 4, steps)
                self.bindText(stmt, 5, type)
                sqlite3_bind_int64(stmt, 6, id)
            }
        }
    }

    func listTemplates() throws -> [TemplateRecord] {
        try queue.sync {
            try rows("SELECT id, name, content, variables, steps, type FROM template ORDER BY id DESC") { stmt in
                TemplateRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    name: text(stmt, 1),
                    content: text(stmt, 2),
                    variables: text(stmt, 3),
                    steps: text(stmt, 4),
                    type: text(stmt, 5)
                )
            }
        }
    }

    func deleteTemplate(_ id: Int64) throws {
        try queue.sync {
            try exec("DELETE FROM template WHERE id = ?") { stmt in
                sqlite3_bind_int64(stmt, 1, id)
            }
        }
    }

    // MARK: - Backups

    @discardableResult
    func addBackup(deviceId: Int64, filePath: String, versionNote: String, backupTime: String? = nil) throws -> Int64 {
        try queue.sync {
            try insert("INSERT INTO config_backup (device_id, file_path, version_note, backup_time) VALUES (?, ?, ?, ?)") { stmt in
                sqlite3_bind_int64(stmt, 1, deviceId)
                self.bindText(stmt, 2, filePath)
                self.bindText(stmt, 3, versionNote)
                self.bindText(stmt, 4, backupTime ?? now())
            }
        }
    }

    func listBackups() throws -> [BackupRecord] {
        try queue.sync {
            try rows("SELECT id, device_id, file_path, version_note, backup_time FROM config_backup ORDER BY id DESC") { stmt in
                BackupRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    deviceId: sqlite3_column_int64(stmt, 1),
                    filePath: text(stmt, 2),
                    versionNote: text(stmt, 3),
                    backupTime: text(stmt, 4)
                )
            }
        }
    }

    func deleteBackup(_ id: Int64) throws {
        try queue.sync {
            try exec("DELETE FROM config_backup WHERE id = ?") { stmt in
                sqlite3_bind_int64(stmt, 1, id)
            }
        }
    }

    // MARK: - Audit (append-only, capped)

    @discardableResult
    func addAudit(deviceId: Int64, operateType: String, commandContent: String, operatorName: String,
                  operateTime: String? = nil, result: String, remark: String) throws -> Int64 {
        try queue.sync {
            var content = commandContent
            if content.count > 8000 {
                content = String(content.prefix(8000)) + "..."
            }
            var remarkText = remark
            if remarkText.count > 2000 {
                remarkText = String(remarkText.prefix(2000))
            }
            let time = operateTime ?? now()
            let prev = (try? rows("SELECT audit_hash FROM audit_log ORDER BY id DESC LIMIT 1") {
                self.text($0, 0)
            }.first) ?? ""
            let hash = Hashes.shared.audit(prevHash: prev ?? "", deviceId: deviceId,
                                           type: operateType, content: content,
                                           operator: operatorName, time: time,
                                           result: result, remark: remarkText)
            let id = try insert("""
            INSERT INTO audit_log (device_id, operate_type, command_content, operator, operate_time, result, remark, audit_hash)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """) { stmt in
                sqlite3_bind_int64(stmt, 1, deviceId)
                self.bindText(stmt, 2, operateType)
                self.bindText(stmt, 3, content)
                self.bindText(stmt, 4, operatorName)
                self.bindText(stmt, 5, time)
                self.bindText(stmt, 6, result)
                self.bindText(stmt, 7, remarkText)
                self.bindText(stmt, 8, hash)
            }
            try exec("""
            DELETE FROM audit_log WHERE id NOT IN
            (SELECT id FROM audit_log ORDER BY id DESC LIMIT 8000)
            """)
            return id
        }
    }

    func listAudits(limit: Int = 50) throws -> [AuditRecord] {
        try queue.sync {
            try rows("""
            SELECT id, device_id, operate_type, command_content, operator, operate_time, result, remark, audit_hash
            FROM audit_log ORDER BY id DESC LIMIT ?
            """, map: { stmt in
                AuditRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    deviceId: sqlite3_column_int64(stmt, 1),
                    operateType: text(stmt, 2),
                    commandContent: text(stmt, 3),
                    operatorName: text(stmt, 4),
                    operateTime: text(stmt, 5),
                    result: text(stmt, 6),
                    remark: text(stmt, 7),
                    auditHash: text(stmt, 8)
                )
            }, bind: { stmt in
                sqlite3_bind_int(stmt, 1, Int32(max(1, limit)))
            })
        }
    }

    func checkpoint() throws {
        try queue.sync { try exec("PRAGMA wal_checkpoint(FULL)") }
    }

    func closeHandle() {
        queue.sync {
            if let handle {
                sqlite3_close(handle)
            }
            handle = nil
        }
    }

    func countAudits() throws -> Int64 {
        try queue.sync {
            try rows("SELECT COUNT(*) FROM audit_log") { stmt in
                sqlite3_column_int64(stmt, 0)
            }.first ?? 0
        }
    }

    func verifyAuditChain() throws -> (Bool, Int64) {
        try queue.sync {
            let list = try rows("""
            SELECT id, device_id, operate_type, command_content, operator, operate_time, result, remark, audit_hash
            FROM audit_log ORDER BY id ASC
            """) { stmt in
                AuditRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    deviceId: sqlite3_column_int64(stmt, 1),
                    operateType: text(stmt, 2),
                    commandContent: text(stmt, 3),
                    operatorName: text(stmt, 4),
                    operateTime: text(stmt, 5),
                    result: text(stmt, 6),
                    remark: text(stmt, 7),
                    auditHash: text(stmt, 8)
                )
            }
            var prev = ""
            for item in list {
                if item.auditHash.isEmpty { prev = ""; continue }
                let expected = Hashes.shared.audit(prevHash: prev, deviceId: item.deviceId,
                                                   type: item.operateType, content: item.commandContent,
                                                   operator: item.operatorName, time: item.operateTime,
                                                   result: item.result, remark: item.remark)
                if expected != item.auditHash { return (false, item.id) }
                prev = item.auditHash
            }
            return (true, 0)
        }
    }

    // MARK: - Topology / assets / licenses

    func listTopo() throws -> [TopoRecord] {
        try queue.sync {
            try rows("""
            SELECT id, name, node_type, parent, link_type, remark, x, y, created_time
            FROM topo_node ORDER BY id ASC
            """) { stmt in
                TopoRecord(id: sqlite3_column_int64(stmt, 0), name: text(stmt, 1),
                           nodeType: text(stmt, 2), parent: text(stmt, 3), linkType: text(stmt, 4),
                           remark: text(stmt, 5), x: sqlite3_column_int64(stmt, 6),
                           y: sqlite3_column_int64(stmt, 7), createdTime: text(stmt, 8))
            }
        }
    }

    @discardableResult
    func addTopo(name: String, nodeType: String, parent: String, linkType: String,
                 remark: String, x: Int64, y: Int64) throws -> Int64 {
        try queue.sync {
            try insert("""
            INSERT INTO topo_node (name, node_type, parent, link_type, remark, x, y, created_time)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """) { stmt in
                self.bindText(stmt, 1, name)
                self.bindText(stmt, 2, nodeType)
                self.bindText(stmt, 3, parent)
                self.bindText(stmt, 4, linkType)
                self.bindText(stmt, 5, remark)
                sqlite3_bind_int64(stmt, 6, x)
                sqlite3_bind_int64(stmt, 7, y)
                self.bindText(stmt, 8, now())
            }
        }
    }

    func updateTopoPosition(id: Int64, x: Int64, y: Int64) throws {
        try queue.sync {
            try exec("UPDATE topo_node SET x = ?, y = ? WHERE id = ?") { stmt in
                sqlite3_bind_int64(stmt, 1, x)
                sqlite3_bind_int64(stmt, 2, y)
                sqlite3_bind_int64(stmt, 3, id)
            }
        }
    }

    func deleteTopo(id: Int64) throws {
        try queue.sync { try exec("DELETE FROM topo_node WHERE id = ?") { sqlite3_bind_int64($0, 1, id) } }
    }

    func listAssets() throws -> [AssetRecord] {
        try queue.sync {
            try rows("SELECT id, name, model, serial_no, warranty, remark, created_time FROM asset_record ORDER BY id DESC") { stmt in
                AssetRecord(id: sqlite3_column_int64(stmt, 0), name: text(stmt, 1), model: text(stmt, 2),
                            serialNo: text(stmt, 3), warranty: text(stmt, 4), remark: text(stmt, 5),
                            createdTime: text(stmt, 6))
            }
        }
    }

    @discardableResult
    func addAsset(name: String, model: String, serialNo: String, warranty: String,
                  remark: String) throws -> Int64 {
        try queue.sync {
            try insert("INSERT INTO asset_record (name, model, serial_no, warranty, remark, created_time) VALUES (?, ?, ?, ?, ?, ?)") { stmt in
                self.bindText(stmt, 1, name)
                self.bindText(stmt, 2, model)
                self.bindText(stmt, 3, serialNo)
                self.bindText(stmt, 4, warranty)
                self.bindText(stmt, 5, remark)
                self.bindText(stmt, 6, now())
            }
        }
    }

    func deleteAsset(id: Int64) throws {
        try queue.sync { try exec("DELETE FROM asset_record WHERE id = ?") { sqlite3_bind_int64($0, 1, id) } }
    }

    func listLicenses(limit: Int = 20) throws -> [LicenseRecord] {
        try queue.sync {
            try rows("""
            SELECT id, device_id, device_name, total, expired, expiring, notes, checked_time
            FROM license_info ORDER BY id DESC LIMIT ?
            """, map: { stmt in
                LicenseRecord(id: sqlite3_column_int64(stmt, 0), deviceId: sqlite3_column_int64(stmt, 1),
                              deviceName: text(stmt, 2), total: sqlite3_column_int64(stmt, 3),
                              expired: sqlite3_column_int64(stmt, 4), expiring: sqlite3_column_int64(stmt, 5),
                              notes: text(stmt, 6), checkedTime: text(stmt, 7))
            }, bind: { sqlite3_bind_int($0, 1, Int32(max(1, limit))) })
        }
    }

    @discardableResult
    func addLicense(deviceId: Int64, deviceName: String, total: Int64, expired: Int64,
                    expiring: Int64, notes: String) throws -> Int64 {
        try queue.sync {
            try insert("""
            INSERT INTO license_info (device_id, device_name, total, expired, expiring, notes, checked_time)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            """) { stmt in
                sqlite3_bind_int64(stmt, 1, deviceId)
                self.bindText(stmt, 2, deviceName)
                sqlite3_bind_int64(stmt, 3, total)
                sqlite3_bind_int64(stmt, 4, expired)
                sqlite3_bind_int64(stmt, 5, expiring)
                self.bindText(stmt, 6, notes)
                self.bindText(stmt, 7, now())
            }
        }
    }

    // MARK: - Serial logs

    @discardableResult
    func addSerialLog(filePath: String, deviceId: Int64, time: String? = nil, size: Int64) throws -> Int64 {
        try queue.sync {
            try insert("INSERT INTO serial_log (file_path, device_id, time, size) VALUES (?, ?, ?, ?)") { stmt in
                self.bindText(stmt, 1, filePath)
                sqlite3_bind_int64(stmt, 2, deviceId)
                self.bindText(stmt, 3, time ?? now())
                sqlite3_bind_int64(stmt, 4, size)
            }
        }
    }

    func listSerialLogs(limit: Int = 50) throws -> [SerialLogRecord] {
        try queue.sync {
            try rows("SELECT id, file_path, device_id, time, size FROM serial_log ORDER BY id DESC LIMIT ?", map: { stmt in
                SerialLogRecord(
                    id: sqlite3_column_int64(stmt, 0),
                    filePath: text(stmt, 1),
                    deviceId: sqlite3_column_int64(stmt, 2),
                    time: text(stmt, 3),
                    size: sqlite3_column_int64(stmt, 4)
                )
            }, bind: { stmt in
                sqlite3_bind_int(stmt, 1, Int32(max(1, limit)))
            })
        }
    }
}
