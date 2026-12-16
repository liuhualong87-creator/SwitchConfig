import { router } from '@kit.ArkUI';
import { t } from '../common/I18n';
import { Palette, Radius, TextSize } from '../common/Theme';
import { DeviceRecord, ProjectRecord, SiteRecord } from '../common/Models';
import { appDb } from '../common/Store';
import {
  ActionButton, DangerSheet, EmptyState, FormInput, PageHeader
} from '../components/CommonViews';

@Entry
@Component
struct DevicesPage {
  @StorageLink('lang') lang: string = 'zh';
  @State tab: string = 'projects';
  @State projects: ProjectRecord[] = [];
  @State sites: SiteRecord[] = [];
  @State allSites: SiteRecord[] = [];
  @State devices: DeviceRecord[] = [];
  @State selectedProjectId: number = 0;
  @State selectedSiteId: number = 0;
  @State showProjectForm: boolean = false;
  @State showSiteForm: boolean = false;
  @State showDeviceForm: boolean = false;
  @State projectName: string = '';
  @State projectCountry: string = '';
  @State projectRemark: string = '';
  @State siteName: string = '';
  @State siteLocation: string = '';
  @State deviceName: string = '';
  @State deviceBtName: string = '';
  @State deviceManufacturer: string = '';
  @State deviceSerial: string = '';
  @State deviceMgmtIp: string = '';
  @State deviceVlan: string = '10';
  @State deviceRemark: string = '';
  @State showDelete: boolean = false;
  @State deleteMessage: string = '';
  private deleteKind: string = '';
  private deleteId: number = 0;

  aboutToAppear(): void {
    this.loadAll();
  }

