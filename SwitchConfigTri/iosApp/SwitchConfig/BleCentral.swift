import Foundation
import CoreBluetooth
import UIKit
import Combine

struct BleDevice: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
    var manufacturer: String
    var supportsNUS: Bool
}

enum BleError: Error {
    case unauthorized
    case poweredOff
    case unsupported
    case deviceNotFound
    case timeout
    case nusNotFound
    case connectFailed
    case notConnected
    case writeFailed
    case cancelled
}

private enum NusUUID {
    static let service = CBUUID(string: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
    static let tx = CBUUID(string: "6E400002-B5A3-F393-E0A9-E50E24DCCA9E")
    static let rx = CBUUID(string: "6E400003-B5A3-F393-E0A9-E50E24DCCA9E")
}

// BCL21-BLE / generic FFE0 transparent serial: FFE1 is write+notify on ONE characteristic.
private enum FfeUUID {
    static let service = CBUUID(string: "0000FFE0-0000-1000-8000-00805F9B34FB")
    static let char = CBUUID(string: "0000FFE1-0000-1000-8000-00805F9B34FB")
}

@MainActor
final class BleCentral: NSObject, ObservableObject {
    static let shared = BleCentral()

    @Published private(set) var state: CBManagerState = .unknown
    @Published private(set) var devices: [BleDevice] = []
    @Published private(set) var scanning = false
    @Published private(set) var connected = false
    @Published private(set) var connectedName: String?
    @Published private(set) var connectedId: UUID?
    @Published private(set) var connectedManufacturer: String = ""
    @Published private(set) var connectedProfile: String = "NUS"
    @Published private(set) var lastError: BleError?

    var onData: (@MainActor (String) -> Void)?
    var onConnectionChange: (@MainActor (Bool, String) -> Void)?

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var txCharacteristic: CBCharacteristic?
    private var rxCharacteristic: CBCharacteristic?
    private var writeType: CBCharacteristicWriteType = .withoutResponse
    private var chunkSize = 180
    private var pendingServiceDiscovery = 0
    private var discovered: [UUID: CBPeripheral] = [:]
    private var pendingContinuation: CheckedContinuation<Void, Error>?
    private var connectTimeoutTask: Task<Void, Never>?
    private var pendingWriteContinuation: CheckedContinuation<Void, Error>?
    // Serializes GATT writes so a second write cannot overwrite the first
    // write's pendingWriteContinuation while it is still in flight.
    private var writeQueue: Task<Void, Error>? = nil
    private var backgroundObserver: NSObjectProtocol?
    private var lastConnectionId: UUID?
    private var lastConnectionName = ""
    private var lastConnectionManufacturer = ""

    private override init() {
        super.init()
    }

