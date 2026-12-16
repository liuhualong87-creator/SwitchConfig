import { ble } from '@kit.ConnectivityKit';
import { constant } from '@kit.ConnectivityKit';
import { buffer, util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { ScanDeviceItem } from '../common/Models';

export const NUS_SERVICE_UUID: string = '6e400001-b5a3-f393-e0a9-e50e24dcca9e';
export const NUS_TX_UUID: string = '6e400002-b5a3-f393-e0a9-e50e24dcca9e';
export const NUS_RX_UUID: string = '6e400003-b5a3-f393-e0a9-e50e24dcca9e';
// BCL21-BLE / generic FFE0 transparent serial: FFE1 is write+notify on ONE characteristic.
export const FFE0_SERVICE_UUID: string = '0000ffe0-0000-1000-8000-00805f9b34fb';
export const FFE1_CHAR_UUID: string = '0000ffe1-0000-1000-8000-00805f9b34fb';

function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve: (value: void) => void) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

export interface TransportListener {
  onData: (text: string) => void;
  onConnectionChange: (connected: boolean, name: string) => void;
}

export class BleNusTransport {
  private client: ble.GattClientDevice | null = null;
  private txChar: ble.BLECharacteristic | null = null;
  private rxChar: ble.BLECharacteristic | null = null;
  private rxUuid: string = '';
  private profileName: string = 'NUS';
  private listener: TransportListener | null = null;
  private connected: boolean = false;
  private deviceName: string = '';
  private deviceId: string = '';
  private scanning: boolean = false;
  private scanListener: ((devices: ScanDeviceItem[]) => void) | null = null;
  private connecting: boolean = false;
  private negotiatedMtu: number = 23;
  private writeQueue: Promise<void> = Promise.resolve();
  private static readonly DESIRED_MTU: number = 517;
  private static readonly MIN_CHUNK: number = 20;
  private static readonly MAX_CHUNK: number = 180;

  private scanHandler: (results: Array<ble.ScanResult>) => void = (results: Array<ble.ScanResult>) => {
    this.handleScanResults(results);
  };

  private connectionHandler: (state: ble.BLEConnectionChangeState) => void = (state: ble.BLEConnectionChangeState) => {
    const isConnected = state.state === constant.ProfileConnectionState.STATE_CONNECTED;
    this.connected = isConnected;
    if (!isConnected && this.listener !== null) {
      this.listener.onConnectionChange(false, this.deviceName);
    }
  };

  private notifyHandler: (data: ble.BLECharacteristic) => void = (data: ble.BLECharacteristic) => {
    const expected: string = this.rxUuid.length > 0 ? this.rxUuid : NUS_RX_UUID;
    if (data.characteristicUuid.toLowerCase() !== expected) {
      return;
    }
    const text = buffer.from(data.characteristicValue).toString('utf-8');
    if (this.listener !== null && text.length > 0) {
      this.listener.onData(text);
    }
  };

  setListener(listener: TransportListener): void {
    this.listener = listener;
  }

  isConnected(): boolean {
    return this.connected;
  }

  getDeviceName(): string {
    return this.deviceName;
  }

  getDeviceId(): string {
    return this.deviceId;
  }

  /** 'NUS' or 'GATT' — which profile was used to bind TX/RX. */
  getProfileName(): string {
    return this.profileName;
  }

  startScan(onFind: (devices: ScanDeviceItem[]) => void): void {
    this.scanListener = onFind;
    if (this.scanning) {
      return;
    }
    const options: ble.ScanOptions = {
      dutyMode: ble.ScanDuty.SCAN_MODE_LOW_LATENCY,
      matchMode: ble.MatchMode.MATCH_MODE_AGGRESSIVE
    };
    ble.on('BLEDeviceFind', this.scanHandler);
    const filters: Array<ble.ScanFilter> = [];
    ble.startBLEScan(filters, options);
    this.scanning = true;
  }

