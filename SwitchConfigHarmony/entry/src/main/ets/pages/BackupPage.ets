import { router } from '@kit.ArkUI';
import { t, tf, errorLabel } from '../common/I18n';
import { Palette, Radius, TextSize, shortTime } from '../common/Theme';
import {
  BackupRecord, DeviceRecord, DiffLine, TaskProgress, CommandResult
} from '../common/Models';
import { consoleSession } from '../core/CommandEngine';
import { buildSteps } from '../core/Templates';
import { filterAllowedCommands } from '../core/Whitelist';
import { cleanConfigOutput, buildDiff, extractConfigCommands, summarizeDiff } from '../core/VrpParser';
import { appDb } from '../common/Store';
import { exportPortExcel } from '../core/ReportExport';
import { writeAudit } from '../common/Audit';
import { backupsDir, exportsDir, readTextFile, writeTextFile, safeStamp, deleteFile } from '../common/Files';
import {
  ActionButton, DangerSheet, EmptyState, FormInput, PageHeader, SectionTitle, TaskOverlay
} from '../components/CommonViews';

@Entry
@Component
struct BackupPage {
  @StorageLink('lang') lang: string = 'zh';
  @StorageLink('bleConnected') connected: boolean = false;
  @StorageLink('fastTimeout') fastTimeout: number = 2000;
  @StorageLink('displayTimeout') displayTimeout: number = 30000;
  @StorageLink('saveTimeout') saveTimeout: number = 15000;
  @StorageLink('expertMode') expertMode: boolean = false;
  @State backups: BackupRecord[] = [];
  @State devices: DeviceRecord[] = [];
  @State selectedDeviceId: number = 0;
  @State note: string = '';
  @State selectionA: number = 0;
  @State selectionB: number = 0;
  @State showTask: boolean = false;
  @State taskRunning: boolean = false;
  @State taskFinished: boolean = false;
  @State taskPercent: number = 0;
  @State taskMessage: string = '';
  @State taskLog: string = '';
  @State canStop: boolean = false;
  @State showDiff: boolean = false;
  @State diffLines: DiffLine[] = [];
  @State diffSummaryText: string = '';
  @State showRestoreConfirm: boolean = false;
  @State restoreMessage: string = '';
  @State showDeleteConfirm: boolean = false;
  @State exportingPorts: boolean = false;
  @State sectionKey: string = '';
  @State showSectionConfirm: boolean = false;
  @State sectionMessage: string = '';
  private sectionCommands: string[] = [];
  private pendingRestoreId: number = 0;
  private pendingDeleteId: number = 0;

  aboutToAppear(): void {
    this.loadData();
  }

