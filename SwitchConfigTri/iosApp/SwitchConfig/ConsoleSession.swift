import Foundation
import SharedCore

struct ConsoleResult {
    var command: String
    var success: Bool
    var output: String
    var elapsedMs: Int
    var pages: Int
    var error: String
}

struct TaskProgress {
    var index: Int
    var total: Int
    var command: String
    var state: String
    var detail: String
}

struct VerifyReport {
    var items: [CheckItem]
    var summary: VerifySummary
    var rawAll: String
}

private enum ExpectOutcome {
    case matched
    case done
    case timeout
    case stopped
    case disconnected
    case login
}

private enum PromptOutcome {
    case ok
    case timeout
    case stopped
    case notConnected
    case login
}

@MainActor
final class ConsoleSession: ObservableObject {
    static let shared = ConsoleSession()

    @Published private(set) var rawLog = ""
    @Published private(set) var connected = false
    @Published private(set) var busy = false
    @Published private(set) var state = "idle"
    @Published private(set) var pagingCount = 0
    @Published private(set) var authPrompt = ""
    @Published private(set) var deviceName = ""
    @Published private(set) var deviceId: UUID?
    @Published private(set) var lastOutput = ""
    @Published private(set) var loginFailures = 0
    @Published private(set) var notice: String?

    private weak var appState: AppState?
    private weak var transport: BleCentral?

    private var buffer = ""
    private var stopped = false
    private var paused = false
    private var handledMore = 0
    private var expectScanPos = 0
    private var loginInFlight = false

    private let maxLog = 400_000
    private let keepLog = 260_000

    private init() {}

    var loginLocked: Bool {
        loginFailures >= 3
    }

    func bind(_ app: AppState) {
        appState = app
        let ble = BleCentral.shared
        transport = ble
        ble.onData = { [weak self] text in
            self?.handleData(text)
        }
        ble.onConnectionChange = { [weak self] connected, name in
            self?.handleConnection(connected, name: name)
        }
    }

    func isBusy() -> Bool {
        busy
    }

    private func sleep(_ ms: Int) async {
        try? await Task.sleep(nanoseconds: UInt64(max(0, ms)) * 1_000_000)
    }

    private func handleConnection(_ isConnected: Bool, name: String) {
        connected = isConnected
        if isConnected {
            deviceName = name
            notice = nil
            state = "connected"
            systemLine("BLE connected: \(name)")
        } else {
            state = "disconnected"
            systemLine("BLE disconnected")
            notice = appState?.t("term.disconnectedHint")
            loginInFlight = false
        }
    }

    private func handleData(_ text: String) {
        guard !text.isEmpty else { return }
        buffer += text
        appendLog(text)
        if buffer.count > 30000 && !busy {
            buffer = String(buffer.suffix(8000))
        }
        if !loginInFlight {
            let tail = String(buffer.suffix(240))
            if Vrp.shared.looksLikeAuthPrompt(text: tail) && !Vrp.shared.hasPromptAtEnd(text: tail) {
                let kind = Vrp.shared.authKind(text: tail)
                if !kind.isEmpty {
                    authPrompt = kind
                }
            }
        }
    }

    private func appendLog(_ text: String) {
        guard !text.isEmpty else { return }
        rawLog += text
        if rawLog.count > maxLog {
            rawLog = String(rawLog.suffix(keepLog))
        }
    }

    private func systemLine(_ text: String) {
        // Mask secrets centrally so any system message (including expect-send
        // content that may carry a password) never leaks plaintext into the log.
        appendLog("\n[\(Vrp.shared.maskSecrets(text: text))]\n")
    }

    func clearLog() {
        rawLog = ""
    }

    func dismissAuthPrompt() {
        authPrompt = ""
    }

    // MARK: - Connection

    func connect(device: BleDevice) async throws {
        rawLog = ""
        buffer = ""
        authPrompt = ""
        loginFailures = 0
        notice = nil
        deviceId = device.id
        deviceName = device.name
        try await transport?.connect(device)
        connected = true
        if let welcome = appState?.t("term.welcome"), !welcome.isEmpty {
            appendLog(welcome + "\n")
        }
        systemLine("Connected \(device.name)")
        do {
            try await sendText("\r")
        } catch {
            systemLine("Wake failed")
        }
        await sleep(1500)
    }

