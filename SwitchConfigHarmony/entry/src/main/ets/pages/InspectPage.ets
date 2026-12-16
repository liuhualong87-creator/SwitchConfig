import { router } from '@kit.ArkUI';
import { t, errorLabel } from '../common/I18n';
import { Palette, Radius, TextSize } from '../common/Theme';
import { CheckItem, CommandResult } from '../common/Models';
import { consoleSession } from '../core/CommandEngine';
import { excerptForDisplay, stripAnsi, normalizeNewlines, parseAlarmSeverity, AlarmSummary } from '../core/VrpParser';
import { parseApSummary, parseDdmAlerts, parseLicenseSummary, ApSummary, DdmAlert, LicenseSummary } from '../core/Diagnostics';
import { writeAudit } from '../common/Audit';
import { appDb } from '../common/Store';
import { saveLogFile, fileSize } from '../common/Files';
import { exportAcceptanceReport, ReportMeta } from '../core/ReportExport';
import {
  ActionButton, EmptyState, PageHeader, SectionTitle, StatusPill, TaskOverlay
} from '../components/CommonViews';

class InspectTask {
  key: string = '';
  title: string = '';
  command: string = '';
  enabled: boolean = true;
}

class InspectResult {
  alarmText: string = '';
  extraText: string = '';
  key: string = '';
  title: string = '';
  command: string = '';
  success: boolean = false;
  output: string = '';
  elapsedMs: number = 0;
  error: string = '';
}

@Entry
@Component
struct InspectPage {
  @StorageLink('lang') lang: string = 'zh';
  @StorageLink('bleConnected') connected: boolean = false;
  @StorageLink('displayTimeout') displayTimeout: number = 30000;
  @State cpuOn: boolean = true;
  @State memOn: boolean = true;
  @State portOn: boolean = true;
  @State alarmOn: boolean = true;
  @State opticalOn: boolean = true;
  @State stackOn: boolean = false;
  @State trunkOn: boolean = false;
  @State apOn: boolean = false;
  @State licenseOn: boolean = false;
  @State results: InspectResult[] = [];
  @State expandedKey: string = '';
  @State showTask: boolean = false;
  @State running: boolean = false;
  @State finished: boolean = false;
  @State percent: number = 0;
  @State taskMessage: string = '';
  @State taskLog: string = '';
  @State lastSummary: string = '';
  @State exporting: boolean = false;
  @StorageLink('bleDeviceName') deviceName: string = '';
  @StorageLink('detectedModelName') detectedModel: string = '';
  @StorageLink('detectedVersion') detectedVersion: string = '';
  @StorageLink('operator') operator: string = 'engineer';
  private stopRequested: boolean = false;

