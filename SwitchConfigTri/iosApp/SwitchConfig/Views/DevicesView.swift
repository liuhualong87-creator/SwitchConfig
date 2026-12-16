import SwiftUI
import SharedCore

@MainActor
struct DevicesView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared
    @ObservedObject private var ble = BleCentral.shared

    @State private var tab = "projects"
    @State private var projects: [ProjectRecord] = []
    @State private var sites: [SiteRecord] = []
    @State private var allSites: [SiteRecord] = []
    @State private var devices: [DeviceRecord] = []
    @State private var selectedProjectId: Int64 = 0
    @State private var selectedSiteId: Int64 = 0
    @State private var editingProjectId: Int64 = 0
    @State private var editingSiteId: Int64 = 0
    @State private var editingDeviceId: Int64 = 0

    @State private var showProjectForm = false
    @State private var showSiteForm = false
    @State private var showDeviceForm = false

    @State private var projectName = ""
    @State private var projectCountry = ""
    @State private var projectRemark = ""
    @State private var siteName = ""
    @State private var siteLocation = ""
    @State private var deviceName = ""
    @State private var deviceBtName = ""
    @State private var deviceManufacturer = ""
    @State private var deviceSerial = ""
    @State private var deviceMgmtIp = ""
    @State private var deviceVlan = "10"
    @State private var deviceRemark = ""

    @State private var showDelete = false
    @State private var deleteMessage = ""
    @State private var deleteKind = ""
    @State private var deleteId: Int64 = 0

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    Text(app.t("dev.subtitle"))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textFaint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    tabBar
                    if tab == "projects" {
                        projectsSection
                    } else {
                        devicesSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle(app.t("dev.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear { loadAll() }
        .overlay {
            if showDelete {
                DangerDialog(
                    title: app.t("common.delete"),
                    message: deleteMessage,
                    requireNote: false,
                    confirmLabel: app.t("common.delete"),
                    onConfirm: { _ in performDelete() },
                    onCancel: { showDelete = false }
                )
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            tabButton("projects", title: app.t("dev.projects"))
            tabButton("devices", title: app.t("dev.devices"))
        }
        .padding(4)
        .background(Theme.cardAlt)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private func tabButton(_ key: String, title: String) -> some View {
        Button {
            tab = key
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

    private var projectsSection: some View {
        VStack(spacing: 12) {
            HStack {
                Text(app.t("dev.projects"))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Theme.text)
                Spacer()
                PrimaryButton(label: showProjectForm ? app.t("common.close") : app.t("dev.newProject"),
                              tone: .ghost, compact: true) {
                    toggleProjectForm()
                }
            }
            if showProjectForm {
                Card {
                    VStack(spacing: 10) {
                        Field(label: app.t("dev.projectName"), placeholder: "Togo University",
                              text: $projectName, required: true)
                        Field(label: app.t("dev.country"), placeholder: "Togo / Ethiopia",
                              text: $projectCountry)
                        Field(label: app.t("common.note"), placeholder: app.t("common.note"),
                              text: $projectRemark)
                        PrimaryButton(label: editingProjectId > 0 ? app.t("common.save") : app.t("common.add"),
                                      tone: .primary,
                                      active: !projectName.trimmingCharacters(in: .whitespaces).isEmpty) {
                            saveProject()
                        }
                    }
                }
            }
            if projects.isEmpty {
                Card { EmptyState(text: app.t("dev.noProjects"), glyph: "PRJ") }
            } else {
                VStack(spacing: 8) {
                    ForEach(projects) { project in
                        projectRow(project)
                    }
                }
            }
            if selectedProjectId > 0 {
                HStack {
                    Text(app.t("dev.sites"))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(Theme.text)
                    Spacer()
                    PrimaryButton(label: showSiteForm ? app.t("common.close") : app.t("dev.newSite"),
                                  tone: .ghost, compact: true) {
                        toggleSiteForm()
                    }
                }
                if showSiteForm {
                    Card {
                        VStack(spacing: 10) {
                            Field(label: app.t("dev.siteName"), placeholder: "DC-1 / 2F",
                                  text: $siteName, required: true)
                            Field(label: app.t("dev.location"), placeholder: app.t("dev.location"),
                                  text: $siteLocation)
                            PrimaryButton(label: editingSiteId > 0 ? app.t("common.save") : app.t("common.add"),
                                          tone: .primary,
                                          active: !siteName.trimmingCharacters(in: .whitespaces).isEmpty) {
                                saveSite()
                            }
                        }
                    }
                }
                if sites.isEmpty {
                    Card { EmptyState(text: app.t("dev.noSites"), glyph: "SITE") }
                } else {
                    VStack(spacing: 8) {
                        ForEach(sites) { site in
                            siteRow(site)
                        }
                    }
                }
            }
            Text(app.t("dev.tip"))
                .font(.system(size: 10))
                .foregroundColor(Theme.textFaint)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func projectRow(_ project: ProjectRecord) -> some View {
        HStack(spacing: 10) {
            Text("PRJ")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(selectedProjectId == project.id ? Color(hex: 0x04231F) : Theme.cyan)
                .frame(width: 38, height: 38)
                .background(selectedProjectId == project.id ? Theme.accent : Theme.cyanTint)
                .cornerRadius(11)
            VStack(alignment: .leading, spacing: 3) {
                Text(project.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Text((project.country.isEmpty ? app.t("common.none") : project.country)
                     + (project.remark.isEmpty ? "" : " · " + project.remark))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 5) {
                smallTagButton("EDIT", color: Theme.cyan, background: Theme.cyanTint) {
                    beginEditProject(project)
                }
                smallTagButton("DEL", color: Theme.danger, background: Theme.dangerTint) {
                    askDelete(kind: "project", id: project.id,
                              message: app.t("dev.deleteWarn") + "\n" + project.name)
                }
            }
        }
        .padding(11)
        .background(selectedProjectId == project.id ? Theme.accentTint : Theme.card)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(selectedProjectId == project.id ? Theme.accent : Theme.border, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectProject(project.id)
        }
    }

    private func siteRow(_ site: SiteRecord) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(site.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.text)
                Text(site.location.isEmpty ? app.t("common.none") : site.location)
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 5) {
                HStack(spacing: 5) {
                    smallTagButton("EDIT", color: Theme.cyan, background: Theme.cyanTint) {
                        beginEditSite(site)
                    }
                    smallTagButton("DEV", color: Theme.accent, background: Theme.accentTint) {
                        selectedSiteId = site.id
                        resetDeviceForm()
                        selectedSiteId = site.id
                        tab = "devices"
                        showDeviceForm = true
                    }
                }
                smallTagButton("DEL", color: Theme.danger, background: Theme.dangerTint) {
                    askDelete(kind: "site", id: site.id,
                              message: app.t("dev.deleteWarn") + "\n" + site.name)
                }
            }
        }
        .padding(11)
        .background(Theme.cardAlt)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private var devicesSection: some View {
        VStack(spacing: 12) {
            HStack {
                Text(app.t("dev.devices"))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Theme.text)
                Spacer()
                PrimaryButton(label: showDeviceForm ? app.t("common.close") : app.t("dev.newDevice"),
                              tone: .ghost, compact: true) {
                    toggleDeviceForm()
                }
            }
            if showDeviceForm {
                Card {
                    VStack(spacing: 10) {
                        Text(app.t("dev.selectSite"))
                            .font(.system(size: 13))
                            .foregroundColor(Theme.textSub)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if allSites.isEmpty {
                            Text(app.t("dev.noSites"))
                                .font(.system(size: 11))
                                .foregroundColor(Theme.textFaint)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(allSites) { site in
                                        Button {
                                            selectedSiteId = site.id
                                        } label: {
                                            Text(site.name)
                                                .font(.system(size: 10))
                                                .foregroundColor(selectedSiteId == site.id
                                                                 ? Color(hex: 0x04231F) : Theme.textSub)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(selectedSiteId == site.id
                                                            ? Theme.accent : Theme.cardAlt)
                                                .cornerRadius(999)
                                                .overlay(
                                                    Capsule().stroke(selectedSiteId == site.id
                                                                     ? Theme.accent : Theme.border,
                                                                     lineWidth: 1)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        Field(label: app.t("dev.deviceName"), placeholder: "SW-ACC-01",
                              text: $deviceName, required: true)
                        Field(label: app.t("dev.bluetoothName"), placeholder: "SC-BCL21-<SN>",
                              text: $deviceBtName)
                        Field(label: app.t("dev.manufacturerData"), placeholder: app.t("common.optional"),
                              text: $deviceManufacturer)
                        Field(label: app.t("dev.serialNo"), placeholder: "210235...",
                              text: $deviceSerial)
                        Field(label: app.t("dev.mgmtIp"), placeholder: "192.168.10.2",
                              text: $deviceMgmtIp)
                        Field(label: app.t("dev.mgmtVlan"), placeholder: "10",
                              text: $deviceVlan, numeric: true)
                        Field(label: app.t("common.note"), placeholder: app.t("dev.bindHint"),
                              text: $deviceRemark)
                        PrimaryButton(label: editingDeviceId > 0 ? app.t("common.save") : app.t("common.add"),
                                      tone: .primary,
                                      active: !deviceName.trimmingCharacters(in: .whitespaces).isEmpty
                                          && selectedSiteId > 0) {
                            saveDevice()
                        }
                    }
                }
            }
            if devices.isEmpty {
                Card { EmptyState(text: app.t("dev.noDevices"), glyph: "SW") }
            } else {
                VStack(spacing: 8) {
                    ForEach(devices) { device in
                        deviceRow(device)
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text(app.t("dev.bindHint"))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSub)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(app.t("ble.bindingTitle") + " · " + app.t("home.scan"))
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func deviceRow(_ device: DeviceRecord) -> some View {
        HStack(spacing: 10) {
            Text("SW")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(Theme.accent)
                .frame(width: 38, height: 38)
                .background(Theme.accentTint)
                .cornerRadius(11)
            VStack(alignment: .leading, spacing: 3) {
                Text(device.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Text(projectNameOf(device.siteId) + " / " + siteNameOf(device.siteId)
                     + (device.managementIp.isEmpty ? "" : " · " + device.managementIp))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .lineLimit(1)
                Text(device.bluetoothName.isEmpty ? app.t("ble.unbound") : device.bluetoothName)
                    .font(.system(size: 10))
                    .foregroundColor(device.bluetoothName.isEmpty ? Theme.textFaint : Theme.cyan)
                    .lineLimit(1)
                if !device.serialNo.isEmpty {
                    Text(app.t("dev.serialNo") + " · " + device.serialNo)
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                        .lineLimit(1)
                }
                if !device.bluetoothManufacturerData.isEmpty {
                    Text(app.t("dev.manufacturerData") + " · " + device.bluetoothManufacturerData)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(Theme.textFaint)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 5) {
                if console.connected && !(ble.connectedName ?? "").isEmpty {
                    smallTagButton(app.t("common.binding"), color: Theme.accent,
                                   background: Theme.accentTint) {
                        bindCurrent(device)
                    }
                }
                smallTagButton("EDIT", color: Theme.cyan, background: Theme.cyanTint) {
                    beginEditDevice(device)
                }
                smallTagButton("DEL", color: Theme.danger, background: Theme.dangerTint) {
                    askDelete(kind: "device", id: device.id,
                              message: app.t("dev.deleteWarn") + "\n" + device.name)
                }
            }
        }
        .padding(11)
        .background(Theme.card)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private func loadAll() {
        do {
            projects = try app.db.listProjects()
            allSites = try app.db.listAllSites()
            devices = try app.db.listDevices()
            if selectedProjectId > 0 {
                sites = try app.db.listSites(projectId: selectedProjectId)
            } else {
                sites = []
            }
        } catch {
            projects = []
            allSites = []
            devices = []
            sites = []
        }
        if app.activeDeviceId > 0, let active = devices.first(where: { $0.id == app.activeDeviceId }) {
            selectedSiteId = active.siteId
        }
    }

    private func selectProject(_ id: Int64) {
        selectedProjectId = id
        do {
            sites = try app.db.listSites(projectId: id)
        } catch {
            sites = []
        }
        if let first = sites.first {
            selectedSiteId = first.id
        }
    }

    private func projectNameOf(_ siteId: Int64) -> String {
        guard let site = allSites.first(where: { $0.id == siteId }) else { return "" }
        return projects.first(where: { $0.id == site.projectId })?.name ?? ""
    }

    private func siteNameOf(_ siteId: Int64) -> String {
        allSites.first(where: { $0.id == siteId })?.name ?? app.t("common.none")
    }

    private func smallTagButton(_ label: String, color: Color, background: Color,
                                action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(color)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(background)
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }

    private func toggleProjectForm() {
        if showProjectForm {
            showProjectForm = false
            resetProjectForm()
        } else {
            resetProjectForm()
            showProjectForm = true
        }
    }

    private func toggleSiteForm() {
        if showSiteForm {
            showSiteForm = false
            resetSiteForm()
        } else {
            resetSiteForm()
            showSiteForm = true
        }
    }

    private func toggleDeviceForm() {
        if showDeviceForm {
            showDeviceForm = false
            resetDeviceForm()
        } else {
            resetDeviceForm()
            showDeviceForm = true
        }
    }

    private func resetProjectForm() {
        editingProjectId = 0
        projectName = ""
        projectCountry = ""
        projectRemark = ""
    }

    private func resetSiteForm() {
        editingSiteId = 0
        siteName = ""
        siteLocation = ""
    }

    private func resetDeviceForm() {
        editingDeviceId = 0
        deviceName = ""
        deviceBtName = ""
        deviceManufacturer = ""
        deviceSerial = ""
        deviceMgmtIp = ""
        deviceVlan = "10"
        deviceRemark = ""
    }

    private func beginEditProject(_ project: ProjectRecord) {
        editingProjectId = project.id
        projectName = project.name
        projectCountry = project.country
        projectRemark = project.remark
        showProjectForm = true
        tab = "projects"
    }

    private func beginEditSite(_ site: SiteRecord) {
        editingSiteId = site.id
        siteName = site.name
        siteLocation = site.location
        selectedProjectId = site.projectId
        selectProject(site.projectId)
        showSiteForm = true
        tab = "projects"
    }

    private func beginEditDevice(_ device: DeviceRecord) {
        editingDeviceId = device.id
        selectedSiteId = device.siteId
        deviceName = device.name
        deviceBtName = device.bluetoothName
        deviceManufacturer = device.bluetoothManufacturerData
        deviceSerial = device.serialNo
        deviceMgmtIp = device.managementIp
        deviceVlan = String(device.vlanId)
        deviceRemark = device.remark
        showDeviceForm = true
        tab = "devices"
    }

    private func saveProject() {
        let name = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            app.showToast(app.t("dev.required"))
            return
        }
        let wasEditing = editingProjectId > 0
        let country = projectCountry.trimmingCharacters(in: .whitespaces)
        let remark = projectRemark.trimmingCharacters(in: .whitespaces)
        do {
            if wasEditing {
                try app.db.updateProject(id: editingProjectId, name: name,
                                         country: country, remark: remark)
            } else {
                selectedProjectId = try app.db.addProject(name: name, country: country,
                                                          remark: remark,
                                                          createTime: Support.isoNow())
            }
            let target = selectedProjectId
            resetProjectForm()
            showProjectForm = false
            loadAll()
            if target > 0 {
                selectProject(target)
            }
            app.showToast(wasEditing ? app.t("common.operationSuccess") : app.t("dev.added"))
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func saveSite() {
        guard selectedProjectId > 0 else {
            app.showToast(app.t("dev.selectProject"))
            return
        }
        let name = siteName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            app.showToast(app.t("dev.required"))
            return
        }
        let wasEditing = editingSiteId > 0
        let location = siteLocation.trimmingCharacters(in: .whitespaces)
        do {
            if wasEditing {
                try app.db.updateSite(id: editingSiteId, name: name, location: location)
            } else {
                selectedSiteId = try app.db.addSite(projectId: selectedProjectId,
                                                    name: name, location: location)
            }
            resetSiteForm()
            showSiteForm = false
            let project = selectedProjectId
            loadAll()
            selectProject(project)
            app.showToast(wasEditing ? app.t("common.operationSuccess") : app.t("dev.added"))
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func saveDevice() {
        guard selectedSiteId > 0 else {
            app.showToast(app.t("dev.selectSite"))
            return
        }
        let name = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            app.showToast(app.t("dev.required"))
            return
        }
        let wasEditing = editingDeviceId > 0
        let vlan = Int64(Int(deviceVlan.trimmingCharacters(in: .whitespaces)) ?? 0)
        let device = DeviceRecord(
            id: editingDeviceId,
            siteId: selectedSiteId,
            name: name,
            bluetoothName: deviceBtName.trimmingCharacters(in: .whitespaces),
            bluetoothManufacturerData: deviceManufacturer.trimmingCharacters(in: .whitespaces),
            serialNo: deviceSerial.trimmingCharacters(in: .whitespaces),
            managementIp: deviceMgmtIp.trimmingCharacters(in: .whitespaces),
            vlanId: vlan,
            remark: deviceRemark.trimmingCharacters(in: .whitespaces)
        )
        do {
            if wasEditing {
                try app.db.updateDevice(device)
            } else {
                try app.db.addDevice(device)
            }
            resetDeviceForm()
            showDeviceForm = false
            loadAll()
            app.showToast(wasEditing ? app.t("common.operationSuccess") : app.t("dev.added"))
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func bindCurrent(_ device: DeviceRecord) {
        guard console.connected, let btName = ble.connectedName, !btName.isEmpty else {
            app.showToast(app.t("common.connectFirst"))
            return
        }
        do {
            try app.db.updateDeviceBinding(id: device.id, bluetoothName: btName,
                                           manufacturerData: ble.connectedManufacturer)
            app.activeDeviceId = device.id
            loadAll()
            app.showToast(app.t("ble.bindSuccess"))
            Audit.write(app: app, type: "bind", commands: [btName], result: "success",
                        remark: device.name)
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func askDelete(kind: String, id: Int64, message: String) {
        deleteKind = kind
        deleteId = id
        deleteMessage = message
        showDelete = true
    }

    private func performDelete() {
        showDelete = false
        do {
            switch deleteKind {
            case "device":
                try app.db.deleteDevice(deleteId)
            case "site":
                for device in try app.db.listDevicesBySite(deleteId) {
                    try app.db.deleteDevice(device.id)
                }
                try app.db.deleteSite(deleteId)
                if selectedSiteId == deleteId { selectedSiteId = 0 }
            case "project":
                for site in try app.db.listSites(projectId: deleteId) {
                    for device in try app.db.listDevicesBySite(site.id) {
                        try app.db.deleteDevice(device.id)
                    }
                    try app.db.deleteSite(site.id)
                }
                try app.db.deleteProject(deleteId)
                if selectedProjectId == deleteId {
                    selectedProjectId = 0
                    selectedSiteId = 0
                    sites = []
                }
            default:
                break
            }
            loadAll()
            app.showToast(app.t("dev.deleted"))
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }
}