    func reconnect() async -> Bool {
        guard deviceId != nil else { return false }
        do {
            rawLog = ""
            buffer = ""
            authPrompt = ""
            loginFailures = 0
            try await transport?.reconnect()
            connected = true
            notice = appState?.t("term.stateUncertain")
            systemLine("Reconnected. Verify state with display current-configuration")
            try? await sendText("\r")
            await sleep(1200)
            return true
        } catch {
            connected = false
            systemLine("Reconnect failed")
            return false
        }
    }

    func disconnect() {
        transport?.disconnect()
        connected = false
    }

    private func sendText(_ text: String) async throws {
        guard let transport else { throw BleError.notConnected }
        try await transport.write(text)
    }

    // MARK: - Login

    func login(username: String, password: String, kind: String) async -> Bool {
        guard connected else { return false }
        guard !loginLocked else { return false }
        loginInFlight = true
        defer { loginInFlight = false }
        systemLine("Login (\(kind.isEmpty ? "password" : kind))")
        do {
            if kind == "aaa" {
                try await sendText(username + "\r")
                for _ in 0..<10 {
                    await sleep(250)
                    let mid = String(buffer.suffix(160)).lowercased()
                    if mid.contains("password:") { break }
                }
                try await sendText(password + "\r")
            } else {
                try await sendText(password + "\r")
            }
            await sleep(1600)
            if Vrp.shared.hasPromptAtEnd(text: buffer) {
                authPrompt = ""
                loginFailures = 0
                systemLine("Login submitted")
                return true
            }
            let tail = String(buffer.suffix(200))
            if Vrp.shared.looksLikeAuthPrompt(text: tail) {
                authPrompt = Vrp.shared.authKind(text: tail)
                loginFailures += 1
                return false
            }
            authPrompt = ""
            systemLine("Login submitted")
            return true
        } catch {
            loginFailures += 1
            return false
        }
    }

    // MARK: - Command execution

    func timeoutForCommand(_ command: String) -> Int32 {
        let fast = Int32(appState?.fastTimeout ?? 2000)
        let display = Int32(appState?.displayTimeout ?? 30000)
        let keygen = Int32(appState?.keygenTimeout ?? 60000)
        let lower = command.lowercased()
        if lower.hasPrefix("display ") || lower.hasPrefix("ping ") || lower.hasPrefix("tracert ") {
            return display
        }
        if lower.hasPrefix("rsa local-key-pair create") {
            return keygen
        }
        if lower == "save" {
            return max(fast, 15000)
        }
        return fast
    }

    private func whitelistGate(_ command: String) -> ConsoleResult? {
        let expert = appState?.expertMode ?? false
        let check = Whitelist.shared.check(command: command, expertMode: expert)
        if check.allowed { return nil }
        systemLine("Blocked by whitelist: \(command)")
        return ConsoleResult(command: command, success: false, output: "",
                             elapsedMs: 0, pages: 0, error: "whitelist")
    }

    func runCommand(_ command: String, timeoutMs: Int32) async -> ConsoleResult {
        let cmd = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else {
            return failure(cmd, error: "empty", start: Date())
        }
        guard connected else {
            return failure(cmd, error: "notConnected", start: Date())
        }
        guard !loginLocked else {
            return failure(cmd, error: "login", start: Date())
        }
        guard authPrompt.isEmpty else {
            return failure(cmd, error: "login", start: Date())
        }
        guard !isBusy() else {
            return failure(cmd, error: "busy", start: Date())
        }
        if let blocked = whitelistGate(cmd) {
            return blocked
        }
        busy = true
        stopped = false
        state = "running"
        defer {
            busy = false
            state = "idle"
        }
        return await executeStep(command: cmd, expects: [], timeoutMs: timeoutMs)
    }

