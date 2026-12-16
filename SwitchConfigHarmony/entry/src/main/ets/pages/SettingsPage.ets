import { router } from '@kit.ArkUI';
import { t } from '../common/I18n';
import { Palette, Radius, TextSize, shortTime } from '../common/Theme';
import { AppSettings, AuditRecord, ProjectRecord, DeviceRecord, BackupRecord } from '../common/Models';
import { appDb } from '../common/Store';
import { settingsService } from '../common/Settings';
import { writeAudit, auditLabel, verifyAuditChain, AuditVerifyResult } from '../common/Audit';
import { exportsDir, writeTextFile, safeStamp } from '../common/Files';
import { testTcpReachable } from '../core/NetTest';
import { exportDatabase, importDatabase } from '../core/DataBackup';
import { isPrivateIp } from '../core/VrpParser';
import {
  ActionButton, DangerSheet, EmptyState, FormInput, PageHeader, SectionTitle, StatusPill
} from '../components/CommonViews';

@Entry
@Component
struct SettingsPage {
  @StorageLink('lang') lang: string = 'zh';
  @StorageLink('expertMode') expertMode: boolean = false;
  @StorageLink('autoVerify') autoVerify: boolean = true;
  @StorageLink('fastTimeout') fastTimeout: number = 2000;
  @StorageLink('displayTimeout') displayTimeout: number = 30000;
  @StorageLink('keygenTimeout') keygenTimeout: number = 60000;
  @StorageLink('saveTimeout') saveTimeout: number = 15000;
  @StorageLink('diffBeforeDeploy') diffBeforeDeploy: boolean = true;
  @StorageLink('autoReconnect') autoReconnect: boolean = true;
  @StorageLink('keepaliveEnabled') keepaliveEnabled: boolean = false;
  @StorageLink('reconnectAttempts') reconnectAttempts: number = 3;
  @StorageLink('reconnectIntervalMs') reconnectIntervalMs: number = 3000;
  @StorageLink('keepaliveIntervalMs') keepaliveIntervalMs: number = 60000;
  @StorageLink('operator') operator: string = 'engineer';
  @State fastText: string = '2000';
  @State displayText: string = '30000';
  @State keygenText: string = '60000';
  @State saveText: string = '15000';
  @State reconnectAttemptsText: string = '3';
  @State reconnectIntervalText: string = '3000';
  @State keepaliveIntervalText: string = '60000';
  @State operatorText: string = 'engineer';
  @State audits: AuditRecord[] = [];
  @State auditCount: number = 0;
  @State showAllAudit: boolean = false;
  @State showExpertConfirm: boolean = false;
  @State projectCount: number = 0;
  @State deviceCount: number = 0;
  @State backupCount: number = 0;
  @State sshIp: string = '192.168.10.2';
  @State sshPort: string = '22';
  @State sshTesting: boolean = false;
  @State sshResult: string = '';
  @State sshOk: boolean = false;
  @State auditVerifyText: string = '';
  @State auditVerifying: boolean = false;
  @State dbPassword: string = '';
  @State dbPath: string = '';
  @State dbBusy: boolean = false;

  aboutToAppear(): void {
    this.fastText = this.fastTimeout.toString();
    this.displayText = this.displayTimeout.toString();
    this.keygenText = this.keygenTimeout.toString();
    this.saveText = this.saveTimeout.toString();
    this.reconnectAttemptsText = this.reconnectAttempts.toString();
    this.reconnectIntervalText = this.reconnectIntervalMs.toString();
    this.keepaliveIntervalText = this.keepaliveIntervalMs.toString();
    this.operatorText = this.operator;
    this.loadStats();
    this.loadAudits();
  }