  onPageShow(): void {
    this.loadData();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private async loadData(): Promise<void> {
    try {
      this.backups = await appDb.listBackups();
      this.devices = await appDb.listDevices();
      const active = AppStorage.get<number>('activeDeviceId');
      if (active !== undefined && active > 0) {
        this.selectedDeviceId = active;
      }
    } catch (error) {
      this.backups = [];
    }
  }

  private deviceName(id: number): string {
    if (id <= 0) {
      return t('bak.noDevice');
    }
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].id === id) {
        return this.devices[i].name;
      }
    }
    return t('bak.noDevice');
  }

  private appendTask(line: string): void {
    let text = this.taskLog + line + '\n';
    if (text.length > 30000) {
      text = text.substring(text.length - 22000);
    }
    this.taskLog = text;
  }

  private async performBackup(deviceId: number, note: string, resetUi: boolean): Promise<boolean> {
    if (resetUi) {
      this.taskLog = '';
      this.taskPercent = 0;
      this.taskFinished = false;
      this.canStop = false;
      this.taskRunning = true;
    }
    this.taskMessage = t('bak.creating');
    this.appendTask('> screen-length 0 temporary');
    await consoleSession.runCommand('screen-length 0 temporary', this.fastTimeout);
    this.taskPercent = 20;
    this.appendTask('> display current-configuration');
    const result: CommandResult = await consoleSession.runCommand('display current-configuration', this.displayTimeout);
    if (!result.success) {
      this.appendTask('✗ ' + errorLabel(result.error));
      if (resetUi) {
        this.taskRunning = false;
        this.taskFinished = true;
        this.taskMessage = t('bak.readFail') + '：' + errorLabel(result.error);
      }
      return false;
    }
    const cleaned = cleanConfigOutput(result.output, 'display current-configuration');
    if (cleaned.trim().length === 0) {
      this.appendTask('✗ empty configuration');
      if (resetUi) {
        this.taskRunning = false;
        this.taskFinished = true;
        this.taskMessage = t('bak.readFail');
      }
      return false;
    }
    this.taskPercent = 65;
    const fileName = 'backup-' + (deviceId > 0 ? deviceId.toString() : 'local') + '-' + safeStamp() + '.cfg';
    const path = writeTextFile(backupsDir(), fileName, cleaned);
    const id = await appDb.addBackup(deviceId, path, note, new Date().toISOString());
    await consoleSession.runCommand('screen-length 24', this.fastTimeout);
    await writeAudit('backup', ['display current-configuration'], 'success', note);
    this.appendTask('✓ ' + path);
    this.appendTask('✓ ' + t('bak.created') + ' #' + id.toString());
    this.taskPercent = 100;
    if (resetUi) {
      this.taskRunning = false;
      this.taskFinished = true;
      this.taskMessage = t('bak.done');
    }
    await this.loadData();
    return true;
  }

  private async createBackup(): Promise<void> {
    if (!this.connected) {
      this.toast(t('common.connectFirst'));
      return;
    }
    this.showTask = true;
    const ok = await this.performBackup(this.selectedDeviceId, this.note, true);
    if (ok) {
      this.note = '';
      this.toast(t('common.operationSuccess'));
    }
  }

  private toggleSelection(id: number): void {
    if (this.selectionA === id) {
      this.selectionA = this.selectionB;
      this.selectionB = 0;
      return;
    }
    if (this.selectionB === id) {
      this.selectionB = 0;
      return;
    }
    if (this.selectionA === 0) {
      this.selectionA = id;
      return;
    }
    if (this.selectionB === 0) {
      this.selectionB = id;
      return;
    }
    this.selectionB = id;
  }

  private selectionLabel(id: number): string {
    if (this.selectionA === id) {
      return 'A';
    }
    if (this.selectionB === id) {
      return 'B';
    }
    return '';
  }

  private backupById(id: number): BackupRecord | null {
    for (let i = 0; i < this.backups.length; i++) {
      if (this.backups[i].id === id) {
        return this.backups[i];
      }
    }
    return null;
  }

  private openDiff(): void {
    if (this.selectionA === 0 || this.selectionB === 0) {
      this.toast(t('bak.selectTwo'));
      return;
    }
    const first = this.backupById(this.selectionA);
    const second = this.backupById(this.selectionB);
    if (first === null || second === null) {
      this.toast(t('bak.noFile'));
      return;
    }
    const oldText = readTextFile(first.filePath);
    const newText = readTextFile(second.filePath);
    if (oldText.length === 0 || newText.length === 0) {
      this.toast(t('bak.noFile'));
      return;
    }
    const lines = buildDiff(oldText, newText);
    const capped: DiffLine[] = [];
    for (let i = 0; i < lines.length && i < 1500; i++) {
      capped.push(lines[i]);
    }
    this.diffLines = capped;
    const summary = summarizeDiff(lines);
    this.diffSummaryText = '+' + summary.passCount.toString() + ' / -' + summary.failCount.toString() +
      ' / =' + summary.warnCount.toString();
    this.showDiff = true;
  }

  private exportSelected(): void {
    const id = this.selectionA > 0 ? this.selectionA : this.selectionB;
    if (id <= 0) {
      this.toast(t('bak.selectOne'));
      return;
    }
    const record = this.backupById(id);
    if (record === null) {
      this.toast(t('bak.noFile'));
      return;
    }
    const content = readTextFile(record.filePath);
    if (content.length === 0) {
      this.toast(t('bak.noFile'));
      return;
    }
    const path = writeTextFile(exportsDir(), 'config-' + safeStamp() + '.cfg', content);
    this.toast(t('bak.exported') + '：' + path);
  }

  private async exportPorts(): Promise<void> {
    const id = this.selectionA > 0 ? this.selectionA : this.selectionB;
    if (id <= 0) {
      this.toast(t('bak.selectOne'));
      return;
    }
    const record = this.backupById(id);
    if (record === null) {
      this.toast(t('bak.noFile'));
      return;
    }
    const content = readTextFile(record.filePath);
    if (content.length === 0) {
      this.toast(t('bak.noFile'));
      return;
    }
    this.exportingPorts = true;
    try {
      const locations: Map<string, string> = new Map<string, string>();
      const path = exportPortExcel(content, locations);
      this.toast(t('rep.exported') + '：' + path);
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
    this.exportingPorts = false;
  }

  private openRestore(id: number): void {
    if (!this.connected) {
      this.toast(t('common.connectFirst'));
      return;
    }
    const record = this.backupById(id);
    if (record === null) {
      this.toast(t('bak.noFile'));
      return;
    }
    const content = readTextFile(record.filePath);
    if (content.length === 0) {
      this.toast(t('bak.noFile'));
      return;
    }
    const commands = extractConfigCommands(content);
    if (commands.length === 0) {
      this.toast(t('bak.noFile'));
      return;
    }
    const blocked = filterAllowedCommands(commands, this.expertMode);
    if (blocked.length > 0) {
      this.toast((this.expertMode ? t('common.blockedByWhitelist') : t('common.expertModeRequired')) + '：' + blocked[0]);
      return;
    }
    this.pendingRestoreId = id;
    let preview = commands.slice(0, 24).join('\n');
    if (commands.length > 24) {
      preview += '\n…';
    }
    this.restoreMessage = t('bak.restoreWarn') + '\n\n' +
      tf('bak.previewCommands', [commands.length.toString()]) + '\n' + preview;
    this.showRestoreConfirm = true;
  }

  private buildSectionCommands(content: string, key: string): string[] {
    const lowerKey = key.toLowerCase();
    const lines = content.split('\n');
    const blocks: string[][] = [];
    let current: string[] = [];
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].replace(/\s+$/, '');
      if (line.trim() === '#' || line.trim() === '!') {
        if (current.length > 0) {
          blocks.push(current);
          current = [];
        }
        continue;
      }
      if (line.trim().length === 0) {
        continue;
      }
      current.push(line);
    }
    if (current.length > 0) {
      blocks.push(current);
    }
    const commands: string[] = ['system-view'];
    for (let i = 0; i < blocks.length; i++) {
      const block = blocks[i];
      let matched = false;
      for (let j = 0; j < block.length; j++) {
        if (block[j].toLowerCase().indexOf(lowerKey) >= 0) {
          matched = true;
          break;
        }
      }
      if (!matched) {
        continue;
      }
      for (let j = 0; j < block.length; j++) {
        const line = block[j].trim();
        if (line === 'return' || line === 'save' || line === 'system-view') {
          continue;
        }
        commands.push(line);
      }
    }
    if (commands.length <= 1) {
      return [];
    }
    commands.push('return');
    commands.push('save');
    return commands;
  }

  private prepareSectionRestore(): void {
    if (!this.connected) {
      this.toast(t('common.connectFirst'));
      return;
    }
    const key = this.sectionKey.trim();
    if (key.length === 0) {
      this.toast(t('bak.sectionKey'));
      return;
    }
    const id = this.selectionA > 0 ? this.selectionA : this.selectionB;
    const record = id > 0 ? this.backupById(id) : null;
    if (record === null) {
      this.toast(t('bak.selectOne'));
      return;
    }
    const content = readTextFile(record.filePath);
    const commands = this.buildSectionCommands(content, key);
    if (commands.length === 0) {
      this.toast(t('bak.sectionEmpty'));
      return;
    }
    const blocked = filterAllowedCommands(commands, this.expertMode);
    if (blocked.length > 0) {
      this.toast((this.expertMode ? t('common.blockedByWhitelist') : t('common.expertModeRequired')) + '：' + blocked[0]);
      return;
    }
    this.sectionCommands = commands;
    let preview = commands.slice(0, 24).join('\n');
    if (commands.length > 24) {
      preview += '\n…';
    }
    this.sectionMessage = t('bak.sectionWarn') + '\n\n' + preview;
    this.showSectionConfirm = true;
  }

  private async executeSectionRestore(note: string): Promise<void> {
    this.showSectionConfirm = false;
    const commands = this.sectionCommands;
    if (commands.length === 0) {
      return;
    }
    this.showTask = true;
    this.taskLog = '';
    this.taskRunning = true;
    this.taskFinished = false;
    this.taskPercent = 0;
    this.canStop = true;
    this.taskMessage = t('bak.rollbackCreated');
    const restoreDevice = this.selectedDeviceId;
    const rollback = await this.performBackup(restoreDevice, 'rollback-before-section', false);
    if (!rollback) {
      this.taskRunning = false;
      this.taskFinished = true;
      this.taskMessage = t('bak.readFail');
      return;
    }
    this.appendTask('✓ ' + t('bak.rollbackCreated'));
    this.taskPercent = 10;
    this.taskMessage = t('bak.restoring');
    const steps = buildSteps(commands.join('\n'), this.fastTimeout, this.displayTimeout, 60000, this.saveTimeout);
    const results = await consoleSession.runSteps(steps, (progress: TaskProgress) => {
      if (progress.state === 'running') {
        this.taskPercent = Math.floor(10 + (progress.index * 85 / progress.total));
        this.taskMessage = tf('tpl.stepOf', [(progress.index + 1).toString(), progress.total.toString()]);
        this.appendTask('→ ' + progress.command);
      } else if (progress.state === 'success') {
        this.appendTask('✓ ' + progress.command);
      } else if (progress.state === 'failed') {
        this.appendTask('✗ ' + progress.command + ' · ' + errorLabel(progress.detail));
      }
    }, false);
    let success = results.length === steps.length;
    for (let i = 0; i < results.length; i++) {
      if (!results[i].success) {
        success = false;
      }
    }
    this.taskRunning = false;
    this.taskFinished = true;
    this.canStop = false;
    if (success) {
      this.taskPercent = 100;
      this.taskMessage = t('bak.restoreDone');
      await writeAudit('restore', commands, 'success', note);
      this.toast(t('bak.done'));
    } else {
      this.taskMessage = t('bak.restoreAbort');
      await writeAudit('restore', commands, 'failed', note);
      this.toast(t('bak.restoreAbort'));
    }
  }

  private async executeRestore(note: string): Promise<void> {
    this.showRestoreConfirm = false;
    const record = this.backupById(this.pendingRestoreId);
    if (record === null) {
      return;
    }
    const content = readTextFile(record.filePath);
    const commands = extractConfigCommands(content);
    if (commands.length === 0) {
      this.toast(t('bak.noFile'));
      return;
    }
    if (commands[0] !== 'system-view') {
      commands.unshift('system-view');
    }
    this.showTask = true;
    this.taskLog = '';
    this.taskRunning = true;
    this.taskFinished = false;
    this.taskPercent = 0;
    this.canStop = true;
    this.taskMessage = t('bak.rollbackCreated');
    this.appendTask('> ' + tf('bak.previewCommands', [commands.length.toString()]));
    const restoreDevice = record.deviceId > 0 ? record.deviceId : this.selectedDeviceId;
    const rollback = await this.performBackup(restoreDevice, 'rollback-before-restore', false);
    if (!rollback) {
      this.taskRunning = false;
      this.taskFinished = true;
      this.taskMessage = t('bak.readFail');
      await writeAudit('restore', commands, 'failed', note);
      return;
    }
    this.appendTask('✓ ' + t('bak.rollbackCreated'));
    this.taskRunning = true;
    this.taskPercent = 10;
    this.taskMessage = t('bak.restoring');
    commands.push('return');
    const steps = buildSteps(commands.join('\n'), this.fastTimeout, this.displayTimeout, 60000, this.saveTimeout);
    const results = await consoleSession.runSteps(steps, (progress: TaskProgress) => {
      if (progress.state === 'running') {
        this.taskPercent = Math.floor(10 + (progress.index * 85 / progress.total));
        this.taskMessage = tf('tpl.stepOf', [(progress.index + 1).toString(), progress.total.toString()]);
        this.appendTask('→ ' + progress.command);
      } else if (progress.state === 'success') {
        this.appendTask('✓ ' + progress.command);
      } else if (progress.state === 'failed') {
        this.appendTask('✗ ' + progress.command + ' · ' + errorLabel(progress.detail));
      }
    }, false);
    let success = results.length === steps.length;
    for (let i = 0; i < results.length; i++) {
      if (!results[i].success) {
        success = false;
      }
    }
    this.taskRunning = false;
    this.taskFinished = true;
    this.canStop = false;
    if (success) {
      this.taskPercent = 100;
      this.taskMessage = t('bak.restoreDone');
      this.appendTask('✓ ' + t('bak.restoreDone'));
      this.appendTask(t('bak.verifyHint'));
      await writeAudit('restore', commands, 'success', note);
      this.toast(t('bak.done'));
    } else {
      this.taskMessage = t('bak.restoreAbort');
      this.appendTask('✗ ' + t('bak.restoreAbort'));
      await writeAudit('restore', commands, 'failed', note);
    }
  }

  private stopTask(): void {
    consoleSession.requestStop();
    this.taskMessage = t('common.stopped');
  }

  private closeTask(): void {
    this.showTask = false;
    this.loadData();
  }

  private openDelete(id: number): void {
    this.pendingDeleteId = id;
    this.showDeleteConfirm = true;
  }

  private async deleteBackup(): Promise<void> {
    const id = this.pendingDeleteId;
    this.showDeleteConfirm = false;
    if (id <= 0) {
      return;
    }
    const record = this.backupById(id);
    try {
      if (record !== null) {
        deleteFile(record.filePath);
      }
      await appDb.deleteBackup(id);
      if (this.selectionA === id) {
        this.selectionA = 0;
      }
      if (this.selectionB === id) {
        this.selectionB = 0;
      }
      await this.loadData();
      this.toast(t('bak.deleted'));
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  @Builder
  deviceChip(id: number, label: string) {
    Text(label)
      .fontSize(10)
      .fontColor(this.selectedDeviceId === id ? '#04231F' : Palette.textSub)
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.selectedDeviceId === id ? Palette.accent : Palette.cardAlt)
      .border({ width: 1, color: this.selectedDeviceId === id ? Palette.accent : Palette.border })
      .onClick(() => {
        this.selectedDeviceId = id;
      })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        PageHeader({
          title: t('bak.title'),
          subtitle: t('bak.subtitle'),
          onBack: () => {
            this.back();
          }
        })

        Scroll() {
          Column({ space: 12 }) {
            Column({ space: 12 }) {
              Row() {
                Text(t('bak.create'))
                  .fontSize(TextSize.section)
                  .fontColor(Palette.text)
                  .fontWeight(FontWeight.Bold)
                Blank()
                Text(t('common.device') + '：' + this.deviceName(this.selectedDeviceId))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
              }
              .width('100%')
              Scroll() {
                Row({ space: 8 }) {
                  this.deviceChip(0, t('bak.noDevice'))
                  ForEach(this.devices, (device: DeviceRecord) => {
                    this.deviceChip(device.id, device.name)
                  }, (device: DeviceRecord) => device.id.toString())
                }
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')
              FormInput({
                label: t('bak.note'),
                placeholder: t('bak.notePlaceholder'),
                value: this.note,
                onChange: (value: string) => {
                  this.note = value;
                }
              })
              ActionButton({
                label: t('bak.create'),
                tone: 'accent',
                active: this.connected && !this.taskRunning,
                onTap: () => {
                  this.createBackup();
                }
              })
              if (!this.connected) {
                Text(t('config.needConnected'))
                  .fontSize(11)
                  .fontColor(Palette.warn)
                  .width('100%')
              }
            }
            .width('100%')
            .padding(14)
            .borderRadius(Radius.card)
            .backgroundColor(Palette.card)
            .border({ width: 1, color: Palette.border })

            SectionTitle({ text: t('bak.list'), hint: this.backups.length.toString() + ' ' + t('common.items') })

            Row({ space: 10 }) {
              ActionButton({
                label: t('bak.diff'),
                tone: 'ghost',
                active: this.selectionA > 0 && this.selectionB > 0,
                compact: true,
                onTap: () => {
                  this.openDiff();
                }
              })
              ActionButton({
                label: t('common.export'),
                tone: 'ghost',
                active: this.selectionA > 0 || this.selectionB > 0,
                compact: true,
                onTap: () => {
                  this.exportSelected();
                }
              })
              ActionButton({
                label: t('rep.exportPort'),
                tone: 'ghost',
                active: (this.selectionA > 0 || this.selectionB > 0) && !this.exportingPorts,
                compact: true,
                onTap: () => {
                  this.exportPorts();
                }
              })
              Blank()
              Text(this.selectionA > 0 ? 'A' : '·')
                .fontSize(11)
                .fontColor(Palette.accent)
              Text(this.selectionB > 0 ? 'B' : '·')
                .fontSize(11)
                .fontColor(Palette.warn)
            }
            .width('100%')
            Row({ space: 10 }) {
              Column({ space: 4 }) {
                Text(t('bak.section'))
                  .fontSize(TextSize.small)
                  .fontColor(Palette.textSub)
                Text(t('bak.sectionHint'))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            Row({ space: 10 }) {
              TextInput({ placeholder: t('bak.sectionKey'), text: this.sectionKey })
                .fontSize(TextSize.small)
                .fontColor(Palette.text)
                .placeholderColor(Palette.textFaint)
                .height(40)
                .layoutWeight(1)
                .padding({ left: 10, right: 10 })
                .borderRadius(Radius.control)
                .backgroundColor(Palette.cardAlt)
                .border({ width: 1, color: Palette.border })
                .onChange((value: string) => {
                  this.sectionKey = value;
                })
              ActionButton({
                label: t('bak.sectionRun'),
                tone: 'warn',
                compact: true,
                active: (this.selectionA > 0 || this.selectionB > 0) && this.sectionKey.trim().length > 0,
                onTap: () => {
                  this.prepareSectionRestore();
                }
              })
            }
            .width('100%')

            if (this.backups.length === 0) {
              Column() {
                EmptyState({ text: t('bak.noBackups'), glyph: '▤' })
              }
              .width('100%')
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })
            } else {
              Column({ space: 8 }) {
                ForEach(this.backups, (item: BackupRecord) => {
                  Row({ space: 10 }) {
                    Text(this.selectionLabel(item.id))
                      .fontSize(11)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.selectionLabel(item.id).length > 0 ? '#04231F' : Palette.textFaint)
                      .width(28)
                      .height(28)
                      .textAlign(TextAlign.Center)
                      .borderRadius(8)
                      .backgroundColor(this.selectionLabel(item.id).length > 0 ? Palette.accent : Palette.cardAlt)
                      .border({ width: 1, color: Palette.border })
                      .onClick(() => {
                        this.toggleSelection(item.id);
                      })
                    Column({ space: 3 }) {
                      Text(item.versionNote.length > 0 ? item.versionNote : t('bak.currentConfig'))
                        .fontSize(TextSize.small)
                        .fontColor(Palette.text)
                        .fontWeight(FontWeight.Medium)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(shortTime(item.backupTime) + ' · ' + this.deviceName(item.deviceId))
                        .fontSize(10)
                        .fontColor(Palette.textFaint)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                    Column({ space: 5 }) {
                      Text('RST')
                        .fontSize(9)
                        .fontColor(Palette.warn)
                        .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                        .borderRadius(4)
                        .backgroundColor('#3A2E12')
                        .onClick(() => {
                          this.openRestore(item.id);
                        })
                      Text('DEL')
                        .fontSize(9)
                        .fontColor(Palette.danger)
                        .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                        .borderRadius(4)
                        .backgroundColor('#3B1B1D')
                        .onClick(() => {
                          this.openDelete(item.id);
                        })
                    }
                    .alignItems(HorizontalAlign.End)
                  }
                  .width('100%')
                  .padding(11)
                  .borderRadius(Radius.control)
                  .backgroundColor(Palette.cardAlt)
                  .border({
                    width: 1,
                    color: this.selectionA === item.id ? Palette.accent :
                      (this.selectionB === item.id ? Palette.warn : Palette.border)
                  })
                }, (item: BackupRecord) => item.id.toString())
              }
              .width('100%')
              .padding(10)
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })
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
                Text(t('bak.restore'))
                  .fontSize(TextSize.small)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Palette.warn)
                Blank()
              }
              .width('100%')
              Text(t('bak.restoreWarn'))
                .fontSize(11)
                .fontColor(Palette.textSub)
                .lineHeight(18)
                .width('100%')
              Text(t('bak.verifyHint'))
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

      if (this.showTask) {
        TaskOverlay({
          title: t('bak.title'),
          statusText: this.taskMessage,
          percent: this.taskPercent,
          logText: this.taskLog,
          running: this.taskRunning,
          paused: false,
          finished: this.taskFinished,
          showStop: this.canStop,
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

      if (this.showDiff) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(Palette.overlay)
          Column({ space: 10 }) {
            Row() {
              Text(t('bak.diffTitle'))
                .fontSize(TextSize.section)
                .fontColor(Palette.text)
                .fontWeight(FontWeight.Bold)
              Blank()
              Text(this.diffSummaryText)
                .fontSize(10)
                .fontColor(Palette.textFaint)
              Button(t('common.close'))
                .type(ButtonType.Normal)
                .fontSize(TextSize.tiny)
                .fontColor(Palette.textSub)
                .backgroundColor(Palette.cardAlt)
                .borderRadius(Radius.control)
                .height(30)
                .margin({ left: 8 })
                .onClick(() => {
                  this.showDiff = false;
                })
            }
            .width('100%')
            Scroll() {
              Column() {
                ForEach(this.diffLines, (line: DiffLine, index: number) => {
                  Row({ space: 6 }) {
                    Text(line.type === 'added' ? '+' : (line.type === 'removed' ? '-' : ' '))
                      .fontSize(10)
                      .fontColor(line.type === 'added' ? Palette.ok :
                        (line.type === 'removed' ? Palette.danger : Palette.textFaint))
                      .width(10)
                    Text(line.text)
                      .fontSize(10)
                      .fontFamily('monospace')
                      .fontColor(line.type === 'same' ? Palette.textSub : Palette.text)
                      .lineHeight(15)
                      .layoutWeight(1)
                  }
                  .width('100%')
                  .padding({ top: 2, bottom: 2, left: 6, right: 6 })
                  .backgroundColor(line.type === 'added' ? '#12352E' :
                    (line.type === 'removed' ? '#3B1B1D' : Color.Transparent))
                }, (line: DiffLine, index: number) => index.toString())
              }
              .width('100%')
            }
            .width('100%')
            .layoutWeight(1)
            .padding(8)
            .borderRadius(Radius.control)
            .backgroundColor(Palette.terminalBg)
            .border({ width: 1, color: Palette.border })
            .scrollBar(BarState.Auto)
          }
          .width('94%')
          .height('78%')
          .padding(16)
          .borderRadius(Radius.card)
          .backgroundColor(Palette.card)
          .border({ width: 1, color: Palette.borderStrong })
        }
        .width('100%')
        .height('100%')
      }

      if (this.showRestoreConfirm) {
        DangerSheet({
          title: t('bak.restore'),
          message: this.restoreMessage,
          requireNote: true,
          confirmText: t('bak.restore'),
          onConfirm: (note: string) => {
            this.executeRestore(note);
          },
          onCancel: () => {
            this.showRestoreConfirm = false;
          }
        })
      }

      if (this.showSectionConfirm) {
        DangerSheet({
          title: t('common.highRisk'),
          message: this.sectionMessage,
          requireNote: true,
          confirmText: t('bak.sectionRun'),
          onConfirm: (note: string) => {
            this.executeSectionRestore(note);
          },
          onCancel: () => {
            this.showSectionConfirm = false;
          }
        })
      }

      if (this.showDeleteConfirm) {
        DangerSheet({
          title: t('bak.delete'),
          message: t('bak.deleteConfirm'),
          requireNote: false,
          confirmText: t('common.delete'),
          onConfirm: (note: string) => {
            this.deleteBackup();
          },
          onCancel: () => {
            this.showDeleteConfirm = false;
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
