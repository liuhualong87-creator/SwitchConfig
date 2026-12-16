import SwiftUI
import SharedCore

@MainActor
struct AssetView: View {
    @EnvironmentObject private var app: AppState

    @State private var assets: [AssetRecord] = []
    @State private var licenses: [LicenseRecord] = []
    @State private var name = ""
    @State private var model = ""
    @State private var serial = ""
    @State private var warranty = ""
    @State private var remark = ""

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            Field(label: app.t("asset.name"), placeholder: "S5720-28X", text: $name,
                                  required: true)
                            Field(label: app.t("asset.model"), placeholder: "S5720-28X-SI-AC", text: $model)
                            Field(label: app.t("asset.serial"), placeholder: "2102351XXX", text: $serial)
                            Field(label: app.t("asset.warranty"), placeholder: "2027-12-31",
                                  text: $warranty)
                            Field(label: app.t("common.note"), placeholder: app.t("common.optional"),
                                  text: $remark)
                            PrimaryButton(label: app.t("common.add"), tone: .primary,
                                          active: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
                                addAsset()
                            }
                        }
                    }
                    SectionTitle(text: app.t("asset.ledger"), hint: "\(assets.count)")
                    if assets.isEmpty {
                        Card { EmptyState(text: app.t("asset.empty"), glyph: "▦") }
                    } else {
                        ForEach(assets) { asset in
                            Card {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(asset.name + (asset.model.isEmpty ? "" : " · " + asset.model))
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(Theme.text)
                                        Text((asset.serialNo.isEmpty ? "-" : asset.serialNo) + " · "
                                             + (asset.warranty.isEmpty ? "-" : asset.warranty))
                                            .font(.system(size: 9))
                                            .foregroundColor(Theme.textFaint)
                                    }
                                    Spacer()
                                    Button(app.t("common.delete")) {
                                        try? app.db.deleteAsset(id: asset.id)
                                        load()
                                    }
                                    .font(.system(size: 10))
                                    .foregroundColor(Theme.danger)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    SectionTitle(text: app.t("asset.licenses"), hint: "\(licenses.count)")
                    if licenses.isEmpty {
                        Card { EmptyState(text: app.t("asset.noLicense"), glyph: "◎") }
                    } else {
                        ForEach(licenses) { lic in
                            Card {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(lic.deviceName.isEmpty ? app.t("bak.noDevice") : lic.deviceName)
                                        .font(.system(size: 12))
                                        .foregroundColor(Theme.text)
                                    Text(app.t("ins.licenseTotal") + " \(lic.total) · "
                                         + app.t("ins.licenseExpired") + " \(lic.expired) · "
                                         + app.t("ins.licenseExpiring") + " \(lic.expiring)")
                                        .font(.system(size: 9))
                                        .foregroundColor(Theme.textFaint)
                                    if !lic.notes.isEmpty {
                                        Text(lic.notes)
                                            .font(.system(size: 9))
                                            .foregroundColor(Theme.textFaint)
                                            .lineLimit(2)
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
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { load() }
    }

    private func load() {
        assets = (try? app.db.listAssets()) ?? []
        licenses = (try? app.db.listLicenses()) ?? []
    }

    private func addAsset() {
        do {
            _ = try app.db.addAsset(name: name.trimmingCharacters(in: .whitespaces),
                                    model: model.trimmingCharacters(in: .whitespaces),
                                    serialNo: serial.trimmingCharacters(in: .whitespaces),
                                    warranty: warranty.trimmingCharacters(in: .whitespaces),
                                    remark: remark.trimmingCharacters(in: .whitespaces))
            name = ""
            model = ""
            serial = ""
            warranty = ""
            remark = ""
            load()
        } catch {
            app.showToast(app.t("common.operationFailed"))
        }
    }
}
