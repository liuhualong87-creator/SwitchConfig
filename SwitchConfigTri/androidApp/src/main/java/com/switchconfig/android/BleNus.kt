package com.switchconfig.android

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanRecord
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Base64
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.withTimeoutOrNull
import java.util.Locale
import java.util.UUID

class BleException(val code: String, message: String = code) : Exception(message)

data class BleDevice(
    val address: String,
    val name: String,
    val rssi: Int,
    val manufacturerData: String,
    val connectable: Boolean
)

class BleNus(context: Context) {
    interface Listener {
        fun onData(text: String)
        fun onConnectionChange(connected: Boolean, name: String)
    }

    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val adapter: BluetoothAdapter? =
        (appContext.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

    private var listener: Listener? = null

    private var scanning = false
    private var scanCallback: ScanCallback? = null
    private var scanResultsCb: ((List<BleDevice>) -> Unit)? = null
    private var scanStateCb: ((Boolean) -> Unit)? = null
    private var scanErrorCb: ((String) -> Unit)? = null
    private val discovered = LinkedHashMap<String, BleDevice>()
    private val stopRunnable = Runnable { stopScan() }

    private var gatt: BluetoothGatt? = null
    private var txChar: BluetoothGattCharacteristic? = null
    private var rxChar: BluetoothGattCharacteristic? = null
    @Volatile
    private var profileName = "NUS"
    private var negotiatedMtu = 23
    @Volatile
    private var connected = false
    private var connecting = false
    private var deviceName = ""
    private var deviceAddress = ""
    private var connectDeferred: CompletableDeferred<Unit>? = null
    private var writeDeferred: CompletableDeferred<Boolean>? = null
    private val writeMutex = Mutex()

    fun setListener(listener: Listener?) {
        this.listener = listener
    }

    fun isConnected(): Boolean = connected

    fun getDeviceName(): String = deviceName

    fun getDeviceAddress(): String = deviceAddress

    /** "NUS" or "GATT" — which profile was used to bind TX/RX. */
    fun getProfileName(): String = profileName

    fun isScanning(): Boolean = scanning

    fun hasAdapter(): Boolean = adapter != null

    fun isBluetoothEnabled(): Boolean {
        val a = adapter ?: return false
        return try {
            a.isEnabled
        } catch (e: SecurityException) {
            false
        }
    }

    fun startScan(
        onResults: (List<BleDevice>) -> Unit,
        onState: (Boolean) -> Unit = {},
        onError: (String) -> Unit = {}
    ): Boolean {
        scanResultsCb = onResults
        scanStateCb = onState
        scanErrorCb = onError
        val a = adapter
        if (a == null) {
            onState(false)
            onError("unsupported")
            return false
        }
        if (missingPermissions(appContext).isNotEmpty()) {
            onState(false)
            onError("permission")
            return false
        }
        val enabled = try {
            a.isEnabled
        } catch (e: SecurityException) {
            false
        }
        if (!enabled) {
            onState(false)
            onError("disabled")
            return false
        }
        val scanner = try {
            a.bluetoothLeScanner
        } catch (e: SecurityException) {
            null
        }
        if (scanner == null) {
            onState(false)
            onError("unsupported")
            return false
        }
        if (scanning) {
            haltScan(notifyState = true)
        }
        discovered.clear()
        val callback = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                handleResult(result)
            }

            override fun onBatchScanResults(results: MutableList<ScanResult>) {
                for (result in results) handleResult(result)
            }

            override fun onScanFailed(errorCode: Int) {
                mainHandler.post {
                    scanning = false
                    mainHandler.removeCallbacks(stopRunnable)
                    scanStateCb?.invoke(false)
                    scanErrorCb?.invoke("scanFailed")
                }
            }
        }
        scanCallback = callback
        scanning = true
        onState(true)
        try {
            val settings = ScanSettings.Builder()
                .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
                .build()
            scanner.startScan(null, settings, callback)
        } catch (e: SecurityException) {
            scanning = false
            onState(false)
            onError("permission")
            return false
        } catch (e: Exception) {
            scanning = false
            onState(false)
            onError("scanFailed")
            return false
        }
        mainHandler.removeCallbacks(stopRunnable)
        mainHandler.postDelayed(stopRunnable, SCAN_WINDOW_MS)
        return true
    }

    fun stopScan() {
        haltScan(notifyState = true)
        scanResultsCb = null
        scanStateCb = null
        scanErrorCb = null
    }

    private fun haltScan(notifyState: Boolean) {
        mainHandler.removeCallbacks(stopRunnable)
        val callback = scanCallback
        scanCallback = null
        if (callback != null) {
            val scanner = try {
                adapter?.bluetoothLeScanner
            } catch (e: SecurityException) {
                null
            }
            try {
                scanner?.stopScan(callback)
            } catch (e: Exception) {
                // The scanner is already stopped or the adapter is off.
            }
        }
        val wasScanning = scanning
        scanning = false
        if (wasScanning && notifyState) {
            scanStateCb?.invoke(false)
        }
    }

    private fun handleResult(result: ScanResult) {
        mainHandler.post {
            if (!scanning) return@post
            val address = try {
                result.device.address
            } catch (e: SecurityException) {
                ""
            }
            if (address.isNullOrEmpty()) return@post
            val name = advertisedName(result)
            val manufacturer = manufacturerBase64(result.scanRecord)
            val previous = discovered[address]
            val merged = BleDevice(
                address = address,
                name = name.ifEmpty { previous?.name ?: "" },
                rssi = result.rssi,
                manufacturerData = manufacturer.ifEmpty { previous?.manufacturerData ?: "" },
                connectable = result.isConnectable
            )
            discovered[address] = merged
            val list = discovered.values.sortedByDescending { it.rssi }
            scanResultsCb?.invoke(list)
        }
    }

    @SuppressLint("MissingPermission")
    private fun advertisedName(result: ScanResult): String {
        val recordName = result.scanRecord?.deviceName
        if (!recordName.isNullOrEmpty()) return recordName
        return try {
            result.device.name ?: ""
        } catch (e: SecurityException) {
            ""
        }
    }

    private fun manufacturerBase64(record: ScanRecord?): String {
        val data = record?.manufacturerSpecificData ?: return ""
        if (data.size() == 0) return ""
        val builder = StringBuilder()
        for (i in 0 until data.size()) {
            if (builder.isNotEmpty()) builder.append('|')
            builder.append(Base64.encodeToString(data.valueAt(i), Base64.NO_WRAP))
        }
        return builder.toString()
    }

    suspend fun connect(address: String, name: String) {
        withContext(Dispatchers.Main.immediate) {
            val a = adapter ?: throw BleException("unsupported", "Bluetooth adapter is unavailable")
            if (!hasConnectPermission(appContext)) {
                throw BleException("permission", "Bluetooth permission denied")
            }
            val enabled = try {
                a.isEnabled
            } catch (e: SecurityException) {
                false
            }
            if (!enabled) throw BleException("disabled", "Bluetooth is off")
            if (connecting) throw BleException("busy", "Connection already in progress")
            stopScan()
            disconnectInternal(notify = false)
            connecting = true
            deviceName = name.ifBlank { address }
            deviceAddress = address
            val device = try {
                a.getRemoteDevice(address)
            } catch (e: IllegalArgumentException) {
                connecting = false
                throw BleException("connect", "Invalid Bluetooth address")
            } catch (e: SecurityException) {
                connecting = false
                throw BleException("permission", "Bluetooth permission denied")
            }
            val deferred = CompletableDeferred<Unit>()
            connectDeferred = deferred
            val newGatt = try {
                device.connectGatt(appContext, false, gattCallback, BluetoothDevice.TRANSPORT_LE)
            } catch (e: SecurityException) {
                connectDeferred = null
                connecting = false
                throw BleException("permission", "Bluetooth permission denied")
            } catch (e: Exception) {
                connectDeferred = null
                connecting = false
                throw BleException("connect", e.message ?: "connectGatt failed")
            }
            if (newGatt == null) {
                connectDeferred = null
                connecting = false
                throw BleException("connect", "connectGatt failed")
            }
            gatt = newGatt
            try {
                withTimeout(CONNECT_TIMEOUT_MS) { deferred.await() }
            } catch (e: TimeoutCancellationException) {
                disconnectInternal(notify = false)
                throw BleException("timeout", "Bluetooth connection timed out")
            } catch (e: BleException) {
                disconnectInternal(notify = false)
                throw e
            } catch (e: CancellationException) {
                disconnectInternal(notify = false)
                throw e
            } catch (e: Exception) {
                disconnectInternal(notify = false)
                throw BleException("connect", e.message ?: "Bluetooth connection failed")
            }
            connecting = false
            connected = true
            try {
                newGatt.requestConnectionPriority(BluetoothGatt.CONNECTION_PRIORITY_HIGH)
            } catch (e: SecurityException) {
                // Priority is an optimization only.
            }
            listener?.onConnectionChange(true, deviceName)
        }
    }

    suspend fun write(text: String) {
        if (text.isEmpty()) return
        writeMutex.withLock {
            if (!connected) throw BleException("notConnected", "BLE is not connected")
            val bytes = text.toByteArray(Charsets.UTF_8)
            val chunkSize = maxOf(20, negotiatedMtu - 3)
            var offset = 0
            while (offset < bytes.size) {
                if (!connected) throw BleException("notConnected", "BLE is not connected")
                val end = minOf(offset + chunkSize, bytes.size)
                val part = bytes.copyOfRange(offset, end)
                val ok = writeChunk(part)
                if (!ok) throw BleException("write", "BLE write failed")
                offset = end
                if (offset < bytes.size) delay(12)
            }
        }
    }

    private suspend fun writeChunk(part: ByteArray): Boolean {
        return withContext(Dispatchers.Main.immediate) {
            val activeGatt = gatt ?: return@withContext false
            val activeTx = txChar ?: return@withContext false
            if (!connected) return@withContext false
            val deferred = CompletableDeferred<Boolean>()
            writeDeferred?.complete(false)
            writeDeferred = deferred
            val started = try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    activeGatt.writeCharacteristic(
                        activeTx,
                        part,
                        BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                    ) == 0
                } else {
                    activeTx.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
                    activeTx.value = part
                    activeGatt.writeCharacteristic(activeTx)
                }
            } catch (e: SecurityException) {
                false
            } catch (e: Exception) {
                false
            }
            if (!started) {
                if (writeDeferred === deferred) writeDeferred = null
                return@withContext false
            }
            val result = withTimeoutOrNull(WRITE_TIMEOUT_MS) { deferred.await() } ?: false
            if (writeDeferred === deferred) writeDeferred = null
            result
        }
    }

    suspend fun disconnect() {
        withContext(Dispatchers.Main.immediate) {
            disconnectInternal(notify = true)
            deviceName = ""
            deviceAddress = ""
        }
    }

    private fun disconnectInternal(notify: Boolean) {
        val wasConnected = connected
        connected = false
        val pendingWrite = writeDeferred
        writeDeferred = null
        pendingWrite?.complete(false)
        val pendingConnect = connectDeferred
        connectDeferred = null
        if (pendingConnect != null && !pendingConnect.isCompleted) {
            pendingConnect.completeExceptionally(BleException("connect", "Disconnected"))
        }
        val activeGatt = gatt
        gatt = null
        txChar = null
        rxChar = null
        profileName = "NUS"
        negotiatedMtu = 23
        if (activeGatt != null) {
            try {
                activeGatt.disconnect()
            } catch (e: Exception) {
                // Ignore stack state errors.
            }
            try {
                activeGatt.close()
            } catch (e: Exception) {
                // Ignore stack state errors.
            }
        }
        connecting = false
        if (notify && wasConnected) {
            listener?.onConnectionChange(false, deviceName)
        }
    }

    private fun failConnect(code: String, message: String) {
        val pending = connectDeferred
        connectDeferred = null
        if (pending != null && !pending.isCompleted) {
            pending.completeExceptionally(BleException(code, message))
        }
    }

    private fun completeConnect() {
        val pending = connectDeferred
        connectDeferred = null
        if (pending != null && !pending.isCompleted) {
            pending.complete(Unit)
        }
    }

    private val gattCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            mainHandler.post {
                if (newState == BluetoothProfile.STATE_CONNECTED) {
                    if (this@BleNus.gatt !== gatt) return@post
                    val requested = try {
                        gatt.requestMtu(DESIRED_MTU)
                    } catch (e: SecurityException) {
                        false
                    }
                    if (!requested) {
                        try {
                            gatt.discoverServices()
                        } catch (e: SecurityException) {
                            failConnect("permission", "Service discovery permission denied")
                        }
                    }
                } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                    val wasConnected = connected
                    connected = false
                    val pendingWrite = writeDeferred
                    writeDeferred = null
                    pendingWrite?.complete(false)
                    failConnect("connect", "Bluetooth disconnected")
                    if (this@BleNus.gatt === gatt) {
                        this@BleNus.gatt = null
                        txChar = null
                        rxChar = null
                        negotiatedMtu = 23
                    }
                    try {
                        gatt.close()
                    } catch (e: Exception) {
                        // Ignore close errors.
                    }
                    connecting = false
                    if (wasConnected) {
                        listener?.onConnectionChange(false, deviceName)
                    }
                }
            }
        }

        override fun onMtuChanged(gatt: BluetoothGatt, mtu: Int, status: Int) {
            mainHandler.post {
                if (this@BleNus.gatt !== gatt) return@post
                negotiatedMtu = if (status == BluetoothGatt.GATT_SUCCESS) maxOf(23, mtu) else 23
                try {
                    gatt.discoverServices()
                } catch (e: SecurityException) {
                    failConnect("permission", "Service discovery permission denied")
                } catch (e: Exception) {
                    failConnect("connect", "Service discovery failed")
                }
            }
        }

        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            mainHandler.post {
                if (this@BleNus.gatt !== gatt) return@post
                if (status != BluetoothGatt.GATT_SUCCESS) {
                    failConnect("nus", "Service discovery failed")
                    return@post
                }
                // Prefer the well-known Nordic NUS profile; fall back to any GATT
                // service exposing a writable TX and a notifiable RX characteristic.
                val pair = findSerialCharacteristics(gatt)
                if (pair == null) {
                    failConnect("nus", "No writable/notifiable GATT characteristic pair found")
                    return@post
                }
                txChar = pair.first
                rxChar = pair.second
                profileName = pair.third
                val notificationEnabled = try {
                    gatt.setCharacteristicNotification(pair.second, true)
                } catch (e: SecurityException) {
                    false
                } catch (e: Exception) {
                    false
                }
                if (!notificationEnabled) {
                    failConnect("nus", "Unable to enable notifications")
                    return@post
                }
                val descriptor = pair.second.getDescriptor(CCCD_UUID)
                if (descriptor == null) {
                    completeConnect()
                    return@post
                }
                val writeStarted = try {
                    descriptor.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                    gatt.writeDescriptor(descriptor)
                } catch (e: SecurityException) {
                    false
                } catch (e: Exception) {
                    false
                }
                if (!writeStarted) {
                    failConnect("nus", "Unable to write notification descriptor")
                }
            }
        }

        override fun onDescriptorWrite(
            gatt: BluetoothGatt,
            descriptor: BluetoothGattDescriptor,
            status: Int
        ) {
            mainHandler.post {
                if (this@BleNus.gatt !== gatt) return@post
                if (descriptor.uuid != CCCD_UUID) return@post
                if (status == BluetoothGatt.GATT_SUCCESS) {
                    completeConnect()
                } else {
                    failConnect("nus", "Notification descriptor write failed")
                }
            }
        }

        override fun onCharacteristicWrite(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            status: Int
        ) {
            mainHandler.post {
                val pending = writeDeferred
                writeDeferred = null
                pending?.complete(status == BluetoothGatt.GATT_SUCCESS)
            }
        }

        @Deprecated("Deprecated in Java")
        override fun onCharacteristicChanged(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic
        ) {
            if (rxChar == null || characteristic.uuid != rxChar?.uuid) return
            val value = characteristic.value ?: return
            emitData(value)
        }

        override fun onCharacteristicChanged(
            gatt: BluetoothGatt,
            characteristic: BluetoothGattCharacteristic,
            value: ByteArray
        ) {
            if (rxChar == null || characteristic.uuid != rxChar?.uuid) return
            emitData(value)
        }
    }

    /**
     * Resolve the TX (writable) and RX (notifiable) characteristics.
     * 1) Nordic NUS UUIDs when present (backward compatible).
     * 2) Otherwise scan all services: prefer a TX+RX pair inside one service,
     *    then fall back to any writable + any notifiable characteristic.
     * Returns Triple(tx, rx, profileName).
     */
    private fun findSerialCharacteristics(gatt: BluetoothGatt): Triple<BluetoothGattCharacteristic, BluetoothGattCharacteristic, String>? {
        val services = try {
            gatt.services
        } catch (e: Exception) {
            null
        }
        if (services.isNullOrEmpty()) return null

        fun isWritable(c: BluetoothGattCharacteristic): Boolean {
            val p = c.properties
            return (p and BluetoothGattCharacteristic.PROPERTY_WRITE) != 0 ||
                (p and BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) != 0
        }
        fun isNotifiable(c: BluetoothGattCharacteristic): Boolean {
            val p = c.properties
            return (p and BluetoothGattCharacteristic.PROPERTY_NOTIFY) != 0 ||
                (p and BluetoothGattCharacteristic.PROPERTY_INDICATE) != 0
        }

        // 1) NUS by UUID (two characteristics).
        val nus = try { gatt.getService(NUS_SERVICE_UUID) } catch (e: Exception) { null }
        if (nus != null) {
            val tx = nus.getCharacteristic(NUS_TX_UUID)
            val rx = nus.getCharacteristic(NUS_RX_UUID)
            if (tx != null && rx != null) return Triple(tx, rx, "NUS")
        }

        // 2) FFE0/FFE1 by UUID — a SINGLE characteristic that is both write+notify
        //    (BCL21-BLE and many generic透传 modules use this layout).
        val ffe0 = try { gatt.getService(FFE0_SERVICE_UUID) } catch (e: Exception) { null }
        if (ffe0 != null) {
            val ffe1 = ffe0.getCharacteristic(FFE1_CHAR_UUID)
            if (ffe1 != null && isWritable(ffe1) && isNotifiable(ffe1)) {
                return Triple(ffe1, ffe1, "GATT")
            }
        }

        // 3) Generic: a single characteristic that is BOTH writable and notifiable.
        val all = services.flatMap { s -> try { s.characteristics.toList() } catch (e: Exception) { emptyList() } }
        val both = all.firstOrNull { isWritable(it) && isNotifiable(it) }
        if (both != null) return Triple(both, both, "GATT")

        // 4a) Prefer a writable + notifiable pair within one service.
        for (service in services) {
            val chars = try { service.characteristics } catch (e: Exception) { null } ?: continue
            val tx = chars.firstOrNull { isWritable(it) }
            val rx = chars.firstOrNull { isNotifiable(it) && it.uuid != tx?.uuid }
            if (tx != null && rx != null) return Triple(tx, rx, "GATT")
        }

        // 4b) Cross-service fallback.
        val anyTx = all.firstOrNull { isWritable(it) }
        val anyRx = all.firstOrNull { isNotifiable(it) && it.uuid != anyTx?.uuid }
        if (anyTx != null && anyRx != null) return Triple(anyTx, anyRx, "GATT")
        return null
    }

    private fun emitData(value: ByteArray) {
        val text = String(value, Charsets.UTF_8)
        if (text.isEmpty()) return
        mainHandler.post {
            listener?.onData(text)
        }
    }

    companion object {
        val NUS_SERVICE_UUID: UUID = UUID.fromString("6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
        val NUS_TX_UUID: UUID = UUID.fromString("6E400002-B5A3-F393-E0A9-E50E24DCCA9E")
        val NUS_RX_UUID: UUID = UUID.fromString("6E400003-B5A3-F393-E0A9-E50E24DCCA9E")
        // BCL21 / common FFE0 transparent serial: FFE1 is write+notify on ONE characteristic.
        val FFE0_SERVICE_UUID: UUID = UUID.fromString("0000FFE0-0000-1000-8000-00805F9B34FB")
        val FFE1_CHAR_UUID: UUID = UUID.fromString("0000FFE1-0000-1000-8000-00805F9B34FB")
        private val CCCD_UUID: UUID = UUID.fromString("00002902-0000-1000-8000-00805F9B34FB")

        private const val DESIRED_MTU = 517
        private const val CONNECT_TIMEOUT_MS = 20000L
        private const val WRITE_TIMEOUT_MS = 3000L
        private const val SCAN_WINDOW_MS = 20000L

        fun isSerialModule(name: String): Boolean {
            val upper = name.uppercase(Locale.US)
            return upper.contains("SC-") || upper.contains("BCL") || upper.contains("NUS")
        }

        fun hasBluetooth(context: Context): Boolean {
            val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
            return manager?.adapter != null
        }

        fun requiredPermissions(): Array<String> {
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                arrayOf(
                    Manifest.permission.BLUETOOTH_SCAN,
                    Manifest.permission.BLUETOOTH_CONNECT
                )
            } else {
                arrayOf(
                    Manifest.permission.BLUETOOTH,
                    Manifest.permission.BLUETOOTH_ADMIN,
                    Manifest.permission.ACCESS_FINE_LOCATION
                )
            }
        }

        fun missingPermissions(context: Context): List<String> {
            return requiredPermissions().filter {
                ContextCompat.checkSelfPermission(context, it) != PackageManager.PERMISSION_GRANTED
            }
        }

        fun hasConnectPermission(context: Context): Boolean {
            val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                Manifest.permission.BLUETOOTH_CONNECT
            } else {
                Manifest.permission.BLUETOOTH
            }
            return ContextCompat.checkSelfPermission(context, permission) ==
                PackageManager.PERMISSION_GRANTED
        }
    }
}
