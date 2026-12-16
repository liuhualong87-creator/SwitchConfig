import SwiftUI
import SharedCore

private final class BatchRow: Identifiable {
    let id = UUID()
    let index: Int
    let name: String
    let bleName: String
    let mgmtIp: String
    let vlan: String
    let user: String
    let pwd: String
    let varsText: String
    var valid: Bool
    var message: String
    var status: String = "waiting"
    var detail: String = ""

    init(index: Int, name: String, bleName: String, mgmtIp: String, vlan: String,
         user: String, pwd: String, varsText: String, valid: Bool, message: String) {
        self.index = index
        self.name = name
        self.bleName = bleName
        self.mgmtIp = mgmtIp
        self.vlan = vlan
        self.user = user
        self.pwd = pwd
        self.varsText = varsText
        self.valid = valid
        self.message = message
    }
}

@MainActor
struct BatchView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared
    @ObservedObject private var ble = BleCentral.shared

    @State private var kind = "backup"
    @State private var templateId = "switch"
    @State private var csvText = "name,bleName,mgmtIp,vlan,user,pwd,vars\nSW1,SC-BCL21-001,192.168.10.2,10,netadmin,ChangeMe@2026,"
    @State private var rows: [BatchRow] = []
    @State private var parsed = false
    @State private var running = false
    @State private var stopRequested = false
    @State private var logText = ""
    @State private var okCount = 0
    @State private var failCount = 0
    @State private var percent = 0.0

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PageHeader(title: app.t("batch.title"), subtitle: app.t("batch.subtitle"),
                           connected: console.connected)
                ScrollView {
                    VStack(spacing: 12) {
                        kindCard
                        csvCard
                        if !rows.isEmpty { queueCard }
                        if !logText.isEmpty { logCard }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var kindCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text(app.t("batch.type"))
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textSub)
                HStack(spacing: 8) {
                    chip(app.t("batch.backup"), active: kind == "backup") { kind = "backup"; parsed = false }
                    chip(app.t("batch.inspect"), active: kind == "inspect") { kind = "inspect"; parsed = false }
                    chip(app.t("batch.apply"), active: kind == "apply") { kind = "apply"; parsed = false }
                }
                if kind == "apply" {
                    HStack(spacing: 8) {
                        ForEach(Templates.shared.BUILTIN_TEMPLATES, id: \.id) { item in
                            chip(app.t(item.nameKey), active: templateId == item.id) {
                                templateId = item.id
                                parsed = false
                            }
                        }
                    }
                }
            }
        }
    }

    private var csvCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text(app.t("batch.csvHint"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                TextEditor(text: $csvText)
                    .font(Theme.monoSmall)
                    .foregroundColor(Theme.text)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 140)
                    .background(Theme.inputFill)
                    .cornerRadius(10)
                HStack(spacing: 10) {
                    PrimaryButton(label: app.t("batch.parse"), tone: .primary,
                                  active: !running) { parseCsv() }
                    PrimaryButton(label: running ? app.t("common.stop") : app.t("batch.start"),
                                  tone: .accent,
                                  active: running || (parsed && !rows.isEmpty)) {
                        if running {
                            stopRequested = true
                            console.requestStop()
                        } else {
                            startBatch()
                        }
                    }
                    Spacer()
                    Text("\(okCount) / \(failCount)")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }
            }
        }
    }

    private var queueCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: app.t("batch.queue"), hint: "\(rows.count)")
            ForEach(rows) { row in
                Card {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.name + " · " + row.bleName)
                                .font(.system(size: 12))
                                .foregroundColor(row.valid ? Theme.text : Theme.danger)
                            let detail = row.detail.isEmpty ? row.message : row.detail
                            if !detail.isEmpty {
                                Text(detail)
                                    .font(.system(size: 9))
                                    .foregroundColor(Theme.textFaint)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        StatusPill(text: statusLabel(row.status), tone: statusTone(row.status))
                    }
                }
            }
        }
    }

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(text: app.t("batch.log"), hint: "")
            Text(logText)
                .font(Theme.monoSmall)
                .foregroundColor(Theme.textSub)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Theme.terminalBg)
                .cornerRadius(10)
        }
    }

    private func chip(_ label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(active ? Color(hex: 0x04231F) : Theme.textSub)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(active ? Theme.accent : Theme.cardAlt)
                .cornerRadius(18)
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(active ? Theme.accent : Theme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func statusLabel(_ status: String) -> String {
        switch status {
        case "waiting": return app.t("batch.waiting")
        case "connecting": return app.t("batch.connecting")
        case "login": return app.t("batch.login")
        case "running": return app.t("batch.running")
        case "done": return app.t("common.success")
        case "failed": return app.t("common.failed")
        default: return status
        }
    }

    private func statusTone(_ status: String) -> PillTone {
        switch status {
        case "done": return .ok
        case "failed": return .danger
        case "running", "connecting", "login": return .warn
        default: return .info
        }
    }

    private func parseVars(_ text: String) -> [String: String] {
        var map: [String: String] = [:]
        for part in text.split(separator: ";") {
            let idx = part.firstIndex(of: "=")
            if let idx = idx, idx != part.startIndex {
                let key = String(part[part.startIndex..<idx]).trimmingCharacters(in: .whitespaces)
                let value = String(part[part.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
                map[key] = value
            }
        }
        return map
    }

    private func buildValues(_ row: BatchRow) -> [String: String] {
        var map: [String: String] = [:]
        for def in Templates.shared.getBuiltinTemplate(id: templateId).variables {
            map[def.key] = def.defaultValue
        }
        if !row.vlan.isEmpty { map["mgmt_vlan"] = row.vlan }
        if !row.mgmtIp.isEmpty { map["mgmt_ip"] = row.mgmtIp }
        if !row.user.isEmpty { map["ssh_user"] = row.user }
        if !row.pwd.isEmpty { map["ssh_pwd"] = row.pwd }
        for (k, v) in parseVars(row.varsText) { map[k] = v }
        if let vlan = map["mgmt_vlan"], let source = map["ssh_source"],
           source.hasPrefix("ssh server source-interface Vlanif") {
            map["ssh_source"] = "ssh server source-interface Vlanif" + vlan
        }
        return map
    }

    private func variableIssue(_ row: BatchRow) -> String {
        let values = buildValues(row)
        for def in Templates.shared.getBuiltinTemplate(id: templateId).variables {
            if (values[def.key] ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                return app.t("tpl.missingVar") + " · " + def.key
            }
        }
        return ""
    }

    private func parseCsv() {
        var list: [BatchRow] = []
        let lines = csvText.split(separator: "\n", omittingEmptySubsequences: true)
        for (index, raw) in lines.enumerated() {
            let cells = raw.split(separator: ",", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            if index == 0 && (cells.first?.lowercased().contains("name") == true) { continue }
            let row = BatchRow(
                index: list.count + 1,
                name: cells.count > 0 ? cells[0] : "",
                bleName: cells.count > 1 ? cells[1] : "",
                mgmtIp: cells.count > 2 ? cells[2] : "",
                vlan: cells.count > 3 ? cells[3] : "",
                user: cells.count > 4 ? cells[4] : "",
                pwd: cells.count > 5 ? cells[5] : "",
                varsText: cells.count > 6 ? cells[6] : "",
                valid: false,
                message: ""
            )
            if row.name.isEmpty || row.bleName.isEmpty {
                row.valid = false
                row.message = app.t("batch.missingName")
            } else if kind == "apply" {
                let issue = variableIssue(row)
                row.valid = issue.isEmpty
                row.message = issue
            } else {
                row.valid = true
            }
            list.append(row)
        }
        rows = list
        parsed = true
        if list.isEmpty { app.showToast(app.t("batch.noRows")) }
    }

    private func findDevice(_ name: String, timeoutSeconds: Int) async -> BleDevice? {
        _ = ble.startScan(clear: true)
        let deadline = Date().addingTimeInterval(TimeInterval(timeoutSeconds))
        defer { ble.stopScan() }
        while Date() < deadline {
            if let found = ble.devices.first(where: {
                $0.name.caseInsensitiveCompare(name) == .orderedSame ||
                    $0.name.localizedCaseInsensitiveContains(name)
            }) {
                return found
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return nil
    }

    private func append(_ line: String) {
        logText += line + "\n"
        if logText.count > 24000 { logText = String(logText.suffix(18000)) }
    }

    private func startBatch() {
        let validRows = rows.filter { $0.valid }
        guard !validRows.isEmpty else {
            app.showToast(app.t("batch.noValidRows"))
            return
        }
        running = true
        stopRequested = false
        okCount = 0
        failCount = 0
        percent = 0
        logText = ""
        Task {
            var done = 0
            for row in validRows {
                if stopRequested { break }
                row.status = "connecting"
                append("> " + row.name + " (" + row.bleName + ")")
                do {
                    guard let device = await findDevice(row.bleName, timeoutSeconds: 15) else {
                        throw NSError(domain: "batch", code: 1,
                                      userInfo: [NSLocalizedDescriptionKey: app.t("batch.deviceNotFound")])
                    }
                    try await ble.connect(device)
                    await app.detectModel()
                    if !console.authPrompt.isEmpty {
                        if row.pwd.isEmpty {
                            throw NSError(domain: "batch", code: 2,
                                          userInfo: [NSLocalizedDescriptionKey: app.t("err.loginRequired")])
                        }
                        row.status = "login"
                        let user = row.user.isEmpty ? "admin" : row.user
                        _ = await console.login(username: user, password: row.pwd,
                                                kind: console.authPrompt)
                    }
                    row.status = "running"
                    try await executeRow(row)
                    row.status = "done"
                    okCount += 1
                    append("OK " + row.name + " · " + row.detail)
                } catch {
                    row.status = "failed"
                    row.detail = error.localizedDescription
                    failCount += 1
                    append("FAIL " + row.name + " · " + row.detail)
                }
                done += 1
                percent = Double(done) * 100.0 / Double(validRows.count)
            }
            await console.disconnect()
            running = false
            app.showToast(app.t("batch.done") + " · \(okCount)/\(validRows.count)")
        }
    }

    private func executeRow(_ row: BatchRow) async throws {
        switch kind {
        case "backup":
            let result = await console.runCommand("display current-configuration",
                                                  timeoutMs: Int32(app.displayTimeout))
            guard result.success else { throw NSError(domain: "batch", code: 3,
                userInfo: [NSLocalizedDescriptionKey: app.t("diff.readFailed")]) }
            let dir = try FileStore.backupsDirectory()
            let url = try FileStore.write(result.output, to: dir,
                                          fileName: "batch-\(row.name)-\(FileStore.safeStamp()).cfg")
            _ = try app.db.addBackup(deviceId: 0, filePath: url.path,
                                     versionNote: "batch backup " + row.name)
            row.detail = url.lastPathComponent
        case "inspect":
            let commands = ["display version", "display cpu-usage", "display memory-usage",
                            "display interface brief", "display alarm active"]
            var fail = 0
            for cmd in commands {
                let r = await console.runCommand(cmd, timeoutMs: Int32(app.displayTimeout))
                if !r.success { fail += 1 }
            }
            row.detail = "\(fail)/\(commands.count)"
        default:
            let values = buildValues(row)
            let rendered = Templates.shared.render(
                content: Templates.shared.getBuiltinTemplate(id: templateId).content,
                values: values)
            guard rendered.missing.isEmpty else {
                throw NSError(domain: "batch", code: 4,
                              userInfo: [NSLocalizedDescriptionKey:
                                app.t("tpl.missingVar") + " · " + rendered.missing.joined(separator: ",")])
            }
            let steps = Templates.shared.buildSteps(content: rendered.text,
                                                    fastTimeout: Int32(app.fastTimeout),
                                                    displayTimeout: Int32(app.displayTimeout),
                                                    keygenTimeout: Int32(app.keygenTimeout),
                                                    saveTimeout: Int32(app.saveTimeout))
            let commands = steps.map { $0.command }
            let blocked = Whitelist.shared.filterBlocked(commands: commands, expertMode: app.expertMode)
            guard blocked.isEmpty else {
                throw NSError(domain: "batch", code: 5,
                              userInfo: [NSLocalizedDescriptionKey: app.t("common.blockedByWhitelist")])
            }
            guard let detected = app.detectedModel else {
                throw NSError(domain: "batch", code: 6,
                              userInfo: [NSLocalizedDescriptionKey: app.t("model.detectFailed")])
            }
            guard detected.family == templateId else {
                throw NSError(domain: "batch", code: 7,
                              userInfo: [NSLocalizedDescriptionKey:
                                app.t("batch.familyMismatch") + " · " + detected.label])
            }
            let results = await console.runSteps(steps, stepMode: false) { progress in
                if progress.state == "running" {
                    self.append("  > " + Vrp.shared.maskSecrets(text: progress.command))
                }
            }
            guard !results.contains(where: { !$0.success }) else {
                throw NSError(domain: "batch", code: 8,
                              userInfo: [NSLocalizedDescriptionKey: app.t("tpl.taskFailed")])
            }
            row.detail = "\(commands.count) " + app.t("config.commands")
        }
    }
}
