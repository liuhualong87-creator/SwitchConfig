import SwiftUI
import SharedCore

private struct InspectTask {
    let key: String
    let title: String
    let command: String
}

private struct InspectResult: Identifiable {
    let key: String
    let title: String
    let command: String
    let success: Bool
    let output: String
    let elapsedMs: Int
    let error: String
    var extra: String = ""

    var id: String { key }
}

@MainActor
struct InspectView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared

    @State private var cpuOn = true
    @State private var memOn = true
    @State private var portOn = true
    @State private var alarmOn = true
    @State private var opticalOn = true
    @State private var stackOn = false
    @State private var trunkOn = false
    @State private var apOn = false
    @State private var licenseOn = false

    @State private var results: [InspectResult] = []
    @State private var expandedKey = ""
    @State private var lastSummary = ""

    @State private var showTask = false
    @State private var running = false
    @State private var finished = false
    @State private var percent = 0.0
    @State private var taskMessage = ""
    @State private var taskLog = ""
    @State private var stopRequested = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    Text(app.t("ins.subtitle"))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textFaint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    optionsCard
                    PrimaryButton(label: app.t("ins.runAll"), tone: .accent,
                                  active: console.connected && !running) {
                        runInspection()
                    }
                    if !console.connected {
                        Text(app.t("config.needConnected"))
                            .font(.system(size: 11))
                            .foregroundColor(Theme.warn)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Theme.warnTint)
                            .cornerRadius(12)
                    }
                    if !lastSummary.isEmpty {
                        HStack {
                            StatusPill(text: lastSummary, tone: .ok)
                            Spacer()
                            PrimaryButton(label: app.t("rep.exportReport"), tone: .ghost,
                                          active: !results.isEmpty, compact: true) {
                                exportReport()
                            }
                        }
                    }
                    if results.isEmpty {
                        Card { EmptyState(text: app.t("ins.noOutput"), glyph: "INS") }
                    } else {
                        SectionTitle(text: app.t("ins.result"),
                                     hint: "\(results.count) \(app.t("common.items"))")
                        ForEach(results) { item in
                            resultCard(item)
                        }
                    }
                    Text(app.t("ins.hint"))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle(app.t("ins.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .overlay {
            if showTask {
                TaskOverlay(
                    title: app.t("ins.title"),
                    statusText: taskMessage,
                    percent: percent,
                    logText: taskLog,
                    running: running,
                    paused: false,
                    finished: finished,
                    showStop: true,
                    onStop: {
                        stopRequested = true
                        console.requestStop()
                        taskMessage = app.t("common.stopped")
                    },
                    onContinue: { console.continueTask() },
                    onClose: { showTask = false }
                )
            }
        }
    }

    private var optionsCard: some View {
        Card {
            VStack(spacing: 0) {
                HStack {
                    Text(app.t("ins.selectAll"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textSub)
                    Spacer()
                    Text("\(tasks.count)/5")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.accent)
                }
                .padding(.bottom, 6)
                optionRow(key: "cpu", title: app.t("ins.cpu"), command: "display cpu-usage", isOn: $cpuOn)
                optionRow(key: "mem", title: app.t("ins.memory"), command: "display memory-usage", isOn: $memOn)
                optionRow(key: "port", title: app.t("ins.ports"), command: "display interface brief", isOn: $portOn)
                optionRow(key: "alarm", title: app.t("ins.alarm"), command: "display alarm active", isOn: $alarmOn)
                optionRow(key: "optical", title: app.t("ins.optical"),
                          command: "display transceiver diagnosis interface", isOn: $opticalOn)
                optionRow(key: "stack", title: app.t("ins.stack"),
                          command: "display stack", isOn: $stackOn)
                optionRow(key: "trunk", title: app.t("ins.trunk"),
                          command: "display eth-trunk", isOn: $trunkOn)
                optionRow(key: "ap", title: app.t("ins.ap"),
                          command: "display ap all", isOn: $apOn)
                optionRow(key: "license", title: app.t("ins.license"),
                          command: "display license", isOn: $licenseOn)
            }
        }
    }

    private func optionRow(key: String, title: String, command: String,
                           isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.text)
                Text(command)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(Theme.textFaint)
                    .lineLimit(1)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Theme.accent)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.border).frame(height: 1)
        }
    }

    private func resultCard(_ item: InspectResult) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    StatusPill(text: item.success ? app.t("common.success") : app.t("common.failed"),
                               tone: item.success ? .ok : .danger)
                    Text(item.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.text)
                    Spacer()
                    Text("\(item.elapsedMs) ms")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }
                if !item.extra.isEmpty {
                    Text(item.extra)
                        .font(.system(size: 10))
                        .foregroundColor(Theme.cyan)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !item.output.isEmpty {
                    Text(outputText(item))
                        .font(Theme.monoSmall)
                        .foregroundColor(Theme.textSub)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Theme.terminalBg)
                        .cornerRadius(10)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            expandedKey = expandedKey == item.key ? "" : item.key
                        }
                } else {
                    Text(app.errorLabel(item.error))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.danger)
                }
            }
        }
    }

    private var tasks: [InspectTask] {
        var list: [InspectTask] = []
        if cpuOn {
            list.append(InspectTask(key: "cpu", title: app.t("ins.cpu"), command: "display cpu-usage"))
        }
        if memOn {
            list.append(InspectTask(key: "mem", title: app.t("ins.memory"),
                                    command: "display memory-usage"))
        }
        if portOn {
            list.append(InspectTask(key: "port", title: app.t("ins.ports"),
                                    command: "display interface brief"))
        }
        if alarmOn {
            list.append(InspectTask(key: "alarm", title: app.t("ins.alarm"),
                                    command: "display alarm active"))
        }
        if opticalOn {
            list.append(InspectTask(key: "optical", title: app.t("ins.optical"),
                                    command: "display transceiver diagnosis interface"))
        }
        if stackOn {
            list.append(InspectTask(key: "stack", title: app.t("ins.stack"),
                                    command: "display stack"))
        }
        if trunkOn {
            list.append(InspectTask(key: "trunk", title: app.t("ins.trunk"),
                                    command: "display eth-trunk"))
        }
        if apOn {
            list.append(InspectTask(key: "ap", title: app.t("ins.ap"),
                                    command: "display ap all"))
        }
        if licenseOn {
            list.append(InspectTask(key: "license", title: app.t("ins.license"),
                                    command: "display license"))
        }
        return list
    }

    private func inspectionExtra(_ key: String, _ output: String) -> String {
        switch key {
        case "alarm":
            let a = Vrp.shared.parseAlarmSeverity(raw: output)
            return "\(app.t("ins.critical")) \(a.critical) · \(app.t("ins.major")) \(a.major) · "
                + "\(app.t("ins.minor")) \(a.minor) · \(app.t("ins.warning")) \(a.warning)"
        case "optical":
            let alerts = Vrp.shared.parseDdmAlerts(raw: output)
            if alerts.isEmpty { return app.t("ins.ddmOk") }
            let sample = alerts.prefix(4).map { $0.port + " " + $0.value }.joined(separator: " / ")
            return app.t("ins.ddmAlerts") + " \(alerts.count) · " + sample
        case "ap":
            let ap = Vrp.shared.parseApSummary(raw: output)
            var text = "\(app.t("ins.apTotal")) \(ap.total) · \(app.t("ins.apOnline")) \(ap.online)"
                + " · \(app.t("ins.apOffline")) \(ap.offline)"
            if !ap.offlineNames.isEmpty { text += " · " + ap.offlineNames.joined(separator: ",") }
            return text
        case "license":
            let lic = Vrp.shared.parseLicenseSummary(raw: output)
            return "\(app.t("ins.licenseTotal")) \(lic.total) · \(app.t("ins.licenseExpired")) \(lic.expired)"
                + " · \(app.t("ins.licenseExpiring")) \(lic.expiring)"
        default:
            return ""
        }
    }

    private func outputText(_ item: InspectResult) -> String {
        if expandedKey == item.key {
            return item.output
        }
        return Vrp.shared.excerptForDisplay(raw: item.output, max: 900)
    }

    private func appendTask(_ line: String) {
        var text = taskLog + line + "\n"
        if text.count > 28000 {
            text = String(text.suffix(20000))
        }
        taskLog = text
    }

    private func runInspection() {
        guard console.connected else {
            app.showToast(app.t("common.connectFirst"))
            return
        }
        let list = tasks
        guard !list.isEmpty else {
            app.showToast(app.t("ins.selectAll"))
            return
        }
        stopRequested = false
        showTask = true
        running = true
        finished = false
        percent = 0
        taskLog = ""
        taskMessage = app.t("ins.running")
        results = []
        Task {
            var collected: [InspectResult] = []
            var successCount = 0
            for (index, task) in list.enumerated() {
                if stopRequested { break }
                taskMessage = "\(task.title) (\(index + 1)/\(list.count))"
                appendTask("> " + task.command)
                let result = await console.runCommand(task.command,
                                                      timeoutMs: Int32(app.displayTimeout))
                let extra = result.success ? inspectionExtra(task.key, result.output) : ""
                let item = InspectResult(
                    key: task.key,
                    title: task.title,
                    command: task.command,
                    success: result.success,
                    output: Vrp.shared.excerptForDisplay(raw: result.output, max: 6000),
                    elapsedMs: result.elapsedMs,
                    error: result.error,
                    extra: extra
                )
                collected.append(item)
                results = collected
                if result.success {
                    successCount += 1
                    appendTask("OK " + task.title + " (\(result.elapsedMs) ms)")
                } else {
                    appendTask("FAIL " + task.title + " · " + app.errorLabel(result.error))
                }
                percent = Double(index + 1) * 100.0 / Double(list.count)
                if stopRequested { break }
            }
            running = false
            finished = true
            if !stopRequested {
                percent = 100
            }
            taskMessage = stopRequested ? app.t("common.stopped") : app.t("ins.done")
            lastSummary = "\(successCount)/\(list.count) · " + app.t("ins.summary")
            appendTask(app.t("ins.summary") + " · " + lastSummary)
            let commands = list.map { $0.command }
            Audit.write(app: app, type: "inspect", commands: commands,
                        result: successCount == list.count ? "success" : "failed",
                        remark: lastSummary)
            saveRecord()
            saveLicense()
            app.showToast(app.t("ins.recordSaved"))
        }
    }

    private func saveLicense() {
        guard let item = results.first(where: { $0.key == "license" && $0.success }) else { return }
        let lic = Vrp.shared.parseLicenseSummary(raw: item.output)
        _ = try? app.db.addLicense(deviceId: app.activeDeviceId,
                                   deviceName: console.deviceName,
                                   total: Int64(lic.total), expired: Int64(lic.expired),
                                   expiring: Int64(lic.expiring),
                                   notes: lic.notes.joined(separator: " | "))
    }

    private func exportReport() {
        guard !results.isEmpty else { return }
        let items = results.map { item in
            CheckItem(key: item.title,
                      status: item.success ? "pass" : "fail",
                      detailKey: item.success ? "\(item.elapsedMs) ms" : app.t("common.failed"),
                      detailArgs: [],
                      raw: item.output)
        }
        let html = Report.shared.acceptanceHtml(
            items: items,
            deviceName: console.deviceName,
            model: app.detectedModel?.label ?? "",
            version: app.detectedVersion,
            operator: app.operatorName,
            lang: app.lang)
        do {
            let dir = try FileStore.exportsDirectory()
            let url = try FileStore.write(html, to: dir,
                                          fileName: "acceptance-\(FileStore.safeStamp()).html")
            app.showToast(app.t("rep.exported") + " · " + url.lastPathComponent)
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func saveRecord() {
        var content = "SwitchConfig inspection report\n" + Support.isoNow() + "\n\n"
        for item in results {
            content += "### " + item.title + "\n$ " + item.command + "\n"
                + Vrp.shared.stripAnsi(text: item.output) + "\n\n"
        }
        do {
            let url = try FileStore.saveInspectionReport(content)
            let size = FileStore.fileSize(url)
            try? app.db.addSerialLog(filePath: url.path, deviceId: app.activeDeviceId,
                                    time: Support.isoNow(), size: size)
        } catch {
            // Report persistence is best-effort; inspection results stay on screen.
        }
    }
}