  onPageShow(): void {
    this.loadStats();
    this.loadAudits();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private async loadStats(): Promise<void> {
    try {
      const projects: ProjectRecord[] = await appDb.listProjects();
      const devices: DeviceRecord[] = await appDb.listDevices();
      const backups: BackupRecord[] = await appDb.listBackups();
      this.projectCount = projects.length;
      this.deviceCount = devices.length;
      this.backupCount = backups.length;
    } catch (error) {
      console.error('stats failed');
    }
  }

  private async loadAudits(): Promise<void> {
    try {
      this.auditCount = await appDb.countAudits();
      this.audits = await appDb.listAudits(this.showAllAudit ? 100 : 10);
    } catch (error) {
      this.audits = [];
    }
  }

  private currentSettings(): AppSettings {
    const settings = new AppSettings();
    settings.lang = this.lang;
    settings.fastTimeout = this.num(this.fastText, this.fastTimeout);
    settings.displayTimeout = this.num(this.displayText, this.displayTimeout);
    settings.keygenTimeout = this.num(this.keygenText, this.keygenTimeout);
    settings.saveTimeout = this.num(this.saveText, this.saveTimeout);
    settings.diffBeforeDeploy = this.diffBeforeDeploy;
    settings.autoReconnect = this.autoReconnect;
    settings.keepaliveEnabled = this.keepaliveEnabled;
    settings.reconnectAttempts = this.numMin(this.reconnectAttemptsText, this.reconnectAttempts, 1, 10);
    settings.reconnectIntervalMs = this.numMin(this.reconnectIntervalText, this.reconnectIntervalMs, 500, 60000);
    settings.keepaliveIntervalMs = this.numMin(this.keepaliveIntervalText, this.keepaliveIntervalMs, 5000, 600000);
    settings.expertMode = this.expertMode;
    settings.operator = this.operatorText.trim().length > 0 ? this.operatorText.trim() : 'engineer';
    settings.autoVerify = this.autoVerify;
    return settings;
  }

  private numMin(value: string, fallback: number, min: number, max: number): number {
    const n = Number(value.trim());
    if (isNaN(n) || n < min || n > max) {
      return fallback;
    }
    return Math.floor(n);
  }

  private num(value: string, fallback: number): number {
    const n = Number(value.trim());
    if (isNaN(n) || n < 500 || n > 300000) {
      return fallback;
    }
    return Math.floor(n);
  }

  private async persist(showToast: boolean): Promise<void> {
    const settings = this.currentSettings();
    if (settings.fastTimeout !== Number(this.fastText) ||
      settings.displayTimeout !== Number(this.displayText) ||
      settings.keygenTimeout !== Number(this.keygenText) ||
      settings.saveTimeout !== Number(this.saveText)) {
      this.toast(t('set.timeoutInvalid'));
      return;
    }
    try {
      await settingsService.save(settings);
      AppStorage.setOrCreate<string>('lang', settings.lang);
      AppStorage.setOrCreate<number>('fastTimeout', settings.fastTimeout);
      AppStorage.setOrCreate<number>('displayTimeout', settings.displayTimeout);
      AppStorage.setOrCreate<number>('keygenTimeout', settings.keygenTimeout);
      AppStorage.setOrCreate<number>('saveTimeout', settings.saveTimeout);
      AppStorage.setOrCreate<boolean>('diffBeforeDeploy', settings.diffBeforeDeploy);
      AppStorage.setOrCreate<boolean>('autoReconnect', settings.autoReconnect);
      AppStorage.setOrCreate<boolean>('keepaliveEnabled', settings.keepaliveEnabled);
      AppStorage.setOrCreate<number>('reconnectAttempts', settings.reconnectAttempts);
      AppStorage.setOrCreate<number>('reconnectIntervalMs', settings.reconnectIntervalMs);
      AppStorage.setOrCreate<number>('keepaliveIntervalMs', settings.keepaliveIntervalMs);
      AppStorage.setOrCreate<boolean>('expertMode', settings.expertMode);
      AppStorage.setOrCreate<string>('operator', settings.operator);
      AppStorage.setOrCreate<boolean>('autoVerify', settings.autoVerify);
      if (showToast) {
        this.toast(t('set.saved'));
      }
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private async changeLanguage(lang: string): Promise<void> {
    this.lang = lang;
    await this.persist(false);
    this.toast(t('set.languageChanged'));
  }

  private toggleAuditList(): void {
    this.showAllAudit = !this.showAllAudit;
    this.loadAudits();
  }

  private async exportAudit(): Promise<void> {
    try {
      const list = await appDb.listAudits(500);
      let content = 'SwitchConfig audit log\n' + new Date().toISOString() + '\n';
      content += 'time\ttype\toperator\tresult\tdevice\tdetail\n';
      for (let i = 0; i < list.length; i++) {
        const item = list[i];
        const detail = item.commandContent.replace(/\n/g, ' | ').replace(/\t/g, ' ');
        content += item.operateTime + '\t' + item.operateType + '\t' + item.operator + '\t' +
          item.result + '\t' + item.deviceId.toString() + '\t' + detail + '\t' + item.remark + '\n';
      }
      const path = writeTextFile(exportsDir(), 'audit-' + safeStamp() + '.csv', content);
      this.toast(t('set.auditExported') + '：' + path);
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private async verifyChain(): Promise<void> {
    this.auditVerifying = true;
    try {
      const result: AuditVerifyResult = await verifyAuditChain();
      if (result.ok) {
        this.auditVerifyText = t('set.chainOk') + ' (' + result.valid.toString() + '/' + result.total.toString() + ')';
      } else {
        this.auditVerifyText = t('set.chainBroken') + ' #' + result.brokenId.toString();
      }
    } catch (error) {
      this.auditVerifyText = t('common.operationFailed');
    }
    this.auditVerifying = false;
  }

  private async backupDb(): Promise<void> {
    this.dbBusy = true;
    try {
      const path = await exportDatabase(this.dbPassword);
      this.dbPath = path;
      this.toast(t('db.exported') + '：' + path);
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
    this.dbBusy = false;
  }

  private async restoreDb(): Promise<void> {
    if (this.dbPath.trim().length === 0) {
      this.toast(t('db.pathRequired'));
      return;
    }
    this.dbBusy = true;
    try {
      await importDatabase(this.dbPath.trim(), this.dbPassword);
      this.toast(t('db.restored'));
    } catch (error) {
      const message = error instanceof Error ? error.message : t('common.operationFailed');
      this.toast(message);
    }
    this.dbBusy = false;
  }

  private async confirmExpert(note: string): Promise<void> {
    this.showExpertConfirm = false;
    this.expertMode = true;
    await this.persist(false);
    await writeAudit('expert', ['expert mode enabled'], 'success', note);
    this.toast(t('common.expertModeOn'));
    this.loadAudits();
  }

  private async testSsh(): Promise<void> {
    const ip = this.sshIp.trim();
    const port = Number(this.sshPort.trim());
    if (!isPrivateIp(ip)) {
      this.sshOk = false;
      this.sshResult = t('set.sshPrivateOnly');
      return;
    }
    if (isNaN(port) || port < 1 || port > 65535) {
      this.sshOk = false;
      this.sshResult = t('common.invalidInput');
      return;
    }
    this.sshTesting = true;
    this.sshResult = t('set.testing');
    this.sshOk = false;
    const ok = await testTcpReachable(ip, port, 5000);
    this.sshTesting = false;
    this.sshOk = ok;
    this.sshResult = ok ? t('set.sshReachable') : t('set.sshUnreachable');
    await writeAudit('query', ['tcp ' + ip + ':' + port.toString()], ok ? 'success' : 'failed', 'ssh reachability');
    this.loadAudits();
  }

  private async disableExpert(): Promise<void> {
    this.expertMode = false;
    await this.persist(false);
    await writeAudit('expert', ['expert mode disabled'], 'success', '');
    this.toast(t('common.expertModeOff'));
    this.loadAudits();
  }

  @Builder
  languageButton(code: string, label: string) {
    Text(label)
      .fontSize(TextSize.small)
      .fontColor(this.lang === code ? '#04231F' : Palette.textSub)
      .fontWeight(this.lang === code ? FontWeight.Bold : FontWeight.Normal)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .padding({ top: 9, bottom: 9 })
      .borderRadius(9)
      .backgroundColor(this.lang === code ? Palette.accent : Palette.cardAlt)
      .border({ width: 1, color: this.lang === code ? Palette.accent : Palette.border })
      .onClick(() => {
        this.changeLanguage(code);
      })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        PageHeader({
          title: t('set.title'),
          subtitle: t('set.subtitle'),
          onBack: () => {
            this.back();
          }
        })

        Scroll() {
          Column({ space: 12 }) {
            Column({ space: 10 }) {
              Row() {
                Text(t('set.language'))
                  .fontSize(TextSize.small)
                  .fontColor(Palette.textSub)
                  .fontWeight(FontWeight.Medium)
                Blank()
                Text(t('set.languageHint'))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
              }
              .width('100%')
              Row({ space: 8 }) {
                this.languageButton('zh', '中文')
                this.languageButton('en', 'English')
                this.languageButton('fr', 'Français')
              }
              .width('100%')
            }
            .width('100%')
            .padding(14)
            .borderRadius(Radius.card)
            .backgroundColor(Palette.card)
            .border({ width: 1, color: Palette.border })

            Column({ space: 12 }) {
              Row() {
                Text(t('set.timeouts'))
                  .fontSize(TextSize.section)
                  .fontColor(Palette.text)
                  .fontWeight(FontWeight.Bold)
                Blank()
                Text(t('common.ms'))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
              }
              .width('100%')
              FormInput({
                label: t('set.fastTimeout'),
                placeholder: '2000',
                value: this.fastText,
                numeric: true,
                onChange: (value: string) => {
                  this.fastText = value;
                }
              })
              FormInput({
                label: t('set.displayTimeout'),
                placeholder: '30000',
                value: this.displayText,
                numeric: true,
                onChange: (value: string) => {
                  this.displayText = value;
                }
              })
              FormInput({
                label: t('set.keygenTimeout'),
                placeholder: '60000',
                value: this.keygenText,
                numeric: true,
                onChange: (value: string) => {
                  this.keygenText = value;
                }
              })
              FormInput({
                label: t('set.saveTimeout'),
                placeholder: '15000',
                value: this.saveText,
                numeric: true,
                onChange: (value: string) => {
                  this.saveText = value;
                }
              })
              FormInput({
                label: t('set.operator'),
                placeholder: 'engineer',
                value: this.operatorText,
                helper: t('set.operatorHint'),
                onChange: (value: string) => {
                  this.operatorText = value;
                }
              })
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(t('set.autoVerify'))
                    .fontSize(TextSize.small)
                    .fontColor(Palette.textSub)
                  Text(t('config.autoVerify'))
                    .fontSize(10)
                    .fontColor(Palette.textFaint)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.autoVerify })
                  .selectedColor(Palette.accent)
                  .switchPointColor('#062A26')
                  .onChange((isOn: boolean) => {
                    this.autoVerify = isOn;
                    this.persist(false);
                  })
              }
              .width('100%')
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(t('set.diffBeforeDeploy'))
                    .fontSize(TextSize.small)
                    .fontColor(Palette.textSub)
                  Text(t('set.diffHint'))
                    .fontSize(10)
                    .fontColor(Palette.textFaint)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.diffBeforeDeploy })
                  .selectedColor(Palette.accent)
                  .switchPointColor('#062A26')
                  .onChange((isOn: boolean) => {
                    this.diffBeforeDeploy = isOn;
                    this.persist(false);
                  })
              }
              .width('100%')
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(t('set.autoReconnect'))
                    .fontSize(TextSize.small)
                    .fontColor(Palette.textSub)
                  Text(t('set.autoReconnectHint'))
                    .fontSize(10)
                    .fontColor(Palette.textFaint)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.autoReconnect })
                  .selectedColor(Palette.accent)
                  .switchPointColor('#062A26')
                  .onChange((isOn: boolean) => {
                    this.autoReconnect = isOn;
                    this.persist(false);
                  })
              }
              .width('100%')
              if (this.autoReconnect) {
                Row({ space: 10 }) {
                  FormInput({
                    label: t('set.reconnectAttempts'),
                    placeholder: '3',
                    value: this.reconnectAttemptsText,
                    numeric: true,
                    onChange: (value: string) => {
                      this.reconnectAttemptsText = value;
                    }
                  })
                  FormInput({
                    label: t('set.reconnectInterval'),
                    placeholder: '3000',
                    value: this.reconnectIntervalText,
                    numeric: true,
                    onChange: (value: string) => {
                      this.reconnectIntervalText = value;
                    }
                  })
                }
                .width('100%')
              }
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(t('set.keepalive'))
                    .fontSize(TextSize.small)
                    .fontColor(Palette.textSub)
                  Text(t('set.keepaliveHint'))
                    .fontSize(10)
                    .fontColor(Palette.textFaint)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.keepaliveEnabled })
                  .selectedColor(Palette.accent)
                  .switchPointColor('#062A26')
                  .onChange((isOn: boolean) => {
                    this.keepaliveEnabled = isOn;
                    this.persist(false);
                  })
              }
              .width('100%')
              if (this.keepaliveEnabled) {
                FormInput({
                  label: t('set.keepaliveInterval'),
                  placeholder: '60000',
                  value: this.keepaliveIntervalText,
                  numeric: true,
                  onChange: (value: string) => {
                    this.keepaliveIntervalText = value;
                  }
                })
              }
              ActionButton({
                label: t('set.saveSettings'),
                tone: 'primary',
                onTap: () => {
                  this.persist(true);
                }
              })
            }
            .width('100%')
            .padding(14)
            .borderRadius(Radius.card)
            .backgroundColor(Palette.card)
            .border({ width: 1, color: Palette.border })

            Column({ space: 10 }) {
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(t('set.expert'))
                    .fontSize(TextSize.small)
                    .fontColor(this.expertMode ? Palette.warn : Palette.text)
                    .fontWeight(FontWeight.Medium)
                  Text(t('set.expertHint'))
                    .fontSize(10)
                    .fontColor(Palette.textFaint)
                    .lineHeight(15)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.expertMode })
                  .selectedColor(Palette.warn)
                  .switchPointColor('#2A2410')
                  .onChange((isOn: boolean) => {
                    if (isOn && !this.expertMode) {
                      this.showExpertConfirm = true;
                    } else if (!isOn && this.expertMode) {
                      this.disableExpert();
                    }
                  })
              }
              .width('100%')
              if (this.expertMode) {
                Text(t('set.expertWarn'))
                  .fontSize(10)
                  .fontColor(Palette.warn)
                  .lineHeight(15)
                  .width('100%')
              }
            }
            .width('100%')
            .padding(14)
            .borderRadius(Radius.card)
            .backgroundColor('#1A160C')
            .border({ width: 1, color: '#4A3A12' })

            Column({ space: 10 }) {
              Row() {
                Text(t('set.storage'))
                  .fontSize(TextSize.small)
                  .fontColor(Palette.textSub)
                  .fontWeight(FontWeight.Medium)
                Blank()
                Text(this.projectCount.toString() + ' / ' + this.deviceCount.toString() + ' / ' +
                  this.backupCount.toString())
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
              }
              .width('100%')
              Text(t('set.storageHint'))
                .fontSize(10)
                .fontColor(Palette.textFaint)
                .lineHeight(16)
                .width('100%')
              FormInput({
                label: t('db.password'),
                placeholder: t('db.passwordHint'),
                value: this.dbPassword,
                password: true,
                helper: t('db.passwordHint'),
                onChange: (value: string) => {
                  this.dbPassword = value;
                }
              })
              FormInput({
                label: t('db.path'),
                placeholder: '/data/.../scdb-xxx.scdb',
                value: this.dbPath,
                onChange: (value: string) => {
                  this.dbPath = value;
                }
              })
              Row({ space: 10 }) {
                ActionButton({
                  label: t('db.export'),
                  tone: 'primary',
                  active: !this.dbBusy,
                  onTap: () => {
                    this.backupDb();
                  }
                })
                ActionButton({
                  label: t('db.restore'),
                  tone: 'ghost',
                  active: !this.dbBusy && this.dbPath.trim().length > 0,
                  onTap: () => {
                    this.restoreDb();
                  }
                })
              }
              .width('100%')
              Text(t('db.restoreHint'))
                .fontSize(10)
                .fontColor(Palette.warn)
                .lineHeight(16)
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .borderRadius(Radius.card)
            .backgroundColor(Palette.card)
            .border({ width: 1, color: Palette.border })

            Column({ space: 10 }) {
              Row() {
                Text(t('set.sshTest'))
                  .fontSize(TextSize.small)
                  .fontColor(Palette.textSub)
                  .fontWeight(FontWeight.Medium)
                Blank()
                if (this.sshTesting) {
                  LoadingProgress()
                    .width(16)
                    .height(16)
                    .color(Palette.accent)
                }
              }
              .width('100%')
              Text(t('set.sshTestHint'))
                .fontSize(10)
                .fontColor(Palette.textFaint)
                .lineHeight(15)
                .width('100%')
              FormInput({
                label: t('dev.mgmtIp'),
                placeholder: '192.168.10.2',
                value: this.sshIp,
                onChange: (value: string) => {
                  this.sshIp = value;
                }
              })
              FormInput({
                label: t('set.sshPort'),
                placeholder: '22',
                value: this.sshPort,
                numeric: true,
                onChange: (value: string) => {
                  this.sshPort = value;
                }
              })
              ActionButton({
                label: t('set.sshTest'),
                tone: 'primary',
                active: !this.sshTesting,
                onTap: () => {
                  this.testSsh();
                }
              })
              if (this.sshResult.length > 0) {
                Text(this.sshResult)
                  .fontSize(11)
                  .fontColor(this.sshOk ? Palette.ok : Palette.warn)
                  .width('100%')
              }
            }
            .width('100%')
            .padding(14)
            .borderRadius(Radius.card)
            .backgroundColor(Palette.card)
            .border({ width: 1, color: Palette.border })

            Row() {
              Text(t('set.audit'))
                .fontSize(TextSize.section)
                .fontColor(Palette.text)
                .fontWeight(FontWeight.Bold)
              Text(' ' + this.auditCount.toString())
                .fontSize(10)
                .fontColor(Palette.textFaint)
              Blank()
              Text(this.showAllAudit ? t('common.close') : t('home.viewAll'))
                .fontSize(10)
                .fontColor(Palette.cyan)
                .onClick(() => {
                  this.toggleAuditList();
                })
              Text('EXP')
                .fontSize(10)
                .fontColor(Palette.accent)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(5)
                .backgroundColor('#0F2A28')
                .margin({ left: 8 })
                .onClick(() => {
                  this.exportAudit();
                })
              Text(t('set.verifyChain'))
                .fontSize(10)
                .fontColor(Palette.cyan)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(5)
                .backgroundColor('#122A3A')
                .margin({ left: 8 })
                .onClick(() => {
                  this.verifyChain();
                })
            }
            .width('100%')
            if (this.auditVerifying || this.auditVerifyText.length > 0) {
              Text(this.auditVerifying ? t('set.verifying') : this.auditVerifyText)
                .fontSize(10)
                .fontColor(Palette.textSub)
                .width('100%')
                .padding(8)
                .borderRadius(Radius.control)
                .backgroundColor(Palette.cardAlt)
            }

            if (this.audits.length === 0) {
              Column() {
                EmptyState({ text: t('set.auditEmpty'), glyph: '▦' })
              }
              .width('100%')
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })
            } else {
              Column() {
                ForEach(this.audits, (item: AuditRecord) => {
                  Column({ space: 4 }) {
                    Row({ space: 8 }) {
                      Text(auditLabel(item.operateType))
                        .fontSize(10)
                        .fontColor(Palette.cyan)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(4)
                        .backgroundColor('#122A3A')
                      Text(item.operator)
                        .fontSize(10)
                        .fontColor(Palette.textFaint)
                      Blank()
                      Text(shortTime(item.operateTime))
                        .fontSize(10)
                        .fontColor(Palette.textFaint)
                      StatusPill({
                        text: item.result === 'success' ? t('common.success') : t('common.failed'),
                        tone: item.result === 'success' ? 'ok' : 'danger'
                      })
                    }
                    .width('100%')
                    Text(item.commandContent.length > 0 ? item.commandContent : item.remark)
                      .fontSize(10)
                      .fontFamily('monospace')
                      .fontColor(Palette.textSub)
                      .maxLines(3)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                    if (item.remark.length > 0) {
                      Text(item.remark)
                        .fontSize(10)
                        .fontColor(Palette.textFaint)
                        .maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                    }
                  }
                  .width('100%')
                  .padding({ top: 9, bottom: 9 })
                  .border({ width: { bottom: 1 }, color: Palette.border })
                }, (item: AuditRecord) => item.id.toString())
              }
              .width('100%')
              .padding({ left: 14, right: 14 })
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })
            }

            SectionTitle({ text: t('set.safety'), hint: '' })
            Column({ space: 8 }) {
              Text(t('set.safetyText'))
                .fontSize(11)
                .fontColor(Palette.textSub)
                .lineHeight(18)
                .width('100%')
              Divider()
                .color(Palette.border)
              Text(t('set.about'))
                .fontSize(TextSize.small)
                .fontColor(Palette.text)
                .fontWeight(FontWeight.Bold)
                .width('100%')
              Text(t('set.aboutText'))
                .fontSize(10)
                .fontColor(Palette.textFaint)
                .lineHeight(16)
                .width('100%')
              Text(t('set.version') + '：1.1.0')
                .fontSize(10)
                .fontColor(Palette.textFaint)
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .borderRadius(Radius.card)
            .backgroundColor(Palette.card)
            .border({ width: 1, color: Palette.border })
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

      if (this.showExpertConfirm) {
        DangerSheet({
          title: t('set.expert'),
          message: t('set.expertWarn'),
          requireNote: true,
          confirmText: t('common.enabled'),
          onConfirm: (note: string) => {
            this.confirmExpert(note);
          },
          onCancel: () => {
            this.showExpertConfirm = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
