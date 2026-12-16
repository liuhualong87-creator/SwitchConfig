import SwiftUI
import SharedCore

struct PageHeader: View {
    @EnvironmentObject private var app: AppState
    let title: String
    let subtitle: String
    var connected: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textFaint)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Circle()
                    .fill(connected ? Theme.ok : Theme.textFaint)
                    .frame(width: 7, height: 7)
                Text(connected ? app.t("common.connected") : app.t("common.disconnected"))
                    .font(.system(size: 11))
                    .foregroundColor(connected ? Theme.ok : Theme.textFaint)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(connected ? Theme.okTint : Theme.cardAlt)
            .cornerRadius(999)
            .overlay(
                Capsule().stroke(connected ? Theme.ok.opacity(0.4) : Theme.border, lineWidth: 1)
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity)
    }
}

struct DangerDialog: View {
    @EnvironmentObject private var app: AppState
    let title: String
    let message: String
    var requireNote = true
    var confirmLabel: String = ""
    var cancelLabel: String = ""
    let onConfirm: (String) -> Void
    let onCancel: () -> Void

    @State private var note = ""

    var body: some View {
        ZStack {
            Theme.overlay
                .ignoresSafeArea()
                .onTapGesture { onCancel() }
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("!")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Theme.danger)
                        .frame(width: 24, height: 24)
                        .background(Theme.dangerTint)
                        .cornerRadius(12)
                    Text(title.isEmpty ? app.t("common.confirmTitle") : title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(Theme.text)
                    Spacer()
                }

                ScrollView {
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textSub)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 150)

                if requireNote {
                    TextField(app.t("common.notePlaceholder"), text: $note)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.text)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(Theme.cardAlt)
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Theme.borderStrong, lineWidth: 1)
                        )
                        .onChange(of: note) { newValue in
                            if newValue.count > 200 {
                                note = String(newValue.prefix(200))
                            }
                        }
                }

                HStack(spacing: 10) {
                    Button(action: onCancel) {
                        Text(cancelLabel.isEmpty ? app.t("common.cancel") : cancelLabel)
                            .font(.system(size: 15))
                            .foregroundColor(Theme.textSub)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(Theme.cardAlt)
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Theme.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)

                    Button(action: {
                        guard !requireNote || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        onConfirm(note.trimmingCharacters(in: .whitespacesAndNewlines))
                    }) {
                        Text(confirmLabel.isEmpty ? app.t("common.confirm") : confirmLabel)
                            .font(.system(size: 15))
                            .foregroundColor(Color(hex: 0xFEE2E2))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(requireNote && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        ? Color(hex: 0x4C1D1D) : Color(hex: 0xB91C1C))
                            .cornerRadius(12)
                    }
                    .buttonStyle(.plain)
                    .disabled(requireNote && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(20)
            .frame(maxWidth: 520)
            .background(Theme.card)
            .cornerRadius(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Theme.borderStrong, lineWidth: 1)
            )
            .padding(.horizontal, 20)
        }
    }
}

struct TaskOverlay: View {
    @EnvironmentObject private var app: AppState
    let title: String
    let statusText: String
    let percent: Double
    let logText: String
    let running: Bool
    let paused: Bool
    let finished: Bool
    var showStop = true
    var onStop: () -> Void
    var onContinue: () -> Void
    var onClose: () -> Void

    var body: some View {
        ZStack {
            Theme.overlay.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(Theme.text)
                        Text(statusText)
                            .font(.system(size: 11))
                            .foregroundColor(Theme.textSub)
                    }
                    Spacer()
                    if finished {
                        Button(action: onClose) {
                            Text(app.t("common.close"))
                                .font(.system(size: 13))
                                .foregroundColor(Theme.textSub)
                                .padding(.horizontal, 12)
                                .frame(height: 34)
                                .background(Theme.cardAlt)
                                .cornerRadius(12)
                        }
                        .buttonStyle(.plain)
                    }
                }

                ProgressView(value: min(max(percent, 0), 100), total: 100)
                    .progressViewStyle(.linear)
                    .tint(finished ? Theme.ok : Theme.accent)

                ScrollView {
                    Text(logText.isEmpty ? app.t("term.noLog") : logText)
                        .font(Theme.mono)
                        .foregroundColor(logText.isEmpty ? Theme.textFaint : Color(hex: 0xB8D9D2))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .frame(height: 210)
                .background(Theme.terminalBg)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Theme.border, lineWidth: 1)
                )

                HStack(spacing: 10) {
                    if paused && !finished {
                        PrimaryButton(label: app.t("common.start"), tone: .accent) {
                            onContinue()
                        }
                    }
                    if (running || paused) && !finished && showStop {
                        PrimaryButton(label: app.t("common.stop"), tone: .danger) {
                            onStop()
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: 640)
            .background(Theme.card)
            .cornerRadius(18)
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Theme.borderStrong, lineWidth: 1)
            )
            .padding(.horizontal, 16)
        }
    }
}

struct CommandPreview: View {
    @EnvironmentObject private var app: AppState
    let title: String
    var hint: String = ""
    let text: String
    var height: CGFloat = 160

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title.isEmpty ? app.t("config.preview") : title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.textSub)
                Spacer()
                if !hint.isEmpty {
                    Text(hint)
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }
            }
            ScrollView([.vertical, .horizontal]) {
                Text(text.isEmpty ? app.t("config.noCommands") : text)
                    .font(Theme.mono)
                    .foregroundColor(text.isEmpty ? Theme.textFaint : Color(hex: 0xBFE3DC))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .frame(height: height)
            .background(Theme.terminalBg)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Theme.border, lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct VerifyResultsPanel: View {
    @EnvironmentObject private var app: AppState
    let items: [CheckItem]
    let summaryText: String
    var loading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(app.t("config.validate"))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.textSub)
                Spacer()
                if loading {
                    ProgressView()
                        .tint(Theme.accent)
                }
            }
            if !summaryText.isEmpty {
                Text(summaryText)
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSub)
            }
            ForEach(items, id: \.key) { item in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(Verifier.statusText(app: app, status: item.status))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(statusColor(item.status))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(statusColor(item.status).opacity(0.16))
                            .cornerRadius(4)
                        Text(app.t("verify.\(item.key)"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Theme.text)
                        Spacer()
                    }
                    Text(app.tf(item.detailKey, item.detailArgs))
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSub)
                        .fixedSize(horizontal: false, vertical: true)
                    if !item.raw.isEmpty {
                        Text(item.raw)
                            .font(Theme.monoSmall)
                            .foregroundColor(Theme.textFaint)
                            .lineLimit(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(Theme.cardAlt)
                            .cornerRadius(8)
                    }
                }
                .padding(.vertical, 7)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Theme.border).frame(height: 1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusColor(_ status: String) -> Color {
        switch status {
        case "pass": return Theme.ok
        case "warn": return Theme.warn
        case "fail": return Theme.danger
        default: return Theme.textFaint
        }
    }
}

struct KeyValueRow: View {
    let label: String
    let value: String
    var valueColor: Color = Theme.text

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(Theme.textFaint)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 11))
                .foregroundColor(valueColor)
                .multilineTextAlignment(.trailing)
        }
    }
}