    func activate() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main, options: [
            CBCentralManagerOptionShowPowerAlertKey: true
        ])
        backgroundObserver = NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
    }

    func deactivate() {
        if let observer = backgroundObserver {
            NotificationCenter.default.removeObserver(observer)
            backgroundObserver = nil
        }
        central?.delegate = nil
        central = nil
    }

    @objc private func handleEnterBackground() {
        stopScan()
    }

    var stateMessageKey: String {
        switch state {
        case .poweredOn: return "common.enabled"
        case .unauthorized: return "ble.permissionDenied"
        case .poweredOff: return "common.disabled"
        case .unsupported: return "err.ble"
        case .resetting: return "common.loading"
        default: return "ble.permissionHint"
        }
    }

    var stateError: BleError {
        switch state {
        case .unauthorized: return .unauthorized
        case .poweredOff: return .poweredOff
        case .unsupported: return .unsupported
        default: return .connectFailed
        }
    }

    @discardableResult
    func startScan(clear: Bool = true) -> Bool {
        activate()
        guard state == .poweredOn else {
            lastError = stateError
            return false
        }
        if clear {
            devices.removeAll()
            discovered.removeAll()
        }
        lastError = nil
        central?.scanForPeripherals(withServices: nil, options: [
            CBCentralManagerScanOptionAllowDuplicatesKey: true
        ])
        scanning = true
        return true
    }

    func stopScan() {
        central?.stopScan()
        scanning = false
    }

    func connect(_ device: BleDevice, timeoutSeconds: TimeInterval = 15) async throws {
        try await connect(identifier: device.id, name: device.name,
                          manufacturer: device.manufacturer, timeoutSeconds: timeoutSeconds)
    }

    func connect(identifier: UUID, name: String, manufacturer: String = "",
                 timeoutSeconds: TimeInterval = 15) async throws {
        activate()
        guard state == .poweredOn else { throw stateError }
        if scanning { stopScan() }

        let target = discovered[identifier]
            ?? central?.retrievePeripherals(withIdentifiers: [identifier]).first
        guard let target else { throw BleError.deviceNotFound }

        if connected, peripheral?.identifier == identifier {
            connectedName = name
            return
        }
        if let current = peripheral, current.identifier != identifier {
            central?.cancelPeripheralConnection(current)
        }
        cleanupConnection(notify: false)
        cancelPendingConnect()

        let cached = devices.first(where: { $0.id == identifier })
        peripheral = target
        target.delegate = self
        connectedId = identifier
        connectedName = name
        connectedManufacturer = cached?.manufacturer ?? manufacturer
        lastConnectionId = identifier
        lastConnectionName = name
        lastConnectionManufacturer = connectedManufacturer

        lastError = nil
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                pendingContinuation = continuation
                connectTimeoutTask?.cancel()
                connectTimeoutTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(max(1, timeoutSeconds) * 1_000_000_000))
                    guard !Task.isCancelled else { return }
                    self?.failConnect(.timeout)
                }
                central?.connect(target, options: nil)
            }
        } catch {
            if connectedId == identifier && !connected {
                connectedId = nil
                connectedName = nil
            }
            throw error
        }
    }

    func reconnect(timeoutSeconds: TimeInterval = 15) async throws {
        guard let identifier = lastConnectionId ?? connectedId else {
            throw BleError.deviceNotFound
        }
        let name = lastConnectionName.isEmpty ? (connectedName ?? "") : lastConnectionName
        try await connect(identifier: identifier, name: name,
                          manufacturer: lastConnectionManufacturer,
                          timeoutSeconds: timeoutSeconds)
    }

    func disconnect() {
        cancelPendingConnect()
        if let peripheral {
            central?.cancelPeripheralConnection(peripheral)
        }
        let wasConnected = connected
        let name = connectedName ?? ""
        cleanupConnection(notify: false)
        connectedId = nil
        connectedName = nil
        if wasConnected {
            onConnectionChange?(false, name)
        }
    }

    func write(_ text: String) async throws {
        if text.isEmpty { return }
        // Chain onto the previous write so concurrent callers cannot interleave
        // GATT writes (which would clobber pendingWriteContinuation).
        let previous = writeQueue
        let task = Task<Void, Error> {
            _ = try? await previous?.value
            try await writeLocked(text)
        }
        writeQueue = task
        defer {
            if writeQueue === task { writeQueue = nil }
        }
        return try await task.value
    }

    private func writeLocked(_ text: String) async throws {
        guard connected, let peripheral, let tx = txCharacteristic else {
            throw BleError.notConnected
        }
        let data = Data(text.utf8)
        var offset = 0
        while offset < data.count {
            // Re-check connection state each chunk so a mid-write disconnect
            // aborts promptly instead of pushing remaining chunks into a dead link.
            guard connected, let peripheral, let tx = txCharacteristic else {
                throw BleError.notConnected
            }
            let length = min(chunkSize, data.count - offset)
            let chunk = data.subdata(in: offset..<(offset + length))
            if writeType == .withoutResponse {
                peripheral.writeValue(chunk, for: tx, type: .withoutResponse)
                try await Task.sleep(nanoseconds: 12_000_000)
            } else {
                try await writeWithResponse(chunk, peripheral: peripheral, characteristic: tx)
            }
            offset += length
            if offset < data.count {
                try await Task.sleep(nanoseconds: 18_000_000)
            }
        }
    }

    private func writeWithResponse(_ chunk: Data, peripheral: CBPeripheral,
                                   characteristic: CBCharacteristic) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            pendingWriteContinuation = continuation
            peripheral.writeValue(chunk, for: characteristic, type: .withResponse)
        }
    }

    // MARK: - Internal state transitions

    private func handleState(_ newState: CBManagerState) {
        state = newState
        if newState != .poweredOn {
            if scanning {
                central?.stopScan()
                scanning = false
            }
            if pendingContinuation != nil {
                failConnect(stateError)
            }
        }
    }

    private func handleDiscovery(device: BleDevice) {
        if let index = devices.firstIndex(where: { $0.id == device.id }) {
            devices[index] = device
        } else {
            devices.append(device)
        }
        devices.sort { lhs, rhs in
            if lhs.supportsNUS != rhs.supportsNUS { return lhs.supportsNUS && !rhs.supportsNUS }
            return lhs.rssi > rhs.rssi
        }
    }

    private func handleConnected(_ peripheral: CBPeripheral) {
        guard let current = self.peripheral, current.identifier == peripheral.identifier else {
            central?.cancelPeripheralConnection(peripheral)
            return
        }
        // Discover all services so we can fall back to a generic GATT serial
        // profile when the device does not implement Nordic NUS.
        peripheral.discoverServices(nil)
    }

    private func handleServices(_ peripheral: CBPeripheral, hasError: Bool) {
        guard self.peripheral?.identifier == peripheral.identifier else { return }
        if hasError {
            failConnect(.connectFailed)
            return
        }
        let services = peripheral.services ?? []
        guard !services.isEmpty else {
            failConnect(.nusNotFound)
            return
        }
        // Prefer NUS; otherwise discover characteristics of every service.
        if let nus = services.first(where: { $0.uuid == NusUUID.service }) {
            pendingServiceDiscovery = 1
            peripheral.discoverCharacteristics([NusUUID.tx, NusUUID.rx], for: nus)
        } else {
            pendingServiceDiscovery = services.count
            for service in services {
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    private func handleCharacteristics(_ peripheral: CBPeripheral, service: CBService, hasError: Bool) {
        guard self.peripheral?.identifier == peripheral.identifier else { return }
        if hasError { noteServiceDiscoveryFinished(); return }
        guard let characteristics = service.characteristics, !characteristics.isEmpty else {
            noteServiceDiscoveryFinished()
            return
        }
        // Already bound (e.g. NUS service processed first).
        if txCharacteristic != nil && rxCharacteristic != nil { return }

        func isWritable(_ c: CBCharacteristic) -> Bool {
            c.properties.contains(.write) || c.properties.contains(.writeWithoutResponse)
        }
        func isNotifiable(_ c: CBCharacteristic) -> Bool {
            c.properties.contains(.notify) || c.properties.contains(.indicate)
        }

        var tx: CBCharacteristic?
        var rx: CBCharacteristic?
        var profile = "GATT"

        if service.uuid == NusUUID.service,
           let nusTx = characteristics.first(where: { $0.uuid == NusUUID.tx }),
           let nusRx = characteristics.first(where: { $0.uuid == NusUUID.rx }) {
            tx = nusTx
            rx = nusRx
            profile = "NUS"
        } else if let ffe1 = characteristics.first(where: { $0.uuid == FfeUUID.char }),
                  isWritable(ffe1) && isNotifiable(ffe1) {
            // BCL21 / FFE0 transparent serial: ONE characteristic is write+notify.
            tx = ffe1
            rx = ffe1
            profile = "GATT"
        } else if let both = characteristics.first(where: { isWritable($0) && isNotifiable($0) }) {
            // Generic GATT: a single bidirectional characteristic.
            tx = both
            rx = both
            profile = "GATT"
        } else {
            // Generic GATT: separate writable + notifiable characteristics.
            tx = characteristics.first(where: isWritable)
            rx = characteristics.first(where: { isNotifiable($0) && $0.uuid != tx?.uuid })
        }
        guard let tx, let rx else {
            noteServiceDiscoveryFinished()
            return
        }

        txCharacteristic = tx
        rxCharacteristic = rx
        connectedProfile = profile
        print("[BLE][PROFILE] \(profile) TX=\(tx.uuid.uuidString) RX=\(rx.uuid.uuidString)")
        if tx.properties.contains(.writeWithoutResponse) {
            writeType = .withoutResponse
            chunkSize = max(20, min(180, peripheral.maximumWriteValueLength(for: .withoutResponse)))
        } else {
            writeType = .withResponse
            chunkSize = max(20, min(180, peripheral.maximumWriteValueLength(for: .withResponse)))
        }
        peripheral.setNotifyValue(true, for: rx)
        pendingServiceDiscovery = 0
        finishConnect()
    }

    /// Called after each service's characteristics callback; fails once every
    /// discovered service has been examined without finding a usable pair.
    private func noteServiceDiscoveryFinished() {
        guard !connected, pendingServiceDiscovery > 0 else { return }
        pendingServiceDiscovery -= 1
        if pendingServiceDiscovery == 0, txCharacteristic == nil || rxCharacteristic == nil {
            failConnect(.nusNotFound)
        }
    }

    private func handleNotifyState(_ peripheral: CBPeripheral, hasError: Bool) {
        guard hasError else { return }
        if pendingContinuation != nil {
            failConnect(.nusNotFound)
        }
    }

    private func handleIncoming(_ peripheral: CBPeripheral, characteristic: CBCharacteristic, data: Data) {
        guard let rx = rxCharacteristic, characteristic.uuid == rx.uuid else { return }
        let text = String(decoding: data, as: UTF8.self)
        guard !text.isEmpty else { return }
        onData?(text)
    }

    private func finishConnect() {
        connected = true
        connectedId = peripheral?.identifier
        connectedName = connectedName ?? devices.first(where: { $0.id == peripheral?.identifier })?.name
        lastError = nil
        connectTimeoutTask?.cancel()
        connectTimeoutTask = nil
        if let continuation = pendingContinuation {
            pendingContinuation = nil
            continuation.resume(returning: ())
        }
        onConnectionChange?(true, connectedName ?? "")
    }

    private func failConnect(_ error: BleError) {
        if let peripheral, !connected {
            central?.cancelPeripheralConnection(peripheral)
        }
        lastError = error
        connectTimeoutTask?.cancel()
        connectTimeoutTask = nil
        cleanupConnection(notify: false)
        if let continuation = pendingContinuation {
            pendingContinuation = nil
            continuation.resume(throwing: error)
        }
    }

    private func cancelPendingConnect() {
        connectTimeoutTask?.cancel()
        connectTimeoutTask = nil
        if let continuation = pendingContinuation {
            pendingContinuation = nil
            continuation.resume(throwing: BleError.cancelled)
        }
    }

    private func cleanupConnection(notify: Bool) {
        let name = connectedName ?? ""
        peripheral?.delegate = nil
        peripheral = nil
        txCharacteristic = nil
        rxCharacteristic = nil
        connectedProfile = "NUS"
        pendingServiceDiscovery = 0
        connected = false
        if let continuation = pendingWriteContinuation {
            pendingWriteContinuation = nil
            continuation.resume(throwing: BleError.notConnected)
        }
        if notify {
            onConnectionChange?(false, name)
        }
    }

    private func handleDisconnect(_ peripheral: CBPeripheral) {
        let wasConnected = connected
        let name = connectedName ?? ""
        if pendingContinuation != nil {
            connectTimeoutTask?.cancel()
            connectTimeoutTask = nil
            cleanupConnection(notify: false)
            if let continuation = pendingContinuation {
                pendingContinuation = nil
                continuation.resume(throwing: BleError.connectFailed)
            }
            connectedId = nil
            connectedName = nil
            if wasConnected {
                onConnectionChange?(false, name)
            }
            return
        }
        guard self.peripheral?.identifier == peripheral.identifier else { return }
        cleanupConnection(notify: false)
        connectedId = nil
        connectedName = nil
        if wasConnected {
            onConnectionChange?(false, name)
        }
    }
}

extension BleCentral: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let newState = central.state
        Task { @MainActor in
            self.handleState(newState)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any],
                                    rssi RSSI: NSNumber) {
        let identifier = peripheral.identifier
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let peripheralName = peripheral.name
        let manufacturerData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        let serviceUUIDs = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let manufacturer = manufacturerData?.map { String(format: "%02X", $0) }.joined() ?? ""
        let supportsNUS = serviceUUIDs.contains(NusUUID.service)
        let name = advName ?? peripheralName ?? ""
        let rssi = RSSI.intValue
        Task { @MainActor in
            self.discovered[identifier] = peripheral
            self.handleDiscovery(device: BleDevice(
                id: identifier,
                name: name,
                rssi: rssi,
                manufacturer: manufacturer,
                supportsNUS: supportsNUS
            ))
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            self.handleConnected(peripheral)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didFailToConnect peripheral: CBPeripheral,
                                    error: Error?) {
        Task { @MainActor in
            self.failConnect(.connectFailed)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDisconnectPeripheral peripheral: CBPeripheral,
                                    error: Error?) {
        Task { @MainActor in
            self.handleDisconnect(peripheral)
        }
    }
}

extension BleCentral: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let hasError = error != nil
        Task { @MainActor in
            self.handleServices(peripheral, hasError: hasError)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didDiscoverCharacteristicsFor service: CBService,
                                error: Error?) {
        let hasError = error != nil
        Task { @MainActor in
            self.handleCharacteristics(peripheral, service: service, hasError: hasError)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didUpdateNotificationStateFor characteristic: CBCharacteristic,
                                error: Error?) {
        let hasError = error != nil
        Task { @MainActor in
            self.handleNotifyState(peripheral, hasError: hasError)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didUpdateValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        guard error == nil, let value = characteristic.value else { return }
        Task { @MainActor in
            self.handleIncoming(peripheral, characteristic: characteristic, data: value)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didWriteValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        let failed = error != nil
        Task { @MainActor in
            guard let continuation = self.pendingWriteContinuation else { return }
            self.pendingWriteContinuation = nil
            if failed {
                continuation.resume(throwing: BleError.writeFailed)
            } else {
                continuation.resume(returning: ())
            }
        }
    }
}
