import SwiftUI
import SharedCore

private enum ConfigSection: String, CaseIterable, Identifiable {
    case vlan
    case port
    case vlanif
    case ssh

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .vlan: return "config.vlan"
        case .port: return "config.port"
        case .vlanif: return "config.vlanif"
        case .ssh: return "config.ssh"
        }
    }
}

private struct ConfigPlan {
    var commands: [String] = []
    var highRisk = false
    var vlanId: Int32 = 0
    var acl: Int32 = 0
    var auditType = "config"
}

@MainActor
struct ConfigView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared

    @State private var section: ConfigSection = .vlan

    @State private var vlanAction = "create"
    @State private var vlanId = "10"
    @State private var vlanName = "MGMT_VLAN"

    @State private var portRange = "1"
    @State private var portMode = "access"
    @State private var portPvid = "10"
    @State private var portAllowed = "10"
    @State private var portTagged = ""
    @State private var portUntagged = ""
    @State private var ifPrefix = "GigabitEthernet0/0/"

    @State private var vlanifId = "10"
    @State private var vlanifIp = "192.168.10.2"
    @State private var vlanifMask = "255.255.255.0"
    @State private var vlanifDesc = "MGMT"
    @State private var vlanifGateway = ""

    @State private var mgmtVlan = "10"
    @State private var mgmtIp = "192.168.10.2"
    @State private var mgmtMask = "255.255.255.0"
    @State private var aclNumber = "2000"
    @State private var mgmtNet = "192.168.10.0"
    @State private var wildcard = "0.0.0.255"
    @State private var autoWildcard = true
    @State private var sshUser = "netadmin"
    @State private var sshPwd = ""
    @State private var sshGateway = ""
    @State private var sshSource = "ssh server source-interface Vlanif10"

    @State private var showConfirm = false
    @State private var confirmMessage = ""
    @State private var confirmRequireNote = false
    @State private var pendingPlan = ConfigPlan()

    @State private var showTask = false
    @State private var running = false
    @State private var finished = false
    @State private var percent = 0.0
    @State private var taskLog = ""
    @State private var taskStatus = ""

    @State private var verifyItems: [CheckItem] = []
    @State private var verifySummaryText = ""
    @State private var verifyLoading = false

    private var plan: ConfigPlan {
        buildPlan()
    }

    private var previewText: String {
        plan.commands.joined(separator: "\n")
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PageHeader(title: app.t("config.title"), subtitle: app.t("config.subtitle"),
                           connected: console.connected)
                sectionPicker
                ScrollView {
                    VStack(spacing: 12) {
                        if !console.authPrompt.isEmpty {
                            authBanner
                        }
                        formCard
                        CommandPreview(title: app.t("config.preview"),
                                       hint: previewText.isEmpty ? app.t("config.noCommands")
                                           : "\(plan.commands.count) \(app.t("config.commands"))",
                                       text: previewText)
                        actionRow
                        if !console.connected {
                            Text(app.t("config.needConnected"))
                                .font(.system(size: 11))
                                .foregroundColor(Theme.warn)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(Theme.warnTint)
                                .cornerRadius(12)
                        }
                        if verifyLoading || !verifyItems.isEmpty {
                            Card {
                                VerifyResultsPanel(items: verifyItems, summaryText: verifySummaryText,
                                                   loading: verifyLoading)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
        }
        .onChange(of: section) { _ in
            verifyItems = []
            verifySummaryText = ""
            verifyLoading = false
        }
        .onChange(of: mgmtMask) { newValue in
            if autoWildcard {
                wildcard = Vrp.shared.maskToWildcard(mask: newValue)
            }
        }
        .onChange(of: mgmtVlan) { newValue in
            sshSource = "ssh server source-interface Vlanif" + newValue.trimmingCharacters(in: .whitespaces)
        }
        .overlay {
            if showConfirm {
                DangerDialog(
                    title: confirmRequireNote ? app.t("common.highRisk") : app.t("common.confirmTitle"),
                    message: confirmMessage,
                    requireNote: confirmRequireNote,
                    confirmLabel: app.t("common.execute"),
                    onConfirm: { note in
                        showConfirm = false
                        startPlan(pendingPlan, note: note)
                    },
                    onCancel: { showConfirm = false }
                )
            }
        }
        .overlay {
            if showTask {
                TaskOverlay(
                    title: app.t("config.progress"),
                    statusText: taskStatus,
                    percent: percent,
                    logText: taskLog,
                    running: running,
                    paused: false,
                    finished: finished,
                    showStop: true,
                    onStop: {
                        console.requestStop()
                        taskStatus = app.t("common.stopped")
                    },
                    onContinue: { console.continueTask() },
                    onClose: { showTask = false }
                )
            }
        }
    }

    private var sectionPicker: some View {
        Picker("", selection: $section) {
            ForEach(ConfigSection.allCases) { item in
                Text(app.t(item.titleKey)).tag(item)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var authBanner: some View {
        Card {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.t("term.loginTitle"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.warn)
                    Text(app.t("term.pendingAuth"))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }
                Spacer()
                PrimaryButton(label: app.t("term.submit"), tone: .warn, compact: true) {
                    app.selectedTab = 1
                }
            }
        }
        .background(Theme.warnTint)
    }

    @ViewBuilder private var formCard: some View {
        Card {
            switch section {
            case .vlan:
                vlanForm
            case .port:
                portForm
            case .vlanif:
                vlanifForm
            case .ssh:
                sshForm
            }
        }
    }

    private var vlanForm: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                chip(app.t("config.createVlan"), selected: vlanAction == "create") {
                    vlanAction = "create"
                }
                chip(app.t("config.renameVlan"), selected: vlanAction == "rename") {
                    vlanAction = "rename"
                }
                chip(app.t("config.deleteVlan"), selected: vlanAction == "delete") {
                    vlanAction = "delete"
                }
                Spacer()
            }
            Field(label: app.t("config.vlanId"), placeholder: "1-4094",
                  text: $vlanId, required: true, numeric: true)
            if vlanAction != "delete" {
                Field(label: app.t("config.vlanName"), placeholder: "MGMT_VLAN",
                      text: $vlanName, required: vlanAction == "rename")
            }
            if vlanAction == "delete" {
                Text(app.t("config.deleteVlanWarn"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.warn)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Theme.warnTint)
                    .cornerRadius(12)
            }
        }
    }

    private var portForm: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                chip(app.t("config.access"), selected: portMode == "access") {
                    portMode = "access"
                }
                chip(app.t("config.trunk"), selected: portMode == "trunk") {
                    portMode = "trunk"
                }
                chip(app.t("config.hybrid"), selected: portMode == "hybrid") {
                    portMode = "hybrid"
                }
                Spacer()
            }
            Field(label: app.t("config.portRange"), placeholder: "1-8",
                  text: $portRange, required: true, helper: app.t("config.portHint"))
            Field(label: app.t("config.interface"), placeholder: "GigabitEthernet0/0/",
                  text: $ifPrefix, required: true)
            Field(label: app.t("config.pvid"), placeholder: "10",
                  text: $portPvid, required: portMode == "access", numeric: true)
            if portMode == "trunk" {
                Field(label: app.t("config.allowedVlans"), placeholder: "10 20 30",
                      text: $portAllowed, required: true, helper: app.t("config.vlanListHint"))
            }
            if portMode == "hybrid" {
                Field(label: app.t("config.taggedVlans"), placeholder: "10 20",
                      text: $portTagged)
                Field(label: app.t("config.untaggedVlans"), placeholder: "30",
                      text: $portUntagged)
            }
        }
    }

    private var vlanifForm: some View {
        VStack(spacing: 12) {
            Field(label: app.t("config.vlanId"), placeholder: "10",
                  text: $vlanifId, required: true, numeric: true)
            Field(label: app.t("config.ip"), placeholder: "192.168.10.2",
                  text: $vlanifIp, required: true)
            Field(label: app.t("config.mask"), placeholder: "255.255.255.0",
                  text: $vlanifMask, required: true)
            Field(label: app.t("config.gateway"), placeholder: "192.168.10.1",
                  text: $vlanifGateway)
            Field(label: app.t("config.desc"), placeholder: "MGMT",
                  text: $vlanifDesc)
        }
    }

    private var sshForm: some View {
        VStack(spacing: 12) {
            Text(app.t("config.sshBaselineDesc"))
                .font(.system(size: 11))
                .foregroundColor(Theme.textSub)
                .frame(maxWidth: .infinity, alignment: .leading)
            Field(label: app.t("config.mgmtVlan"), placeholder: "10",
                  text: $mgmtVlan, required: true, numeric: true)
            Field(label: app.t("config.ip"), placeholder: "192.168.10.2",
                  text: $mgmtIp, required: true)
            Field(label: app.t("config.mask"), placeholder: "255.255.255.0",
                  text: $mgmtMask, required: true)
            Field(label: app.t("config.gateway"), placeholder: "192.168.10.1",
                  text: $sshGateway)
            Field(label: app.t("config.aclNumber"), placeholder: "2000",
                  text: $aclNumber, required: true, numeric: true)
            Field(label: app.t("config.mgmtNet"), placeholder: "192.168.10.0",
                  text: $mgmtNet, required: true)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.t("config.wildcard"))
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textSub)
                    Text(autoWildcard ? app.t("config.wildcardAuto") : app.t("config.wildcard"))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }
                Spacer()
                Toggle("", isOn: $autoWildcard)
                    .labelsHidden()
                    .tint(Theme.accent)
                    .onChange(of: autoWildcard) { isOn in
                        if isOn {
                            wildcard = Vrp.shared.maskToWildcard(mask: mgmtMask)
                        }
                    }
            }
            Field(label: app.t("config.wildcard"), placeholder: "0.0.0.255",
                  text: $wildcard, required: true)
            Field(label: app.t("config.sshUser"), placeholder: "netadmin",
                  text: $sshUser, required: true)
            Field(label: app.t("config.sshPwd"), placeholder: "ChangeMe@2026",
                  text: $sshPwd, required: true, secure: true,
                  helper: app.t("config.sshPwdHint"))
            Field(label: app.t("tpl.sshSource"), placeholder: "ssh server source-interface Vlanif10",
                  text: $sshSource, required: true,
                  helper: "VRP8: ssh server source-address " + mgmtIp)
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            PrimaryButton(label: app.t("config.run"), tone: .accent,
                          active: canDeploy) {
                deploy()
            }
            PrimaryButton(label: app.t("config.validate"), tone: .ghost,
                          active: canDeploy && !verifyLoading) {
                manualVerify()
            }
        }
    }

    private var canDeploy: Bool {
        console.connected && console.authPrompt.isEmpty && !previewText.isEmpty && !console.busy
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: selected ? .bold : .regular))
                .foregroundColor(selected ? Color(hex: 0x04231F) : Theme.textSub)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(selected ? Theme.accent : Theme.cardAlt)
                .cornerRadius(999)
                .overlay(
                    Capsule().stroke(selected ? Theme.accent : Theme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Plan building

    private func num(_ value: String) -> Int32 {
        Int32(value.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }

    private func validVlan(_ value: String) -> Bool {
        let n = num(value)
        return n >= 1 && n <= 4094
    }

    private func validAcl(_ value: String) -> Bool {
        let n = num(value)
        return n >= 2000 && n <= 3999
    }

    private func validIp(_ value: String) -> Bool {
        Vrp.shared.validIp(ip: value)
    }

    private func buildPlan() -> ConfigPlan {
        var p = ConfigPlan()
        switch section {
        case .vlan:
            guard validVlan(vlanId) else { return p }
            let id = num(vlanId)
            let commands = Templates.shared.buildVlanPlan(action: vlanAction, vlanId: id, name: vlanName)
            guard !commands.isEmpty else { return p }
            p.commands = commands
            p.highRisk = vlanAction == "delete"
            p.vlanId = vlanAction == "delete" ? 0 : id
            p.acl = 0
        case .port:
            guard !Templates.shared.expandPorts(spec: portRange).isEmpty else { return p }
            let pvid = num(portPvid)
            if portMode == "access" && !validVlan(portPvid) { return p }
            if portMode == "trunk" && portAllowed.trimmingCharacters(in: .whitespaces).isEmpty {
                return p
            }
            let commands = Templates.shared.buildPortPlan(
                range: portRange,
                prefix: ifPrefix,
                mode: portMode,
                pvid: pvid,
                allowed: portAllowed,
                tagged: portTagged,
                untagged: portUntagged
            )
            guard !commands.isEmpty else { return p }
            p.commands = commands
            p.vlanId = portMode == "access" ? pvid : 0
            p.acl = 0
        case .vlanif:
            guard validVlan(vlanifId), validIp(vlanifIp), validIp(vlanifMask) else { return p }
            let gateway = vlanifGateway.trimmingCharacters(in: .whitespaces)
            if !gateway.isEmpty && !validIp(gateway) { return p }
            let commands = Templates.shared.buildVlanifPlan(
                vlanId: num(vlanifId),
                ip: vlanifIp,
                mask: vlanifMask,
                gateway: vlanifGateway,
                description: vlanifDesc
            )
            guard !commands.isEmpty else { return p }
            p.commands = commands
            p.highRisk = true
            p.vlanId = num(vlanifId)
            p.acl = 0
        case .ssh:
            guard validVlan(mgmtVlan), validIp(mgmtIp), validIp(mgmtMask) else { return p }
            guard validIp(mgmtNet), validAcl(aclNumber), validIp(wildcard) else { return p }
            guard !sshUser.trimmingCharacters(in: .whitespaces).isEmpty,
                  !sshPwd.trimmingCharacters(in: .whitespaces).isEmpty,
                  !sshSource.trimmingCharacters(in: .whitespaces).isEmpty else { return p }
            let gateway = sshGateway.trimmingCharacters(in: .whitespaces)
            if !gateway.isEmpty && !validIp(gateway) { return p }
            let values: [String: String] = [
                "mgmt_vlan": String(num(mgmtVlan)),
                "mgmt_ip": mgmtIp.trimmingCharacters(in: .whitespaces),
                "mask": mgmtMask.trimmingCharacters(in: .whitespaces),
                "acl_number": String(num(aclNumber)),
                "mgmt_net": mgmtNet.trimmingCharacters(in: .whitespaces),
                "wildcard": wildcard.trimmingCharacters(in: .whitespaces),
                "ssh_user": sshUser.trimmingCharacters(in: .whitespaces),
                "ssh_pwd": sshPwd,
                "ssh_source": sshSource.trimmingCharacters(in: .whitespaces)
            ]
            let commands = Templates.shared.buildSshCommands(values: values, gateway: sshGateway)
            guard !commands.isEmpty else { return p }
            p.commands = commands
            p.highRisk = true
            p.vlanId = num(mgmtVlan)
            p.acl = num(aclNumber)
        }
        return p
    }

    // MARK: - Deploy

    private func deploy() {
        guard console.authPrompt.isEmpty else {
            app.showToast(app.t("err.loginRequired"))
            return
        }
        let currentPlan = plan
        guard !currentPlan.commands.isEmpty else {
            app.showToast(app.t("config.noCommands"))
            return
        }
        guard console.connected else {
            app.showToast(app.t("common.connectFirst"))
            return
        }
        let blocked = Whitelist.shared.filterBlocked(commands: currentPlan.commands,
                                                     expertMode: app.expertMode)
        if !blocked.isEmpty {
            let reason = app.expertMode ? app.t("common.blockedByWhitelist") : app.t("common.expertModeRequired")
            app.showToast(reason + " · " + blocked[0])
            return
        }
        pendingPlan = currentPlan
        var message = currentPlan.commands.joined(separator: "\n")
        if message.count > 1200 {
            message = String(message.prefix(1200)) + "\n..."
        }
        if section == .vlan && vlanAction == "delete" {
            message = app.t("config.deleteVlanWarn") + "\n\n" + message
        }
        confirmMessage = message
        confirmRequireNote = currentPlan.highRisk
        showConfirm = true
    }

    private func appendTask(_ line: String) {
        var text = taskLog + line + "\n"
        if text.count > 24000 {
            text = String(text.suffix(18000))
        }
        taskLog = text
    }

    private func startPlan(_ plan: ConfigPlan, note: String) {
        showTask = true
        running = true
        finished = false
        percent = 0
        taskLog = ""
        taskStatus = app.t("config.progress")
        appendTask("> \(plan.commands.count) \(app.t("config.commands"))")
        let steps = Templates.shared.buildSteps(
            content: plan.commands.joined(separator: "\n"),
            fastTimeout: Int32(app.fastTimeout),
            displayTimeout: Int32(app.displayTimeout),
            keygenTimeout: Int32(app.keygenTimeout),
            saveTimeout: Int32(app.saveTimeout)
        )
        guard !steps.isEmpty else {
            running = false
            finished = true
            taskStatus = app.t("config.deployFailed")
            return
        }
        Task {
            let results = await console.runSteps(steps, stepMode: false) { progress in
                switch progress.state {
                case "running":
                    taskStatus = app.tf("tpl.stepOf", ["\(progress.index + 1)", "\(progress.total)"])
                    appendTask("> " + progress.command)
                case "success":
                    percent = Double(progress.index + 1) * 100.0 / Double(progress.total)
                    appendTask("OK " + progress.command)
                case "failed":
                    appendTask("FAIL " + progress.command + " · " + app.errorLabel(progress.detail))
                    taskStatus = app.t("config.stepFailed")
                default:
                    break
                }
            }
            let success = results.count == steps.count && results.allSatisfy { $0.success }
            running = false
            if success {
                percent = 100
                taskStatus = app.t("config.deploySuccess")
                appendTask("OK " + app.t("config.deploySuccess"))
            } else {
                taskStatus = app.t("config.deployFailed")
                appendTask("FAIL " + app.t("config.deployFailed"))
            }
            Audit.write(app: app, type: plan.auditType, commands: plan.commands,
                        result: success ? "success" : "failed", remark: note)
            if success && app.autoVerify && plan.vlanId > 0 {
                await runVerifyInline(vlanId: plan.vlanId, acl: plan.acl)
            }
            finished = true
            running = false
        }
    }

    private func runVerifyInline(vlanId: Int32, acl: Int32) async {
        verifyLoading = true
        taskStatus = app.t("config.validate")
        appendTask("> " + app.t("config.validate"))
        let report = await Verifier.verifyBaseline(
            session: console,
            app: app,
            vlanId: vlanId,
            aclNumber: acl,
            displayTimeout: Int32(app.displayTimeout)
        ) { name, index, total in
            taskStatus = "\(name) (\(index)/\(total))"
            appendTask("· " + name)
        }
        verifyItems = report.items
        verifySummaryText = Verifier.summaryText(app: app, summary: report.summary)
        verifyLoading = false
        appendTask(verifySummaryText)
        taskStatus = app.t("common.done")
        Audit.write(app: app, type: "query",
                    commands: ["display vlan", "display interface Vlanif\(vlanId)"],
                    result: "success", remark: "verification")
    }

    private func manualVerify() {
        guard console.authPrompt.isEmpty else {
            app.showToast(app.t("err.loginRequired"))
            return
        }
        let currentPlan = plan
        guard currentPlan.vlanId > 0 else {
            app.showToast(app.t("config.noCommands"))
            return
        }
        guard console.connected else {
            app.showToast(app.t("common.connectFirst"))
            return
        }
        verifyLoading = true
        verifyItems = []
        verifySummaryText = ""
        Task {
            let report = await Verifier.verifyBaseline(
                session: console,
                app: app,
                vlanId: currentPlan.vlanId,
                aclNumber: currentPlan.acl,
                displayTimeout: Int32(app.displayTimeout)
            ) { _, _, _ in
            }
            verifyItems = report.items
            verifySummaryText = Verifier.summaryText(app: app, summary: report.summary)
            verifyLoading = false
        }
    }
}
