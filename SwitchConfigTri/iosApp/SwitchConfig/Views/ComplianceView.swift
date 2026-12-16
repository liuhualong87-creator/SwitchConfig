import SwiftUI
import SharedCore

@MainActor
struct ComplianceView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var console = ConsoleSession.shared

    @State private var scanning = false
    @State private var items: [ComplianceItem] = []
    @State private var score = 0
    @State private var summary = ""

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PageHeader(title: app.t("cmp.title"), subtitle: app.t("cmp.subtitle"),
                           connected: console.connected)
                ScrollView {
                    VStack(spacing: 12) {
                        Card {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .center) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(app.t("cmp.score"))
                                            .font(.system(size: 10))
                                            .foregroundColor(Theme.textFaint)
                                        Text("\(score)")
                                            .font(.system(size: 30, weight: .bold))
                                            .foregroundColor(score >= 80 ? Theme.ok
                                                             : (score >= 60 ? Theme.warn : Theme.danger))
                                    }
                                    Spacer()
                                    if !summary.isEmpty {
                                        StatusPill(text: summary, tone: .info)
                                    }
                                }
                                Text(app.t("cmp.hint"))
                                    .font(.system(size: 10))
                                    .foregroundColor(Theme.textFaint)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 10) {
                                    PrimaryButton(label: scanning ? app.t("cmp.scanning")
                                                  : app.t("cmp.scan"), tone: .accent,
                                                  active: console.connected && !scanning) {
                                        scan()
                                    }
                                    PrimaryButton(label: app.t("cmp.exportScript"), tone: .ghost,
                                                  active: !items.isEmpty) {
                                        exportScript()
                                    }
                                }
                            }
                        }
                        if items.isEmpty {
                            EmptyState(text: app.t("cmp.noResult"), glyph: "✓")
                        } else {
                            ForEach(items, id: \.id) { item in
                                Card {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text(app.t(item.nameKey))
                                                .font(.system(size: 13, weight: .medium))
                                                .foregroundColor(Theme.text)
                                            Spacer()
                                            StatusPill(text: statusText(item.status),
                                                       tone: statusTone(item.status))
                                        }
                                        if !item.remediation.isEmpty {
                                            Text(item.remediation.joined(separator: "\n"))
                                                .font(Theme.mono)
                                                .font(.system(size: 10))
                                                .foregroundColor(Theme.textSub)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .padding(8)
                                                .background(Theme.terminalBg)
                                                .cornerRadius(8)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func statusText(_ status: String) -> String {
        switch status {
        case "pass": return app.t("verify.pass")
        case "warn": return app.t("verify.warn")
        case "fail": return app.t("verify.fail")
        default: return app.t("verify.unknown")
        }
    }

    private func statusTone(_ status: String) -> PillTone {
        switch status {
        case "pass": return .ok
        case "warn": return .warn
        case "fail": return .danger
        default: return .info
        }
    }

    private func scan() {
        guard console.connected, !scanning else { return }
        scanning = true
        Task {
            let result = await console.runCommand("display current-configuration",
                                                  timeoutMs: Int32(app.displayTimeout))
            if !result.success {
                scanning = false
                app.showToast(app.t("diff.readFailed"))
                return
            }
            let config = Vrp.shared.cleanConfigOutput(raw: result.output,
                                                     command: "display current-configuration")
            let evaluated = Compliance.shared.evaluate(configText: config)
            items = evaluated
            score = Int(Compliance.shared.score(items: evaluated))
            let passCount = evaluated.filter { $0.status == "pass" }.count
            let warnCount = evaluated.filter { $0.status == "warn" }.count
            let failCount = evaluated.filter { $0.status == "fail" }.count
            summary = app.t("verify.pass") + " \(passCount) · " + app.t("verify.warn") + " \(warnCount) · "
                + app.t("verify.fail") + " \(failCount)"
            scanning = false
            app.showToast(app.t("cmp.done"))
        }
    }

    private func exportScript() {
        guard !items.isEmpty else { return }
        let script = Compliance.shared.buildRemediation(items: items)
        do {
            let dir = try FileStore.exportsDirectory()
            let url = try FileStore.write(script, to: dir,
                                          fileName: "remediation-\(FileStore.safeStamp()).txt")
            app.showToast(app.t("rep.exported") + "：" + url.lastPathComponent)
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }
}
