import Foundation

enum FileStore {
    private static let stampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    static var appSupportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("SwitchConfig", isDirectory: true)
    }

    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    static func makeDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: nil)
    }

    static func backupsDirectory() throws -> URL {
        let url = appSupportDirectory.appendingPathComponent("backups", isDirectory: true)
        try makeDirectory(url)
        return url
    }

    static func logsDirectory() throws -> URL {
        let url = appSupportDirectory.appendingPathComponent("logs", isDirectory: true)
        try makeDirectory(url)
        return url
    }

    static func exportsDirectory() throws -> URL {
        let url = appSupportDirectory.appendingPathComponent("exports", isDirectory: true)
        try makeDirectory(url)
        return url
    }

    static func safeStamp() -> String {
        stampFormatter.string(from: Date())
    }

    @discardableResult
    static func write(_ content: String, to directory: URL, fileName: String) throws -> URL {
        try makeDirectory(directory)
        let url = directory.appendingPathComponent(fileName)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func read(_ url: URL) -> String {
        (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    static func remove(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }

    static func fileSize(_ url: URL) -> Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    @discardableResult
    static func saveSerialLog(_ content: String) throws -> URL {
        try write(content, to: documentsDirectory, fileName: "sc-serial-\(safeStamp()).log")
    }

    @discardableResult
    static func saveInspectionReport(_ content: String) throws -> URL {
        try write(content, to: logsDirectory(), fileName: "inspect-\(safeStamp()).log")
    }

    @discardableResult
    static func saveAuditExport(_ content: String) throws -> URL {
        try write(content, to: documentsDirectory, fileName: "sc-audit-\(safeStamp()).csv")
    }

    @discardableResult
    static func exportConfig(_ content: String) throws -> URL {
        try write(content, to: documentsDirectory, fileName: "sc-config-\(safeStamp()).cfg")
    }
}
