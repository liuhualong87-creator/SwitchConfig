import SwiftUI
import SharedCore

private struct VarRow: Identifiable {
    let key: String
    let label: String
    let example: String
    let isPassword: Bool

    var id: String { key }
}

@MainActor
struct TemplatesView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared

    private let defaultCustomTemplate = [
        "system-view",
        "vlan {{vlan_id}}",
        "name {{vlan_name}}",
        "quit",
        "return",
        "save"
    ].joined(separator: "\n")

    @State private var tab = "builtin"
    @State private var builtinId = "switch"
    @State private var modelId = "s5700"
    @State private var templates: [TemplateRecord] = []
    @State private var selectedId: Int64 = 0
    @State private var editName = ""
    @State private var editContent = ""
    @State private var varValues: [String: String] = [:]

    @State private var showRunConfirm = false
    @State private var showDiff = false
    @State private var diffLoading = false
    @State private var diffLines: [DiffLine] = []
    @State private var showResume = false
    @State private var resumeIndex = 0
    @State private var pendingStepMode = false
    @State private var showDeleteConfirm = false

    @State private var showTask = false
    @State private var running = false
    @State private var paused = false
    @State private var finished = false
    @State private var percent = 0.0
    @State private var taskLog = ""
    @State private var taskStatus = ""

    @State private var verifyItems: [CheckItem] = []
    @State private var verifySummaryText = ""
    @State private var verifyLoading = false

    private var baseline: TemplateDefinition {
        Templates.shared.baselineTemplate()
    }

    private var builtin: BuiltinTemplate {
        Templates.shared.getBuiltinTemplate(id: builtinId)
    }

    private var model: DeviceModel {
        Templates.shared.getDeviceModel(id: modelId)
    }

    private var currentContent: String {
        tab == "builtin" ? builtin.content : editContent
    }

    private var varRows: [VarRow] {
        if tab == "builtin" {
            return builtin.variables.map { def in
                VarRow(key: def.key,
                       label: app.t(def.label),
                       example: def.example,
                       isPassword: def.key.lowercased().contains("pwd"))
            }
        }
        return Templates.shared.extractVariables(content: editContent).map { key in
            VarRow(key: key, label: key, example: "",
                   isPassword: key.lowercased().contains("pwd"))
        }
    }

    private var rendered: RenderResult {
        Templates.shared.render(content: currentContent, values: varValues)
    }

    private var previewText: String {
        rendered.text
    }

    private var missingText: String {
        rendered.missing.joined(separator: ", ")
    }

    private var steps: [CommandStep] {
        Templates.shared.buildSteps(
            content: previewText,
            fastTimeout: Int32(app.fastTimeout),
            displayTimeout: Int32(app.displayTimeout),
            keygenTimeout: Int32(app.keygenTimeout),
            saveTimeout: Int32(app.saveTimeout)
        )
    }

    private var expectCount: Int {
        steps.filter { !$0.expects.isEmpty }.count
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PageHeader(title: app.t("tpl.title"), subtitle: app.t("tpl.subtitle"),
                           connected: console.connected)
                tabBar
                ScrollView {
                    VStack(spacing: 12) {
                        if !console.authPrompt.isEmpty {
                            authBanner
                        }
                        if tab == "builtin" {
                            builtinCard
                        } else {
                            customListCard
                            if selectedId > 0 || !editContent.isEmpty {
                                editorCard
                            }
                        }
                        if !currentContent.isEmpty {
                            variablesSection
                            CommandPreview(title: app.t("tpl.preview"),
                                           hint: expectCount > 0
                                               ? app.tf("tpl.expectCount", ["\(expectCount)"])
                                               : commandLabel,
                                           text: previewText)
                            if !missingText.isEmpty {
                                Text(app.t("tpl.missingVar") + " · " + missingText)
                                    .font(.system(size: 11))
                                    .foregroundColor(Theme.danger)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(Theme.dangerTint)
                                    .cornerRadius(12)
                            }
                            runRow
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
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
        }
        .onAppear {
            loadTemplates()
            if let detected = app.detectedModel {
                modelId = detected.id
                builtinId = detected.family
                varValues = [:]
            }
            seedValues(reset: true)
        }
        .onChange(of: app.detectedModel?.id) { newValue in
            guard let id = newValue, id != modelId else { return }
            modelId = id
            builtinId = Templates.shared.getDeviceModel(id: id).family
            varValues = [:]
            seedValues(reset: false)
        }
        .overlay {
            if showDiff {
                ZStack {
                    Theme.overlay.ignoresSafeArea()
                        .onTapGesture { showDiff = false }
                    VStack(alignment: .leading, spacing: 12) {
                        Text(app.t("diff.title"))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(Theme.text)
                        if diffLoading {
                            Text(app.t("diff.loading"))
                                .font(.system(size: 12))
                                .foregroundColor(Theme.accent)
                        } else if diffLines.isEmpty {
                            Text(app.t("diff.empty"))
                                .font(.system(size: 12))
                                .foregroundColor(Theme.textFaint)
                        } else {
                            ScrollView {
                                VStack(alignment: .leading, spacing: 2) {
                                    ForEach(changedDiff.indices, id: \.self) { index in
                                        let line = changedDiff[index]
                                        Text(diffPrefix(line.type) + line.text)
                                            .font(Theme.mono)
                                            .font(.system(size: 10))
                                            .foregroundColor(diffColor(line.type))
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                            .frame(maxHeight: 300)
                            .padding(8)
                            .background(Theme.terminalBg)
                            .cornerRadius(10)
                        }
                        HStack(spacing: 10) {
                            PrimaryButton(label: app.t("common.cancel"), tone: .ghost) {
                                showDiff = false
                            }
                            PrimaryButton(label: app.t("common.confirm"), tone: .accent,
                                          active: !diffLines.isEmpty && !diffLoading) {
                                proceedAfterDiff()
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: 520)
                    .background(Theme.card)
                    .cornerRadius(18)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(Theme.borderStrong, lineWidth: 1)
                    )
                    .padding(24)
                }
            }
        }
        .alert(app.t("resume.title"), isPresented: $showResume) {
            Button(app.t("resume.continue")) {
                executeRun(startIndex: resumeIndex)
            }
            Button(app.t("resume.restart")) {
                executeRun(startIndex: 0)
            }
            Button(app.t("resume.abort"), role: .cancel) {}
        } message: {
            Text(app.tf("resume.found", ["\(resumeIndex)", "\(steps.count)"]))
        }
        .overlay {
            if showRunConfirm {
                DangerDialog(
                    title: app.t("common.confirmTitle"),
                    message: app.t("tpl.runConfirm") + "\n\n" + truncatedPreview,
                    requireNote: false,
                    confirmLabel: pendingStepMode ? app.t("tpl.stepRun") : app.t("tpl.executeAll"),
                    onConfirm: { _ in executeRun() },
                    onCancel: { showRunConfirm = false }
                )
            }
        }
        .overlay {
            if showDeleteConfirm {
                DangerDialog(
                    title: app.t("tpl.deleteTemplate"),
                    message: app.t("tpl.deleteWarn"),
                    requireNote: false,
                    confirmLabel: app.t("common.delete"),
                    onConfirm: { _ in deleteTemplate() },
                    onCancel: { showDeleteConfirm = false }
                )
            }
        }
        .overlay {
            if showTask {
                TaskOverlay(
                    title: app.t("tpl.progress"),
                    statusText: taskStatus,
                    percent: percent,
                    logText: taskLog,
                    running: running,
                    paused: paused,
                    finished: finished,
                    showStop: true,
                    onStop: {
                        console.requestStop()
                        paused = false
                        taskStatus = app.t("common.stopped")
                    },
                    onContinue: {
                        paused = false
                        running = true
                        taskStatus = app.t("tpl.progress")
                        console.continueTask()
                    },
                    onClose: { showTask = false }
                )
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            tabButton("builtin", title: app.t("tpl.builtin"))
            tabButton("custom", title: app.t("tpl.custom"))
        }
        .padding(4)
        .background(Theme.cardAlt)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Theme.border, lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func tabButton(_ key: String, title: String) -> some View {
        Button {
            switchTab(key)
        } label: {
            Text(title)
                .font(.system(size: 13, weight: tab == key ? .bold : .regular))
                .foregroundColor(tab == key ? Color(hex: 0x04231F) : Theme.textSub)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(tab == key ? Theme.accent : Color.clear)
                .cornerRadius(9)
        }
        .buttonStyle(.plain)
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
                StatusPill(text: app.t("term.pendingAuth"), tone: .warn)
            }
        }
        .background(Theme.warnTint)
    }

    private var builtinCard: some View {
        VStack(spacing: 10) {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(app.t("tpl.model"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textSub)
                    Spacer()
                    StatusPill(text: model.dialect, tone: .info)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Templates.shared.DEVICE_MODELS, id: \.id) { item in
                            Button {
                                selectModel(item.id)
                            } label: {
                                Text(item.label)
                                    .font(.system(size: 10))
                                    .foregroundColor(modelId == item.id ? Color(hex: 0x04231F) : Theme.textSub)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(modelId == item.id ? Theme.accent : Theme.cardAlt)
                                    .cornerRadius(20)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20)
                                            .stroke(modelId == item.id ? Theme.accent : Theme.border, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Text(app.t("tpl.modelHint"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
            }
        }
        Card {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Templates.shared.BUILTIN_TEMPLATES, id: \.id) { item in
                    Button {
                        selectBuiltin(item.id)
                    } label: {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(app.t(item.nameKey))
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(builtinId == item.id ? Theme.accent : Theme.text)
                                Text(app.t(item.descKey))
                                    .font(.system(size: 10))
                                    .foregroundColor(Theme.textFaint)
                                    .lineLimit(2)
                            }
                            Spacer()
                            if builtinId == item.id {
                                Text("✓")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(Theme.accent)
                            }
                        }
                        .padding(12)
                        .background(builtinId == item.id ? Theme.accentTint : Theme.cardAlt)
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(builtinId == item.id ? Theme.accent : Theme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: 6) {
                    StatusPill(text: commandLabel, tone: .info)
                    if expectCount > 0 {
                        StatusPill(text: app.tf("tpl.expectCount", ["\(expectCount)"]), tone: .warn)
                    }
                    Spacer()
                    Button(app.t("tpl.duplicate")) {
                        duplicateBuiltin()
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(Theme.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Theme.accentTint)
                    .cornerRadius(6)
                    .buttonStyle(.plain)
                }
                Text(app.t("tpl.builtinReadonly"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
            }
        }
        }
    }

    private var customListCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(app.t("tpl.custom"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textSub)
                    Spacer()
                    Button(app.t("tpl.new")) {
                        newTemplate()
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(Theme.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Theme.accentTint)
                    .cornerRadius(6)
                    .buttonStyle(.plain)
                }
                if templates.isEmpty {
                    EmptyState(text: app.t("tpl.noTemplates"), glyph: "[]")
                } else {
                    VStack(spacing: 8) {
                        ForEach(templates) { item in
                            Button {
                                selectCustom(item)
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.name)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundColor(selectedId == item.id ? Theme.accent : Theme.text)
                                            .lineLimit(1)
                                        Text(item.variables.isEmpty ? app.t("tpl.noVars") : item.variables)
                                            .font(.system(size: 10))
                                            .foregroundColor(Theme.textFaint)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Text(">")
                                        .font(.system(size: 16))
                                        .foregroundColor(Theme.textFaint)
                                }
                                .padding(11)
                                .background(selectedId == item.id ? Theme.accentTint : Theme.cardAlt)
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(selectedId == item.id ? Theme.accent : Theme.border,
                                                lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var editorCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Field(label: app.t("tpl.name"), placeholder: app.t("tpl.name"), text: $editName,
                      required: true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(app.t("tpl.rawEditor"))
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textSub)
                    TextEditor(text: Binding(
                        get: { editContent },
                        set: { setEditContent($0) }
                    ))
                    .font(Theme.mono)
                    .foregroundColor(Theme.text)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 220)
                    .background(Theme.inputFill)
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Theme.borderStrong, lineWidth: 1)
                    )
                }
                HStack(spacing: 10) {
                    PrimaryButton(label: app.t("tpl.saveTemplate"), tone: .accent,
                                  active: !editName.trimmingCharacters(in: .whitespaces).isEmpty
                                      && !editContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                        saveTemplate()
                    }
                    if selectedId > 0 {
                        PrimaryButton(label: app.t("tpl.deleteTemplate"), tone: .danger) {
                            showDeleteConfirm = true
                        }
                    }
                }
            }
        }
    }

    private var variablesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: app.t("tpl.variables"),
                         hint: varRows.isEmpty ? app.t("tpl.noVars") : "\(varRows.count)")
            if varRows.isEmpty {
                Text(app.t("tpl.noVars"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
            } else {
                Card {
                    VStack(spacing: 10) {
                        ForEach(varRows) { row in
                            Field(
                                label: row.label,
                                placeholder: row.example.isEmpty ? row.key : row.example,
                                text: Binding(
                                    get: { varValues[row.key] ?? "" },
                                    set: { setVar(row.key, $0) }
                                ),
                                required: tab == "builtin",
                                secure: row.isPassword
                            )
                        }
                        Text(app.t("tpl.varsHint"))
                            .font(.system(size: 10))
                            .foregroundColor(Theme.textFaint)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private var runRow: some View {
        HStack(spacing: 10) {
            PrimaryButton(label: app.t("tpl.executeAll"), tone: .accent,
                          active: canRun) {
                openRun(stepMode: false)
            }
            PrimaryButton(label: app.t("tpl.stepRun"), tone: .ghost,
                          active: canRun) {
                openRun(stepMode: true)
            }
        }
    }

    private var canRun: Bool {
        console.connected && console.authPrompt.isEmpty && missingText.isEmpty
            && !previewText.isEmpty && !console.busy
    }

    private var commandLabel: String {
        steps.isEmpty ? app.t("config.noCommands") : "\(steps.count) \(app.t("config.commands"))"
    }

    private var truncatedPreview: String {
        previewText.count > 1000 ? String(previewText.prefix(1000)) + "\n..." : previewText
    }

    // MARK: - State helpers

    private func loadTemplates() {
        do {
            templates = try app.db.listTemplates()
        } catch {
            templates = []
        }
    }

    private func seedValues(reset: Bool) {
        if reset {
            varValues = [:]
        }
        if tab == "builtin" {
            var map = varValues
            for def in builtin.variables where map[def.key] == nil {
                map[def.key] = def.defaultValue
            }
            if map["uplink_port"] != nil { map["uplink_port"] = model.ifPrefix + "1" }
            if map["lan_port"] != nil { map["lan_port"] = model.ifPrefix + "1" }
            if map["mgmt_port"] != nil { map["mgmt_port"] = model.ifPrefix + "1" }
            if map["wan_port"] != nil { map["wan_port"] = model.ifPrefix + "2" }
            if map["ssh_source"] != nil {
                let vlan = map["mgmt_vlan"] ?? ""
                let source = model.sshSource.replacingOccurrences(of: "{{mgmt_vlan}}", with: vlan)
                if !source.isEmpty { map["ssh_source"] = source }
            }
            varValues = map
        } else {
            let keys = Templates.shared.extractVariables(content: editContent)
            var map: [String: String] = [:]
            for key in keys {
                map[key] = varValues[key] ?? ""
            }
            varValues = map
        }
    }

    private func switchTab(_ key: String) {
        guard tab != key else { return }
        tab = key
        if key == "builtin" {
            selectedId = 0
            varValues = [:]
            seedValues(reset: false)
        } else {
            seedValues(reset: false)
        }
        verifyItems = []
        verifySummaryText = ""
    }

    private func selectCustom(_ item: TemplateRecord) {
        tab = "custom"
        selectedId = item.id
        editName = item.name
        editContent = item.content
        varValues = [:]
        seedValues(reset: false)
        verifyItems = []
        verifySummaryText = ""
    }

    private func newTemplate() {
        tab = "custom"
        selectedId = 0
        editName = ""
        editContent = defaultCustomTemplate
        varValues = [:]
        seedValues(reset: false)
        verifyItems = []
        verifySummaryText = ""
    }

    private func duplicateBuiltin() {
        tab = "custom"
        selectedId = 0
        editName = app.t(builtin.nameKey) + " · " + app.t("tpl.duplicate")
        editContent = builtin.content
        var map: [String: String] = [:]
        for def in builtin.variables {
            map[def.key] = def.defaultValue
        }
        varValues = map
        seedValues(reset: false)
        verifyItems = []
        verifySummaryText = ""
    }

    private func selectBuiltin(_ id: String) {
        tab = "builtin"
        selectedId = 0
        builtinId = id
        if model.family != id {
            modelId = Templates.shared.DEVICE_MODELS.first(where: { $0.family == id })?.id ?? modelId
        }
        varValues = [:]
        seedValues(reset: false)
        verifyItems = []
        verifySummaryText = ""
    }

    private func selectModel(_ id: String) {
        modelId = id
        if model.family != builtinId {
            selectBuiltin(model.family)
        } else {
            seedValues(reset: false)
        }
    }

    private func setEditContent(_ value: String) {
        editContent = value
        let keys = Templates.shared.extractVariables(content: value)
        var map: [String: String] = [:]
        for key in keys {
            map[key] = varValues[key] ?? ""
        }
        varValues = map
    }

    private func setVar(_ key: String, _ value: String) {
        var map = varValues
        map[key] = value
        if tab == "builtin" && key == "mgmt_vlan" && map["ssh_source"] != nil {
            let vlan = value.trimmingCharacters(in: .whitespaces)
            let source = model.sshSource.replacingOccurrences(of: "{{mgmt_vlan}}", with: vlan)
            if !source.isEmpty { map["ssh_source"] = source }
        }
        varValues = map
    }

    private func saveTemplate() {
        let name = editName.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = editContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            app.showToast(app.t("tpl.nameRequired"))
            return
        }
        guard !content.isEmpty else {
            app.showToast(app.t("tpl.contentRequired"))
            return
        }
        let variables = Templates.shared.extractVariables(content: editContent).joined(separator: ",")
        let stepCount = String(steps.count)
        do {
            if selectedId > 0 {
                try app.db.updateTemplate(id: selectedId, name: name, content: editContent,
                                          variables: variables, steps: stepCount, type: "custom")
            } else {
                selectedId = try app.db.addTemplate(name: name, content: editContent,
                                                   variables: variables, steps: stepCount,
                                                   type: "custom")
            }
            loadTemplates()
            app.showToast(app.t("tpl.saved"))
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func deleteTemplate() {
        showDeleteConfirm = false
        guard selectedId > 0 else { return }
        do {
            try app.db.deleteTemplate(selectedId)
            selectedId = 0
            editName = ""
            editContent = ""
            varValues = [:]
            previewTextReset()
            loadTemplates()
            app.showToast(app.t("common.success"))
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func previewTextReset() {
        verifyItems = []
        verifySummaryText = ""
    }

    // MARK: - Run

    private func openRun(stepMode: Bool) {
        guard console.connected else {
            app.showToast(app.t("common.connectFirst"))
            return
        }
        guard console.authPrompt.isEmpty else {
            app.showToast(app.t("err.loginRequired"))
            return
        }
        guard !previewText.isEmpty, !steps.isEmpty else {
            app.showToast(app.t("config.noCommands"))
            return
        }
        guard missingText.isEmpty else {
            app.showToast(app.t("tpl.missingVar") + " · " + missingText)
            return
        }
        let commands = steps.map { $0.command }
        let blocked = Whitelist.shared.filterBlocked(commands: commands, expertMode: app.expertMode)
        guard blocked.isEmpty else {
            app.showToast(app.expertMode ? app.t("common.blockedByWhitelist")
                           : app.t("common.expertModeRequired"))
            return
        }
        pendingStepMode = stepMode
        if app.diffBeforeDeploy {
            showDiff = true
            diffLoading = true
            diffLines = []
            Task {
                let result = await console.runCommand("display current-configuration",
                                                      timeoutMs: Int32(app.displayTimeout))
                if !result.success {
                    diffLoading = false
                    showDiff = false
                    app.showToast(app.t("diff.readFailed"))
                    showRunConfirm = true
                    return
                }
                let current = Vrp.shared.cleanConfigOutput(raw: result.output,
                                                         command: "display current-configuration")
                diffLines = Vrp.shared.buildPlannedDiff(currentConfig: current, targetConfig: previewText)
                diffLoading = false
            }
        } else {
            showRunConfirm = true
        }
    }

    private func proceedAfterDiff() {
        showDiff = false
        let commands = steps.map { $0.command }
        let index = checkpointIndex(commands)
        if index > 0 && index < commands.count {
            resumeIndex = index
            showResume = true
        } else {
            showRunConfirm = true
        }
    }

    private var changedDiff: [DiffLine] {
        diffLines.filter { $0.type != "same" }
    }

    private func diffPrefix(_ type: String) -> String {
        if type == "added" { return "+ " }
        if type == "removed" { return "- " }
        return "  "
    }

    private func diffColor(_ type: String) -> Color {
        if type == "added" { return Theme.ok }
        if type == "removed" { return Theme.danger }
        return Theme.textFaint
    }

    private func checkpointIndex(_ commands: [String]) -> Int {
        let d = UserDefaults.standard
        guard let saved = d.string(forKey: "sc.cpCommands"),
              saved == commands.joined(separator: "\n") else { return 0 }
        return min(max(d.integer(forKey: "sc.cpIndex"), 0), commands.count)
    }

    private func saveCheckpoint(_ commands: [String], _ index: Int, _ name: String) {
        let d = UserDefaults.standard
        d.set(commands.joined(separator: "\n"), forKey: "sc.cpCommands")
        d.set(index, forKey: "sc.cpIndex")
        d.set(name, forKey: "sc.cpName")
    }

    private func clearCheckpoint() {
        let d = UserDefaults.standard
        d.removeObject(forKey: "sc.cpCommands")
        d.removeObject(forKey: "sc.cpIndex")
        d.removeObject(forKey: "sc.cpName")
    }

    private func appendTask(_ line: String) {
        var text = taskLog + line + "\n"
        if text.count > 24000 {
            text = String(text.suffix(18000))
        }
        taskLog = text
    }

    private func executeRun(startIndex: Int = 0) {
        showRunConfirm = false
        let allSteps = steps
        guard !allSteps.isEmpty else { return }
        let safeStart = min(max(startIndex, 0), allSteps.count - 1)
        let runSteps = safeStart > 0 ? Array(allSteps[safeStart...]) : allSteps
        let allCommands = allSteps.map { $0.command }
        let checkpointName = tab == "builtin" ? app.t(builtin.nameKey) : editName
        showTask = true
        running = true
        paused = false
        finished = false
        percent = 0
        taskLog = ""
        taskStatus = app.t("tpl.progress")
        appendTask("> \(runSteps.count) \(app.t("config.commands"))")
        let stepMode = pendingStepMode
        Task {
            let results = await console.runSteps(runSteps, stepMode: stepMode) { progress in
                switch progress.state {
                case "running":
                    running = true
                    paused = false
                    taskStatus = app.tf("tpl.stepOf", ["\(progress.index + 1)", "\(progress.total)"])
                    appendTask("> " + progress.command)
                case "success":
                    percent = Double(progress.index + 1) * 100.0 / Double(progress.total)
                    appendTask("OK " + progress.command)
                    saveCheckpoint(allCommands, safeStart + progress.index + 1, checkpointName)
                case "failed":
                    appendTask("FAIL " + progress.command + " · " + app.errorLabel(progress.detail))
                    taskStatus = app.t("tpl.taskFailed")
                case "paused":
                    running = false
                    paused = true
                    taskStatus = app.t("tpl.waitingConfirm")
                default:
                    break
                }
            }
            let success = results.count == runSteps.count && results.allSatisfy { $0.success }
            running = false
            paused = false
            if success {
                percent = 100
            }
            taskStatus = success ? app.t("tpl.taskDone") : app.t("tpl.taskFailed")
            appendTask(success ? app.t("tpl.taskDone") : app.t("tpl.taskFailed"))
            let auditName = checkpointName
            if success { clearCheckpoint() }
            Audit.write(app: app, type: "template", commands: runSteps.map { $0.command },
                        result: success ? "success" : "failed", remark: auditName)
            if success && app.autoVerify {
                let vlan = numberVar("mgmt_vlan")
                if vlan > 0 {
                    await runVerifyInline(vlanId: vlan, acl: numberVar("acl_number"))
                }
            }
            finished = true
            running = false
        }
    }

    private func numberVar(_ key: String) -> Int32 {
        Int32((varValues[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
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
        Audit.write(app: app, type: "query", commands: ["display vlan"],
                    result: "success", remark: "template verification")
    }
}