    func runSteps(_ steps: [CommandStep], stepMode: Bool,
                  onProgress: (TaskProgress) -> Void) async -> [ConsoleResult] {
        guard !steps.isEmpty else { return [] }
        guard connected else {
            return [failure("", error: "notConnected", start: Date())]
        }
        guard authPrompt.isEmpty else {
            return [failure("", error: "login", start: Date())]
        }
        guard !isBusy() else {
            return [failure("", error: "busy", start: Date())]
        }
        var results: [ConsoleResult] = []
        busy = true
        stopped = false
        paused = false
        state = "running"
        var aborted = false
        if steps[0].command == "system-view" {
            await softReturn()
        }
        for (index, step) in steps.enumerated() {
            if stopped {
                aborted = true
                break
            }
            onProgress(TaskProgress(index: index, total: steps.count,
                                    command: step.command, state: "running", detail: ""))
            let outcome: ConsoleResult
            if let blocked = whitelistGate(step.command) {
                outcome = blocked
            } else {
                outcome = await executeStep(command: step.command,
                                            expects: step.expects,
                                            timeoutMs: step.timeoutMs)
            }
            results.append(outcome)
            let detail = outcome.success ? "" : outcome.error
            onProgress(TaskProgress(index: index, total: steps.count,
                                    command: step.command,
                                    state: outcome.success ? "success" : "failed",
                                    detail: detail))
            if !outcome.success {
                aborted = true
                break
            }
            if stepMode && index < steps.count - 1 {
                onProgress(TaskProgress(index: index, total: steps.count,
                                        command: "", state: "paused", detail: ""))
                paused = true
                while paused && !stopped {
                    await sleep(100)
                }
                if stopped {
                    aborted = true
                    break
                }
            }
        }
        busy = false
        paused = false
        state = aborted ? "stopped" : "idle"
        return results
    }

    func continueTask() {
        paused = false
    }

    func requestStop() {
        stopped = true
        paused = false
    }

    private func softReturn() async {
        guard connected else { return }
        let prompt = Vrp.shared.lastNonEmptyLine(text: buffer)
        if prompt.isEmpty || !prompt.hasPrefix("[") { return }
        buffer = ""
        do {
            try await sendText("return\r\n")
        } catch {
            return
        }
        let deadline = Date().addingTimeInterval(1.5)
        while Date() < deadline {
            if Vrp.shared.hasPromptAtEnd(text: buffer) { return }
            await sleep(80)
        }
    }

    private func executeStep(command: String, expects: [ExpectRule],
                             timeoutMs: Int32) async -> ConsoleResult {
        let start = Date()
        buffer = ""
        handledMore = 0
        expectScanPos = 0
        pagingCount = 0
        let expert = appState?.expertMode ?? false
        let masked = Vrp.shared.maskSecrets(text: command)
        systemLine(expert ? "Expert: \(masked)" : "$ \(masked)")
        do {
            try await sendText(command + "\r\n")
        } catch {
            return failure(command, error: "write", start: start)
        }
        let deadline = start.addingTimeInterval(Double(timeoutMs) / 1000.0)
        if !expects.isEmpty {
            for rule in expects {
                let outcome = await waitForExpect(rule, deadline: deadline)
                switch outcome {
                case .timeout:
                    return failure(command, error: "timeout", start: start)
                case .stopped:
                    return failure(command, error: "stopped", start: start)
                case .disconnected:
                    return failure(command, error: "notConnected", start: start)
                case .login:
                    return failure(command, error: "login", start: start)
                case .done:
                    return evaluate(command, start: start)
                case .matched:
                    continue
                }
            }
        }
        let outcome = await waitForPrompt(deadline: deadline)
        switch outcome {
        case .ok:
            return evaluate(command, start: start)
        case .timeout:
            return failure(command, error: "timeout", start: start)
        case .stopped:
            return failure(command, error: "stopped", start: start)
        case .notConnected:
            return failure(command, error: "notConnected", start: start)
        case .login:
            return failure(command, error: "login", start: start)
        }
    }

    private func evaluate(_ command: String, start: Date) -> ConsoleResult {
        lastOutput = buffer
        var result = ConsoleResult(command: command, success: true, output: buffer,
                                   elapsedMs: elapsed(start), pages: pagingCount, error: "")
        if !Vrp.shared.detectVrpError(raw: buffer).isEmpty {
            result.success = false
            result.error = "vrpError"
        }
        return result
    }

    private func failure(_ command: String, error: String, start: Date) -> ConsoleResult {
        ConsoleResult(command: command, success: false, output: "", elapsedMs: elapsed(start),
                      pages: pagingCount, error: error)
    }

    private func elapsed(_ start: Date) -> Int {
        Int(Date().timeIntervalSince(start) * 1000)
    }

