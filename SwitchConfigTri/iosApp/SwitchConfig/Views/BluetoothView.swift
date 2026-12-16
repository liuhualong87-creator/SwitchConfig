import SwiftUI
import UIKit
import SharedCore

/// BLE scan / bind page (harmony: pages/BluetoothPage.ets).
/// Presented from the home dashboard (sheet) and from the terminal empty state.
@MainActor
struct BluetoothView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared
    @ObservedObject private var ble = BleCentral.shared

    var onClose: (() -> Void)? = nil

    @State private var serialOnly = true
    @State private var selectedId: UUID?
    @State private var connecting = false
    @State private var errorText = ""
    @State private var infoText = ""
    @State private var profiles: [DeviceRecord] = []
    @State private var selectedProfileId: Int64 = 0
    @State private var showDevices = false
    @State private var showBindSheet = false

    private var visibleDevices: [BleDevice] {
        let list = serialOnly ? ble.devices.filter { looksLikeSerialModule($0.name) } : ble.devices
        return list.sorted { $0.rssi > $1.rssi }
    }

    private var selectedDevice: BleDevice? {
        guard let selectedId else { return nil }
        return ble.devices.first(where: { $0.id == selectedId })
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 12) {
                        headerCard
                        controlsCard
                        deviceCard
                        if let device = selectedDevice {
                            selectedCard(device)
                        }
                        profileCard
                        guideCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            .navigationTitle(app.t("ble.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(app.t("common.close")) { close() }
                        .foregroundColor(Theme.accent)
                }
            }
            .sheet(isPresented: $showDevices) {
                DevicesView()
                    .environmentObject(app)
            }
            .onAppear {
                loadProfiles()
                if ble.state == .poweredOn && ble.devices.isEmpty {
                    _ = ble.startScan()
                }
            }
            .onDisappear { ble.stopScan() }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Sections

    private var headerCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(app.t("ble.subtitle"))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSub)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    StatusPill(text: app.t("ble.bluetooth") + " · " + app.t(ble.stateMessageKey),
                               tone: ble.state == .poweredOn ? .ok : .warn)
                }
                if ble.state == .unauthorized {
                    Text(app.t("ble.permissionDenied"))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                    PrimaryButton(label: app.t("set.title"), tone: .ghost, compact: true) {
                        openSystemSettings()
                    }
                }
                if !errorText.isEmpty {
                    Text(errorText)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !infoText.isEmpty {
                    Text(infoText)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.cyan)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var controlsCard: some View {
        Card {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    PrimaryButton(label: ble.scanning ? app.t("ble.scanning") : app.t("ble.startScan"),
                                  tone: .accent, active: ble.state == .poweredOn && !ble.scanning) {
                        startScan()
                    }
                    PrimaryButton(label: app.t("ble.stopScan"), tone: .ghost,
                                  active: ble.scanning, compact: true) {
                        ble.stopScan()
                    }
                }
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.t("ble.filterNus"))
                            .font(.system(size: 12))
                            .foregroundColor(Theme.textSub)
                        Text(serialOnly ? app.t("ble.filterNus") : app.t("ble.showAll"))
                            .font(.system(size: 9))
                            .foregroundColor(Theme.textFaint)
                    }
                    Spacer()
                    Toggle("", isOn: $serialOnly)
                        .labelsHidden()
                        .tint(Theme.accent)
                }
                HStack {
                    Text(app.t("ble.refreshList"))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.cyan)
                        .onTapGesture { startScan() }
                    Spacer()
                    Text("\(visibleDevices.count) \(app.t("common.items"))")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }
            }
        }
    }

    private var deviceCard: some View {
        Card {
            VStack(spacing: 8) {
                if visibleDevices.isEmpty {
                    EmptyState(text: ble.scanning ? app.t("ble.scanning") : app.t("ble.noDevices"),
                               glyph: "BLE")
                } else {
                    ForEach(visibleDevices) { device in
                        deviceRow(device)
                    }
                }
            }
        }
    }

    private func deviceRow(_ device: BleDevice) -> some View {
        let isSelected = device.id == selectedId
        return Button {
            selectedId = device.id
            errorText = ""
            infoText = ""
        } label: {
            HStack(spacing: 10) {
                Text("BT")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Theme.accent)
                    .frame(width: 26, height: 26)
                    .background(Theme.accentTint)
                    .cornerRadius(8)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(device.name.isEmpty ? app.t("common.unknown") : device.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                        if device.supportsNUS {
                            Text("NUS")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(Theme.accent)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Theme.accentTint)
                                .cornerRadius(4)
                        }
                    }
                    Text(device.id.uuidString)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundColor(Theme.textFaint)
                        .lineLimit(1)
                    if !device.manufacturer.isEmpty {
                        Text(app.t("ble.manufacturer") + ": " + device.manufacturer)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundColor(Theme.textFaint)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(device.rssi) dBm")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(device.rssi > -70 ? Theme.ok : Theme.warn)
                    Text(isSelected ? "OK" : app.t("common.select"))
                        .font(.system(size: 10))
                        .foregroundColor(isSelected ? Theme.ok : Theme.accent)
                }
            }
            .padding(10)
            .background(Theme.cardAlt)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Theme.accent : Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(connecting)
    }

    private func selectedCard(_ device: BleDevice) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text(app.t("ble.connectedTo"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
                Text(displayName(device))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                HStack(spacing: 10) {
                    PrimaryButton(label: connecting ? app.t("ble.connecting") : app.t("ble.connectAndOpen"),
                                  tone: .accent, active: !connecting) {
                        connectSelected(device)
                    }
                    PrimaryButton(label: app.t("common.binding"), tone: .ghost, compact: true) {
                        showBindSheet = true
                    }
                    if connecting {
                        ProgressView().tint(Theme.accent)
                    }
                }
            }
        }
    }

    private var profileCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Text(app.t("ble.bindingTitle"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.text)
                Text(app.t("dev.bindHint"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
                if profiles.isEmpty {
                    EmptyState(text: app.t("dev.noDevices"), glyph: "DEV")
                    PrimaryButton(label: app.t("dev.newDevice"), tone: .ghost, compact: true) {
                        showDevices = true
                    }
                } else {
                    Picker(app.t("ble.selectProfile"), selection: $selectedProfileId) {
                        Text(app.t("ble.unbound")).tag(Int64(0))
                        ForEach(profiles) { profile in
                            Text(profile.name).tag(profile.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.accent)
                    HStack(spacing: 10) {
                        PrimaryButton(label: app.t("common.binding"), tone: .accent,
                                      active: selectedProfileId > 0 && selectedDevice != nil,
                                      compact: true) {
                            bindSelectedProfile()
                        }
                        PrimaryButton(label: app.t("dev.newDevice"), tone: .ghost, compact: true) {
                            showDevices = true
                        }
                    }
                    if selectedDevice == nil {
                        Text(app.t("ble.selectDeviceFirst"))
                            .font(.system(size: 10))
                            .foregroundColor(Theme.warn)
                    }
                }
            }
        }
        .confirmationDialog(app.t("ble.bindingTitle"), isPresented: $showBindSheet, titleVisibility: .visible) {
            ForEach(profiles) { profile in
                Button(profile.name) { bind(profile: profile) }
            }
            Button(app.t("common.cancel"), role: .cancel) {}
        }
    }

    private var guideCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Text(app.t("ble.guideTitle"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Theme.warn)
                Text(app.t("ble.guide"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textSub)
                    .fixedSize(horizontal: false, vertical: true)
                Text(app.t("ble.scanTip"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Actions

    private func startScan() {
        errorText = ""
        infoText = ""
        ble.stopScan()
        selectedId = nil
        if !ble.startScan() {
            errorText = app.t(ble.stateMessageKey)
        }
    }

    private func loadProfiles() {
        do {
            profiles = try app.db.listDevices()
            let active = app.activeDeviceId
            if active > 0, profiles.contains(where: { $0.id == active }) {
                selectedProfileId = active
            }
        } catch {
            profiles = []
            errorText = app.t("common.operationFailed")
        }
    }

    private func connectSelected(_ device: BleDevice) {
        guard !connecting else { return }
        connecting = true
        errorText = ""
        infoText = ""
        let name = displayName(device)
        Task {
            do {
                try await console.connect(device: device)
                ble.stopScan()
                matchProfile(device)
                await app.detectModel()
                app.showToast(app.t("ble.connectedTo") + " " + name)
                connecting = false
                close(openTerminal: true)
            } catch {
                errorText = connectErrorText(error)
                connecting = false
            }
        }
    }

    private func matchProfile(_ device: BleDevice) {
        let matched = profiles.first(where: { profile in
            if !profile.bluetoothName.isEmpty, profile.bluetoothName == device.name {
                return true
            }
            if !profile.bluetoothManufacturerData.isEmpty,
               !device.manufacturer.isEmpty,
               profile.bluetoothManufacturerData == device.manufacturer {
                return true
            }
            return false
        })
        guard let matched else { return }
        app.activeDeviceId = matched.id
        selectedProfileId = matched.id
        infoText = app.t("ble.connectedTo") + " " + matched.name
    }

    private func bind(profile: DeviceRecord) {
        guard let device = selectedDevice else {
            errorText = app.t("ble.selectDeviceFirst")
            return
        }
        do {
            try app.db.updateDeviceBinding(id: profile.id, bluetoothName: device.name,
                                           manufacturerData: device.manufacturer)
            app.activeDeviceId = profile.id
            selectedProfileId = profile.id
            let command = "bind " + profile.name + " <= " + displayName(device) + " " + device.manufacturer
            Audit.write(app: app, type: "bind", commands: [command], result: "success",
                        remark: "BLE binding updated")
            app.showToast(app.t("ble.bindSuccess") + " " + profile.name)
            errorText = ""
            loadProfiles()
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func bindSelectedProfile() {
        guard let profile = profiles.first(where: { $0.id == selectedProfileId }) else {
            errorText = app.t("ble.selectDeviceFirst")
            return
        }
        bind(profile: profile)
    }

    private func connectErrorText(_ error: Error) -> String {
        guard let bleError = error as? BleError else {
            return app.t("ble.connectFailed") + "：" + app.t("ble.guide")
        }
        switch bleError {
        case .nusNotFound:
            return app.t("ble.nusNotFound")
        case .notConnected:
            return app.t("err.notConnected")
        case .unauthorized:
            return app.t("ble.permissionDenied")
        case .poweredOff:
            return app.t("common.disabled")
        case .timeout:
            return app.t("err.timeout")
        case .unsupported:
            return app.t("err.ble")
        default:
            return app.t("ble.connectFailed") + "：" + app.t("ble.guide")
        }
    }

    private func close(openTerminal: Bool = false) {
        ble.stopScan()
        if let onClose {
            onClose()
        }
        if openTerminal {
            app.selectedTab = 1
        }
    }

    private func displayName(_ device: BleDevice) -> String {
        device.name.isEmpty ? device.id.uuidString : device.name
    }

    private func looksLikeSerialModule(_ name: String) -> Bool {
        let upper = name.uppercased()
        return upper.contains("SC-") || upper.contains("BCL") || upper.contains("NUS")
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
