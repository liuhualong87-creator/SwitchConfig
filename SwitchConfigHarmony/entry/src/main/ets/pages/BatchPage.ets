import { router } from '@kit.ArkUI';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { getAppContext } from '../common/AppContext';
import { t, errorLabel } from '../common/I18n';
import { Palette, Radius, TextSize } from '../common/Theme';
import { CommandStep, ScanDeviceItem, VariableDef } from '../common/Models';
import { consoleSession } from '../core/CommandEngine';
import { bleTransport } from '../core/BleService';
import { detectDeviceModel } from '../core/DeviceDetect';
import { buildSteps, getBuiltinTemplate, maskSecrets, renderTemplate, RenderResult } from '../core/Templates';
import { filterAllowedCommands } from '../core/Whitelist';
import { appDb } from '../common/Store';
import { writeAudit } from '../common/Audit';
import { backupsDir, safeStamp, writeTextFile } from '../common/Files';
import {
  ActionButton, EmptyState, FormTextArea, PageHeader, SectionTitle, StatusPill
} from '../components/CommonViews';

class BatchRow {
  index: number = 0;
  name: string = '';
  bleName: string = '';
  mgmtIp: string = '';
  vlan: string = '';
  user: string = '';
  pwd: string = '';
  varsText: string = '';
  valid: boolean = false;
  message: string = '';
  status: string = 'waiting';
  detail: string = '';
  itemId: number = 0;
}

@Entry
@Component
struct BatchPage {
  @StorageLink('lang') lang: string = 'zh';
  @StorageLink('bleConnected') connected: boolean = false;
  @StorageLink('displayTimeout') displayTimeout: number = 30000;
  @StorageLink('fastTimeout') fastTimeout: number = 2000;
  @StorageLink('keygenTimeout') keygenTimeout: number = 60000;
  @StorageLink('saveTimeout') saveTimeout: number = 15000;
  @StorageLink('expertMode') expertMode: boolean = false;
  @State kind: string = 'backup';
  @State templateId: string = 'switch';
  @State csvText: string = 'name,bleName,mgmtIp,vlan,user,pwd,vars\nSW1,SC-BCL21-001,192.168.10.2,10,netadmin,ChangeMe@2026,\n';
  @State rows: BatchRow[] = [];
  @State parsed: boolean = false;
  @State running: boolean = false;
  @State finished: boolean = false;
  @State currentIndex: number = -1;
  @State percent: number = 0;
  @State logText: string = '';
  @State totalCount: number = 0;
  @State okCount: number = 0;
  @State failCount: number = 0;
  private stopRequested: boolean = false;

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private appendLog(line: string): void {
    let text = this.logText + line + '\n';
    if (text.length > 24000) {
      text = text.substring(text.length - 18000);
    }
    this.logText = text;
  }

  private parseVars(text: string): Map<string, string> {
    const map: Map<string, string> = new Map<string, string>();
    const parts = text.split(';');
    for (let i = 0; i < parts.length; i++) {
      const part = parts[i].trim();
      if (part.length === 0) {
        continue;
      }
      const eq = part.indexOf('=');
      if (eq <= 0) {
        continue;
      }
      map.set(part.substring(0, eq).trim(), part.substring(eq + 1).trim());
    }
    return map;
  }

