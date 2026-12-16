import SwiftUI
import SharedCore

@MainActor
struct BackupView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared

    @State private var backups: [BackupRecord] = []
    @State private var devices: [DeviceRecord] = []
    @State private var selectedDeviceId: Int64 = 0
    @State private var note = ""
    @State private var selectionA: Int64 = 0
    @State private var selectionB: Int64 = 0

    @State private var showTask = false
    @State private var taskRunning = false
    @State private var taskFinished = false
    @State private var taskPercent = 0.0
    @State private var taskMessage = ""
    @State private var taskLog = ""
    @State private var canStop = false

    @State private var showDiff = false
    @State private var diffLines: [DiffLine] = []
    @State private var diffSummaryText = ""

    @State private var showRestoreConfirm = false
    @State private var restoreMessage = ""
    @State private var showDeleteConfirm = false
    @State private var pendingRestoreId: Int64 = 0
    @State private var pendingDeleteId: Int64 = 0

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PageHeader(title: app.t("bak.title"), subtitle: app.t("bak.subtitle"),
                           connected: console.connected)
                ScrollView {
                    VStack(spacing: 12) {
                        createCard
                        SectionTitle(text: app.t("bak.list"),
                                     hint: "\(backups.count) \(app.t("common.items"))")
                        listActions
                        backupList
                        warningCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
        }
        .onAppear { loadData() }
        .overlay {
            if showTask {
                TaskOverlay(
                    title: app.t("bak.title"),
                    statusText: taskMessage,
                    percent: taskPercent,
                    logText: taskLog,
                    running: taskRunning,
                    paused: false,
                    finished: taskFinished,
                    showStop: canStop,
                    onStop: {
                        console.requestStop()
                        taskMessage = app.t("common.stopped")
                    },
                    onContinue: { console.continueTask() },
                    onClose: {
                        showTask = false
                        loadData()
                    }
                )
            }
        }
        .overlay {
            if showDiff {
                diffOverlay
            }
        }
        .overlay {
            if showRestoreConfirm {
                DangerDialog(
                    title: app.t("bak.restore"),
                    message: restoreMessage,
                    requireNote: true,
                    confirmLabel: app.t("bak.restore"),
                    onConfirm: { note in
                        showRestoreConfirm = false
                        executeRestore(note: note)
                    },
                    onCancel: { showRestoreConfirm = false }
                )
            }
        }
        .overlay {
            if showDeleteConfirm {
                DangerDialog(
                    title: app.t("bak.delete"),
                    message: app.t("bak.deleteConfirm"),
                    requireNote: false,
                    confirmLabel: app.t("common.delete"),
                    onConfirm: { _ in deleteBackup() },
                    onCancel: { showDeleteConfirm = false }
                )
            }
        }
    }

    private var createCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(app.t("bak.create"))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(Theme.text)
                    Spacer()
                    Text(app.t("common.device") + " · " + deviceName(selectedDeviceId))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                        .lineLimit(1)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        deviceChip(0, label: app.t("bak.noDevice"))
                        ForEach(devices) { device in
                            deviceChip(device.id, label: device.name)
                        }
                    }
                }
                Field(label: app.t("bak.note"), placeholder: app.t("bak.notePlaceholder"),
                      text: $note)
                PrimaryButton(label: app.t("bak.create"), tone: .accent,
                              active: console.connected && console.authPrompt.isEmpty && !taskRunning) {
                    createBackup()
                }
                if !console.connected {
                    Text(app.t("config.needConnected"))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.warn)
                }
            }
        }
    }

    private func deviceChip(_ id: Int64, label: String) -> some View {
        Button {
            selectedDeviceId = id
        } label: {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(selectedDeviceId == id ? Color(hex: 0x04231F) : Theme.textSub)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(selectedDeviceId == id ? Theme.accent : Theme.cardAlt)
                .cornerRadius(999)
                .overlay(
                    Capsule().stroke(selectedDeviceId == id ? Theme.accent : Theme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private var listActions: some View {
        HStack(spacing: 10) {
            PrimaryButton(label: app.t("bak.diff"), tone: .ghost,
                          active: selectionA > 0 && selectionB > 0, compact: true) {
                openDiff()
            }
            PrimaryButton(label: app.t("common.export"), tone: .ghost,
                          active: selectionA > 0 || selectionB > 0, compact: true) {
                exportSelected()
            }
            PrimaryButton(label: app.t("rep.exportPort"), tone: .ghost,
                          active: selectionA > 0 || selectionB > 0, compact: true) {
                exportPorts()
            }
            Spacer()
            Text(selectionA > 0 ? "A" : "·")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Theme.accent)
            Text(selectionB > 0 ? "B" : "·")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Theme.warn)
        }
    }

    private var backupList: some View {
        Group {
            if backups.isEmpty {
                Card {
                    EmptyState(text: app.t("bak.noBackups"), glyph: "CFG")
                }
            } else {
                Card {
                    VStack(spacing: 8) {
                        ForEach(backups) { item in
                            backupRow(item)
                        }
                    }
                }
            }
        }
    }

    private func backupRow(_ item: BackupRecord) -> some View {
        HStack(spacing: 10) {
            Button {
                toggleSelection(item.id)
            } label: {
                Text(selectionLabel(item.id))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(selectionLabel(item.id).isEmpty ? Theme.textFaint : Color(hex: 0x04231F))
                    .frame(width: 28, height: 28)
                    .background(selectionLabel(item.id).isEmpty ? Theme.cardAlt : Theme.accent)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Theme.border, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.versionNote.isEmpty ? app.t("bak.currentConfig") : item.versionNote)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Text(Support.shortTime(item.backupTime) + " · " + deviceName(item.deviceId))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 5) {
                Button("RST") {
                    openRestore(item.id)
                }
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(Theme.warn)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Theme.warnTint)
                .cornerRadius(4)
                .buttonStyle(.plain)

                Button("DEL") {
                    pendingDeleteId = item.id
                    showDeleteConfirm = true
                }
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(Theme.danger)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Theme.dangerTint)
                .cornerRadius(4)
                .buttonStyle(.plain)
            }
        }
        .padding(11)
        .background(Theme.cardAlt)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(selectionA == item.id ? Theme.accent
                        : (selectionB == item.id ? Theme.warn : Theme.border), lineWidth: 1)
        )
    }

    private var warningCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("!")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Theme.warn)
                        .frame(width: 22, height: 22)
                        .background(Theme.warnTint)
                        .cornerRadius(11)
                    Text(app.t("bak.restore"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.warn)
                    Spacer()
                }
                Text(app.t("bak.restoreWarn"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSub)
                    .fixedSize(horizontal: false, vertical: true)
                Text(app.t("bak.verifyHint"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .background(Theme.warnTint)
    }

    private var diffOverlay: some View {
        ZStack {
            Theme.overlay.ignoresSafeArea()
            VStack(spacing: 10) {
                HStack {
                    Text(app.t("bak.diffTitle"))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(Theme.text)
                    Spacer()
                    Text(diffSummaryText)
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                    Button(app.t("common.close")) {
                        showDiff = false
                    }
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSub)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Theme.cardAlt)
                    .cornerRadius(8)
                    .buttonStyle(.plain)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(diffLines.indices), id: \.self) { index in
                            let line = diffLines[index]
                            HStack(alignment: .top, spacing: 6) {
                                Text(line.type == "added" ? "+" : (line.type == "removed" ? "-" : " "))
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(line.type == "added" ? Theme.ok
                                                     : (line.type == "removed" ? Theme.danger : Theme.textFaint))
                                    .frame(width: 10, alignment: .leading)
                                Text(line.text)
                                    .font(Theme.monoSmall)
                                    .foregroundColor(line.type == "same" ? Theme.textSub : Theme.text)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(line.type == "added" ? Theme.okTint
                                        : (line.type == "removed" ? Theme.dangerTint : Color.clear))
                        }
                    }
                }
                .padding(8)
                .background(Theme.terminalBg)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Theme.border, lineWidth: 1)
                )
            }
            .padding(16)
            .background(Theme.card)
            .cornerRadius(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Theme.borderStrong, lineWidth: 1)
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 70)
        }
    }

    // MARK: - Data

    private func loadData() {
        do {
            backups = try app.db.listBackups()
            devices = try app.db.listDevices()
        } catch {
            backups = []
            devices = []
        }
        if app.activeDeviceId > 0 {
            selectedDeviceId = app.activeDeviceId
        }
    }

    private func deviceName(_ id: Int64) -> String {
        guard id > 0 else { return app.t("bak.noDevice") }
        return devices.first(where: { $0.id == id })?.name ?? app.t("bak.noDevice")
    }

    private func backupById(_ id: Int64) -> BackupRecord? {
        backups.first(where: { $0.id == id })
    }

    private func appendTask(_ line: String) {
        var text = taskLog + line + "\n"
        if text.count > 30000 {
            text = String(text.suffix(22000))
        }
        taskLog = text
    }

    private func resetTaskUi() {
        taskLog = ""
        taskPercent = 0
        taskFinished = false
        canStop = false
        taskRunning = true
    }

    private func performBackup(deviceId: Int64, note: String, resetUi: Bool) async -> Bool {
        if resetUi {
            resetTaskUi()
        }
        taskMessage = app.t("bak.creating")
        appendTask("> screen-length 0 temporary")
        _ = await console.runCommand("screen-length 0 temporary", timeoutMs: Int32(app.fastTimeout))
        taskPercent = 20
        appendTask("> display current-configuration")
        let result = await console.runCommand("display current-configuration",
                                              timeoutMs: Int32(app.displayTimeout))
        guard result.success else {
            appendTask("FAIL " + app.errorLabel(result.error))
            if resetUi {
                taskRunning = false
                taskFinished = true
                taskMessage = app.t("bak.readFail") + " · " + app.errorLabel(result.error)
            }
            return false
        }
        let cleaned = Vrp.shared.cleanConfigOutput(raw: result.output, command: "display current-configuration")
        guard !cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            appendTask("FAIL " + app.t("bak.readFail"))
            if resetUi {
                taskRunning = false
                taskFinished = true
                taskMessage = app.t("bak.readFail")
            }
            return false
        }
        taskPercent = 65
        let fileName = "backup-\(deviceId > 0 ? String(deviceId) : "local")-\(FileStore.safeStamp()).cfg"
        do {
            let url = try FileStore.write(cleaned, to: try FileStore.backupsDirectory(), fileName: fileName)
            let id = try app.db.addBackup(deviceId: deviceId, filePath: url.path,
                                          versionNote: note, backupTime: Support.isoNow())
            _ = await console.runCommand("screen-length 24", timeoutMs: Int32(app.fastTimeout))
            Audit.write(app: app, type: "backup", commands: ["display current-configuration"],
                        result: "success", remark: note)
            appendTask("OK " + url.lastPathComponent + " #\(id)")
            appendTask("OK " + app.t("bak.created"))
            taskPercent = 100
            if resetUi {
                taskRunning = false
                taskFinished = true
                taskMessage = app.t("bak.done")
            }
            loadData()
            return true
        } catch {
            appendTask("FAIL " + app.t("err.file"))
            if resetUi {
                taskRunning = false
                taskFinished = true
                taskMessage = app.t("bak.readFail")
            }
            return false
        }
    }

    private func createBackup() {
        guard console.connected else {
            app.showToast(app.t("common.connectFirst"))
            return
        }
        guard console.authPrompt.isEmpty else {
            app.showToast(app.t("err.loginRequired"))
            return
        }
        showTask = true
        Task {
            let ok = await performBackup(deviceId: selectedDeviceId, note: note, resetUi: true)
            if ok {
                note = ""
                app.showToast(app.t("common.operationSuccess"))
            }
        }
    }

    private func toggleSelection(_ id: Int64) {
        if selectionA == id {
            selectionA = selectionB
            selectionB = 0
            return
        }
        if selectionB == id {
            selectionB = 0
            return
        }
        if selectionA == 0 {
            selectionA = id
            return
        }
        if selectionB == 0 {
            selectionB = id
            return
        }
        selectionB = id
    }

    private func selectionLabel(_ id: Int64) -> String {
        if selectionA == id { return "A" }
        if selectionB == id { return "B" }
        return ""
    }

    private func openDiff() {
        guard selectionA > 0, selectionB > 0 else {
            app.showToast(app.t("bak.selectTwo"))
            return
        }
        guard let first = backupById(selectionA), let second = backupById(selectionB) else {
            app.showToast(app.t("bak.noFile"))
            return
        }
        let oldText = FileStore.read(URL(fileURLWithPath: first.filePath))
        let newText = FileStore.read(URL(fileURLWithPath: second.filePath))
        guard !oldText.isEmpty, !newText.isEmpty else {
            app.showToast(app.t("bak.noFile"))
            return
        }
        let lines = Vrp.shared.buildDiff(oldText: oldText, newText: newText)
        diffLines = Array(lines.prefix(1500))
        let summary = Vrp.shared.summarizeDiff(lines: lines)
        diffSummaryText = "+\(summary.added) / -\(summary.removed) / =\(summary.unchanged)"
        showDiff = true
    }

    private func exportSelected() {
        let id = selectionA > 0 ? selectionA : selectionB
        guard id > 0, let record = backupById(id) else {
            app.showToast(app.t("bak.selectOne"))
            return
        }
        let content = FileStore.read(URL(fileURLWithPath: record.filePath))
        guard !content.isEmpty else {
            app.showToast(app.t("bak.noFile"))
            return
        }
        do {
            let url = try FileStore.exportConfig(content)
            app.showToast(app.t("bak.exported") + " · " + url.lastPathComponent)
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func exportPorts() {
        let id = selectionA > 0 ? selectionA : selectionB
        guard id > 0, let record = backupById(id) else {
            app.showToast(app.t("bak.selectOne"))
            return
        }
        let content = FileStore.read(URL(fileURLWithPath: record.filePath))
        guard !content.isEmpty else {
            app.showToast(app.t("bak.noFile"))
            return
        }
        let rows = Report.shared.parsePortConfig(configText: content)
        var csv = "\u{FEFF}"
        csv += app.t("rep.port") + "," + app.t("rep.linkType") + "," + app.t("rep.pvid") + ","
            + app.t("rep.tagged") + "," + app.t("rep.untagged") + "," + app.t("rep.desc") + ","
            + app.t("rep.location") + "\n"
        for row in rows {
            csv += [row.port, row.linkType, row.pvid, row.tagged, row.untagged,
                    row.description, row.location].joined(separator: ",") + "\n"
        }
        do {
            let dir = try FileStore.exportsDirectory()
            let url = try FileStore.write(csv, to: dir,
                                          fileName: "ports-\(FileStore.safeStamp()).csv")
            app.showToast(app.t("rep.exported") + " · " + url.lastPathComponent)
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func openRestore(_ id: Int64) {
        guard console.connected else {
            app.showToast(app.t("common.connectFirst"))
            return
        }
        guard console.authPrompt.isEmpty else {
            app.showToast(app.t("err.loginRequired"))
            return
        }
        guard let record = backupById(id) else {
            app.showToast(app.t("bak.noFile"))
            return
        }
        let content = FileStore.read(URL(fileURLWithPath: record.filePath))
        guard !content.isEmpty else {
            app.showToast(app.t("bak.noFile"))
            return
        }
        let commands = Vrp.shared.extractConfigCommands(configText: content)
        guard !commands.isEmpty else {
            app.showToast(app.t("bak.noFile"))
            return
        }
        let blocked = Whitelist.shared.filterBlocked(commands: commands, expertMode: app.expertMode)
        guard blocked.isEmpty else {
            let reason = app.expertMode ? app.t("common.blockedByWhitelist") : app.t("common.expertModeRequired")
            app.showToast(reason + " · " + blocked[0])
            return
        }
        pendingRestoreId = id
        var preview = commands.prefix(24).joined(separator: "\n")
        if commands.count > 24 {
            preview += "\n..."
        }
        restoreMessage = app.t("bak.restoreWarn") + "\n\n"
            + app.tf("bak.previewCommands", ["\(commands.count)"]) + "\n" + preview
        showRestoreConfirm = true
    }

    private func executeRestore(note: String) {
        guard let record = backupById(pendingRestoreId) else { return }
        let content = FileStore.read(URL(fileURLWithPath: record.filePath))
        guard !content.isEmpty else {
            app.showToast(app.t("bak.noFile"))
            return
        }
        var commands = Vrp.shared.extractConfigCommands(configText: content)
        guard !commands.isEmpty else {
            app.showToast(app.t("bak.noFile"))
            return
        }
        if commands.first != "system-view" {
            commands.insert("system-view", at: 0)
        }
        showTask = true
        taskLog = ""
        taskRunning = true
        taskFinished = false
        taskPercent = 0
        canStop = true
        taskMessage = app.t("bak.rollbackCreated")
        appendTask("> " + app.tf("bak.previewCommands", ["\(commands.count)"]))
        Task {
            let restoreDevice = record.deviceId > 0 ? record.deviceId : selectedDeviceId
            let rollback = await performBackup(deviceId: restoreDevice,
                                               note: "rollback-before-restore", resetUi: false)
            guard rollback else {
                taskRunning = false
                taskFinished = true
                canStop = false
                taskMessage = app.t("bak.readFail")
                Audit.write(app: app, type: "restore", commands: commands,
                            result: "failed", remark: note)
                return
            }
            appendTask("OK " + app.t("bak.rollbackCreated"))
            taskRunning = true
            taskPercent = 10
            taskMessage = app.t("bak.restoring")
            commands.append("return")
            let steps = Templates.shared.buildSteps(
                content: commands.joined(separator: "\n"),
                fastTimeout: Int32(app.fastTimeout),
                displayTimeout: Int32(app.displayTimeout),
                keygenTimeout: 60000,
                saveTimeout: Int32(app.saveTimeout)
            )
            guard !steps.isEmpty else {
                taskRunning = false
                taskFinished = true
                taskMessage = app.t("bak.readFail")
                return
            }
            let results = await console.runSteps(steps, stepMode: false) { progress in
                switch progress.state {
                case "running":
                    taskPercent = 10 + Double(progress.index) * 85.0 / Double(progress.total)
                    taskMessage = app.tf("tpl.stepOf", ["\(progress.index + 1)", "\(progress.total)"])
                    appendTask("> " + progress.command)
                case "success":
                    appendTask("OK " + progress.command)
                case "failed":
                    appendTask("FAIL " + progress.command + " · " + app.errorLabel(progress.detail))
                default:
                    break
                }
            }
            let success = results.count == steps.count && results.allSatisfy { $0.success }
            taskRunning = false
            taskFinished = true
            canStop = false
            if success {
                taskPercent = 100
                taskMessage = app.t("bak.restoreDone")
                appendTask("OK " + app.t("bak.restoreDone"))
                appendTask(app.t("bak.verifyHint"))
                Audit.write(app: app, type: "restore", commands: commands,
                            result: "success", remark: note)
                app.showToast(app.t("bak.done"))
            } else {
                taskMessage = app.t("bak.restoreAbort")
                appendTask("FAIL " + app.t("bak.restoreAbort"))
                Audit.write(app: app, type: "restore", commands: commands,
                            result: "failed", remark: note)
            }
        }
    }

    private func deleteBackup() {
        showDeleteConfirm = false
        let id = pendingDeleteId
        guard id > 0, let record = backupById(id) else { return }
        do {
            try app.db.deleteBackup(id)
            FileStore.remove(URL(fileURLWithPath: record.filePath))
            if selectionA == id { selectionA = 0 }
            if selectionB == id { selectionB = 0 }
            loadData()
            app.showToast(app.t("bak.deleted"))
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }
}
