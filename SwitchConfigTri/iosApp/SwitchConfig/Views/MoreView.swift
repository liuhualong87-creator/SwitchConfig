import SwiftUI

@MainActor
struct MoreView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared
    @ObservedObject private var ble = BleCentral.shared

    @State private var showBluetooth = false

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 12) {
                        PageHeader(title: app.t("set.title"), subtitle: app.t("set.subtitle"),
                                   connected: console.connected)
                        statusCard
                        linkCard
                        safetyCard
                        Text(app.t("app.name") + " V1.1 · BLE NUS · 9600 8N1 · " + app.t("home.offline"))
                            .font(.system(size: 10))
                            .foregroundColor(Theme.textFaint)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showBluetooth) {
            BluetoothView(onClose: { showBluetooth = false })
                .environmentObject(app)
        }
    }

    private var statusCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text(app.t("app.tagline"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
                HStack(spacing: 8) {
                    StatusPill(
                        text: console.connected
                            ? (console.deviceName.isEmpty ? app.t("common.connected") : console.deviceName)
                            : app.t("common.disconnected"),
                        tone: console.connected ? .ok : .muted
                    )
                    StatusPill(text: app.t("ble.bluetooth") + " · " + app.t(ble.stateMessageKey),
                               tone: ble.state == .poweredOn ? .info : .warn)
                    if app.expertMode {
                        StatusPill(text: app.t("common.expert"), tone: .warn)
                    }
                    Spacer()
                }
            }
        }
    }

    private var linkCard: some View {
        VStack(spacing: 8) {
            Button {
                showBluetooth = true
            } label: {
                linkRow(title: app.t("home.scan"), subtitle: app.t("ble.subtitle"),
                        symbol: "antenna.radiowaves.left.and.right", accent: Theme.cyan)
            }
            .buttonStyle(.plain)

            NavigationLink {
                DevicesView()
            } label: {
                linkRow(title: app.t("home.devices"), subtitle: app.t("dev.subtitle"),
                        symbol: "square.stack.3d.up", accent: Theme.accent)
            }
            .buttonStyle(.plain)

            NavigationLink {
                InspectView()
            } label: {
                linkRow(title: app.t("home.inspect"), subtitle: app.t("ins.subtitle"),
                        symbol: "stethoscope", accent: Theme.cyan)
            }
            .buttonStyle(.plain)

            NavigationLink {
                ComplianceView()
            } label: {
                linkRow(title: app.t("cmp.title"), subtitle: app.t("cmp.subtitle"),
                        symbol: "checkmark.shield", accent: Theme.ok)
            }
            .buttonStyle(.plain)

            NavigationLink {
                BatchView()
            } label: {
                linkRow(title: app.t("batch.title"), subtitle: app.t("batch.subtitle"),
                        symbol: "square.stack.3d.down.right", accent: Theme.accent)
            }
            .buttonStyle(.plain)

            NavigationLink {
                TopologyView()
            } label: {
                linkRow(title: app.t("topo.title"), subtitle: app.t("topo.subtitle"),
                        symbol: "point.3.connected.trianglepath.dotted", accent: Theme.cyan)
            }
            .buttonStyle(.plain)

            NavigationLink {
                PlanView()
            } label: {
                linkRow(title: app.t("plan.title"), subtitle: app.t("plan.subtitle"),
                        symbol: "doc.text", accent: Theme.purple)
            }
            .buttonStyle(.plain)

            NavigationLink {
                AssetView()
            } label: {
                linkRow(title: app.t("asset.title"), subtitle: app.t("asset.subtitle"),
                        symbol: "shippingbox", accent: Theme.warn)
            }
            .buttonStyle(.plain)

            NavigationLink {
                SettingsView()
            } label: {
                linkRow(title: app.t("home.settings"), subtitle: app.t("set.subtitle"),
                        symbol: "gearshape", accent: Theme.purple)
            }
            .buttonStyle(.plain)
        }
    }

    private func linkRow(title: String, subtitle: String, symbol: String, accent: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(accent)
                .frame(width: 42, height: 42)
                .background(accent.opacity(0.12))
                .cornerRadius(13)
                .overlay(
                    RoundedRectangle(cornerRadius: 13)
                        .stroke(accent.opacity(0.25), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Theme.text)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
                    .lineLimit(1)
            }
            Spacer()
            Text(">")
                .font(.system(size: 18))
                .foregroundColor(Theme.textFaint)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(Theme.card)
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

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
                    Text("RS-232")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Theme.warn)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Theme.warnTint)
                        .cornerRadius(4)
                    Spacer()
                }
                Text(app.t("home.safetyText"))
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSub)
                    .fixedSize(horizontal: false, vertical: true)
                Text(app.t("ble.guide"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .background(Theme.warnTint)
    }
}
