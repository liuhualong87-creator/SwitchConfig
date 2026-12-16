import SwiftUI
import SharedCore

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var app: AppState

    @State private var fastText = "2000"
    @State private var displayText = "30000"
    @State private var keygenText = "60000"
    @State private var saveText = "15000"
    @State private var operatorText = "engineer"

    @State private var audits: [AuditRecord] = []
    @State private var auditCount: Int64 = 0
    @State private var showAllAudit = false

    @State private var showExpertConfirm = false

    @State private var projectCount = 0
    @State private var deviceCount = 0
    @State private var backupCount = 0

    @State private var sshIp = "192.168.10.2"
    @State private var sshPort = "22"
    @State private var sshTesting = false
    @State private var sshResult = ""
    @State private var sshOk = false
    @State private var dbPassword = ""
    @State private var dbPath = ""
    @State private var dbBusy = false
    @State private var auditVerifyText = ""

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    Text(app.t("set.subtitle"))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textFaint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    languageCard
                    timeoutsCard
                    expertCard
                    storageCard
                    sshCard
                    auditSection
                    safetyCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle(app.t("set.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear { syncFromSettings() }
        .overlay {
            if showExpertConfirm {
                DangerDialog(
                    title: app.t("set.expert"),
                    message: app.t("set.expertWarn"),
                    requireNote: true,
                    confirmLabel: app.t("common.enabled"),
                    onConfirm: { note in
                        showExpertConfirm = false
                        enableExpert(note: note)
                    },
                    onCancel: { showExpertConfirm = false }
                )
            }
        }
    }

    private var languageCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(app.t("set.language"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textSub)
                    Spacer()
                    Text(app.t("set.languageHint"))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }
                HStack(spacing: 8) {
                    languageButton("zh", label: app.t("set.langZh"))
                    languageButton("en", label: app.t("set.langEn"))
                    languageButton("fr", label: app.t("set.langFr"))
                }
            }
        }
    }

    private func languageButton(_ code: String, label: String) -> some View {
        Button {
            app.lang = code
            app.showToast(app.t("set.languageChanged"))
        } label: {
            Text(label)
                .font(.system(size: 13, weight: app.lang == code ? .bold : .regular))
                .foregroundColor(app.lang == code ? Color(hex: 0x04231F) : Theme.textSub)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(app.lang == code ? Theme.accent : Theme.cardAlt)
                .cornerRadius(9)
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(app.lang == code ? Theme.accent : Theme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private var timeoutsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(app.t("set.timeouts"))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(Theme.text)
                    Spacer()
                    Text(app.t("common.ms"))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }
                Field(label: app.t("set.fastTimeout"), placeholder: "2000",
                      text: $fastText, numeric: true)
                Field(label: app.t("set.displayTimeout"), placeholder: "30000",
                      text: $displayText, numeric: true)
                Field(label: app.t("set.keygenTimeout"), placeholder: "60000",
                      text: $keygenText, numeric: true)
                Field(label: app.t("set.saveTimeout"), placeholder: "15000",
                      text: $saveText, numeric: true)
                Field(label: app.t("set.operator"), placeholder: "engineer",
                      text: $operatorText, helper: app.t("set.operatorHint"))
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.t("set.autoVerify"))
                            .font(.system(size: 13))
                            .foregroundColor(Theme.textSub)
                        Text(app.t("config.autoVerify"))
                            .font(.system(size: 10))
                            .foregroundColor(Theme.textFaint)
                    }
                    Spacer()
                    Toggle("", isOn: $app.autoVerify)
                        .labelsHidden()
                        .tint(Theme.accent)
                }
                SettingToggle(title: app.t("set.diffBeforeDeploy"),
                              subtitle: app.t("set.diffHint"),
                              isOn: $app.diffBeforeDeploy)
                SettingToggle(title: app.t("set.autoReconnect"),
                              subtitle: app.t("set.autoReconnectHint"),
                              isOn: $app.autoReconnect)
                SettingToggle(title: app.t("set.keepalive"),
                              subtitle: app.t("set.keepaliveHint"),
                              isOn: $app.keepaliveEnabled)
                Field(label: app.t("db.password"), placeholder: app.t("db.passwordHint"),
                      text: $dbPassword, helper: app.t("db.passwordHint"))
                Field(label: app.t("db.path"), placeholder: "/path/scdb-xxx.scdb",
                      text: $dbPath)
                HStack(spacing: 10) {
                    PrimaryButton(label: app.t("db.export"), tone: .primary,
                                  active: !dbBusy) { backupDb() }
                    PrimaryButton(label: app.t("db.restore"), tone: .ghost,
                                  active: !dbBusy && !dbPath.isEmpty) { restoreDb() }
                }
                Text(app.t("db.restoreHint"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.warn)
                PrimaryButton(label: app.t("set.saveSettings"), tone: .primary) {
                    saveSettings()
                }
            }
        }
    }

    private var expertCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.t("set.expert"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(app.expertMode ? Theme.warn : Theme.text)
                        Text(app.t("set.expertHint"))
                            .font(.system(size: 10))
                            .foregroundColor(Theme.textFaint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { app.expertMode },
                        set: { isOn in
                            if isOn && !app.expertMode {
                                showExpertConfirm = true
                            } else if !isOn && app.expertMode {
                                disableExpert()
                            }
                        }
                    ))
                    .labelsHidden()
                    .tint(Theme.warn)
                }
                if app.expertMode {
                    Text(app.t("set.expertWarn"))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.warn)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .background(Theme.warnTint)
    }

    private var storageCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(app.t("set.storage"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textSub)
                    Spacer()
                    Text("\(projectCount) / \(deviceCount) / \(backupCount)")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }
                Text(app.t("set.storageHint"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var sshCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(app.t("set.sshTest"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textSub)
                    Spacer()
                    if sshTesting {
                        ProgressView()
                            .tint(Theme.accent)
                    }
                }
                Text(app.t("set.sshTestHint"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
                Field(label: app.t("dev.mgmtIp"), placeholder: "192.168.10.2", text: $sshIp)
                Field(label: app.t("set.sshPort"), placeholder: "22", text: $sshPort, numeric: true)
                PrimaryButton(label: app.t("set.sshTest"), tone: .primary, active: !sshTesting) {
                    testSsh()
                }
                if !sshResult.isEmpty {
                    Text(sshResult)
                        .font(.system(size: 11))
                        .foregroundColor(sshOk ? Theme.ok : Theme.warn)
                }
            }
        }
    }

    private var auditSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(app.t("set.audit"))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Theme.text)
                Text("\(auditCount)")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                Spacer()
                Button(showAllAudit ? app.t("common.close") : app.t("home.viewAll")) {
                    showAllAudit.toggle()
                    loadAudits()
                }
                .font(.system(size: 10))
                .foregroundColor(Theme.cyan)
                .buttonStyle(.plain)
                Button(app.t("set.verifyChain")) {
                    verifyChain()
                }
                .font(.system(size: 10))
                .foregroundColor(Theme.cyan)
                .buttonStyle(.plain)
                .padding(.leading, 6)
                Button(app.t("common.export")) {
                    exportAudit()
                }
                .font(.system(size: 10))
                .foregroundColor(Theme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Theme.accentTint)
                .cornerRadius(5)
                .buttonStyle(.plain)
                .padding(.leading, 6)
            }
            if !auditVerifyText.isEmpty {
                Text(auditVerifyText)
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textSub)
            }
            Text(app.t("set.auditHint"))
                .font(.system(size: 10))
                .foregroundColor(Theme.textFaint)
            if audits.isEmpty {
                Card { EmptyState(text: app.t("set.auditEmpty"), glyph: "LOG") }
            } else {
                Card {
                    VStack(spacing: 0) {
                        ForEach(audits) { item in
                            auditRow(item)
                        }
                    }
                }
            }
        }
    }

    private func auditRow(_ item: AuditRecord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(app.auditLabel(item.operateType))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(Theme.cyan)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.cyanTint)
                    .cornerRadius(4)
                Text(item.operatorName)
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                Spacer()
                Text(Support.shortTime(item.operateTime))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                StatusPill(text: item.result == "success" ? app.t("common.success")
                           : app.t("common.failed"),
                           tone: item.result == "success" ? .ok : .danger)
            }
            if !item.commandContent.isEmpty {
                Text(item.commandContent)
                    .font(Theme.monoSmall)
                    .foregroundColor(Theme.textSub)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !item.remark.isEmpty {
                Text(item.remark)
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.border).frame(height: 1)
        }
    }

    private var safetyCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text(app.t("set.safety"))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.text)
                Text(app.t("set.safetyText"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSub)
                    .fixedSize(horizontal: false, vertical: true)
                Rectangle().fill(Theme.border).frame(height: 1)
                Text(app.t("home.safety"))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.warn)
                Text(app.t("home.safetyText"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSub)
                    .fixedSize(horizontal: false, vertical: true)
                Rectangle().fill(Theme.border).frame(height: 1)
                Text(app.t("set.about"))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.text)
                Text(app.t("set.aboutText"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
                Text(app.t("set.version") + " · 1.1.0")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
            }
        }
    }

    private func syncFromSettings() {
        fastText = String(app.fastTimeout)
        displayText = String(app.displayTimeout)
        keygenText = String(app.keygenTimeout)
        saveText = String(app.saveTimeout)
        operatorText = app.operatorName
        loadStats()
        loadAudits()
    }

    private func loadStats() {
        projectCount = (try? app.db.listProjects())?.count ?? 0
        deviceCount = (try? app.db.listDevices())?.count ?? 0
        backupCount = (try? app.db.listBackups())?.count ?? 0
    }

    private func loadAudits() {
        auditCount = (try? app.db.countAudits()) ?? 0
        audits = (try? app.db.listAudits(limit: showAllAudit ? 100 : 10)) ?? []
    }

    private func saveSettings() {
        guard let fast = Int(fastText.trimmingCharacters(in: .whitespaces)),
              let display = Int(displayText.trimmingCharacters(in: .whitespaces)),
              let keygen = Int(keygenText.trimmingCharacters(in: .whitespaces)),
              let save = Int(saveText.trimmingCharacters(in: .whitespaces)),
              (500...300_000).contains(fast),
              (500...300_000).contains(display),
              (500...300_000).contains(keygen),
              (500...300_000).contains(save) else {
            app.showToast(app.t("set.timeoutInvalid"))
            return
        }
        app.fastTimeout = fast
        app.displayTimeout = display
        app.keygenTimeout = keygen
        app.saveTimeout = save
        let name = operatorText.trimmingCharacters(in: .whitespacesAndNewlines)
        app.operatorName = name.isEmpty ? "engineer" : name
        app.showToast(app.t("set.saved"))
    }

    private func enableExpert(note: String) {
        app.expertMode = true
        Audit.write(app: app, type: "expert", commands: ["expert mode enabled"],
                    result: "success", remark: note)
        app.showToast(app.t("common.expertModeOn"))
        loadAudits()
    }

    private func disableExpert() {
        app.expertMode = false
        Audit.write(app: app, type: "expert", commands: ["expert mode disabled"],
                    result: "success", remark: "")
        app.showToast(app.t("common.expertModeOff"))
        loadAudits()
    }

    private func testSsh() {
        let ip = sshIp.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Vrp.shared.isPrivateIp(ip: ip) else {
            sshOk = false
            sshResult = app.t("set.sshPrivateOnly")
            return
        }
        guard let port = Int(sshPort.trimmingCharacters(in: .whitespaces)), (1...65535).contains(port) else {
            sshOk = false
            sshResult = app.t("common.invalidInput")
            return
        }
        sshTesting = true
        sshResult = app.t("set.testing")
        sshOk = false
        Task { @MainActor in
            let ok = await SshProbe.probe(host: ip, port: port, timeout: 5)
            sshTesting = false
            sshOk = ok
            sshResult = ok ? app.t("set.sshReachable") : app.t("set.sshUnreachable")
            Audit.write(app: app, type: "query",
                        commands: ["tcp \(ip):\(port)"],
                        result: ok ? "success" : "failed", remark: "ssh reachability")
            loadAudits()
        }
    }

    private func backupDb() {
        dbBusy = true
        do {
            let url = try DataBackup.export(password: dbPassword)
            dbPath = url.path
            app.showToast(app.t("db.exported") + " · " + url.lastPathComponent)
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
        dbBusy = false
    }

    private func restoreDb() {
        dbBusy = true
        do {
            let ok = try DataBackup.import(path: dbPath, password: dbPassword)
            app.showToast(ok ? app.t("db.restored") : app.t("common.operationFailed"))
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
        dbBusy = false
    }

    private func verifyChain() {
        do {
            let result = try app.db.verifyAuditChain()
            auditVerifyText = result.0 ? app.t("set.chainOk")
                : app.t("set.chainBroken") + " #\(result.1)"
        } catch {
            auditVerifyText = app.t("common.operationFailed")
        }
    }

    private func exportAudit() {
        do {
            let list = try app.db.listAudits(limit: 500)
            var content = "SwitchConfig audit log\n" + Support.isoNow() + "\n"
            content += "time\ttype\toperator\tresult\tdevice\tdetail\tremark\n"
            for item in list {
                let detail = item.commandContent
                    .replacingOccurrences(of: "\n", with: " | ")
                    .replacingOccurrences(of: "\t", with: " ")
                let remark = item.remark
                    .replacingOccurrences(of: "\n", with: " ")
                    .replacingOccurrences(of: "\t", with: " ")
                content += "\(item.operateTime)\t\(item.operateType)\t\(item.operatorName)\t"
                    + "\(item.result)\t\(item.deviceId)\t\(detail)\t\(remark)\n"
            }
            let url = try FileStore.saveAuditExport(content)
            app.showToast(app.t("set.auditExported") + " · " + url.lastPathComponent)
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }
}

private struct SettingToggle: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSub)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
            }
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(Theme.accent)
        }
    }
}