  aboutToAppear(): void {
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private tasks(): InspectTask[] {
    const list: InspectTask[] = [];
    if (this.cpuOn) {
      const item = new InspectTask();
      item.key = 'cpu';
      item.title = t('ins.cpu');
      item.command = 'display cpu-usage';
      list.push(item);
    }
    if (this.memOn) {
      const item = new InspectTask();
      item.key = 'mem';
      item.title = t('ins.memory');
      item.command = 'display memory-usage';
      list.push(item);
    }
    if (this.portOn) {
      const item = new InspectTask();
      item.key = 'port';
      item.title = t('ins.ports');
      item.command = 'display interface brief';
      list.push(item);
    }
    if (this.alarmOn) {
      const item = new InspectTask();
      item.key = 'alarm';
      item.title = t('ins.alarm');
      item.command = 'display alarm active';
      list.push(item);
    }
    if (this.opticalOn) {
      const item = new InspectTask();
      item.key = 'optical';
      item.title = t('ins.optical');
      item.command = 'display transceiver diagnosis interface';
      list.push(item);
    }
    if (this.stackOn) {
      const item = new InspectTask();
      item.key = 'stack';
      item.title = t('ins.stack');
      item.command = 'display stack';
      list.push(item);
    }
    if (this.trunkOn) {
      const item = new InspectTask();
      item.key = 'trunk';
      item.title = t('ins.trunk');
      item.command = 'display eth-trunk';
      list.push(item);
    }
    if (this.apOn) {
      const item = new InspectTask();
      item.key = 'ap';
      item.title = t('ins.ap');
      item.command = 'display ap all';
      list.push(item);
    }
    if (this.licenseOn) {
      const item = new InspectTask();
      item.key = 'license';
      item.title = t('ins.license');
      item.command = 'display license';
      list.push(item);
    }
    return list;
  }

  private selectedCount(): number {
    return this.tasks().length;
  }

  private appendTask(line: string): void {
    let text = this.taskLog + line + '\n';
    if (text.length > 28000) {
      text = text.substring(text.length - 20000);
    }
    this.taskLog = text;
  }

  private async runInspection(): Promise<void> {
    if (!this.connected) {
      this.toast(t('common.connectFirst'));
      return;
    }
    const tasks = this.tasks();
    if (tasks.length === 0) {
      this.toast(t('ins.selectAll'));
      return;
    }
    this.stopRequested = false;
    this.showTask = true;
    this.running = true;
    this.finished = false;
    this.percent = 0;
    this.taskLog = '';
    this.taskMessage = t('ins.running');
    this.results = [];
    const collected: InspectResult[] = [];
    let successCount = 0;
    for (let i = 0; i < tasks.length; i++) {
      if (this.stopRequested) {
        break;
      }
      const task = tasks[i];
      this.taskMessage = task.title + ' (' + (i + 1).toString() + '/' + tasks.length.toString() + ')';
      this.appendTask('> ' + task.command);
      const result: CommandResult = await consoleSession.runCommand(task.command, this.displayTimeout);
      const item = new InspectResult();
      item.key = task.key;
      item.title = task.title;
      item.command = task.command;
      item.success = result.success;
      item.output = excerptForDisplay(result.output, 6000);
      item.elapsedMs = result.elapsedMs;
      item.error = result.error;
      if (task.key === 'alarm' && result.success) {
        const alarm: AlarmSummary = parseAlarmSeverity(result.output);
        item.alarmText = t('ins.critical') + ' ' + alarm.critical.toString() + ' · ' +
          t('ins.major') + ' ' + alarm.major.toString() + ' · ' +
          t('ins.minor') + ' ' + alarm.minor.toString() + ' · ' +
          t('ins.warning') + ' ' + alarm.warning.toString();
      } else if (task.key === 'optical' && result.success) {
        const alerts: DdmAlert[] = parseDdmAlerts(result.output);
        if (alerts.length === 0) {
          item.extraText = t('ins.ddmOk');
        } else {
          let detail = t('ins.ddmAlerts') + ' ' + alerts.length.toString() + ' · ';
          const sample: string[] = [];
          for (let k = 0; k < alerts.length && k < 4; k++) {
            sample.push(alerts[k].port + ' ' + alerts[k].value);
          }
          item.extraText = detail + sample.join(' / ');
        }
      } else if (task.key === 'ap' && result.success) {
        const ap: ApSummary = parseApSummary(result.output);
        item.extraText = t('ins.apTotal') + ' ' + ap.total.toString() + ' · ' + t('ins.apOnline') + ' ' +
          ap.online.toString() + ' · ' + t('ins.apOffline') + ' ' + ap.offline.toString() +
          (ap.offlineNames.length > 0 ? ' · ' + ap.offlineNames.join(',') : '');
      } else if (task.key === 'license' && result.success) {
        const lic: LicenseSummary = parseLicenseSummary(result.output);
        item.extraText = t('ins.licenseTotal') + ' ' + lic.total.toString() + ' · ' +
          t('ins.licenseExpired') + ' ' + lic.expired.toString() + ' · ' +
          t('ins.licenseExpiring') + ' ' + lic.expiring.toString();
      }
      collected.push(item);
      this.results = collected.slice(0);
      if (result.success) {
        successCount++;
        this.appendTask('✓ ' + task.title + ' (' + result.elapsedMs.toString() + ' ms)');
      } else {
        this.appendTask('✗ ' + task.title + ' · ' + errorLabel(result.error));
      }
      this.percent = Math.floor((i + 1) * 100 / tasks.length);
    }
    this.running = false;
    this.finished = true;
    const stoppedEarly = this.stopRequested;
    if (!stoppedEarly) {
      this.percent = 100;
    }
    this.taskMessage = stoppedEarly ? t('common.stopped') : t('ins.done');
    this.lastSummary = successCount.toString() + '/' + tasks.length.toString() + ' · ' + t('ins.summary');
    this.appendTask(t('ins.summary') + '：' + this.lastSummary);
    const commands: string[] = [];
    for (let i = 0; i < tasks.length; i++) {
      commands.push(tasks[i].command);
    }
    await writeAudit('inspect', commands, successCount === tasks.length ? 'success' : 'failed', this.lastSummary);
    this.saveRecord(commands);
    this.saveLicenseRecord();
    this.toast(t('ins.recordSaved'));
  }

  private async exportReport(): Promise<void> {
    if (this.results.length === 0) {
      this.toast(t('common.noData'));
      return;
    }
    this.exporting = true;
    try {
      const items: CheckItem[] = [];
      for (let i = 0; i < this.results.length; i++) {
        const r = this.results[i];
        const item: CheckItem = {
          key: r.key,
          name: r.title,
          status: r.success ? 'pass' : 'fail',
          detail: r.success ? (r.elapsedMs.toString() + ' ms') : errorLabel(r.error),
          raw: r.output
        };
        items.push(item);
      }
      const meta = new ReportMeta();
      meta.deviceName = this.deviceName;
      meta.model = this.detectedModel;
      meta.version = this.detectedVersion;
      meta.operator = this.operator;
      const path = exportAcceptanceReport(meta, items);
      this.toast(t('rep.exported') + '：' + path);
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
    this.exporting = false;
  }

  private saveLicenseRecord(): void {
    for (let i = 0; i < this.results.length; i++) {
      const item = this.results[i];
      if (item.key !== 'license' || !item.success) {
        continue;
      }
      const lic: LicenseSummary = parseLicenseSummary(item.output);
      const deviceRaw = AppStorage.get<number>('activeDeviceId');
      const deviceId = deviceRaw === undefined ? 0 : deviceRaw;
      const nameRaw = AppStorage.get<string>('bleDeviceName');
      const deviceName = nameRaw === undefined ? '' : nameRaw;
      const notes = lic.notes.join(' | ');
      appDb.addLicenseRecord(deviceId, deviceName, lic.total, lic.expired, lic.expiring, notes).catch(() => {
        console.error('license record save failed');
      });
    }
  }

  private saveRecord(commands: string[]): void {
    let content = 'SwitchConfig inspection report\n' + new Date().toISOString() + '\n\n';
    for (let i = 0; i < this.results.length; i++) {
      const item = this.results[i];
      content += '### ' + item.title + '\n$ ' + item.command + '\n' +
        normalizeNewlines(stripAnsi(item.output)) + '\n\n';
    }
    try {
      const path = saveLogFile('inspect', content);
      const size = fileSize(path);
      const deviceRaw = AppStorage.get<number>('activeDeviceId');
      const deviceId = deviceRaw === undefined ? 0 : deviceRaw;
      appDb.addSerialLog(path, deviceId, new Date().toISOString(), size).catch(() => {
        console.error('save inspection index failed');
      });
    } catch (error) {
      console.error('save inspection failed');
    }
  }

  private stopTask(): void {
    this.stopRequested = true;
    consoleSession.requestStop();
    this.taskMessage = t('common.stopped');
  }

  private closeTask(): void {
    this.showTask = false;
  }

  private toggleExpanded(key: string): void {
    if (this.expandedKey === key) {
      this.expandedKey = '';
    } else {
      this.expandedKey = key;
    }
  }

  private resultText(item: InspectResult): string {
    if (this.expandedKey === item.key) {
      return item.output;
    }
    return excerptForDisplay(item.output, 900);
  }

  @Builder
  optionRow(key: string, title: string, command: string, on: boolean) {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Text(title)
          .fontSize(TextSize.small)
          .fontColor(Palette.text)
          .fontWeight(FontWeight.Medium)
        Text(command)
          .fontSize(10)
          .fontFamily('monospace')
          .fontColor(Palette.textFaint)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: on })
        .selectedColor(Palette.accent)
        .switchPointColor('#062A26')
        .onChange((isOn: boolean) => {
          if (key === 'cpu') {
            this.cpuOn = isOn;
          } else if (key === 'mem') {
            this.memOn = isOn;
          } else if (key === 'port') {
            this.portOn = isOn;
          } else if (key === 'alarm') {
            this.alarmOn = isOn;
          } else if (key === 'optical') {
            this.opticalOn = isOn;
          } else if (key === 'stack') {
            this.stackOn = isOn;
          } else if (key === 'trunk') {
            this.trunkOn = isOn;
          } else if (key === 'ap') {
            this.apOn = isOn;
          } else {
            this.licenseOn = isOn;
          }
        })
    }
    .width('100%')
    .padding({ top: 9, bottom: 9 })
    .border({ width: { bottom: 1 }, color: Palette.border })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        PageHeader({
          title: t('ins.title'),
          subtitle: t('ins.subtitle'),
          onBack: () => {
            this.back();
          }
        })

