import Foundation
import SharedCore

enum Support {
    static func isoNow() -> String {
        ISO8601DateFormatter().string(from: Date())
    }

    static func shortTime(_ iso: String) -> String {
        if iso.count >= 16 {
            return String(iso.prefix(16)).replacingOccurrences(of: "T", with: " ")
        }
        return iso
    }
}

@MainActor
enum Audit {
    static func write(app: AppState, type: String, commands: [String],
                      result: String, remark: String) {
        let joined = Vrp.shared.maskSecrets(text: commands.joined(separator: "\n"))
        do {
            try app.db.addAudit(
                deviceId: app.activeDeviceId,
                operateType: type,
                commandContent: joined,
                operatorName: app.operatorName.isEmpty ? "engineer" : app.operatorName,
                operateTime: Support.isoNow(),
                result: result,
                remark: remark
            )
        } catch {
            // Audit failures must never abort an operation on the device.
        }
    }
}