    private func waitForPrompt(deadline: Date) async -> PromptOutcome {
        while Date() < deadline {
            if stopped { return .stopped }
            if !connected { return .notConnected }
            if !authPrompt.isEmpty { return .login }
            await handlePaging()
            if Vrp.shared.hasPromptAtEnd(text: buffer) { return .ok }
            await sleep(80)
        }
        return .timeout
    }

    private func waitForExpect(_ rule: ExpectRule, deadline: Date) async -> ExpectOutcome {
        while Date() < deadline {
            if stopped { return .stopped }
            if !connected { return .disconnected }
            if !authPrompt.isEmpty { return .login }
            await handlePaging()
            let tail = expectTail()
            if matches(pattern: rule.match, text: tail) {
                expectScanPos = buffer.count
                if !rule.send.isEmpty {
                    let shown = rule.send.trimmingCharacters(in: .whitespacesAndNewlines)
                    systemLine("expect matched, input: \(shown)")
                    do {
                        try await sendText(rule.send)
                    } catch {
                        return .disconnected
                    }
                    await sleep(250)
                }
                return .matched
            }
            if Vrp.shared.hasPromptAtEnd(text: buffer) { return .done }
            await sleep(80)
        }
        return .timeout
    }

    private func expectTail() -> String {
        let total = buffer.count
        let start = min(max(0, expectScanPos), total)
        return String(buffer.suffix(total - start))
    }

    private func matches(pattern: String, text: String) -> Bool {
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            return regex.firstMatch(in: text, options: [], range: range) != nil
        }
        return text.range(of: pattern, options: .caseInsensitive) != nil
    }

    private func handlePaging() async {
        guard Vrp.shared.hasMoreMarker(text: buffer) else { return }
        let seen = Int(Vrp.shared.countMoreMarkers(text: buffer))
        guard seen > handledMore else { return }
        handledMore = seen
        pagingCount += 1
        do {
            try await sendText(" ")
        } catch {
            return
        }
        await sleep(120)
    }
}

@MainActor
enum Verifier {
    static func verifyBaseline(session: ConsoleSession, app: AppState, vlanId: Int32,
                               aclNumber: Int32, displayTimeout: Int32,
                               onStep: (String, Int, Int) -> Void) async -> VerifyReport {
        let total = aclNumber > 0 ? 5 : 2
        onStep(app.t("verify.vlan"), 1, total)
        let vlanResult = await session.runCommand("display vlan", timeoutMs: displayTimeout)

        onStep(app.t("verify.vlanif"), 2, total)
        let vlanifResult = await session.runCommand("display interface Vlanif\(vlanId)",
                                                    timeoutMs: displayTimeout)

        var sshOutcome: CommandOutcome?
        var vtyOutcome: CommandOutcome?
        var aclOutcome: CommandOutcome?
        if aclNumber > 0 {
            onStep(app.t("verify.ssh"), 3, total)
            let sshResult = await session.runCommand("display ssh server status", timeoutMs: displayTimeout)
            sshOutcome = outcome(from: sshResult)

            onStep(app.t("verify.vty"), 4, total)
            let vtyResult = await session.runCommand("display user-interface vty 0 4", timeoutMs: displayTimeout)
            vtyOutcome = outcome(from: vtyResult)

            onStep(app.t("verify.acl"), 5, total)
            let aclResult = await session.runCommand("display acl \(aclNumber)", timeoutMs: displayTimeout)
            aclOutcome = outcome(from: aclResult)
        }

        let items = Validator.shared.validate(
            vlanId: vlanId,
            aclNumber: aclNumber,
            vlanOutcome: outcome(from: vlanResult),
            vlanifOutcome: outcome(from: vlanifResult),
            sshOutcome: sshOutcome,
            vtyOutcome: vtyOutcome,
            aclOutcome: aclOutcome
        )
        let summary = Validator.shared.summary(items: items)
        let raw = Validator.shared.rawAll(items: items)
        return VerifyReport(items: items, summary: summary, rawAll: raw)
    }

    static func outcome(from result: ConsoleResult) -> CommandOutcome {
        CommandOutcome(success: result.success, output: result.output,
                       errorCode: result.error, errorText: "")
    }

    static func summaryText(app: AppState, summary: VerifySummary) -> String {
        Validator.shared.summaryText(lang: app.lang, summary: summary)
    }

    static func statusText(app: AppState, status: String) -> String {
        Validator.shared.statusText(lang: app.lang, status: status)
    }
}