  stopScan(): void {
    if (!this.scanning) {
      return;
    }
    try {
      ble.stopBLEScan();
    } catch (error) {
      const err = error as BusinessError;
      console.error('stopBLEScan failed: ' + err.message);
    }
    try {
      ble.off('BLEDeviceFind', this.scanHandler);
    } catch (error) {
      const err = error as BusinessError;
      console.error('off BLEDeviceFind failed: ' + err.message);
    }
    this.scanning = false;
    this.scanListener = null;
  }

  private handleScanResults(results: Array<ble.ScanResult>): void {
    if (this.scanListener === null) {
      return;
    }
    const helper = new util.Base64Helper();
    const list: ScanDeviceItem[] = [];
    for (let i = 0; i < results.length; i++) {
      const item = results[i];
      let name = '';
      if (item.deviceName !== undefined) {
        name = item.deviceName;
      }
      let manufacturer = '';
      if (item.data !== undefined && item.data.byteLength > 0) {
        try {
          manufacturer = helper.encodeToStringSync(new Uint8Array(item.data));
        } catch (error) {
          manufacturer = '';
        }
      }
      let connectable = true;
      if (item.connectable !== undefined) {
        connectable = item.connectable;
      }
      const device: ScanDeviceItem = {
        deviceId: item.deviceId,
        name: name,
        rssi: item.rssi,
        manufacturerData: manufacturer,
        connectable: connectable
      };
      list.push(device);
    }
    if (list.length > 0) {
      this.scanListener(list);
    }
  }

