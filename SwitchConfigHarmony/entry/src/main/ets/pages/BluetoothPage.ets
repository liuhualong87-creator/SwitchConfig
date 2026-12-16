import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { abilityAccessCtrl, Permissions } from '@kit.AbilityKit';
import { t } from '../common/I18n';
import { Palette, Radius, TextSize } from '../common/Theme';
import { ScanDeviceItem, DeviceRecord } from '../common/Models';
import { bleTransport } from '../core/BleService';
import { consoleSession } from '../core/CommandEngine';
import { ensureDeviceModel } from '../core/DeviceDetect';
import { appDb } from '../common/Store';
import { getAppContext } from '../common/AppContext';
import { writeAudit } from '../common/Audit';
import {
  ActionButton, EmptyState, PageHeader, SectionTitle, StatusPill
} from '../components/CommonViews';

@Entry
@Component
struct BluetoothPage {
  @StorageLink('lang') lang: string = 'zh';
  @StorageLink('bleConnected') connected: boolean = false;
  @State devices: ScanDeviceItem[] = [];
  @State scanning: boolean = false;
  @State serialOnly: boolean = true;
  @State selectedId: string = '';
  @State selectedName: string = '';
  @State profiles: DeviceRecord[] = [];
  @State showBind: boolean = false;
  @State connectingName: string = '';
  @State errorText: string = '';
  @State infoText: string = '';
  private allDevices: ScanDeviceItem[] = [];

  aboutToAppear(): void {
    this.loadProfiles();
  }

  onPageShow(): void {
    this.loadProfiles();
  }

  aboutToDisappear(): void {
    bleTransport.stopScan();
    this.scanning = false;
  }

  private async loadProfiles(): Promise<void> {
    try {
      this.profiles = await appDb.listDevices();
    } catch (error) {
      this.profiles = [];
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private async ensurePermission(): Promise<boolean> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const permissions: Array<Permissions> = ['ohos.permission.ACCESS_BLUETOOTH'];
      const result = await atManager.requestPermissionsFromUser(getAppContext(), permissions);
      if (result.authResults.length > 0 && result.authResults[0] === 0) {
        return true;
      }
      this.errorText = t('ble.permissionDenied');
      return false;
    } catch (error) {
      this.errorText = t('ble.permissionDenied');
      return false;
    }
  }

  private async startScan(): Promise<void> {
    this.errorText = '';
    const ok = await this.ensurePermission();
    if (!ok) {
      return;
    }
    bleTransport.stopScan();
    this.allDevices = [];
    this.devices = [];
    this.selectedId = '';
    this.selectedName = '';
    this.scanning = true;
    try {
      bleTransport.startScan((batch: ScanDeviceItem[]) => {
        this.mergeDevices(batch);
      });
    } catch (error) {
      this.scanning = false;
      this.errorText = t('err.ble');
    }
  }

  private stopScan(): void {
    bleTransport.stopScan();
    this.scanning = false;
  }

  private mergeDevices(batch: ScanDeviceItem[]): void {
    const map: Map<string, ScanDeviceItem> = new Map<string, ScanDeviceItem>();
    for (let i = 0; i < this.allDevices.length; i++) {
      map.set(this.allDevices[i].deviceId, this.allDevices[i]);
    }
    for (let i = 0; i < batch.length; i++) {
      const existing = map.get(batch[i].deviceId);
      if (existing !== undefined) {
        const merged: ScanDeviceItem = {
          deviceId: batch[i].deviceId,
          name: batch[i].name.length > 0 ? batch[i].name : existing.name,
          rssi: batch[i].rssi,
          manufacturerData: batch[i].manufacturerData.length > 0 ? batch[i].manufacturerData : existing.manufacturerData,
          connectable: batch[i].connectable
        };
        map.set(batch[i].deviceId, merged);
      } else {
        map.set(batch[i].deviceId, batch[i]);
      }
    }
    const mergedList: ScanDeviceItem[] = [];
    map.forEach((value: ScanDeviceItem, key: string) => {
      mergedList.push(value);
    });
    mergedList.sort((a: ScanDeviceItem, b: ScanDeviceItem) => b.rssi - a.rssi);
    this.allDevices = mergedList;
    this.applyFilter();
  }

  private applyFilter(): void {
    const list: ScanDeviceItem[] = [];
    for (let i = 0; i < this.allDevices.length; i++) {
      const device = this.allDevices[i];
      if (this.serialOnly && !this.looksLikeSerialModule(device)) {
        continue;
      }
      list.push(device);
    }
    this.devices = list;
  }

