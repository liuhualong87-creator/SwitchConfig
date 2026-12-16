import SwiftUI
import SharedCore

private enum HomeRoute: Hashable {
    case devices
    case inspect
    case settings
    case batch
    case compliance
    case asset
    case topology
    case plan
}

/// Home dashboard (harmony: pages/Index.ets).
@MainActor
struct HomeView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared
    @ObservedObject private var ble = BleCentral.shared

    @State private var path = NavigationPath()
    @State private var showBluetooth = false
    @State private var projectCount = 0
    @State private var deviceCount = 0
    @State private var backupCount = 0
    @State private var auditCount = 0
    @State private var activeDeviceName = ""
    @State private var recent: [AuditRecord] = []
    @State private var loading = true

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 12) {
                        brandBar
                        heroCard
                        statSection
                        quickSection
                        recentAuditSection
                        safetyCard
                        footer
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .devices: DevicesView()
                case .inspect: InspectView()
                case .settings: SettingsView()
                case .batch: BatchView()
                case .compliance: ComplianceView()
                case .asset: AssetView()
                case .topology: TopologyView()
                case .plan: PlanView()
                }
            }
        }
        .sheet(isPresented: $showBluetooth) {
            BluetoothView(onClose: { showBluetooth = false })
                .environmentObject(app)
        }
        .onAppear { loadStats() }
        .onChange(of: app.selectedTab) { newValue in
            if newValue == 0 { loadStats() }
        }
    }

    // MARK: - Brand

    private var brandBar: some View {
        HStack(spacing: 10) {
            Text("SC")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(Theme.accent)
                .frame(width: 34, height: 34)
                .background(Theme.accentTint)
                .cornerRadius(11)
                .overlay(
                    RoundedRectangle(cornerRadius: 11)
                        .stroke(Theme.accent.opacity(0.35), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(app.t("app.name"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text(app.t("app.tagline"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                path.append(HomeRoute.settings)
            } label: {
                Text("SET")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Theme.textSub)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(Theme.card)
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Theme.border, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 6)
    }

    // MARK: - Hero

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                StatusPill(
                    text: console.connected
                        ? (console.deviceName.isEmpty ? app.t("common.connected") : console.deviceName)
                        : app.t("home.offline"),
                    tone: console.connected ? .ok : .muted
                )
                StatusPill(text: app.t("ble.bluetooth") + " · " + app.t(ble.stateMessageKey),
                           tone: ble.state == .poweredOn ? .info : .warn)
                if app.expertMode {
                    StatusPill(text: app.t("common.expert"), tone: .warn)
                }
                Spacer()
                Text("BLE NUS")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Theme.cyan)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Theme.cyanTint)
                    .cornerRadius(5)
            }
            Text(app.t("home.title"))
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundColor(Theme.text)
            Text(app.t("home.subtitle"))
                .font(.system(size: 11))
                .foregroundColor(Theme.textSub)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Text(app.t("home.activeDevice"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                Text(activeDeviceName.isEmpty ? app.t("home.noDevice") : activeDeviceName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(activeDeviceName.isEmpty ? Theme.textFaint : Theme.accent)
                    .lineLimit(1)
                Spacer()
            }
            HStack(spacing: 10) {
                PrimaryButton(label: app.t("home.scan"), tone: .accent) {
                    showBluetooth = true
                }
                PrimaryButton(label: app.t("home.terminal"), tone: .ghost) {
                    app.selectedTab = 1
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(hex: 0x0E3B4A), Color(hex: 0x14243A)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Theme.accent.opacity(0.3), lineWidth: 1)
        )
    }

    // MARK: - Stats

    private var statSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: app.t("home.stats"), hint: loading ? app.t("common.loading") : "")
            HStack(spacing: 8) {
                metricCard("\(projectCount)", app.t("home.projects"), Theme.accent)
                metricCard("\(deviceCount)", app.t("home.deviceCount"), Theme.cyan)
                metricCard("\(backupCount)", app.t("home.backupCount"), Theme.blue)
                metricCard("\(auditCount)", app.t("home.auditCount"), Theme.purple)
            }
        }
    }

    private func metricCard(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundColor(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(Theme.textSub)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.card)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    // MARK: - Quick actions

    private var quickSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: app.t("home.quickActions"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
                      spacing: 8) {
                // Aligned with harmony pages/Index.ets quick-action grid.
                quickTile("BLE", app.t("home.scan"), Theme.accent) { showBluetooth = true }
                quickTile("TERM", app.t("home.terminal"), Theme.cyan) { app.selectedTab = 1 }
                quickTile("VLAN", app.t("home.commission"), Theme.blue) { app.selectedTab = 2 }
                quickTile("TPL", app.t("home.templates"), Theme.purple) { app.selectedTab = 3 }
                quickTile("BAT", app.t("batch.title"), Theme.accent) { path.append(HomeRoute.batch) }
                quickTile("BAK", app.t("home.backup"), Theme.ok) { app.selectedTab = 4 }
                quickTile("INS", app.t("home.inspect"), Theme.warn) { path.append(HomeRoute.inspect) }
                quickTile("DEV", app.t("home.devices"), Theme.cyan) { path.append(HomeRoute.devices) }
                quickTile("CMP", app.t("cmp.title"), Theme.ok) { path.append(HomeRoute.compliance) }
                quickTile("ASSET", app.t("asset.title"), Theme.warn) { path.append(HomeRoute.asset) }
                quickTile("TOPO", app.t("topo.title"), Theme.cyan) { path.append(HomeRoute.topology) }
                quickTile("PLAN", app.t("plan.title"), Theme.purple) { path.append(HomeRoute.plan) }
                quickTile("SET", app.t("home.settings"), Theme.textSub) { path.append(HomeRoute.settings) }
            }
        }
    }

    private func quickTile(_ badge: String, _ label: String, _ tint: Color,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(badge)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(tint)
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(tint.opacity(0.14))
                    .cornerRadius(9)
                Text(label)
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textSub)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(Theme.card)
            .cornerRadius(14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Recent audit

    private var recentAuditSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle(text: app.t("home.recentAudit"))
                Spacer()
                Button {
                    path.append(HomeRoute.settings)
                } label: {
                    Text(app.t("home.viewAll"))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.cyan)
                }
                .buttonStyle(.plain)
            }
            Card {
                VStack(spacing: 8) {
                    if recent.isEmpty {
                        EmptyState(text: app.t("home.emptyAudit"), glyph: "AUD")
                    } else {
                        ForEach(recent) { item in
                            auditRow(item)
                        }
                    }
                }
            }
        }
    }

    private func auditRow(_ item: AuditRecord) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(app.auditLabel(item.operateType))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.text)
                    StatusPill(text: item.result == "success" ? app.t("common.success") : app.t("common.failed"),
                               tone: item.result == "success" ? .ok : .danger)
                }
                Text(firstLine(item.commandContent))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(Theme.textFaint)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(Support.shortTime(item.operateTime))
                .font(.system(size: 10))
                .foregroundColor(Theme.textFaint)
        }
        .padding(10)
        .background(Theme.cardAlt)
        .cornerRadius(12)
    }

    private func firstLine(_ text: String) -> String {
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { return String(trimmed) }
        }
        return "-"
    }

    // MARK: - Safety & footer

    private var safetyCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Theme.warn)
                        .frame(width: 22, height: 22)
                        .background(Theme.warnTint)
                        .cornerRadius(11)
                    Text(app.t("home.safety"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.warn)
                    Spacer()
                }
                Text(app.t("home.safetyText"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .background(Theme.warnTint)
    }

    private var footer: some View {
        Text(app.t("app.name") + " V1.1 · BLE NUS · 9600 8N1 · " + app.t("home.offline"))
            .font(.system(size: 10))
            .foregroundColor(Theme.textFaint)
            .padding(.top, 4)
    }

    // MARK: - Data

    private func loadStats() {
        loading = true
        projectCount = (try? app.db.listProjects())?.count ?? 0
        let devices = (try? app.db.listDevices()) ?? []
        deviceCount = devices.count
        backupCount = (try? app.db.listBackups())?.count ?? 0
        auditCount = Int((try? app.db.countAudits()) ?? 0)
        recent = Array(((try? app.db.listAudits(limit: 3)) ?? []).prefix(3))
        activeDeviceName = devices.first(where: { $0.id == app.activeDeviceId })?.name ?? ""
        loading = false
    }
}