  private parseCsv(): void {
    const lines = this.csvText.split('\n');
    const rows: BatchRow[] = [];
    let started = false;
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim();
      if (line.length === 0) {
        continue;
      }
      const cells = line.split(',');
      if (!started) {
        started = true;
        const first = cells[0].trim().toLowerCase();
        if (first.indexOf('name') >= 0 || first.indexOf('名称') >= 0) {
          continue;
        }
      }
      const row = new BatchRow();
      row.index = rows.length + 1;
      row.name = cells.length > 0 ? cells[0].trim() : '';
      row.bleName = cells.length > 1 ? cells[1].trim() : '';
      row.mgmtIp = cells.length > 2 ? cells[2].trim() : '';
      row.vlan = cells.length > 3 ? cells[3].trim() : '';
      row.user = cells.length > 4 ? cells[4].trim() : '';
      row.pwd = cells.length > 5 ? cells[5].trim() : '';
      row.varsText = cells.length > 6 ? cells[6].trim() : '';
      if (row.name.length === 0 || row.bleName.length === 0) {
        row.valid = false;
        row.message = t('batch.missingName');
      } else if (this.kind === 'apply') {
        const issue = this.variableIssue(row);
        row.valid = issue.length === 0;
        row.message = issue;
      } else {
        row.valid = true;
      }
      rows.push(row);
    }
    this.rows = rows;
    this.parsed = true;
    this.totalCount = rows.length;
    if (rows.length === 0) {
      this.toast(t('batch.noRows'));
    }
  }

  private variableIssue(row: BatchRow): string {
    const defs = getBuiltinTemplate(this.templateId).variables;
    const values = this.buildValues(row);
    for (let i = 0; i < defs.length; i++) {
      const value = values.get(defs[i].key);
      if (value === undefined || value.trim().length === 0) {
        return t('tpl.missingVar') + '：' + defs[i].key;
      }
    }
    return '';
  }

  private buildValues(row: BatchRow): Map<string, string> {
    const values: Map<string, string> = new Map<string, string>();
    const defs: VariableDef[] = getBuiltinTemplate(this.templateId).variables;
    for (let i = 0; i < defs.length; i++) {
      values.set(defs[i].key, defs[i].defaultValue);
    }
    if (row.vlan.length > 0) {
      values.set('mgmt_vlan', row.vlan);
    }
    if (row.mgmtIp.length > 0) {
      values.set('mgmt_ip', row.mgmtIp);
    }
    if (row.user.length > 0) {
      values.set('ssh_user', row.user);
    }
    if (row.pwd.length > 0) {
      values.set('ssh_pwd', row.pwd);
    }
    const extra = this.parseVars(row.varsText);
    extra.forEach((value: string, key: string) => {
      values.set(key, value);
    });
    const sourceRaw = values.get('ssh_source');
    const vlanRaw = values.get('mgmt_vlan');
    if (sourceRaw !== undefined && vlanRaw !== undefined) {
      const generated = 'ssh server source-interface Vlanif' + vlanRaw;
      if (sourceRaw === 'ssh server source-interface Vlanif10') {
        values.set('ssh_source', generated);
      }
    }
    return values;
  }

  private async importCsv(): Promise<void> {
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['.csv', '.txt'];
      const documentPicker = new picker.DocumentViewPicker(getAppContext());
      const uris = await documentPicker.select(options);
      if (uris.length === 0) {
        return;
      }
      const uri = uris[0];
      const stat = fileIo.statSync(uri);
      const buffer = new ArrayBuffer(stat.size);
      const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        fileIo.readSync(file.fd, buffer);
      } finally {
        fileIo.closeSync(file);
      }
      const decoder = new util.TextDecoder();
      this.csvText = decoder.decodeToString(new Uint8Array(buffer));
      this.parsed = false;
      this.toast(t('batch.imported'));
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private async findDevice(bleName: string, timeoutMs: number): Promise<ScanDeviceItem | null> {
    const lower = bleName.toLowerCase();
    const found = await new Promise<ScanDeviceItem | null>((resolve: (value: ScanDeviceItem | null) => void) => {
      let resolved = false;
      const finish = (item: ScanDeviceItem | null): void => {
        if (resolved) {
          return;
        }
        resolved = true;
        bleTransport.stopScan();
        resolve(item);
      };
      try {
        bleTransport.startScan((batch: ScanDeviceItem[]) => {
          for (let i = 0; i < batch.length; i++) {
            const device = batch[i];
            const name = device.name.toLowerCase();
            if (device.deviceId === bleName || name === lower || (name.length > 0 && name.indexOf(lower) >= 0)) {
              finish(device);
              return;
            }
          }
        });
      } catch (error) {
        finish(null);
        return;
      }
      setTimeout(() => {
        finish(null);
      }, timeoutMs);
    });
    return found;
  }

  private async loginIfNeeded(row: BatchRow): Promise<boolean> {
    const authRaw = AppStorage.get<string>('authPrompt');
    if (authRaw === undefined || authRaw.length === 0) {
      return true;
    }
    if (row.pwd.length === 0) {
      return false;
    }
    const user = row.user.length > 0 ? row.user : 'admin';
    return await consoleSession.login(user, row.pwd, authRaw);
  }

  private async runBackup(row: BatchRow): Promise<string> {
    const result = await consoleSession.runCommand('display current-configuration', this.displayTimeout);
    if (!result.success) {
      throw new Error(errorLabel(result.error));
    }
    const path = writeTextFile(backupsDir(), 'batch-' + row.name + '-' + safeStamp() + '.cfg', result.output);
    await appDb.addBackup(0, path, 'batch backup ' + row.name, new Date().toISOString());
    return path;
  }

  private async runInspect(): Promise<string> {
    const commands: string[] = ['display version', 'display cpu-usage', 'display memory-usage',
      'display interface brief', 'display alarm active'];
    const steps: CommandStep[] = buildSteps(commands.join('\n'), this.fastTimeout, this.displayTimeout,
      this.keygenTimeout, this.saveTimeout);
    const results = await consoleSession.runSteps(steps, (progress) => {
    }, false);
    let failed = 0;
    for (let i = 0; i < results.length; i++) {
      if (!results[i].success) {
        failed++;
      }
    }
    return failed.toString() + '/' + results.length.toString();
  }

  private async runApply(row: BatchRow): Promise<string> {
    const values = this.buildValues(row);
    const rendered: RenderResult = renderTemplate(getBuiltinTemplate(this.templateId).content, values);
    if (rendered.missing.length > 0) {
      throw new Error(t('tpl.missingVar') + '：' + rendered.missing.join(','));
    }
    const steps = buildSteps(rendered.text, this.fastTimeout, this.displayTimeout, this.keygenTimeout,
      this.saveTimeout);
    const commands: string[] = [];
    for (let i = 0; i < steps.length; i++) {
      commands.push(steps[i].command);
    }
    if (filterAllowedCommands(commands, this.expertMode).length > 0) {
      throw new Error(t('common.blockedByWhitelist'));
    }
    const results = await consoleSession.runSteps(steps, (progress) => {
      this.appendLog('  → ' + maskSecrets(progress.command));
    }, false);
    let failed = 0;
    for (let i = 0; i < results.length; i++) {
      if (!results[i].success) {
        failed++;
      }
    }
    if (failed > 0) {
      throw new Error(t('tpl.taskFailed') + ' (' + failed.toString() + ')');
    }
    return commands.length.toString() + ' ' + t('config.commands');
  }

  private updateRow(row: BatchRow): void {
    const list = this.rows.slice(0);
    for (let i = 0; i < list.length; i++) {
      if (list[i].index === row.index) {
        list[i].status = row.status;
        list[i].detail = row.detail;
        break;
      }
    }
    this.rows = list;
    if (row.itemId > 0) {
      appDb.updateBatchItem(row.itemId, row.status, row.detail).catch(() => {
        console.error('batch item update failed');
      });
    }
  }

  private async startBatch(): Promise<void> {
    if (!this.parsed || this.rows.length === 0) {
      this.toast(t('batch.parseFirst'));
      return;
    }
    let validCount = 0;
    for (let i = 0; i < this.rows.length; i++) {
      if (this.rows[i].valid) {
        validCount++;
      }
    }
    if (validCount === 0) {
      this.toast(t('batch.noValidRows'));
      return;
    }
    this.running = true;
    this.finished = false;
    this.stopRequested = false;
    this.okCount = 0;
    this.failCount = 0;
    this.percent = 0;
    this.logText = '';
    this.currentIndex = -1;
    let taskId = 0;
    try {
      taskId = await appDb.createBatchTask(this.kind, validCount);
    } catch (error) {
      taskId = 0;
    }
    let done = 0;
    for (let i = 0; i < this.rows.length; i++) {
      if (this.stopRequested) {
        break;
      }
      const row = this.rows[i];
      if (!row.valid) {
        continue;
      }
      this.currentIndex = i;
      row.status = 'connecting';
      row.detail = '';
      this.updateRow(row);
      this.appendLog('> ' + row.name + ' (' + row.bleName + ')');
      try {
        if (taskId > 0) {
          row.itemId = await appDb.addBatchItem(taskId, row.name, row.bleName);
        }
        await this.executeRow(row);
        row.status = 'done';
        this.okCount++;
        this.appendLog('✓ ' + row.name + ' · ' + row.detail);
      } catch (error) {
        const message = error instanceof Error ? error.message : t('common.failed');
        row.status = 'failed';
        row.detail = message;
        this.failCount++;
        this.appendLog('✗ ' + row.name + ' · ' + message);
      }
      this.updateRow(row);
      done++;
      this.percent = Math.floor(done * 100 / validCount);
    }
    if (taskId > 0) {
      appDb.finishBatchTask(taskId, this.stopRequested ? 'stopped' : 'done').catch(() => {
        console.error('batch finish failed');
      });
    }
    try {
      await consoleSession.disconnect();
    } catch (error) {
      console.error('batch disconnect failed');
    }
    this.running = false;
    this.finished = true;
    this.currentIndex = -1;
    await writeAudit('template', ['batch ' + this.kind], this.failCount === 0 ? 'success' : 'failed',
      this.okCount.toString() + '/' + validCount.toString());
    this.toast(t('batch.done') + '：' + this.okCount.toString() + ' / ' + validCount.toString());
  }

  private async executeRow(row: BatchRow): Promise<void> {
    const device = await this.findDevice(row.bleName, 15000);
    if (device === null) {
      throw new Error(t('batch.deviceNotFound'));
    }
    AppStorage.setOrCreate<boolean>('modelDetected', false);
    await consoleSession.connect(device.deviceId, device.name);
    row.status = 'login';
    this.updateRow(row);
    const logged = await this.loginIfNeeded(row);
    if (!logged) {
      throw new Error(t('err.loginRequired'));
    }
    const model = await detectDeviceModel(this.displayTimeout);
    if (this.kind === 'apply') {
      if (model === null) {
        throw new Error(t('model.detectFailed'));
      }
      if (model.family !== this.templateId) {
        throw new Error(t('batch.familyMismatch') + '：' + model.label);
      }
    }
    row.status = 'running';
    this.updateRow(row);
    if (this.kind === 'backup') {
      row.detail = await this.runBackup(row);
    } else if (this.kind === 'inspect') {
      row.detail = await this.runInspect();
    } else {
      row.detail = await this.runApply(row);
    }
  }

  private stopBatch(): void {
    this.stopRequested = true;
    consoleSession.requestStop();
    this.appendLog(t('common.stopped'));
  }

  private statusLabel(status: string): string {
    if (status === 'waiting') {
      return t('batch.waiting');
    }
    if (status === 'connecting') {
      return t('batch.connecting');
    }
    if (status === 'login') {
      return t('batch.login');
    }
    if (status === 'running') {
      return t('batch.running');
    }
    if (status === 'done') {
      return t('common.success');
    }
    if (status === 'failed') {
      return t('common.failed');
    }
    return status;
  }

  private statusTone(status: string): string {
    if (status === 'done') {
      return 'ok';
    }
    if (status === 'failed') {
      return 'danger';
    }
    if (status === 'running' || status === 'connecting' || status === 'login') {
      return 'warn';
    }
    return 'info';
  }

  @Builder
  kindButton(key: string, label: string) {
    Text(label)
      .fontSize(10)
      .fontColor(this.kind === key ? '#04231F' : Palette.textSub)
      .padding({ left: 10, right: 10, top: 7, bottom: 7 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.kind === key ? Palette.accent : Palette.cardAlt)
      .border({ width: 1, color: this.kind === key ? Palette.accent : Palette.border })
      .onClick(() => {
        if (!this.running) {
          this.kind = key;
          this.parsed = false;
        }
      })
  }

  @Builder
  templateButton(id: string, label: string) {
    Text(label)
      .fontSize(10)
      .fontColor(this.templateId === id ? '#04231F' : Palette.textSub)
      .padding({ left: 10, right: 10, top: 7, bottom: 7 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.templateId === id ? Palette.accent : Palette.cardAlt)
      .border({ width: 1, color: this.templateId === id ? Palette.accent : Palette.border })
      .onClick(() => {
        if (!this.running) {
          this.templateId = id;
          this.parsed = false;
        }
      })
  }

  build() {
    Column() {
      PageHeader({
        title: t('batch.title'),
        subtitle: t('batch.subtitle'),
        onBack: () => {
          this.back();
        }
      })

      Scroll() {
        Column({ space: 12 }) {
          Column({ space: 10 }) {
            Text(t('batch.type'))
              .fontSize(TextSize.small)
              .fontColor(Palette.textSub)
              .width('100%')
            Row({ space: 8 }) {
              this.kindButton('backup', t('batch.backup'))
              this.kindButton('inspect', t('batch.inspect'))
              this.kindButton('apply', t('batch.apply'))
              Blank()
            }
            .width('100%')
            if (this.kind === 'apply') {
              Text(t('batch.template'))
                .fontSize(TextSize.small)
                .fontColor(Palette.textSub)
                .width('100%')
              Row({ space: 8 }) {
                this.templateButton('switch', t('tpl.baselineName'))
                this.templateButton('ac', t('tpl.acName'))
                this.templateButton('firewall', t('tpl.fwName'))
                this.templateButton('router', t('tpl.routerName'))
                Blank()
              }
              .width('100%')
            }
          }
          .width('100%')
          .padding(14)
          .borderRadius(Radius.card)
          .backgroundColor(Palette.card)
          .border({ width: 1, color: Palette.border })

          Column({ space: 10 }) {
            Text(t('batch.csvHint'))
              .fontSize(10)
              .fontColor(Palette.textFaint)
              .lineHeight(16)
              .width('100%')
            FormTextArea({
              label: t('batch.csv'),
              placeholder: 'name,bleName,mgmtIp,vlan,user,pwd,vars',
              value: this.csvText,
              areaHeight: 150,
              onChange: (value: string) => {
                this.csvText = value;
                this.parsed = false;
              }
            })
            Row({ space: 10 }) {
              ActionButton({
                label: t('batch.importFile'),
                tone: 'ghost',
                active: !this.running,
                onTap: () => {
                  this.importCsv();
                }
              })
              ActionButton({
                label: t('batch.parse'),
                tone: 'primary',
                active: !this.running,
                onTap: () => {
                  this.parseCsv();
                }
              })
              ActionButton({
                label: this.running ? t('common.stop') : t('batch.start'),
                tone: 'accent',
                active: this.running ? true : (this.parsed && this.rows.length > 0),
                onTap: () => {
                  if (this.running) {
                    this.stopBatch();
                  } else {
                    this.startBatch();
                  }
                }
              })
              Blank()
              Text(this.okCount.toString() + ' / ' + this.failCount.toString())
                .fontSize(10)
                .fontColor(Palette.textFaint)
            }
            .width('100%')
            if (this.running) {
              Progress({ value: this.percent, total: 100, type: ProgressType.Linear })
                .width('100%')
                .color(Palette.accent)
            }
          }
          .width('100%')
          .padding(14)
          .borderRadius(Radius.card)
          .backgroundColor(Palette.card)
          .border({ width: 1, color: Palette.border })

          if (this.rows.length === 0) {
            EmptyState({ text: t('batch.noRows'), glyph: '☰' })
          } else {
            SectionTitle({ text: t('batch.queue'), hint: this.rows.length.toString() + ' ' + t('common.items') })
            Column({ space: 6 }) {
              ForEach(this.rows, (row: BatchRow) => {
                Row({ space: 8 }) {
                  Column({ space: 3 }) {
                    Text(row.name + ' · ' + row.bleName)
                      .fontSize(TextSize.small)
                      .fontColor(row.valid ? Palette.text : Palette.danger)
                      .maxLines(1)
                    if (row.message.length > 0 || row.detail.length > 0) {
                      Text(row.message.length > 0 ? row.message : row.detail)
                        .fontSize(10)
                        .fontColor(row.status === 'failed' ? Palette.danger : Palette.textFaint)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  StatusPill({ text: this.statusLabel(row.status), tone: this.statusTone(row.status) })
                }
                .width('100%')
                .padding(10)
                .borderRadius(Radius.control)
                .backgroundColor(Palette.cardAlt)
                .border({ width: 1, color: Palette.border })
              }, (row: BatchRow) => row.index.toString() + row.status)
            }
            .width('100%')
          }

          if (this.logText.length > 0) {
            SectionTitle({ text: t('batch.log'), hint: '' })
            Scroll() {
              Text(this.logText)
                .fontSize(10)
                .fontFamily('monospace')
                .fontColor('#BFE3DC')
                .lineHeight(15)
                .width('100%')
            }
            .width('100%')
            .height(180)
            .padding(10)
            .borderRadius(Radius.control)
            .backgroundColor(Palette.terminalBg)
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
  }
}