  private looksLikeSerialModule(device: ScanDeviceItem): boolean {
    const name = device.name.toUpperCase();
    if (name.indexOf('SC-') >= 0 || name.indexOf('BCL') >= 0 || name.indexOf('NUS') >= 0) {
      return true;
    }
    return false;
  }

  private selectedDevice(): ScanDeviceItem | null {
    for (let i = 0; i < this.allDevices.length; i++) {
      if (this.allDevices[i].deviceId === this.selectedId) {
        return this.allDevices[i];
      }
    }
    return null;
  }

  private async connectSelected(): Promise<void> {
    const device = this.selectedDevice();
    if (device === null) {
      this.toast(t('ble.selectDeviceFirst'));
      return;
    }
    const name = device.name.length > 0 ? device.name : device.deviceId;
    this.connectingName = name;
    this.errorText = '';
    try {
      await consoleSession.connect(device.deviceId, name);
      this.matchProfile(device);
      this.toast(t('ble.connectedTo') + ' ' + name);
      bleTransport.stopScan();
      this.scanning = false;
      await this.detectModelAfterConnect();
      router.pushUrl({ url: 'pages/TerminalPage' }).catch((error: BusinessError) => {
        console.error('pushUrl failed: ' + error.message);
      });
    } catch (error) {
      const err = error as BusinessError;
      this.errorText = this.mapConnectError(err);
    } finally {
      this.connectingName = '';
    }
  }

  private async detectModelAfterConnect(): Promise<void> {
    const authRaw = AppStorage.get<string>('authPrompt');
    if (authRaw !== undefined && authRaw.length > 0) {
      this.infoText = '';
      return;
    }
    const timeoutRaw = AppStorage.get<number>('displayTimeout');
    const timeout = timeoutRaw === undefined ? 12000 : timeoutRaw;
    const cap = timeout > 12000 ? 12000 : timeout;
    try {
      const model = await ensureDeviceModel(cap);
      if (model !== null) {
        this.infoText = t('model.detected') + '：' + model.label;
      } else {
        this.infoText = '';
      }
    } catch (error) {
      this.infoText = '';
    }
  }

  private matchProfile(device: ScanDeviceItem): void {
    for (let i = 0; i < this.profiles.length; i++) {
      const profile = this.profiles[i];
      const nameMatch = profile.bluetoothName.length > 0 && profile.bluetoothName === device.name;
      const dataMatch = profile.bluetoothManufacturerData.length > 0 &&
        profile.bluetoothManufacturerData === device.manufacturerData;
      if (nameMatch || dataMatch) {
        AppStorage.setOrCreate<number>('activeDeviceId', profile.id);
        AppStorage.setOrCreate<string>('activeDeviceProfileName', profile.name);
        return;
      }
    }
  }

  private mapConnectError(error: BusinessError): string {
    const message = error.message;
    if (message.indexOf('BLE_SERVICE_DISCOVERY_FAILED') >= 0 ||
      message.indexOf('BLE_NUS_CHARACTERISTIC_MISSING') >= 0) {
      return t('ble.nusNotFound');
    }
    if (message.indexOf('BLE_NOT_CONNECTED') >= 0) {
      return t('err.notConnected');
    }
    return t('ble.connectFailed') + '：' + t('ble.guide');
  }

