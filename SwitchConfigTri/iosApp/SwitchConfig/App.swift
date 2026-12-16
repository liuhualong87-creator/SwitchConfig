import SwiftUI
import SharedCore

@main
struct SwitchConfigApp: App {
    @StateObject private var app = AppState()

    init() {
        Theme.configureAppearance()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .preferredColorScheme(.dark)
                .background(Theme.bg.ignoresSafeArea())
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    private enum Keys {
        static let lang = "sc.lang"
        static let expert = "sc.expertMode"
        static let fast = "sc.fastTimeout"
        static let display = "sc.displayTimeout"
        static let keygen = "sc.keygenTimeout"
        static let save = "sc.saveTimeout"
        static let diffBeforeDeploy = "sc.diffBeforeDeploy"
        static let autoReconnect = "sc.autoReconnect"
        static let keepalive = "sc.keepaliveEnabled"
        static let operatorName = "sc.operator"
        static let autoVerify = "sc.autoVerify"
        static let activeDevice = "sc.activeDeviceId"
    }

    @Published var lang: String {
        didSet { defaults.set(lang, forKey: Keys.lang) }
    }

    @Published var expertMode: Bool {
        didSet { defaults.set(expertMode, forKey: Keys.expert) }
    }

    @Published var fastTimeout: Int {
        didSet { defaults.set(fastTimeout, forKey: Keys.fast) }
    }

    @Published var displayTimeout: Int {
        didSet { defaults.set(displayTimeout, forKey: Keys.display) }
    }

    @Published var keygenTimeout: Int {
        didSet { defaults.set(keygenTimeout, forKey: Keys.keygen) }
    }

    @Published var saveTimeout: Int {
        didSet { defaults.set(saveTimeout, forKey: Keys.save) }
    }

    @Published var diffBeforeDeploy: Bool {
        didSet { defaults.set(diffBeforeDeploy, forKey: Keys.diffBeforeDeploy) }
    }

    @Published var autoReconnect: Bool {
        didSet { defaults.set(autoReconnect, forKey: Keys.autoReconnect) }
    }

    @Published var keepaliveEnabled: Bool {
        didSet { defaults.set(keepaliveEnabled, forKey: Keys.keepalive) }
    }

    @Published var operatorName: String {
        didSet { defaults.set(operatorName, forKey: Keys.operatorName) }
    }

    @Published var autoVerify: Bool {
        didSet { defaults.set(autoVerify, forKey: Keys.autoVerify) }
    }

    @Published var activeDeviceId: Int64 {
        didSet { defaults.set(activeDeviceId, forKey: Keys.activeDevice) }
    }

    @Published var selectedTab: Int = 0

    @Published var detectedModel: DeviceModel?
    @Published var detectedVersion: String = ""

    @Published private(set) var toastMessage: String?

    let db = Database.shared
    private let defaults = UserDefaults.standard
    private var toastToken = UUID()

    init() {
        let d = UserDefaults.standard
        lang = d.string(forKey: Keys.lang) ?? "zh"
        expertMode = d.bool(forKey: Keys.expert)
        fastTimeout = (d.object(forKey: Keys.fast) as? Int) ?? 2000
        displayTimeout = (d.object(forKey: Keys.display) as? Int) ?? 30000
        keygenTimeout = (d.object(forKey: Keys.keygen) as? Int) ?? 60000
        saveTimeout = (d.object(forKey: Keys.save) as? Int) ?? 15000
        diffBeforeDeploy = d.object(forKey: Keys.diffBeforeDeploy) as? Bool ?? true
        autoReconnect = d.object(forKey: Keys.autoReconnect) as? Bool ?? true
        keepaliveEnabled = d.object(forKey: Keys.keepalive) as? Bool ?? false
        operatorName = d.string(forKey: Keys.operatorName) ?? "engineer"
        autoVerify = d.object(forKey: Keys.autoVerify) as? Bool ?? true
        activeDeviceId = Int64(d.object(forKey: Keys.activeDevice) as? Int ?? 0)
        ConsoleSession.shared.bind(self)
        BleCentral.shared.activate()
    }

    func detectModel() async {
        guard ConsoleSession.shared.connected else { return }
        let result = await ConsoleSession.shared.runCommand("display version",
                                                            timeoutMs: Int32(displayTimeout))
        guard result.success else { return }
        let info = Vrp.shared.parseVersionInfo(raw: result.output)
        if info.model.isEmpty { return }
        detectedModel = Templates.shared.matchDeviceModel(series: info.model)
        detectedVersion = info.version
    }

    func t(_ key: String) -> String {
        I18n.shared.t(lang: lang, key: key)
    }

    func tf(_ key: String, _ args: [String]) -> String {
        I18n.shared.tf(lang: lang, key: key, args: args)
    }

    func errorLabel(_ code: String) -> String {
        I18n.shared.errorLabel(lang: lang, code: code)
    }

    func auditLabel(_ type: String) -> String {
        let key = "audit." + type
        let value = t(key)
        return value == key ? type : value
    }

    func showToast(_ message: String) {
        let token = UUID()
        toastToken = token
        toastMessage = message
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard let self, self.toastToken == token else { return }
            self.toastMessage = nil
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var app: AppState
    @State private var tab = 0

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            TabView(selection: Binding(
                get: { app.selectedTab },
                set: { app.selectedTab = $0 }
            )) {
                HomeView()
                    .tabItem { Label(app.t("home.title"), systemImage: "house") }
                    .tag(0)
                TerminalView()
                    .tabItem { Label(app.t("term.title"), systemImage: "terminal") }
                    .tag(1)
                ConfigView()
                    .tabItem { Label(app.t("config.title"), systemImage: "slider.horizontal.3") }
                    .tag(2)
                TemplatesView()
                    .tabItem { Label(app.t("tpl.title"), systemImage: "doc.text") }
                    .tag(3)
                BackupView()
                    .tabItem { Label(app.t("bak.title"), systemImage: "externaldrive") }
                    .tag(4)
                MoreView()
                    .tabItem { Label(app.t("home.settings"), systemImage: "ellipsis.circle") }
                    .tag(5)
            }
            .tint(Theme.accent)
            // Build marker: V2 six-tab layout (backup + more). If the phone still
            // shows five tabs after install, the compiled binary is stale.
            .accessibilityIdentifier("RootTabView.V2.6tabs")
        }
        .overlay(alignment: .bottom) {
            if let message = app.toastMessage {
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Theme.text)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.card.opacity(0.98))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Theme.borderStrong, lineWidth: 1)
                    )
                    .cornerRadius(10)
                    .padding(.bottom, 74)
                    .padding(.horizontal, 24)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: app.toastMessage)
    }
}