  onPageShow(): void {
    this.loadAll();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private async loadAll(): Promise<void> {
    try {
      this.projects = await appDb.listProjects();
      this.allSites = await appDb.listAllSites();
      this.devices = await appDb.listDevices();
      if (this.selectedProjectId > 0) {
        this.sites = await appDb.listSites(this.selectedProjectId);
      }
      const active = AppStorage.get<number>('activeDeviceId');
      if (active !== undefined && active > 0) {
        for (let i = 0; i < this.devices.length; i++) {
          if (this.devices[i].id === active) {
            this.selectedSiteId = this.devices[i].siteId;
          }
        }
      }
    } catch (error) {
      this.projects = [];
    }
  }

  private siteNameOf(siteId: number): string {
    for (let i = 0; i < this.allSites.length; i++) {
      if (this.allSites[i].id === siteId) {
        return this.allSites[i].name;
      }
    }
    return t('common.none');
  }

  private projectNameOf(siteId: number): string {
    for (let i = 0; i < this.allSites.length; i++) {
      if (this.allSites[i].id === siteId) {
        for (let j = 0; j < this.projects.length; j++) {
          if (this.projects[j].id === this.allSites[i].projectId) {
            return this.projects[j].name;
          }
        }
      }
    }
    return '';
  }

  private async addProject(): Promise<void> {
    if (this.projectName.trim().length === 0) {
      this.toast(t('dev.required'));
      return;
    }
    try {
      const id = await appDb.addProject(this.projectName.trim(), this.projectCountry.trim(),
        this.projectRemark.trim(), new Date().toISOString());
      this.projectName = '';
      this.projectCountry = '';
      this.projectRemark = '';
      this.selectedProjectId = id;
      this.showProjectForm = false;
      await this.loadAll();
      this.sites = await appDb.listSites(id);
      this.toast(t('dev.added'));
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private async addSite(): Promise<void> {
    if (this.selectedProjectId <= 0) {
      this.toast(t('dev.selectProject'));
      return;
    }
    if (this.siteName.trim().length === 0) {
      this.toast(t('dev.required'));
      return;
    }
    try {
      const id = await appDb.addSite(this.selectedProjectId, this.siteName.trim(), this.siteLocation.trim());
      this.siteName = '';
      this.siteLocation = '';
      this.selectedSiteId = id;
      this.showSiteForm = false;
      await this.loadAll();
      this.sites = await appDb.listSites(this.selectedProjectId);
      this.toast(t('dev.added'));
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private async addDevice(): Promise<void> {
    if (this.selectedSiteId <= 0) {
      this.toast(t('dev.selectSite'));
      return;
    }
    if (this.deviceName.trim().length === 0) {
      this.toast(t('dev.required'));
      return;
    }
    const vlan = Number(this.deviceVlan);
    const device: DeviceRecord = {
      id: 0,
      siteId: this.selectedSiteId,
      name: this.deviceName.trim(),
      bluetoothName: this.deviceBtName.trim(),
      bluetoothManufacturerData: this.deviceManufacturer.trim(),
      serialNo: this.deviceSerial.trim(),
      managementIp: this.deviceMgmtIp.trim(),
      vlanId: isNaN(vlan) ? 0 : vlan,
      remark: this.deviceRemark.trim()
    };
    try {
      await appDb.addDevice(device);
      this.deviceName = '';
      this.deviceBtName = '';
      this.deviceManufacturer = '';
      this.deviceSerial = '';
      this.deviceMgmtIp = '';
      this.deviceRemark = '';
      this.showDeviceForm = false;
      await this.loadAll();
      this.toast(t('dev.added'));
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private async selectProject(id: number): Promise<void> {
    this.selectedProjectId = id;
    try {
      this.sites = await appDb.listSites(id);
    } catch (error) {
      this.sites = [];
    }
  }

  private askDelete(kind: string, id: number, message: string): void {
    this.deleteKind = kind;
    this.deleteId = id;
    this.deleteMessage = message;
    this.showDelete = true;
  }

  private async performDelete(): Promise<void> {
    this.showDelete = false;
    try {
      if (this.deleteKind === 'device') {
        await appDb.deleteDevice(this.deleteId);
      } else if (this.deleteKind === 'site') {
        const devices = await appDb.listDevicesBySite(this.deleteId);
        for (let i = 0; i < devices.length; i++) {
          await appDb.deleteDevice(devices[i].id);
        }
        await appDb.deleteSite(this.deleteId);
        if (this.selectedSiteId === this.deleteId) {
          this.selectedSiteId = 0;
        }
      } else if (this.deleteKind === 'project') {
        const sites = await appDb.listSites(this.deleteId);
        for (let i = 0; i < sites.length; i++) {
          const devices = await appDb.listDevicesBySite(sites[i].id);
          for (let j = 0; j < devices.length; j++) {
            await appDb.deleteDevice(devices[j].id);
          }
          await appDb.deleteSite(sites[i].id);
        }
        await appDb.deleteProject(this.deleteId);
        if (this.selectedProjectId === this.deleteId) {
          this.selectedProjectId = 0;
          this.selectedSiteId = 0;
          this.sites = [];
        }
      }
      await this.loadAll();
      this.toast(t('dev.deleted'));
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private goBindings(): void {
    router.pushUrl({ url: 'pages/BluetoothPage' }).catch(() => {
      console.error('pushUrl failed');
    });
  }

  @Builder
  tabItem(key: string, label: string) {
    Text(label)
      .fontSize(TextSize.small)
      .fontColor(this.tab === key ? '#04231F' : Palette.textSub)
      .fontWeight(this.tab === key ? FontWeight.Bold : FontWeight.Normal)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .padding({ top: 9, bottom: 9 })
      .borderRadius(9)
      .backgroundColor(this.tab === key ? Palette.accent : Color.Transparent)
      .onClick(() => {
        this.tab = key;
      })
  }

  @Builder
  siteChip(site: SiteRecord) {
    Text(site.name)
      .fontSize(10)
      .fontColor(this.selectedSiteId === site.id ? '#04231F' : Palette.textSub)
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.selectedSiteId === site.id ? Palette.accent : Palette.cardAlt)
      .border({ width: 1, color: this.selectedSiteId === site.id ? Palette.accent : Palette.border })
      .onClick(() => {
        this.selectedSiteId = site.id;
      })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        PageHeader({
          title: t('dev.title'),
          subtitle: t('dev.subtitle'),
          onBack: () => {
            this.back();
          }
        })

        Column() {
          Row({ space: 4 }) {
            this.tabItem('projects', t('dev.projects'))
            this.tabItem('devices', t('dev.devices'))
          }
          .width('100%')
          .padding(4)
          .borderRadius(12)
          .backgroundColor(Palette.cardAlt)
          .border({ width: 1, color: Palette.border })
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 8 })

        Scroll() {
          Column({ space: 12 }) {
            if (this.tab === 'projects') {
              Row() {
                Text(t('dev.projects'))
                  .fontSize(TextSize.section)
                  .fontColor(Palette.text)
                  .fontWeight(FontWeight.Bold)
                Blank()
                ActionButton({
                  label: this.showProjectForm ? t('common.close') : t('dev.newProject'),
                  tone: 'ghost',
                  compact: true,
                  onTap: () => {
                    this.showProjectForm = !this.showProjectForm;
                  }
                })
              }
              .width('100%')

              if (this.showProjectForm) {
                Column({ space: 10 }) {
                  FormInput({
                    label: t('dev.projectName'),
                    placeholder: 'Togo University',
                    value: this.projectName,
                    required: true,
                    onChange: (value: string) => {
                      this.projectName = value;
                    }
                  })
                  FormInput({
                    label: t('dev.country'),
                    placeholder: 'Togo / Ethiopia',
                    value: this.projectCountry,
                    onChange: (value: string) => {
                      this.projectCountry = value;
                    }
                  })
                  FormInput({
                    label: t('common.note'),
                    placeholder: t('common.note'),
                    value: this.projectRemark,
                    onChange: (value: string) => {
                      this.projectRemark = value;
                    }
                  })
                  ActionButton({
                    label: t('common.add'),
                    tone: 'primary',
                    active: this.projectName.trim().length > 0,
                    onTap: () => {
                      this.addProject();
                    }
                  })
                }
                .width('100%')
                .padding(14)
                .borderRadius(Radius.card)
                .backgroundColor(Palette.card)
                .border({ width: 1, color: Palette.border })
              }

              if (this.projects.length === 0) {
                EmptyState({ text: t('dev.noProjects'), glyph: '□' })
              } else {
                Column({ space: 8 }) {
                  ForEach(this.projects, (project: ProjectRecord) => {
                    Row({ space: 10 }) {
                      Text('PRJ')
                        .fontSize(9)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(this.selectedProjectId === project.id ? '#04231F' : Palette.cyan)
                        .width(38)
                        .height(38)
                        .textAlign(TextAlign.Center)
                        .borderRadius(11)
                        .backgroundColor(this.selectedProjectId === project.id ? Palette.accent : '#122A3A')
                      Column({ space: 3 }) {
                        Text(project.name)
                          .fontSize(TextSize.small)
                          .fontColor(Palette.text)
                          .fontWeight(FontWeight.Medium)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text((project.country.length > 0 ? project.country : t('common.none')) +
                          (project.remark.length > 0 ? ' · ' + project.remark : ''))
                          .fontSize(10)
                          .fontColor(Palette.textFaint)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)
                      Text('DEL')
                        .fontSize(9)
                        .fontColor(Palette.danger)
                        .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                        .borderRadius(4)
                        .backgroundColor('#3B1B1D')
                        .onClick(() => {
                          this.askDelete('project', project.id, t('dev.deleteWarn') + '\n' + project.name);
                        })
                    }
                    .width('100%')
                    .padding(11)
                    .borderRadius(Radius.control)
                    .backgroundColor(this.selectedProjectId === project.id ? '#0F2A28' : Palette.card)
                    .border({ width: 1, color: this.selectedProjectId === project.id ? Palette.accent : Palette.border })
                    .onClick(() => {
                      this.selectProject(project.id);
                    })
                  }, (project: ProjectRecord) => project.id.toString())
                }
                .width('100%')
              }

              if (this.selectedProjectId > 0) {
                Row() {
                  Text(t('dev.sites'))
                    .fontSize(TextSize.section)
                    .fontColor(Palette.text)
                    .fontWeight(FontWeight.Bold)
                  Blank()
                  ActionButton({
                    label: this.showSiteForm ? t('common.close') : t('dev.newSite'),
                    tone: 'ghost',
                    compact: true,
                    onTap: () => {
                      this.showSiteForm = !this.showSiteForm;
                    }
                  })
                }
                .width('100%')

                if (this.showSiteForm) {
                  Column({ space: 10 }) {
                    FormInput({
                      label: t('dev.siteName'),
                      placeholder: 'DC-1 / 2F',
                      value: this.siteName,
                      required: true,
                      onChange: (value: string) => {
                        this.siteName = value;
                      }
                    })
                    FormInput({
                      label: t('dev.location'),
                      placeholder: t('dev.location'),
                      value: this.siteLocation,
                      onChange: (value: string) => {
                        this.siteLocation = value;
                      }
                    })
                    ActionButton({
                      label: t('common.add'),
                      tone: 'primary',
                      active: this.siteName.trim().length > 0,
                      onTap: () => {
                        this.addSite();
                      }
                    })
                  }
                  .width('100%')
                  .padding(14)
                  .borderRadius(Radius.card)
                  .backgroundColor(Palette.card)
                  .border({ width: 1, color: Palette.border })
                }

                if (this.sites.length === 0) {
                  EmptyState({ text: t('dev.noSites'), glyph: '△' })
                } else {
                  Column({ space: 8 }) {
                    ForEach(this.sites, (site: SiteRecord) => {
                      Row({ space: 10 }) {
                        Column({ space: 3 }) {
                          Text(site.name)
                            .fontSize(TextSize.small)
                            .fontColor(Palette.text)
                            .fontWeight(FontWeight.Medium)
                          Text(site.location.length > 0 ? site.location : t('common.none'))
                            .fontSize(10)
                            .fontColor(Palette.textFaint)
                        }
                        .alignItems(HorizontalAlign.Start)
                        .layoutWeight(1)
                        Text('DEV')
                          .fontSize(9)
                          .fontColor(Palette.accent)
                          .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                          .borderRadius(4)
                          .backgroundColor('#0F2A28')
                          .onClick(() => {
                            this.selectedSiteId = site.id;
                            this.tab = 'devices';
                            this.showDeviceForm = true;
                          })
                        Text('DEL')
                          .fontSize(9)
                          .fontColor(Palette.danger)
                          .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                          .borderRadius(4)
                          .backgroundColor('#3B1B1D')
                          .onClick(() => {
                            this.askDelete('site', site.id, t('dev.deleteWarn') + '\n' + site.name);
                          })
                      }
                      .width('100%')
                      .padding(11)
                      .borderRadius(Radius.control)
                      .backgroundColor(Palette.cardAlt)
                      .border({ width: 1, color: Palette.border })
                    }, (site: SiteRecord) => site.id.toString())
                  }
                  .width('100%')
                }
              }

              Text(t('dev.tip'))
                .fontSize(10)
                .fontColor(Palette.textFaint)
                .lineHeight(16)
                .width('100%')
            } else {
              Row() {
                Text(t('dev.devices'))
                  .fontSize(TextSize.section)
                  .fontColor(Palette.text)
                  .fontWeight(FontWeight.Bold)
                Blank()
                ActionButton({
                  label: this.showDeviceForm ? t('common.close') : t('dev.newDevice'),
                  tone: 'ghost',
                  compact: true,
                  onTap: () => {
                    this.showDeviceForm = !this.showDeviceForm;
                  }
                })
              }
              .width('100%')

              if (this.showDeviceForm) {
                Column({ space: 10 }) {
                  Text(t('dev.selectSite'))
                    .fontSize(TextSize.small)
                    .fontColor(Palette.textSub)
                    .width('100%')
                  if (this.allSites.length === 0) {
                    Text(t('dev.noSites'))
                      .fontSize(11)
                      .fontColor(Palette.textFaint)
                      .width('100%')
                  } else {
                    Flex({ wrap: FlexWrap.Wrap }) {
                      ForEach(this.allSites, (site: SiteRecord) => {
                        Column() {
                          this.siteChip(site)
                        }
                        .margin({ right: 6, bottom: 6 })
                      }, (site: SiteRecord) => site.id.toString())
                    }
                    .width('100%')
                  }
                  FormInput({
                    label: t('dev.deviceName'),
                    placeholder: 'SW-ACC-01',
                    value: this.deviceName,
                    required: true,
                    onChange: (value: string) => {
                      this.deviceName = value;
                    }
                  })
                  FormInput({
                    label: t('dev.bluetoothName'),
                    placeholder: 'SC-BCL21-<SN>',
                    value: this.deviceBtName,
                    onChange: (value: string) => {
                      this.deviceBtName = value;
                    }
                  })
                  FormInput({
                    label: t('dev.manufacturerData'),
                    placeholder: t('common.optional'),
                    value: this.deviceManufacturer,
                    onChange: (value: string) => {
                      this.deviceManufacturer = value;
                    }
                  })
                  FormInput({
                    label: t('dev.serialNo'),
                    placeholder: '210235...',
                    value: this.deviceSerial,
                    onChange: (value: string) => {
                      this.deviceSerial = value;
                    }
                  })
                  FormInput({
                    label: t('dev.mgmtIp'),
                    placeholder: '192.168.10.2',
                    value: this.deviceMgmtIp,
                    onChange: (value: string) => {
                      this.deviceMgmtIp = value;
                    }
                  })
                  FormInput({
                    label: t('dev.mgmtVlan'),
                    placeholder: '10',
                    value: this.deviceVlan,
                    numeric: true,
                    onChange: (value: string) => {
                      this.deviceVlan = value;
                    }
                  })
                  FormInput({
                    label: t('common.note'),
                    placeholder: t('dev.bindHint'),
                    value: this.deviceRemark,
                    onChange: (value: string) => {
                      this.deviceRemark = value;
                    }
                  })
                  ActionButton({
                    label: t('common.add'),
                    tone: 'primary',
                    active: this.deviceName.trim().length > 0 && this.selectedSiteId > 0,
                    onTap: () => {
                      this.addDevice();
                    }
                  })
                }
                .width('100%')
                .padding(14)
                .borderRadius(Radius.card)
                .backgroundColor(Palette.card)
                .border({ width: 1, color: Palette.border })
              }

              if (this.devices.length === 0) {
                EmptyState({ text: t('dev.noDevices'), glyph: '▣' })
              } else {
                Column({ space: 8 }) {
                  ForEach(this.devices, (device: DeviceRecord) => {
                    Row({ space: 10 }) {
                      Text('SW')
                        .fontSize(10)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(Palette.accent)
                        .width(38)
                        .height(38)
                        .textAlign(TextAlign.Center)
                        .borderRadius(11)
                        .backgroundColor('#0F2A28')
                      Column({ space: 3 }) {
                        Text(device.name)
                          .fontSize(TextSize.small)
                          .fontColor(Palette.text)
                          .fontWeight(FontWeight.Medium)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(this.projectNameOf(device.siteId) + ' / ' + this.siteNameOf(device.siteId) +
                          (device.managementIp.length > 0 ? ' · ' + device.managementIp : ''))
                          .fontSize(10)
                          .fontColor(Palette.textFaint)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(device.bluetoothName.length > 0 ? device.bluetoothName : t('ble.unbound'))
                          .fontSize(10)
                          .fontColor(device.bluetoothName.length > 0 ? Palette.cyan : Palette.textFaint)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)
                      Text('DEL')
                        .fontSize(9)
                        .fontColor(Palette.danger)
                        .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                        .borderRadius(4)
                        .backgroundColor('#3B1B1D')
                        .onClick(() => {
                          this.askDelete('device', device.id, t('dev.deleteWarn') + '\n' + device.name);
                        })
                    }
                    .width('100%')
                    .padding(11)
                    .borderRadius(Radius.control)
                    .backgroundColor(Palette.card)
                    .border({ width: 1, color: Palette.border })
                  }, (device: DeviceRecord) => device.id.toString())
                }
                .width('100%')
              }

              Column({ space: 8 }) {
                Text(t('dev.bindHint'))
                  .fontSize(11)
                  .fontColor(Palette.textSub)
                  .lineHeight(17)
                  .width('100%')
                ActionButton({
                  label: t('ble.bindingTitle'),
                  tone: 'ghost',
                  compact: true,
                  onTap: () => {
                    this.goBindings();
                  }
                })
              }
              .width('100%')
              .padding(14)
              .borderRadius(Radius.card)
              .backgroundColor(Palette.cardAlt)
              .border({ width: 1, color: Palette.border })
            }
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

      if (this.showDelete) {
        DangerSheet({
          title: t('common.delete'),
          message: this.deleteMessage,
          requireNote: false,
          confirmText: t('common.delete'),
          onConfirm: (note: string) => {
            this.performDelete();
          },
          onCancel: () => {
            this.showDelete = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
