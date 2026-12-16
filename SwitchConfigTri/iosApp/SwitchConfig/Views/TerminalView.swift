import SwiftUI
import UIKit
import SharedCore

private enum TerminalSheet: Identifiable {
    case scan
    case login(String)

    var id: String {
        switch self {
        case .scan: return "scan"
        case .login(let kind): return "login-" + kind
        }
    }
}

@MainActor
struct TerminalView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared

    @State private var input = ""
    @State private var sending = false
    @State private var autoScroll = true
    @State private var activeSheet: TerminalSheet?

    private var displayLog: String {
        if console.rawLog.count > 220_000 {
            return String(console.rawLog.suffix(160_000))
        }
        return console.rawLog
    }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PageHeader(title: app.t("term.title"), subtitle: app.t("term.subtitle"),
                           connected: console.connected)
                statusRow
                if let notice = console.notice {
                    Text(notice)
                        .font(.system(size: 10))
                        .foregroundColor(Theme.warn)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                }
                logCard
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity)
                if console.connected {
                    inputRow
                } else {
                    connectPrompt
                }
                footer
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .scan:
                BluetoothView(onClose: { activeSheet = nil })
                    .environmentObject(app)
            case .login(let kind):
                LoginSheet(kind: kind)
                    .environmentObject(app)
            }
        }
        .onChange(of: console.authPrompt) { newValue in
            if !newValue.isEmpty {
                activeSheet = .login(newValue)
            }
        }
    }

    private var statusRow: some View {
        HStack(spacing: 8) {
            StatusPill(
                text: console.connected
                    ? (console.deviceName.isEmpty ? app.t("common.connected") : console.deviceName)
                    : app.t("common.disconnected"),
                tone: console.connected ? .ok : .danger
            )
            StatusPill(text: app.t("term.paging") + " \(console.pagingCount)", tone: .info)
            if app.expertMode {
                StatusPill(text: app.t("common.expertMode"), tone: .warn)
            }
            Spacer(minLength: 4)
            if console.connected {
                Button {
                    console.disconnect()
                } label: {
                    Image(systemName: "bolt.horizontal.circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.danger)
                        .frame(width: 30, height: 28)
                        .background(Theme.dangerTint)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(app.t("common.disconnect"))
            } else {
                PrimaryButton(label: app.t("term.reconnect"), tone: .ghost, compact: true) {
                    reconnect()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var logCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(app.t("term.rawLog"))
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                Spacer()
                Text("\(console.rawLog.utf8.count) \(app.t("term.bytes"))")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
                iconButton(systemName: autoScroll ? "arrow.down.to.line" : "pause.fill",
                           tint: autoScroll ? Theme.ok : Theme.warn,
                           help: app.t("term.paging")) {
                    autoScroll.toggle()
                }
                iconButton(systemName: "eraser", tint: Theme.cyan, help: app.t("term.clear")) {
                    console.clearLog()
                    app.showToast(app.t("common.success"))
                }
                iconButton(systemName: "square.and.arrow.up", tint: Theme.accent,
                           help: app.t("term.export")) {
                    exportLog()
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 6)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(displayLog.isEmpty ? app.t("term.noLog") : displayLog)
                            .font(Theme.mono)
                            .foregroundColor(displayLog.isEmpty ? Theme.textFaint : Color(hex: 0xBFE3DC))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 10)
                        Color.clear
                            .frame(height: 1)
                            .id("log-bottom")
                    }
                }
                .onChange(of: console.rawLog) { _ in
                    if autoScroll {
                        proxy.scrollTo("log-bottom", anchor: .bottom)
                    }
                }
                .onAppear {
                    proxy.scrollTo("log-bottom", anchor: .bottom)
                }
            }
        }
        .background(Theme.terminalBg)
        .cornerRadius(18)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private var inputRow: some View {
        HStack(spacing: 8) {
            TextField(app.t("term.inputPlaceholder"), text: $input)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(Theme.text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.send)
                .onSubmit { send() }
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(Theme.card)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Theme.borderStrong, lineWidth: 1)
                )
            PrimaryButton(label: sending || console.busy ? "..." : app.t("term.send"),
                          tone: .accent, active: !sending && !console.busy, compact: true) {
                send()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var connectPrompt: some View {
        VStack(spacing: 8) {
            Text(app.t("term.noConnection"))
                .font(.system(size: 13))
                .foregroundColor(Theme.textSub)
            PrimaryButton(label: app.t("home.scan"), tone: .primary) {
                activeSheet = .scan
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Text(app.t("term.autoPaging"))
                .font(.system(size: 10))
                .foregroundColor(Theme.textFaint)
            Text("·")
                .font(.system(size: 10))
                .foregroundColor(Theme.textFaint)
            Text(app.t("term.tryWake"))
                .font(.system(size: 10))
                .foregroundColor(Theme.textFaint)
            Spacer()
            Text(app.t("app.name") + " V1.1")
                .font(.system(size: 10))
                .foregroundColor(Theme.textFaint)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func iconButton(systemName: String, tint: Color, help: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 26, height: 22)
                .background(tint.opacity(0.12))
                .cornerRadius(5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(help)
    }

    private func send() {
        let command = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty else {
            app.showToast(app.t("err.needCommand"))
            return
        }
        guard console.connected else {
            app.showToast(app.t("common.connectFirst"))
            return
        }
        guard !sending else { return }
        input = ""
        sending = true
        Task {
            let result = await console.runCommand(command, timeoutMs: console.timeoutForCommand(command))
            sending = false
            if result.success {
                Audit.write(app: app, type: "terminal", commands: [command],
                            result: "success", remark: "\(result.pages) pages")
            } else if result.error == "whitelist" {
                Audit.write(app: app, type: "terminal", commands: [command],
                            result: "failed", remark: "blocked by whitelist")
                app.showToast(app.expertMode ? app.t("err.invalidCommand") : app.t("common.expertModeRequired"))
            } else {
                Audit.write(app: app, type: "terminal", commands: [command],
                            result: "failed", remark: result.error)
                switch result.error {
                case "busy":
                    app.showToast(app.t("err.busy"))
                case "timeout":
                    app.showToast(app.t("term.timeout"))
                case "login":
                    break
                default:
                    app.showToast(app.t("term.sendFailed") + " · " + app.errorLabel(result.error))
                }
            }
        }
    }

    private func exportLog() {
        do {
            let url = try FileStore.saveSerialLog(console.rawLog)
            let size = FileStore.fileSize(url)
            try? app.db.addSerialLog(filePath: url.path, deviceId: app.activeDeviceId,
                                    time: Support.isoNow(), size: size)
            app.showToast(app.t("term.exported") + " · " + url.lastPathComponent)
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func reconnect() {
        Task {
            let ok = await console.reconnect()
            if ok {
                app.showToast(app.t("term.reconnected"))
            } else {
                app.showToast(app.t("term.reconnect") + " · " + app.t("common.failed"))
            }
        }
    }
}

@MainActor
struct LoginSheet: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared
    let kind: String

    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var password = ""
    @State private var errorText = ""
    @State private var working = false

    private var isAaa: Bool { kind == "aaa" }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 10) {
                            Text("ID")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Color(hex: 0x04231F))
                                .frame(width: 34, height: 34)
                                .background(Theme.accent)
                                .cornerRadius(10)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.t("term.loginTitle"))
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundColor(Theme.text)
                                Text(isAaa ? app.t("term.authAaa") : app.t("term.authPassword"))
                                    .font(.system(size: 10))
                                    .foregroundColor(Theme.textFaint)
                            }
                            Spacer()
                        }
                        Text(app.t("term.loginHint"))
                            .font(.system(size: 11))
                            .foregroundColor(Theme.textSub)
                            .fixedSize(horizontal: false, vertical: true)
                        if isAaa {
                            Field(label: app.t("term.username"),
                                  placeholder: app.t("term.username"),
                                  text: $username, required: true)
                        }
                        Field(label: app.t("term.password"),
                              placeholder: app.t("term.password"),
                              text: $password, required: true, secure: true)
                        if !errorText.isEmpty {
                            Text(errorText)
                                .font(.system(size: 11))
                                .foregroundColor(Theme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: 10) {
                            PrimaryButton(label: app.t("term.submit"), tone: .accent,
                                          active: !working && !console.loginLocked) {
                                submit()
                            }
                            PrimaryButton(label: app.t("common.close"), tone: .ghost) {
                                console.dismissAuthPrompt()
                                dismiss()
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(app.t("term.loginTitle"))
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(true)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if console.loginLocked {
                errorText = app.t("term.loginLocked")
            }
        }
    }

    private func submit() {
        guard !console.loginLocked else {
            errorText = app.t("term.loginLocked")
            return
        }
        guard !password.isEmpty else {
            errorText = app.t("common.pleaseInput") + " " + app.t("term.password")
            return
        }
        if isAaa && username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorText = app.t("common.pleaseInput") + " " + app.t("term.username")
            return
        }
        working = true
        errorText = ""
        Task {
            let ok = await console.login(username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                                         password: password, kind: kind)
            working = false
            if ok {
                password = ""
                app.showToast(app.t("common.success"))
                await app.detectModel()
                dismiss()
            } else {
                errorText = console.loginLocked ? app.t("term.loginLocked") : app.t("term.loginFailed")
            }
        }
    }
}
