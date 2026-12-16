import SwiftUI
import SharedCore

@MainActor
struct TopologyView: View {
    @EnvironmentObject private var app: AppState

    @State private var nodes: [TopoRecord] = []
    @State private var positions: [Int64: CGPoint] = [:]
    @State private var name = ""
    @State private var nodeType = "switch"
    @State private var parent = ""
    @State private var linkType = "uplink"
    @State private var remark = ""
    @State private var canvasWidth: CGFloat = 340

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Field(label: app.t("topo.node"), placeholder: "SW1", text: $name)
                            HStack(spacing: 8) {
                                chip(app.t("topo.switch"), nodeType == "switch") { nodeType = "switch" }
                                chip("AC", nodeType == "ac") { nodeType = "ac" }
                                chip("FW", nodeType == "firewall") { nodeType = "firewall" }
                                chip("AR", nodeType == "router") { nodeType = "router" }
                            }
                            Field(label: app.t("topo.parent"), placeholder: "SW-CORE", text: $parent)
                            HStack(spacing: 8) {
                                chip(app.t("topo.uplink"), linkType == "uplink") { linkType = "uplink" }
                                chip("Trunk", linkType == "trunk") { linkType = "trunk" }
                                chip("Access", linkType == "access") { linkType = "access" }
                            }
                            Field(label: app.t("common.note"), placeholder: "GE0/0/1", text: $remark)
                            PrimaryButton(label: app.t("common.add"), tone: .primary) { addNode() }
                        }
                    }
                    if !nodes.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(app.t("topo.canvasHint"))
                                    .font(.system(size: 10))
                                    .foregroundColor(Theme.textFaint)
                                GeometryReader { geo in
                                    ZStack(alignment: .topLeading) {
                                        Path { path in
                                            for node in nodes {
                                                guard let p = positions[node.id],
                                                      let parentNode = nodes.first(where: { $0.name == node.parent }),
                                                      let pp = positions[parentNode.id] else { continue }
                                                path.move(to: CGPoint(x: p.x + 48, y: p.y + 21))
                                                path.addLine(to: CGPoint(x: pp.x + 48, y: pp.y + 21))
                                            }
                                        }
                                        .stroke(Theme.cyan.opacity(0.6), lineWidth: 1)
                                        ForEach(nodes) { node in
                                            let pos = positions[node.id] ?? CGPoint(x: CGFloat(node.x), y: CGFloat(node.y))
                                            VStack(spacing: 2) {
                                                Text(node.name)
                                                    .font(.system(size: 10, weight: .medium))
                                                    .foregroundColor(Theme.text)
                                                    .lineLimit(1)
                                                Text(node.nodeType)
                                                    .font(.system(size: 8))
                                                    .foregroundColor(Theme.textFaint)
                                            }
                                            .frame(width: 96, height: 42)
                                            .background(Theme.cardAlt)
                                            .cornerRadius(10)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10)
                                                    .stroke(Theme.border, lineWidth: 1)
                                            )
                                            .position(x: pos.x + 48, y: pos.y + 21)
                                            .gesture(
                                                DragGesture()
                                                    .onChanged { value in
                                                        let x = min(max(pos.x + value.translation.width, 0),
                                                                    canvasWidth - 96)
                                                        let y = min(max(pos.y + value.translation.height, 0),
                                                                    378)
                                                        positions[node.id] = CGPoint(x: x, y: y)
                                                    }
                                                    .onEnded { _ in
                                                        if let p = positions[node.id] {
                                                            try? app.db.updateTopoPosition(id: node.id,
                                                                                           x: Int64(p.x),
                                                                                           y: Int64(p.y))
                                                        }
                                                    }
                                            )
                                        }
                                    }
                                    .onAppear { canvasWidth = geo.size.width }
                                }
                                .frame(height: 420)
                                .background(Theme.terminalBg)
                                .cornerRadius(10)
                            }
                        }
                        ForEach(nodes) { node in
                            Card {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(node.name + " · " + node.nodeType)
                                            .font(.system(size: 12))
                                            .foregroundColor(Theme.text)
                                        Text((node.parent.isEmpty ? "-" : node.parent) + " · " + node.linkType)
                                            .font(.system(size: 9))
                                            .foregroundColor(Theme.textFaint)
                                    }
                                    Spacer()
                                    Button(app.t("common.delete")) {
                                        try? app.db.deleteTopo(id: node.id)
                                        load()
                                    }
                                    .font(.system(size: 10))
                                    .foregroundColor(Theme.danger)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { load() }
    }

    private func load() {
        nodes = (try? app.db.listTopo()) ?? []
        var map: [Int64: CGPoint] = [:]
        for node in nodes { map[node.id] = CGPoint(x: CGFloat(node.x), y: CGFloat(node.y)) }
        positions = map
    }

    private func addNode() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            app.showToast(app.t("topo.nameRequired"))
            return
        }
        let count = nodes.count
        _ = try? app.db.addTopo(name: trimmed, nodeType: nodeType,
                                parent: parent.trimmingCharacters(in: .whitespaces),
                                linkType: linkType,
                                remark: remark.trimmingCharacters(in: .whitespaces),
                                x: Int64(16 + (count % 3) * 112),
                                y: Int64(16 + (count / 3) * 76))
        name = ""
        parent = ""
        remark = ""
        load()
    }

    private func chip(_ label: String, _ active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(active ? Color(hex: 0x04231F) : Theme.textSub)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(active ? Theme.accent : Theme.cardAlt)
                .cornerRadius(18)
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(active ? Theme.accent : Theme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