  private async bindProfile(profile: DeviceRecord): Promise<void> {
    const device = this.selectedDevice();
    if (device === null) {
      return;
    }
    try {
      await appDb.updateDeviceBinding(profile.id, device.name, device.manufacturerData);
      AppStorage.setOrCreate<number>('activeDeviceId', profile.id);
      AppStorage.setOrCreate<string>('activeDeviceProfileName', profile.name);
      await writeAudit('bind', ['bind ' + profile.name + ' <= ' + device.name + ' ' + device.manufacturerData], 'success', 'BLE binding updated');
      this.toast(t('ble.bindSuccess') + '：' + profile.name);
      this.showBind = false;
      await this.loadProfiles();
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private goDevices(): void {
    this.showBind = false;
    router.pushUrl({ url: 'pages/DevicesPage' }).catch((error: BusinessError) => {
      console.error('pushUrl failed: ' + error.message);
    });
  }

  private back(): void {
    router.back();
  }

  @Builder
  deviceRow(device: ScanDeviceItem) {
    Row({ space: 12 }) {
      Text('BT')
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.selectedId === device.deviceId ? '#04231F' : Palette.cyan)
        .width(40)
        .height(40)
        .textAlign(TextAlign.Center)
        .borderRadius(12)
        .backgroundColor(this.selectedId === device.deviceId ? Palette.accent : '#122A3A')
      Column({ space: 4 }) {
        Text(device.name.length > 0 ? device.name : t('common.unknown'))
          .fontSize(TextSize.body)
          .fontColor(Palette.text)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(device.deviceId)
          .fontSize(10)
          .fontColor(Palette.textFaint)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Column({ space: 4 }) {
        Text(device.rssi.toString() + ' dBm')
          .fontSize(10)
          .fontColor(device.rssi > -70 ? Palette.ok : Palette.warn)
        if (!device.connectable) {
          Text(t('common.unknown'))
            .fontSize(9)
            .fontColor(Palette.textFaint)
        }
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding(12)
    .borderRadius(Radius.control)
    .backgroundColor(this.selectedId === device.deviceId ? '#112A2C' : Palette.cardAlt)
    .border({ width: 1, color: this.selectedId === device.deviceId ? Palette.accent : Palette.border })
    .onClick(() => {
      this.selectedId = device.deviceId;
      this.selectedName = device.name.length > 0 ? device.name : device.deviceId;
      this.infoText = '';
    })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        PageHeader({
          title: t('ble.title'),
          subtitle: t('ble.subtitle'),
          onBack: () => {
            this.back();
          }
        })

        Scroll() {
          Column({ space: 12 }) {
            Column({ space: 10 }) {
              Row({ space: 10 }) {
                ActionButton({
                  label: this.scanning ? t('ble.stopScan') : (this.devices.length > 0 ? t('ble.refreshList') : t('ble.startScan')),
                  tone: this.scanning ? 'ghost' : 'primary',
                  active: this.connectingName.length === 0,
                  onTap: () => {
                    if (this.scanning) {
                      this.stopScan();
                    } else {
                      this.startScan();
                    }
                  }
                })
                Column({ space: 3 }) {
                  Text(this.serialOnly ? t('ble.filterNus') : t('ble.showAll'))
                    .fontSize(11)
                    .fontColor(Palette.textSub)
                  Toggle({ type: ToggleType.Switch, isOn: this.serialOnly })
                    .selectedColor(Palette.accent)
                    .switchPointColor('#062A26')
                    .onChange((isOn: boolean) => {
                      this.serialOnly = isOn;
                      this.applyFilter();
                    })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')

              if (this.scanning) {
                Row({ space: 8 }) {
                  LoadingProgress()
                    .width(16)
                    .height(16)
                    .color(Palette.accent)
                  Text(t('ble.scanning'))
                    .fontSize(11)
                    .fontColor(Palette.accent)
                  Blank()
                  Text(this.devices.length.toString() + ' ' + t('common.items'))
                    .fontSize(10)
                    .fontColor(Palette.textFaint)
                }
                .width('100%')
              }

              if (this.errorText.length > 0) {
                Text(this.errorText)
                  .fontSize(11)
                  .fontColor(Palette.danger)
                  .lineHeight(17)
                  .width('100%')
                  .padding(10)
                  .borderRadius(Radius.control)
                  .backgroundColor('#2A1414')
              }

              if (this.infoText.length > 0) {
                Text(this.infoText)
                  .fontSize(11)
                  .fontColor(Palette.ok)
                  .width('100%')
              }
            }
            .width('100%')
            .padding(14)
            .borderRadius(Radius.card)
            .backgroundColor(Palette.card)
            .border({ width: 1, color: Palette.border })

            if (this.selectedId.length > 0) {
              Column({ space: 10 }) {
                Row({ space: 8 }) {
                  StatusPill({
                    text: this.connectingName.length > 0 ? t('ble.connecting') : t('common.select'),
                    tone: this.connectingName.length > 0 ? 'warn' : 'info'
                  })
                  Text(this.selectedName)
                    .fontSize(TextSize.small)
                    .fontColor(Palette.text)
                    .maxLines(1)
                    .fontWeight(FontWeight.Medium)
                  Blank()
                  if (this.connectingName.length > 0) {
                    LoadingProgress()
                      .width(18)
                      .height(18)
                      .color(Palette.accent)
                  }
                }
                .width('100%')
                Row({ space: 10 }) {
                  ActionButton({
                    label: t('ble.connectAndOpen'),
                    tone: 'accent',
                    active: this.connectingName.length === 0,
                    onTap: () => {
                      this.connectSelected();
                    }
                  })
                  ActionButton({
                    label: t('ble.bindingTitle'),
                    tone: 'ghost',
                    active: this.connectingName.length === 0 && this.profiles.length > 0,
                    onTap: () => {
                      this.showBind = true;
                    }
                  })
                }
                .width('100%')
              }
              .width('100%')
              .padding(14)
              .borderRadius(Radius.card)
              .backgroundColor('#0E1E2C')
              .border({ width: 1, color: '#25465C' })
            }

            SectionTitle({ text: t('ble.bluetooth'), hint: this.devices.length.toString() + ' ' + t('common.items') })

            if (this.devices.length === 0) {
              EmptyState({ text: this.scanning ? t('ble.scanning') : t('ble.noDevices'), glyph: '⌁' })
            } else {
              Column({ space: 8 }) {
                ForEach(this.devices, (device: ScanDeviceItem) => {
                  this.deviceRow(device)
                }, (device: ScanDeviceItem) => device.deviceId)
              }
              .width('100%')
            }

            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Text('!')
                  .fontSize(12)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Palette.warn)
                  .width(22)
                  .height(22)
                  .textAlign(TextAlign.Center)
                  .borderRadius(11)
                  .backgroundColor('#3A2E12')
                Text(t('ble.guideTitle'))
                  .fontSize(TextSize.small)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.warn)
                Blank()
              }
              .width('100%')
              Text(t('ble.guide'))
                .fontSize(11)
                .fontColor(Palette.textSub)
                .lineHeight(18)
                .width('100%')
              Text(t('ble.scanTip'))
                .fontSize(10)
                .fontColor(Palette.textFaint)
                .lineHeight(16)
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .borderRadius(Radius.card)
            .backgroundColor('#1A160C')
            .border({ width: 1, color: '#4A3A12' })
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 28 })
          .alignItems(HorizontalAlign.Start)
        }
        .scrollBar(BarState.Off)
        .layoutWeight(1)
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Palette.bg)

      if (this.showBind) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(Palette.overlay)
            .onClick(() => {
              this.showBind = false;
            })
          Column({ space: 12 }) {
            Row() {
              Text(t('ble.bindingTitle'))
                .fontSize(TextSize.section)
                .fontColor(Palette.text)
                .fontWeight(FontWeight.Bold)
              Blank()
              Button(t('common.close'))
                .type(ButtonType.Normal)
                .fontSize(TextSize.tiny)
                .fontColor(Palette.textSub)
                .backgroundColor(Palette.cardAlt)
                .borderRadius(Radius.control)
                .height(30)
                .onClick(() => {
                  this.showBind = false;
                })
            }
            .width('100%')
            Text(t('ble.selectProfile'))
              .fontSize(TextSize.tiny)
              .fontColor(Palette.textFaint)
              .width('100%')
            if (this.profiles.length === 0) {
              EmptyState({ text: t('dev.noDevices'), glyph: '□' })
              ActionButton({
                label: t('dev.newDevice'),
                tone: 'primary',
                onTap: () => {
                  this.goDevices();
                }
              })
            } else {
              Scroll() {
                Column({ space: 8 }) {
                  ForEach(this.profiles, (profile: DeviceRecord) => {
                    Row({ space: 10 }) {
                      Column({ space: 3 }) {
                        Text(profile.name)
                          .fontSize(TextSize.body)
                          .fontColor(Palette.text)
                          .fontWeight(FontWeight.Medium)
                        Text(profile.bluetoothName.length > 0 ? profile.bluetoothName : t('ble.unbound'))
                          .fontSize(10)
                          .fontColor(Palette.textFaint)
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)
                      Text(t('common.binding'))
                        .fontSize(TextSize.tiny)
                        .fontColor(Palette.accent)
                    }
                    .width('100%')
                    .padding(12)
                    .borderRadius(Radius.control)
                    .backgroundColor(Palette.cardAlt)
                    .border({ width: 1, color: Palette.border })
                    .onClick(() => {
                      this.bindProfile(profile);
                    })
                  }, (profile: DeviceRecord) => profile.id.toString())
                }
                .width('100%')
              }
              .width('100%')
              .constraintSize({ maxHeight: 320 })
              .scrollBar(BarState.Auto)
            }
          }
          .width('88%')
          .constraintSize({ maxWidth: 520 })
          .padding(18)
          .borderRadius(Radius.card)
          .backgroundColor(Palette.card)
          .border({ width: 1, color: Palette.borderStrong })
          .shadow({ radius: 30, color: '#99000000', offsetY: 10 })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}