        Scroll() {
          Column({ space: 12 }) {
            Column({ space: 6 }) {
              Row() {
                Text(t('ins.selectAll'))
                  .fontSize(TextSize.small)
                  .fontColor(Palette.textSub)
                  .fontWeight(FontWeight.Medium)
                Blank()
                Text(this.selectedCount().toString() + '/' + '5')
                  .fontSize(10)
                  .fontColor(Palette.accent)
              }
              .width('100%')
              this.optionRow('cpu', t('ins.cpu'), 'display cpu-usage', this.cpuOn)
              this.optionRow('mem', t('ins.memory'), 'display memory-usage', this.memOn)
              this.optionRow('port', t('ins.ports'), 'display interface brief', this.portOn)
              this.optionRow('alarm', t('ins.alarm'), 'display alarm active', this.alarmOn)
              this.optionRow('optical', t('ins.optical'), 'display transceiver diagnosis interface', this.opticalOn)
              this.optionRow('stack', t('ins.stack'), 'display stack', this.stackOn)
              this.optionRow('trunk', t('ins.trunk'), 'display eth-trunk', this.trunkOn)
              this.optionRow('ap', t('ins.ap'), 'display ap all', this.apOn)
              this.optionRow('license', t('ins.license'), 'display license', this.licenseOn)
            }
            .width('100%')
            .padding(14)
            .borderRadius(Radius.card)
            .backgroundColor(Palette.card)
            .border({ width: 1, color: Palette.border })

            ActionButton({
              label: t('ins.runAll'),
              tone: 'accent',
              active: this.connected && !this.running,
              onTap: () => {
                this.runInspection();
              }
            })
            if (!this.connected) {
              Text(t('config.needConnected'))
                .fontSize(11)
                .fontColor(Palette.warn)
                .width('100%')
                .padding(10)
                .borderRadius(Radius.control)
                .backgroundColor('#2A2410')
            }
            Text(t('ins.hint'))
              .fontSize(10)
              .fontColor(Palette.textFaint)
              .width('100%')

            if (this.lastSummary.length > 0) {
              Row({ space: 8 }) {
                StatusPill({ text: this.lastSummary, tone: 'ok' })
                Blank()
                ActionButton({
                  label: t('rep.exportReport'),
                  tone: 'ghost',
                  compact: true,
                  active: !this.exporting,
                  onTap: () => {
                    this.exportReport();
                  }
                })
              }
              .width('100%')
            }

            if (this.results.length > 0) {
              SectionTitle({ text: t('ins.result'), hint: this.results.length.toString() + ' ' + t('common.items') })
              ForEach(this.results, (item: InspectResult) => {
                Column({ space: 8 }) {
                  Row({ space: 8 }) {
                    StatusPill({
                      text: item.success ? t('common.success') : t('common.failed'),
                      tone: item.success ? 'ok' : 'danger'
                    })
                    Text(item.title)
                      .fontSize(TextSize.small)
                      .fontColor(Palette.text)
                      .fontWeight(FontWeight.Medium)
                    Blank()
                    Text(item.elapsedMs.toString() + ' ms')
                      .fontSize(10)
                      .fontColor(Palette.textFaint)
                  }
                  .width('100%')
                  if (item.alarmText.length > 0) {
                    Text(item.alarmText)
                      .fontSize(10)
                      .fontColor(Palette.warn)
                      .width('100%')
                  }
                  if (item.extraText.length > 0) {
                    Text(item.extraText)
                      .fontSize(10)
                      .fontColor(Palette.cyan)
                      .lineHeight(15)
                      .width('100%')
                  }
                  if (item.output.length > 0) {
                    Text(this.resultText(item))
                      .fontSize(10)
                      .fontFamily('monospace')
                      .fontColor(Palette.textSub)
                      .lineHeight(15)
                      .width('100%')
                      .padding(10)
                      .borderRadius(Radius.control)
                      .backgroundColor(Palette.terminalBg)
                      .onClick(() => {
                        this.toggleExpanded(item.key);
                      })
                  } else {
                    Text(errorLabel(item.error))
                      .fontSize(10)
                      .fontColor(Palette.danger)
                      .width('100%')
                  }
                }
                .width('100%')
                .padding(12)
                .borderRadius(Radius.card)
                .backgroundColor(Palette.card)
                .border({ width: 1, color: Palette.border })
              }, (item: InspectResult) => item.key)
            } else {
              EmptyState({ text: t('ins.noOutput'), glyph: '◎' })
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

      if (this.showTask) {
        TaskOverlay({
          title: t('ins.title'),
          statusText: this.taskMessage,
          percent: this.percent,
          logText: this.taskLog,
          running: this.running,
          paused: false,
          finished: this.finished,
          showStop: true,
          onStop: () => {
            this.stopTask();
          },
          onContinue: () => {
            consoleSession.continueTask();
          },
          onClose: () => {
            this.closeTask();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