  async connect(deviceId: string, deviceName: string): Promise<void> {
    if (this.connecting) {
      throw new Error('BLE_CONNECT_BUSY');
    }
    await this.disconnect();
    // disconnect() resets connecting; re-assert it after cleanup so a concurrent
    // connect() call is rejected while this one is in progress.
    this.connecting = true;
    this.deviceId = deviceId;
    this.deviceName = deviceName;
    this.stopScan();
    const client = ble.createGattClientDevice(deviceId);
    this.client = client;
    client.on('BLEConnectionStateChange', this.connectionHandler);
    client.on('BLECharacteristicChange', this.notifyHandler);
    client.connect();
    let services: Array<ble.GattService> = [];
    for (let attempt = 0; attempt < 14; attempt++) {
      await delay(500);
      try {
        services = await client.getServices();
      } catch (error) {
        services = [];
      }
      if (services.length > 0) {
        break;
      }
    }
    if (services.length === 0) {
      this.connecting = false;
      await this.disconnect();
      throw new Error('BLE_SERVICE_DISCOVERY_FAILED');
    }
    this.txChar = null;
    this.rxChar = null;
    this.rxUuid = '';
    this.profileName = 'GATT';

    // 1) Prefer Nordic NUS by UUID.
    for (let i = 0; i < services.length; i++) {
      const service = services[i];
      if (service.serviceUuid.toLowerCase() !== NUS_SERVICE_UUID) {
        continue;
      }
      for (let j = 0; j < service.characteristics.length; j++) {
        const ch = service.characteristics[j];
        const uuid = ch.characteristicUuid.toLowerCase();
        if (uuid === NUS_TX_UUID) {
          this.txChar = ch;
        } else if (uuid === NUS_RX_UUID) {
          this.rxChar = ch;
        }
      }
      if (this.txChar !== null && this.rxChar !== null) {
        this.profileName = 'NUS';
        break;
      }
      this.txChar = null;
      this.rxChar = null;
    }

    // 2) FFE0/FFE1 by UUID — ONE characteristic that is both write+notify (BCL21-BLE).
    if (this.txChar === null || this.rxChar === null) {
      for (let i = 0; i < services.length; i++) {
        const service = services[i];
        if (service.serviceUuid.toLowerCase() !== FFE0_SERVICE_UUID) {
          continue;
        }
        for (let j = 0; j < service.characteristics.length; j++) {
          const ch = service.characteristics[j];
          if (ch.characteristicUuid.toLowerCase() !== FFE1_CHAR_UUID) {
            continue;
          }
          const p = ch.properties;
          if (p !== undefined && (p.write === true || p.writeNoResponse === true) &&
              (p.notify === true || p.indicate === true)) {
            this.txChar = ch;
            this.rxChar = ch;
            break;
          }
        }
        if (this.txChar !== null && this.rxChar !== null) {
          break;
        }
      }
    }

    // 3) Generic GATT serial: writable TX + notifiable RX.
    if (this.txChar === null || this.rxChar === null) {
      const allChars: ble.BLECharacteristic[] = [];
      let both: ble.BLECharacteristic | null = null;
      for (let i = 0; i < services.length; i++) {
        const chars = services[i].characteristics;
        for (let j = 0; j < chars.length; j++) {
          const c = chars[j];
          allChars.push(c);
          if (both === null) {
            const p = c.properties;
            const writable: boolean = p !== undefined && (p.write === true || p.writeNoResponse === true);
            const notifiable: boolean = p !== undefined && (p.notify === true || p.indicate === true);
            if (writable && notifiable) {
              both = c;
            }
          }
        }
      }
      // 3a) A single bidirectional characteristic.
      if (both !== null) {
        this.txChar = both;
        this.rxChar = both;
      }
      // 3b) Pair inside one service first.
      if (this.txChar === null || this.rxChar === null) {
        for (let i = 0; i < services.length && (this.txChar === null || this.rxChar === null); i++) {
          const chars = services[i].characteristics;
          let txCandidate: ble.BLECharacteristic | null = null;
          let rxCandidate: ble.BLECharacteristic | null = null;
          for (let j = 0; j < chars.length; j++) {
            const c = chars[j];
            const p = c.properties;
            if (p !== undefined && (p.write === true || p.writeNoResponse === true) && txCandidate === null) {
              txCandidate = c;
            }
            if (p !== undefined && (p.notify === true || p.indicate === true) && rxCandidate === null) {
              rxCandidate = c;
            }
          }
          if (txCandidate !== null && rxCandidate !== null &&
              txCandidate.characteristicUuid !== rxCandidate.characteristicUuid) {
            this.txChar = txCandidate;
            this.rxChar = rxCandidate;
          }
        }
      }
      // 3c) cross-service fallback.
      if (this.txChar === null || this.rxChar === null) {
        let txCandidate: ble.BLECharacteristic | null = null;
        let rxCandidate: ble.BLECharacteristic | null = null;
        for (let i = 0; i < allChars.length; i++) {
          const c = allChars[i];
          const p = c.properties;
          if (p !== undefined && (p.write === true || p.writeNoResponse === true) && txCandidate === null) {
            txCandidate = c;
          }
          if (p !== undefined && (p.notify === true || p.indicate === true) && rxCandidate === null) {
            rxCandidate = c;
          }
        }
        if (txCandidate !== null && rxCandidate !== null &&
            txCandidate.characteristicUuid !== rxCandidate.characteristicUuid) {
          this.txChar = txCandidate;
          this.rxChar = rxCandidate;
        }
      }
    }

    if (this.txChar === null || this.rxChar === null) {
      this.connecting = false;
      await this.disconnect();
      throw new Error('BLE_NUS_CHARACTERISTIC_MISSING');
    }
    this.rxUuid = this.rxChar.characteristicUuid.toLowerCase();
    try {
      await client.setCharacteristicChangeNotification(this.rxChar, true);
    } catch (error) {
      const err = error as BusinessError;
      console.error('setCharacteristicChangeNotification failed: ' + err.message);
    }
    // Negotiate a larger MTU so writes are not capped at the default 23-byte
    // ATT MTU (20-byte payload). Fall back to the current MTU if negotiation
    // is unsupported or fails.
    await this.negotiateMtu(client);
    this.connecting = false;
    this.connected = true;
    if (this.listener !== null) {
      this.listener.onConnectionChange(true, this.deviceName);
    }
  }

