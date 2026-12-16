import SwiftUI
import SharedCore

@MainActor
struct PlanView: View {
    @EnvironmentObject private var app: AppState

    @State private var templateName = "PLAN_IMPORT"
    @State private var vlanText = "10,MGMT_VLAN\n20,SERVICE"
    @State private var portText = "GigabitEthernet0/0/1,access,10,UPLINK\nGigabitEthernet0/0/2,trunk,10,TRUNK,10 20"
    @State private var preview = ""
    @State private var issues: [String] = []

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(app.t("plan.hint"))
                                .font(.system(size: 10))
                                .foregroundColor(Theme.textFaint)
                            editor(app.t("plan.vlanPlan"), text: $vlanText, height: 90)
                            editor(app.t("plan.portPlan"), text: $portText, height: 110)
                            HStack(spacing: 10) {
                                PrimaryButton(label: app.t("plan.generate"), tone: .accent) {
                                    generate()
                                }
                                PrimaryButton(label: app.t("plan.saveTemplate"), tone: .ghost) {
                                    save()
                                }
                            }
                            Field(label: app.t("tpl.name"), placeholder: "PLAN_IMPORT",
                                  text: $templateName)
                        }
                    }
                    if !issues.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(issues, id: \.self) { issue in
                                    Text("• " + issue)
                                        .font(.system(size: 10))
                                        .foregroundColor(Theme.danger)
                                }
                            }
                        }
                    }
                    if !preview.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(app.t("plan.preview"))
                                    .font(.system(size: 12))
                                    .foregroundColor(Theme.textSub)
                                Text(preview)
                                    .font(Theme.monoSmall)
                                    .foregroundColor(Theme.textSub)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(Theme.terminalBg)
                                    .cornerRadius(10)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func editor(_ title: String, text: Binding<String>, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(Theme.textSub)
            TextEditor(text: text)
                .font(Theme.monoSmall)
                .foregroundColor(Theme.text)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: height)
                .background(Theme.inputFill)
                .cornerRadius(10)
        }
    }

    private func generate() {
        issues = validate()
        if !issues.isEmpty {
            preview = ""
            app.showToast(app.t("plan.fixIssues"))
            return
        }
        preview = buildConfig()
    }

    private func save() {
        if preview.isEmpty { generate() }
        guard !preview.isEmpty else { return }
        do {
            _ = try app.db.addTemplate(name: templateName.isEmpty ? "PLAN_IMPORT" : templateName,
                                       content: preview, variables: "", steps: "", type: "plan")
            app.showToast(app.t("tpl.saved"))
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }

    private func validate() -> [String] {
        var list: [String] = []
        var ids: [String] = []
        for raw in vlanText.split(separator: "\n") {
            let cells = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard let id = cells.first, !id.isEmpty else { continue }
            guard let num = Int(id), (1...4094).contains(num) else {
                list.append(app.t("plan.badVlan") + " · " + id)
                continue
            }
            if ids.contains(id) { list.append(app.t("plan.dupVlan") + " · " + id) }
            ids.append(id)
        }
        var ports: [String] = []
        for raw in portText.split(separator: "\n") {
            let cells = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard let port = cells.first, !port.isEmpty else { continue }
            if ports.contains(port) { list.append(app.t("plan.dupPort") + " · " + port) }
            ports.append(port)
            let mode = cells.count > 1 ? cells[1] : "access"
            if mode != "access" && mode != "trunk" {
                list.append(app.t("plan.badMode") + " · " + port)
            }
            let pvid = cells.count > 2 ? cells[2] : ""
            if !pvid.isEmpty && !ids.isEmpty && !ids.contains(pvid) {
                list.append(app.t("plan.pvidMissing") + " · " + port)
            }
            let allowed = cells.count > 4 ? cells[4] : ""
            for token in allowed.split(separator: " ") {
                let v = String(token)
                if Int(v) != nil && !ids.isEmpty && !ids.contains(v) {
                    list.append(app.t("plan.allowedMissing") + " · " + port + " vlan " + v)
                }
            }
        }
        return list
    }

    private func buildConfig() -> String {
        var commands = ["system-view"]
        for raw in vlanText.split(separator: "\n") {
            let cells = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard let id = cells.first, !id.isEmpty else { continue }
            commands.append("vlan " + id)
            if cells.count > 1 && !cells[1].isEmpty { commands.append("name " + cells[1]) }
            commands.append("quit")
        }
        for raw in portText.split(separator: "\n") {
            let cells = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard let port = cells.first, !port.isEmpty else { continue }
            let mode = cells.count > 1 ? cells[1] : "access"
            let pvid = cells.count > 2 ? cells[2] : ""
            let desc = cells.count > 3 ? cells[3] : ""
            let allowed = cells.count > 4 ? cells[4] : ""
            commands.append("interface " + port)
            if mode == "trunk" {
                commands.append("port link-type trunk")
                if !pvid.isEmpty { commands.append("port trunk pvid vlan " + pvid) }
                if !allowed.isEmpty { commands.append("port trunk allow-pass vlan " + allowed) }
            } else {
                commands.append("port link-type access")
                if !pvid.isEmpty { commands.append("port default vlan " + pvid) }
            }
            if !desc.isEmpty { commands.append("description " + desc) }
            commands.append("quit")
        }
        commands.append("return")
        commands.append("save")
        return commands.joined(separator: "\n")
    }
}
