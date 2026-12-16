import Foundation
import CryptoKit

enum DataBackup {
    private static let magic = "SCDB1:"
    private static let salt = "SwitchConfig-Offline-Backup"

    private static func key(_ password: String) -> SymmetricKey {
        let digest = SHA256.hash(data: Data((salt + "|" + password).utf8))
        return SymmetricKey(data: digest)
    }

    static func export(password: String) throws -> URL {
        try Database.shared.checkpoint()
        let dbURL = FileStore.appSupportDirectory.appendingPathComponent("switchconfig.db")
        let raw = try Data(contentsOf: dbURL)
        var payload = raw
        if !password.isEmpty {
            let sealed = try AES.GCM.seal(raw, using: key(password))
            guard let combined = sealed.combined else {
                throw NSError(domain: "backup", code: 1)
            }
            payload = Data((magic + combined.base64EncodedString()).utf8)
        }
        let dir = try FileStore.exportsDirectory()
        let name = "scdb-\(FileStore.safeStamp()).scdb"
        let url = dir.appendingPathComponent(name)
        try payload.write(to: url)
        return url
    }

    static func `import`(path: String, password: String) throws -> Bool {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return false }
        var data = try Data(contentsOf: url)
        if data.count > magic.count,
           String(data: data.prefix(magic.count), encoding: .utf8) == magic {
            guard !password.isEmpty else { return false }
            let body = data.dropFirst(magic.count)
            guard let encoded = String(data: body, encoding: .utf8),
                  let combined = Data(base64Encoded: encoded) else { return false }
            let box = try AES.GCM.SealedBox(combined: combined)
            data = try AES.GCM.open(box, using: key(password))
        }
        Database.shared.closeHandle()
        let dbURL = FileStore.appSupportDirectory.appendingPathComponent("switchconfig.db")
        try data.write(to: dbURL)
        try? FileManager.default.removeItem(at: URL(fileURLWithPath: dbURL.path + "-wal"))
        try? FileManager.default.removeItem(at: URL(fileURLWithPath: dbURL.path + "-shm"))
        return true
    }
}