  private async negotiateMtu(client: ble.GattClientDevice): Promise<void> {
    this.negotiatedMtu = 23;
    try {
      // setBLEMtu returns the MTU that actually takes effect. Some stacks may
      // reject the request or clamp it to a smaller value; we keep whatever is
      // returned and fall back to the default 23 on failure.
      const effective = await client.setBLEMtu(BleNusTransport.DESIRED_MTU);
      if (effective > 0) {
        this.negotiatedMtu = effective;
      }
    } catch (error) {
      // setBLEMtu unsupported or failed; keep the default 23-byte MTU.
    }
  }

  private chunkSize(): number {
    // ATT payload capacity is MTU - 3 (ATT opcode + 2-byte handle/offset).
    const payload = this.negotiatedMtu - 3;
    if (payload < BleNusTransport.MIN_CHUNK) {
      return BleNusTransport.MIN_CHUNK;
    }
    if (payload > BleNusTransport.MAX_CHUNK) {
      return BleNusTransport.MAX_CHUNK;
    }
    return payload;
  }

  async write(text: string): Promise<void> {
    if (text.length === 0) {
      return;
    }
    // Serialize writes through a promise chain so concurrent callers (e.g. a
    // login in flight while a command write is issued) cannot interleave GATT
    // writes. ArkTS has no built-in mutex, so we chain onto the previous write.
    const previous = this.writeQueue;
    let release: () => void = () => {};
    this.writeQueue = new Promise<void>((resolve: () => void) => {
      release = resolve;
    });
    try {
      await previous;
      await this.writeLocked(text);
    } finally {
      release();
    }
  }

  private async writeLocked(text: string): Promise<void> {
    if (!this.connected || this.client === null || this.txChar === null) {
      throw new Error('BLE_NOT_CONNECTED');
    }
    const bytes: buffer.Buffer = buffer.from(text, 'utf-8');
    const chunk = this.chunkSize();
    let offset = 0;
    while (offset < bytes.length) {
      // Re-check connection state each chunk so a mid-write disconnect aborts
      // promptly instead of pushing remaining chunks into a dead link.
      if (!this.connected || this.client === null || this.txChar === null) {
        throw new Error('BLE_NOT_CONNECTED');
      }
      const len: number = Math.min(chunk, bytes.length - offset);
      const part: buffer.Buffer = bytes.subarray(offset, offset + len);
      const data: ArrayBuffer = part.buffer.slice(part.byteOffset, part.byteOffset + part.length) as ArrayBuffer;
      this.txChar.characteristicValue = data;
      await this.client.writeCharacteristicValue(this.txChar, ble.GattWriteType.WRITE);
      offset += len;
      if (offset < bytes.length) {
        await delay(20);
      }
    }
  }

  async disconnect(): Promise<void> {
    this.connected = false;
    this.connecting = false;
    this.negotiatedMtu = 23;
    this.txChar = null;
    this.rxChar = null;
    this.rxUuid = '';
    this.profileName = 'NUS';
    if (this.client !== null) {
      try {
        this.client.off('BLECharacteristicChange', this.notifyHandler);
      } catch (error) {
        console.error('off BLECharacteristicChange failed');
      }
      try {
        this.client.off('BLEConnectionStateChange', this.connectionHandler);
      } catch (error) {
        console.error('off BLEConnectionStateChange failed');
      }
      try {
        this.client.disconnect();
      } catch (error) {
        console.error('GATT disconnect failed');
      }
      try {
        this.client.close();
      } catch (error) {
        console.error('GATT close failed');
      }
      this.client = null;
    }
    if (this.listener !== null) {
      this.listener.onConnectionChange(false, this.deviceName);
    }
  }
}

export const bleTransport: BleNusTransport = new BleNusTransport();
