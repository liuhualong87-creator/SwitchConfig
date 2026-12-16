import { router } from '@kit.ArkUI';
import { t, tf, errorLabel } from '../common/I18n';
import { Palette, Radius, TextSize } from '../common/Theme';
import {
  CheckItem, CommandStep, DiffLine, TaskProgress, TemplateRecord, VariableDef, VerifySummary
} from '../common/Models';
import { consoleSession } from '../core/CommandEngine';
import {
  BUILTIN_TEMPLATES, BuiltinTemplate, buildSteps, DEVICE_MODELS, DeviceModel, extractVariables,
  getBuiltinTemplate, getDeviceModel, renderTemplate, RenderResult
} from '../core/Templates';
import { filterAllowedCommands } from '../core/Whitelist';
import { buildPlannedDiff, cleanConfigOutput, summarizeDiff } from '../core/VrpParser';
import { exportsDir, safeStamp, writeTextFile } from '../common/Files';
import { ensureDeviceModel } from '../core/DeviceDetect';
import { isLocalStandby } from '../core/Diagnostics';
import { verifyBaseline, VerifyReport } from '../core/Validator';
import { appDb } from '../common/Store';
import { writeAudit } from '../common/Audit';
import {
  ActionButton, CommandPreview, DangerSheet, DiffPreviewSheet, EmptyState, FormInput, FormTextArea,
  PageHeader, SectionTitle, TaskOverlay, VerifyResults
} from '../components/CommonViews';

const DEFAULT_CUSTOM: string = [
  'system-view',
  'vlan {{vlan_id}}',
  'name {{vlan_name}}',
  'quit',
  'return',
  'save'
].join('\n');

class VarRow {
  key: string = '';
  label: string = '';
  example: string = '';
  value: string = '';
}

@Entry
@Component
struct TemplatePage {
  @StorageLink('lang') lang: string = 'zh';
  @StorageLink('bleConnected') connected: boolean = false;
  @StorageLink('authPrompt') authPrompt: string = '';
  @StorageLink('expertMode') expertMode: boolean = false;
  @StorageLink('autoVerify') autoVerify: boolean = true;
  @StorageLink('fastTimeout') fastTimeout: number = 2000;
  @StorageLink('displayTimeout') displayTimeout: number = 30000;
  @StorageLink('keygenTimeout') keygenTimeout: number = 60000;
  @StorageLink('saveTimeout') saveTimeout: number = 15000;
  @State tab: string = 'builtin';
  @StorageLink('deviceModelId') modelId: string = 's5700';
  @StorageLink('detectedModelName') detectedName: string = '';
  @StorageLink('detectedVersion') detectedVer: string = '';
  @StorageLink('modelDetected') modelDetected: boolean = false;
  @State builtinId: string = 'switch';
  @State templates: TemplateRecord[] = [];
  @State selectedId: number = 0;
  @State editName: string = '';
  @State editContent: string = '';
  @State varRows: VarRow[] = [];
  @State previewText: string = '';
  @State missingText: string = '';
  @State commandCount: number = 0;
  @State expectCount: number = 0;
  @State verifyItems: CheckItem[] = [];
  @State verifySummaryText: string = '';
  @State verifyLoading: boolean = false;
  @State loading: boolean = false;
  @StorageLink('diffBeforeDeploy') diffBeforeDeploy: boolean = true;
  @State showRunConfirm: boolean = false;
  @State showDiff: boolean = false;
  @State diffLoading: boolean = false;
  @State diffLines: DiffLine[] = [];
  @State diffSummaryText: string = '';
  @State showResume: boolean = false;
  @State resumeInfo: string = '';
  private resumeIndex: number = 0;
  private resumeFromStart: boolean = false;
  private resumeCancelled: boolean = false;
  private resumeResolver: (() => void) | null = null;
  @State showDeleteConfirm: boolean = false;
  @State pendingStepMode: boolean = false;
  @State showTask: boolean = false;
  @State running: boolean = false;
  @State paused: boolean = false;
  @State finished: boolean = false;
  @State percent: number = 0;
  @State taskLog: string = '';
  @State taskStatus: string = '';
  private varValues: Map<string, string> = new Map<string, string>();

  aboutToAppear(): void {
    this.builtinId = getDeviceModel(this.modelId).family;
    this.loadBuiltin();
    this.loadTemplates();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private async loadTemplates(): Promise<void> {
    try {
      this.templates = await appDb.listTemplates();
    } catch (error) {
      this.templates = [];
    }
  }

  private loadBuiltin(): void {
    this.tab = 'builtin';
    this.selectedId = 0;
    this.varValues = new Map<string, string>();
    const defs = getBuiltinTemplate(this.builtinId).variables;
    for (let i = 0; i < defs.length; i++) {
      this.varValues.set(defs[i].key, defs[i].defaultValue);
    }
    this.applyModelDefaults();
    this.refreshVars();
    this.refreshPreview();
  }

  private currentBuiltin(): BuiltinTemplate {
    return getBuiltinTemplate(this.builtinId);
  }

  private firstModelForFamily(family: string): string {
    for (let i = 0; i < DEVICE_MODELS.length; i++) {
      if (DEVICE_MODELS[i].family === family) {
        return DEVICE_MODELS[i].id;
      }
    }
    return this.modelId;
  }

  private modelSshSource(vlan: string): string {
    const model = getDeviceModel(this.modelId);
    if (model.sshSource.length === 0) {
      return '';
    }
    return model.sshSource.split('{{mgmt_vlan}}').join(vlan);
  }

  private applyModelDefaults(): void {
    const model = getDeviceModel(this.modelId);
    const map: Map<string, string> = new Map<string, string>();
    this.varValues.forEach((item: string, key: string) => {
      map.set(key, item);
    });
    const uplinkKeys: string[] = ['uplink_port', 'lan_port'];
    for (let i = 0; i < uplinkKeys.length; i++) {
      if (map.has(uplinkKeys[i])) {
        map.set(uplinkKeys[i], model.ifPrefix + '1');
      }
    }
    if (map.has('mgmt_port')) {
      map.set('mgmt_port', model.ifPrefix + '1');
    }
    if (map.has('wan_port')) {
      map.set('wan_port', model.ifPrefix + '2');
    }
    const vlanRaw = map.get('mgmt_vlan');
    const vlan = vlanRaw !== undefined ? vlanRaw : '';
    const source = this.modelSshSource(vlan);
    if (map.has('ssh_source') && source.length > 0) {
      map.set('ssh_source', source);
    }
    this.varValues = map;
  }

  private applyDetectedModel(model: DeviceModel): void {
    this.modelId = model.id;
    AppStorage.setOrCreate<string>('ifPrefix', model.ifPrefix);
    if (this.tab !== 'builtin') {
      return;
    }
    if (this.builtinId !== model.family) {
      this.builtinId = model.family;
      this.varValues = new Map<string, string>();
      const defs = getBuiltinTemplate(model.family).variables;
      for (let i = 0; i < defs.length; i++) {
        this.varValues.set(defs[i].key, defs[i].defaultValue);
      }
      this.applyModelDefaults();
      this.verifyItems = [];
      this.verifySummaryText = '';
    } else {
      const vlanRaw = this.varValues.get('mgmt_vlan');
      const vlan = vlanRaw !== undefined ? vlanRaw : '';
      const source = this.modelSshSource(vlan);
      if (source.length > 0 && this.varValues.has('ssh_source')) {
        const map: Map<string, string> = new Map<string, string>();
        this.varValues.forEach((item: string, key: string) => {
          map.set(key, item);
        });
        map.set('ssh_source', source);
        this.varValues = map;
      }
    }
    this.refreshVars();
    this.refreshPreview();
  }

  private selectModel(id: string): void {
    this.modelId = id;
    const model = getDeviceModel(id);
    AppStorage.setOrCreate<string>('ifPrefix', model.ifPrefix);
    this.builtinId = model.family;
    this.varValues = new Map<string, string>();
    const defs = getBuiltinTemplate(model.family).variables;
    for (let i = 0; i < defs.length; i++) {
      this.varValues.set(defs[i].key, defs[i].defaultValue);
    }
    this.applyModelDefaults();
    this.refreshVars();
    this.refreshPreview();
    this.verifyItems = [];
    this.verifySummaryText = '';
  }

  private selectBuiltin(id: string): void {
    this.builtinId = id;
    const model = getDeviceModel(this.modelId);
    if (model.family !== id) {
      this.modelId = this.firstModelForFamily(id);
      AppStorage.setOrCreate<string>('ifPrefix', getDeviceModel(this.modelId).ifPrefix);
    }
    this.varValues = new Map<string, string>();
    const defs = getBuiltinTemplate(id).variables;
    for (let i = 0; i < defs.length; i++) {
      this.varValues.set(defs[i].key, defs[i].defaultValue);
    }
    this.applyModelDefaults();
    this.refreshVars();
    this.refreshPreview();
    this.verifyItems = [];
    this.verifySummaryText = '';
  }

  private currentContent(): string {
    if (this.tab === 'builtin') {
      return this.currentBuiltin().content;
    }
    if (this.selectedId > 0 || this.editContent.length > 0) {
      return this.editContent;
    }
    return '';
  }

  private refreshVars(): void {
    const content = this.currentContent();
    const definitions: VariableDef[] = [];
    if (this.tab === 'builtin') {
      const builtinDefs = this.currentBuiltin().variables;
      for (let i = 0; i < builtinDefs.length; i++) {
        const def = builtinDefs[i];
        const copy: VariableDef = {
          key: def.key, label: def.label, example: def.example, defaultValue: def.defaultValue,
          labelKey: def.labelKey
        };
        definitions.push(copy);
      }
    } else {
      const names = extractVariables(content);
      for (let i = 0; i < names.length; i++) {
        const def: VariableDef = {
          key: names[i], label: names[i], example: '', defaultValue: ''
        };
        definitions.push(def);
      }
    }
    const rows: VarRow[] = [];
    for (let i = 0; i < definitions.length; i++) {
      const def = definitions[i];
      if (this.tab === 'builtin') {
        const labelKey = def.labelKey !== undefined ? def.labelKey : '';
        def.label = this.builtinVarLabel(def.key, def.label, labelKey);
      }
      let value = this.varValues.get(def.key);
      if (value === undefined) {
        value = def.defaultValue;
        this.varValues.set(def.key, value);
      }
      const row: VarRow = {
        key: def.key,
        label: def.label,
        example: def.example,
        value: value
      };
      rows.push(row);
    }
    this.varRows = rows;
  }

  private builtinBadge(id: string): string {
    if (id === 'switch') {
      return 'SW';
    }
    if (id === 'ac') {
      return 'AC';
    }
    return 'FW';
  }

  private builtinVarLabel(key: string, fallback: string, labelKey: string): string {
    if (labelKey.length > 0) {
      const text = t(labelKey);
      if (text !== labelKey) {
        return text;
      }
    }
    if (key === 'mgmt_vlan') {
      return t('config.mgmtVlan');
    }
    if (key === 'mgmt_ip') {
      return t('config.ip');
    }
    if (key === 'mask') {
      return t('config.mask');
    }
    if (key === 'acl_number') {
      return t('config.aclNumber');
    }
    if (key === 'mgmt_net') {
      return t('config.mgmtNet');
    }
    if (key === 'wildcard') {
      return t('config.wildcard');
    }
    if (key === 'ssh_user') {
      return t('config.sshUser');
    }
    if (key === 'ssh_pwd') {
      return t('config.sshPwd');
    }
    if (key === 'ssh_source') {
      return t('tpl.sshSource');
    }
    return fallback;
  }

  private setVar(key: string, value: string): void {
    const map: Map<string, string> = new Map<string, string>();
    this.varValues.forEach((item: string, itemKey: string) => {
      map.set(itemKey, item);
    });
    map.set(key, value);
    if (this.tab === 'builtin' && key === 'mgmt_vlan' && map.has('ssh_source')) {
      const source = this.modelSshSource(value);
      if (source.length > 0) {
        map.set('ssh_source', source);
      }
    }
    this.varValues = map;
    const rows: VarRow[] = [];
    for (let i = 0; i < this.varRows.length; i++) {
      const row = this.varRows[i];
      const mapped = map.get(row.key);
      const updated: VarRow = {
        key: row.key,
        label: row.label,
        example: row.example,
        value: mapped !== undefined ? mapped : row.value
      };
      rows.push(updated);
    }
    this.varRows = rows;
    this.refreshPreview();
  }

  private refreshPreview(): void {
    const content = this.currentContent();
    if (content.length === 0) {
      this.previewText = '';
      this.missingText = '';
      this.commandCount = 0;
      this.expectCount = 0;
      return;
    }
    const rendered: RenderResult = renderTemplate(content, this.varValues);
    this.previewText = rendered.text;
    this.missingText = rendered.missing.join(', ');
    const steps: CommandStep[] = buildSteps(rendered.text, this.fastTimeout, this.displayTimeout, this.keygenTimeout, this.saveTimeout);
    this.commandCount = steps.length;
    let expects = 0;
    for (let i = 0; i < steps.length; i++) {
      if (steps[i].expects.length > 0) {
        expects++;
      }
    }
    this.expectCount = expects;
  }

  private switchTab(key: string): void {
    this.tab = key;
    if (key === 'builtin') {
      this.selectBuiltin(this.builtinId);
      return;
    } else if (this.selectedId === 0 && this.editContent.length === 0) {
      this.editContent = '';
      this.editName = '';
    }
    this.refreshVars();
    this.refreshPreview();
  }

  private selectCustom(item: TemplateRecord): void {
    this.tab = 'custom';
    this.selectedId = item.id;
    this.editName = item.name;
    this.editContent = item.content;
    this.varValues = new Map<string, string>();
    this.refreshVars();
    this.refreshPreview();
    this.verifyItems = [];
    this.verifySummaryText = '';
  }

  private newTemplate(): void {
    this.tab = 'custom';
    this.selectedId = 0;
    this.editName = '';
    this.editContent = DEFAULT_CUSTOM;
    this.varValues = new Map<string, string>();
    this.refreshVars();
    this.refreshPreview();
    this.verifyItems = [];
    this.verifySummaryText = '';
  }

  private duplicateBuiltin(): void {
    const builtin = this.currentBuiltin();
    this.tab = 'custom';
    this.selectedId = 0;
    this.editName = t(builtin.nameKey) + ' · ' + t('tpl.duplicate');
    this.editContent = builtin.content;
    this.varValues = new Map<string, string>();
    for (let i = 0; i < builtin.variables.length; i++) {
      this.varValues.set(builtin.variables[i].key, builtin.variables[i].defaultValue);
    }
    this.refreshVars();
    this.refreshPreview();
  }

  private setEditContent(value: string): void {
    this.editContent = value;
    this.refreshVars();
    this.refreshPreview();
  }

  private async saveTemplate(): Promise<void> {
    const name = this.editName.trim();
    const content = this.editContent.trim();
    if (name.length === 0) {
      this.toast(t('tpl.nameRequired'));
      return;
    }
    if (content.length === 0) {
      this.toast(t('tpl.contentRequired'));
      return;
    }
    const names = extractVariables(content);
    const variablesJson = names.join(',');
    const stepsJson = this.commandCount.toString();
    try {
      if (this.selectedId > 0) {
        await appDb.updateTemplate(this.selectedId, name, content, variablesJson, stepsJson, 'custom');
        this.toast(t('tpl.saved'));
      } else {
        const id = await appDb.addTemplate(name, content, variablesJson, stepsJson, 'custom');
        this.selectedId = id;
        this.toast(t('tpl.saved'));
      }
      await this.loadTemplates();
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private async deleteTemplate(): Promise<void> {
    if (this.selectedId <= 0) {
      return;
    }
    try {
      await appDb.deleteTemplate(this.selectedId);
      this.selectedId = 0;
      this.editName = '';
      this.editContent = '';
      this.previewText = '';
      this.showDeleteConfirm = false;
      await this.loadTemplates();
      this.toast(t('common.success'));
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private openRun(stepMode: boolean): void {
    if (!this.connected) {
      this.toast(t('common.connectFirst'));
      return;
    }
    if (this.authPrompt.length > 0) {
      this.toast(t('err.loginRequired'));
      return;
    }
    if (this.previewText.length === 0 || this.commandCount === 0) {
      this.toast(t('config.noCommands'));
      return;
    }
    if (this.missingText.length > 0) {
      this.toast(t('tpl.missingVar') + '：' + this.missingText);
      return;
    }
    const steps = buildSteps(this.previewText, this.fastTimeout, this.displayTimeout, this.keygenTimeout, this.saveTimeout);
    const commands: string[] = [];
    for (let i = 0; i < steps.length; i++) {
      commands.push(steps[i].command);
    }
    const blocked = filterAllowedCommands(commands, this.expertMode);
    if (blocked.length > 0) {
      this.toast(this.expertMode ? t('common.blockedByWhitelist') : t('common.expertModeRequired'));
      return;
    }
    this.pendingStepMode = stepMode;
    if (this.diffBeforeDeploy) {
      this.loadDiffPreview();
      return;
    }
    this.showRunConfirm = true;
  }

  private async loadDiffPreview(): Promise<void> {
    this.showDiff = true;
    this.diffLoading = true;
    this.diffLines = [];
    this.diffSummaryText = '';
    const result = await consoleSession.runCommand('display current-configuration', this.displayTimeout);
    if (!result.success) {
      this.diffLoading = false;
      this.showDiff = false;
      this.toast(t('diff.readFailed'));
      return;
    }
    const current = cleanConfigOutput(result.output, 'display current-configuration');
    const lines = buildPlannedDiff(current, this.previewText);
    this.diffLines = lines;
    const summary = summarizeDiff(lines);
    this.diffSummaryText = tf('diff.summary', [summary.passCount.toString(), summary.failCount.toString(),
      summary.warnCount.toString()]);
    this.diffLoading = false;
  }

  private async exportDiff(): Promise<void> {
    let content = t('diff.title') + '\n' + new Date().toISOString() + '\n\n';
    for (let i = 0; i < this.diffLines.length; i++) {
      const line = this.diffLines[i];
      const prefix = line.type === 'added' ? '+ ' : (line.type === 'removed' ? '- ' : '  ');
      content += prefix + line.text + '\n';
    }
    let addedCount = 0;
    let removedCount = 0;
    for (let i = 0; i < this.diffLines.length; i++) {
      if (this.diffLines[i].type === 'added') {
        addedCount++;
      } else if (this.diffLines[i].type === 'removed') {
        removedCount++;
      }
    }
    try {
      const path = writeTextFile(exportsDir(), 'diff-' + safeStamp() + '.txt', content);
      await appDb.addDiffRecord(this.taskName(), addedCount, removedCount, path);
      this.toast(t('diff.exported') + '：' + path);
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private taskName(): string {
    if (this.tab === 'builtin') {
      return t(this.currentBuiltin().nameKey);
    }
    return this.editName.length > 0 ? this.editName : 'custom';
  }

  private deviceName(): string {
    const raw = AppStorage.get<string>('bleDeviceName');
    return raw === undefined ? '' : raw;
  }

  private waitResumeChoice(): Promise<void> {
    return new Promise<void>((resolve: (value: void) => void) => {
      this.resumeResolver = () => {
        resolve();
      };
    });
  }

  private resolveResume(fromStart: boolean, cancelled: boolean): void {
    this.resumeFromStart = fromStart;
    this.resumeCancelled = cancelled;
    this.showResume = false;
    if (this.resumeResolver !== null) {
      const resolver = this.resumeResolver;
      this.resumeResolver = null;
      resolver();
    }
  }

  private appendTask(line: string): void {
    let text = this.taskLog + line + '\n';
    if (text.length > 24000) {
      text = text.substring(text.length - 18000);
    }
    this.taskLog = text;
  }

  private async executeRun(): Promise<void> {
    this.showRunConfirm = false;
    this.showTask = true;
    this.running = true;
    this.paused = false;
    this.finished = false;
    this.percent = 0;
    this.taskLog = '';
    this.taskStatus = t('model.detecting');
    this.appendTask('> ' + t('model.detecting'));
    const detected = await ensureDeviceModel(this.displayTimeout);
    if (detected !== null && this.tab === 'builtin') {
      const before = this.builtinId;
      this.applyDetectedModel(detected);
      if (before !== this.builtinId) {
        this.appendTask('· ' + t('model.autoSwitched') + '：' + detected.label);
      }
    }
    this.taskStatus = t('tpl.progress');
    if (this.tab === 'builtin' && this.builtinId === 'switch') {
      const stackResult = await consoleSession.runCommand('display stack', this.fastTimeout);
      if (stackResult.success && isLocalStandby(stackResult.output)) {
        this.appendTask(t('tpl.standbyBlocked'));
        this.taskStatus = t('tpl.taskFailed');
        this.toast(t('tpl.standbyBlocked'));
        this.finished = true;
        this.running = false;
        return;
      }
    }
    if (this.previewText.length === 0 || this.missingText.length > 0) {
      this.appendTask(t('tpl.missingVar') + '：' + this.missingText);
      this.taskStatus = t('tpl.taskFailed');
      this.finished = true;
      this.running = false;
      return;
    }
    const steps = buildSteps(this.previewText, this.fastTimeout, this.displayTimeout, this.keygenTimeout, this.saveTimeout);
    const detectedCmds: string[] = [];
    for (let i = 0; i < steps.length; i++) {
      detectedCmds.push(steps[i].command);
    }
    if (filterAllowedCommands(detectedCmds, this.expertMode).length > 0) {
      this.appendTask(t('common.blockedByWhitelist'));
      this.taskStatus = t('tpl.taskFailed');
      this.finished = true;
      this.running = false;
      return;
    }
    if (steps.length === 0) {
      this.running = false;
      this.finished = true;
      return;
    }
    const commandsText = detectedCmds.join('\n');
    let startIndex = 0;
    const checkpoint = await appDb.getCheckpoint();
    if (checkpoint !== null && checkpoint.nextIndex > 0 && checkpoint.nextIndex < steps.length &&
      checkpoint.commands === commandsText) {
      this.resumeIndex = checkpoint.nextIndex;
      this.resumeFromStart = false;
      this.resumeCancelled = false;
      this.resumeInfo = tf('resume.found', [checkpoint.nextIndex.toString(), steps.length.toString()]);
      this.showResume = true;
      await this.waitResumeChoice();
      if (this.resumeCancelled) {
        this.taskStatus = t('common.stopped');
        this.appendTask(t('common.stopped'));
        this.finished = true;
        this.running = false;
        return;
      }
      if (!this.resumeFromStart) {
        startIndex = this.resumeIndex;
        this.appendTask(tf('resume.from', [(startIndex + 1).toString()]));
      }
    }
    const runStepsList = startIndex > 0 ? steps.slice(startIndex) : steps;
    this.appendTask('> ' + runStepsList.length.toString() + ' ' + t('config.commands'));
    const results = await consoleSession.runSteps(runStepsList, (progress: TaskProgress) => {
      if (progress.state === 'running') {
        this.running = true;
        this.paused = false;
        this.taskStatus = tf('tpl.stepOf', [(progress.index + 1).toString(), progress.total.toString()]);
        this.appendTask('→ ' + progress.command);
      } else if (progress.state === 'success') {
        this.percent = Math.floor((progress.index + 1) * 100 / progress.total);
        this.appendTask('✓ ' + progress.command);
        const done = startIndex + progress.index + 1;
        appDb.saveCheckpoint(this.taskName(), this.deviceName(), steps.length, done, commandsText)
          .catch(() => {
            console.error('checkpoint save failed');
          });
      } else if (progress.state === 'failed') {
        this.appendTask('✗ ' + progress.command + ' · ' + errorLabel(progress.detail));
        this.taskStatus = t('tpl.taskFailed');
      } else if (progress.state === 'paused') {
        this.running = false;
        this.paused = true;
        this.taskStatus = t('tpl.waitingConfirm');
      }
    }, this.pendingStepMode);
    let success = results.length === runStepsList.length;
    for (let i = 0; i < results.length; i++) {
      if (!results[i].success) {
        success = false;
      }
    }
    if (success) {
      await appDb.clearCheckpoint();
    }
    this.running = false;
    this.paused = false;
    if (success) {
      this.percent = 100;
    }
    this.taskStatus = success ? t('tpl.taskDone') : t('tpl.taskFailed');
    this.appendTask(success ? t('tpl.taskDone') : t('tpl.taskFailed'));
    const commands: string[] = [];
    for (let i = 0; i < steps.length; i++) {
      commands.push(steps[i].command);
    }
    const auditName = this.tab === 'builtin' ? t(this.currentBuiltin().nameKey) : this.editName;
    await writeAudit('template', commands, success ? 'success' : 'failed', auditName);
    if (success && this.autoVerify && this.tab === 'builtin' && this.builtinId === 'switch') {
      const vlan = this.numberVar('mgmt_vlan');
      const acl = this.numberVar('acl_number');
      if (vlan > 0) {
        await this.runVerifyInline(vlan, acl);
      }
    }
    this.finished = true;
    this.running = false;
  }

  private numberVar(key: string): number {
    const value = this.varValues.get(key);
    if (value === undefined) {
      return 0;
    }
    const n = Number(value);
    if (isNaN(n)) {
      return 0;
    }
    return n;
  }

  private async runVerifyInline(vlanId: number, acl: number): Promise<void> {
    this.verifyLoading = true;
    this.taskStatus = t('config.validate');
    this.appendTask('> ' + t('config.validate'));
    const report: VerifyReport = await verifyBaseline(vlanId, acl, this.displayTimeout,
      (name: string, index: number, total: number) => {
        this.taskStatus = name + ' (' + index.toString() + '/' + total.toString() + ')';
        this.appendTask('· ' + name);
      });
    this.verifyItems = report.items;
    this.verifySummaryText = this.summaryText(report.summary);
    this.verifyLoading = false;
    this.appendTask(this.verifySummaryText);
    await writeAudit('query', ['display vlan'], 'success', 'template verification');
  }

  private summaryText(summary: VerifySummary): string {
    return t('verify.pass') + ' ' + summary.passCount.toString() + ' · ' +
      t('verify.warn') + ' ' + summary.warnCount.toString() + ' · ' +
      t('verify.fail') + ' ' + summary.failCount.toString() + ' · ' +
      t('verify.unknown') + ' ' + summary.unknownCount.toString();
  }

  private stopTask(): void {
    consoleSession.requestStop();
    this.paused = false;
    this.taskStatus = t('common.stopped');
  }

  private continueTask(): void {
    this.paused = false;
    this.running = true;
    this.taskStatus = t('tpl.progress');
    consoleSession.continueTask();
  }

  private closeTask(): void {
    this.showTask = false;
    this.refreshPreview();
  }

  private expectLabel(): string {
    if (this.expectCount > 0) {
      return tf('tpl.expectCount', [this.expectCount.toString()]);
    }
    return '';
  }

  private commandLabel(): string {
    if (this.commandCount > 0) {
      return this.commandCount.toString() + ' ' + t('config.commands');
    }
    return '';
  }

  @Builder
  modelChip(item: DeviceModel) {
    Text(item.label)
      .fontSize(10)
      .fontColor(this.modelId === item.id ? '#04231F' : Palette.textSub)
      .padding({ left: 10, right: 10, top: 7, bottom: 7 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.modelId === item.id ? Palette.accent : Palette.cardAlt)
      .border({ width: 1, color: this.modelId === item.id ? Palette.accent : Palette.border })
      .onClick(() => {
        this.selectModel(item.id);
      })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        PageHeader({
          title: t('tpl.title'),
          subtitle: t('tpl.subtitle'),
          onBack: () => {
            this.back();
          }
        })

        Column() {
          Row({ space: 4 }) {
            Text(t('tpl.builtin'))
              .fontSize(TextSize.small)
              .fontColor(this.tab === 'builtin' ? '#04231F' : Palette.textSub)
              .fontWeight(this.tab === 'builtin' ? FontWeight.Bold : FontWeight.Normal)
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
              .padding({ top: 9, bottom: 9 })
              .borderRadius(9)
              .backgroundColor(this.tab === 'builtin' ? Palette.accent : Color.Transparent)
              .onClick(() => {
                this.switchTab('builtin');
              })
            Text(t('tpl.custom'))
              .fontSize(TextSize.small)
              .fontColor(this.tab === 'custom' ? '#04231F' : Palette.textSub)
              .fontWeight(this.tab === 'custom' ? FontWeight.Bold : FontWeight.Normal)
              .textAlign(TextAlign.Center)
              .layoutWeight(1)
              .padding({ top: 9, bottom: 9 })
              .borderRadius(9)
              .backgroundColor(this.tab === 'custom' ? Palette.accent : Color.Transparent)
              .onClick(() => {
                this.switchTab('custom');
              })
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
            if (this.authPrompt.length > 0) {
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(t('term.loginTitle'))
                    .fontSize(TextSize.small)
                    .fontColor(Palette.warn)
                    .fontWeight(FontWeight.Medium)
                  Text(t('term.pendingAuth'))
                    .fontSize(10)
                    .fontColor(Palette.textFaint)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                ActionButton({
                  label: t('term.submit'),
                  tone: 'warn',
                  compact: true,
                  onTap: () => {
                    router.pushUrl({ url: 'pages/TerminalPage' }).catch((error: Error) => {
                      console.error('pushUrl failed: ' + error.message);
                    });
                  }
                })
              }
              .width('100%')
              .padding(12)
              .borderRadius(Radius.control)
              .backgroundColor('#2A2410')
              .border({ width: 1, color: '#4A3A12' })
            }
            if (this.tab === 'builtin') {
              Column({ space: 10 }) {
                Row() {
                  Text(t('tpl.model'))
                    .fontSize(TextSize.small)
                    .fontColor(Palette.textSub)
                    .fontWeight(FontWeight.Medium)
                  Blank()
                  Text(t('tpl.dialect') + ' · ' + getDeviceModel(this.modelId).dialect)
                    .fontSize(10)
                    .fontColor(Palette.cyan)
                    .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                    .borderRadius(4)
                    .backgroundColor('#122A3A')
                }
                .width('100%')
                Scroll() {
                  Row({ space: 8 }) {
                    ForEach(DEVICE_MODELS, (item: DeviceModel) => {
                      this.modelChip(item)
                    }, (item: DeviceModel) => item.id)
                  }
                }
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
                .width('100%')
                Text(t('tpl.modelHint'))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
                  .lineHeight(16)
                  .width('100%')
                if (this.modelDetected && this.detectedName.length > 0) {
                  Row({ space: 8 }) {
                    Text(t('tpl.matched') + '：' + this.detectedName)
                      .fontSize(10)
                      .fontColor(Palette.ok)
                      .fontWeight(FontWeight.Medium)
                    if (this.detectedVer.length > 0) {
                      Text(this.detectedVer)
                        .fontSize(10)
                        .fontColor(Palette.textFaint)
                    }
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
                ForEach(BUILTIN_TEMPLATES, (item: BuiltinTemplate) => {
                  Row({ space: 10 }) {
                    Text(this.builtinBadge(item.id))
                      .fontSize(11)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.builtinId === item.id ? Palette.accent : Palette.purple)
                      .width(40)
                      .height(40)
                      .textAlign(TextAlign.Center)
                      .borderRadius(12)
                      .backgroundColor(this.builtinId === item.id ? '#0F2A28' : '#231B3A')
                    Column({ space: 3 }) {
                      Text(t(item.nameKey))
                        .fontSize(TextSize.body)
                        .fontColor(this.builtinId === item.id ? Palette.accent : Palette.text)
                        .fontWeight(FontWeight.Medium)
                      Text(t(item.descKey))
                        .fontSize(10)
                        .fontColor(Palette.textFaint)
                        .lineHeight(15)
                        .maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                    if (this.builtinId === item.id) {
                      Text('✓')
                        .fontSize(14)
                        .fontColor(Palette.accent)
                    }
                  }
                  .width('100%')
                  .padding(12)
                  .borderRadius(Radius.control)
                  .backgroundColor(this.builtinId === item.id ? '#0F2A28' : Palette.cardAlt)
                  .border({ width: 1, color: this.builtinId === item.id ? Palette.accent : Palette.border })
                  .onClick(() => {
                    this.selectBuiltin(item.id);
                  })
                }, (item: BuiltinTemplate) => item.id)
              }
              .width('100%')
              .padding(14)
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })

              Column({ space: 10 }) {
                Row({ space: 6 }) {
                  Text(this.commandLabel())
                    .fontSize(10)
                    .fontColor(Palette.cyan)
                    .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                    .borderRadius(4)
                    .backgroundColor('#122A3A')
                  if (this.expectLabel().length > 0) {
                    Text(this.expectLabel())
                      .fontSize(10)
                      .fontColor(Palette.warn)
                      .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                      .borderRadius(4)
                      .backgroundColor('#3A2E12')
                  }
                  Blank()
                  Text(t('tpl.duplicate'))
                    .fontSize(10)
                    .fontColor(Palette.accent)
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .borderRadius(6)
                    .backgroundColor('#0F2A28')
                    .onClick(() => {
                      this.duplicateBuiltin();
                    })
                }
                .width('100%')
                Text(t('tpl.builtinReadonly'))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
                  .width('100%')
              }
              .width('100%')
              .padding(14)
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })
            } else {
              Column({ space: 10 }) {
                Row() {
                  Text(t('tpl.custom'))
                    .fontSize(TextSize.small)
                    .fontColor(Palette.textSub)
                    .fontWeight(FontWeight.Medium)
                  Blank()
                  Text(t('tpl.new'))
                    .fontSize(10)
                    .fontColor(Palette.accent)
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .borderRadius(6)
                    .backgroundColor('#0F2A28')
                    .onClick(() => {
                      this.newTemplate();
                    })
                }
                .width('100%')
                if (this.templates.length === 0) {
                  EmptyState({ text: t('tpl.noTemplates'), glyph: '◇' })
                } else {
                  Column({ space: 8 }) {
                    ForEach(this.templates, (item: TemplateRecord) => {
                      Row({ space: 10 }) {
                        Column({ space: 3 }) {
                          Text(item.name)
                            .fontSize(TextSize.small)
                            .fontColor(this.selectedId === item.id ? Palette.accent : Palette.text)
                            .fontWeight(FontWeight.Medium)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                          Text(item.variables.length > 0 ? item.variables : t('tpl.noVars'))
                            .fontSize(10)
                            .fontColor(Palette.textFaint)
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                        }
                        .alignItems(HorizontalAlign.Start)
                        .layoutWeight(1)
                        Text('›')
                          .fontSize(18)
                          .fontColor(Palette.textFaint)
                      }
                      .width('100%')
                      .padding(11)
                      .borderRadius(Radius.control)
                      .backgroundColor(this.selectedId === item.id ? '#0F2A28' : Palette.cardAlt)
                      .border({ width: 1, color: this.selectedId === item.id ? Palette.accent : Palette.border })
                      .onClick(() => {
                        this.selectCustom(item);
                      })
                    }, (item: TemplateRecord) => item.id.toString())
                  }
                  .width('100%')
                }
              }
              .width('100%')
              .padding(14)
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })

              if (this.tab === 'custom' && (this.selectedId > 0 || this.editContent.length > 0)) {
                Column({ space: 12 }) {
                  FormInput({
                    label: t('tpl.name'),
                    placeholder: t('tpl.name'),
                    value: this.editName,
                    required: true,
                    onChange: (value: string) => {
                      this.editName = value;
                    }
                  })
                  FormTextArea({
                    label: t('tpl.rawEditor'),
                    placeholder: 'system-view\nvlan {{vlan_id}}',
                    value: this.editContent,
                    areaHeight: 220,
                    onChange: (value: string) => {
                      this.setEditContent(value);
                    }
                  })
                  Row({ space: 10 }) {
                    ActionButton({
                      label: t('tpl.saveTemplate'),
                      tone: 'primary',
                      active: this.editName.trim().length > 0 && this.editContent.trim().length > 0,
                      onTap: () => {
                        this.saveTemplate();
                      }
                    })
                    if (this.selectedId > 0) {
                      ActionButton({
                        label: t('tpl.deleteTemplate'),
                        tone: 'danger',
                        active: true,
                        onTap: () => {
                          this.showDeleteConfirm = true;
                        }
                      })
                    }
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(14)
                .borderRadius(Radius.card)
                .backgroundColor(Palette.card)
                .border({ width: 1, color: Palette.border })
              }
            }

            if (this.currentContent().length > 0) {
              SectionTitle({ text: t('tpl.variables'), hint: '' })
              if (this.varRows.length === 0) {
                Text(t('tpl.noVars'))
                  .fontSize(11)
                  .fontColor(Palette.textFaint)
                  .width('100%')
              } else {
                Column({ space: 10 }) {
                  ForEach(this.varRows, (row: VarRow) => {
                    FormInput({
                      label: row.label,
                      placeholder: row.example.length > 0 ? row.example : row.key,
                      value: row.value,
                      required: this.tab === 'builtin',
                      password: row.key.indexOf('pwd') >= 0,
                      onChange: (value: string) => {
                        this.setVar(row.key, value);
                      }
                    })
                  }, (row: VarRow) => row.key)
                }
                .width('100%')
                .padding(14)
                .borderRadius(Radius.card)
                .backgroundColor(Palette.card)
                .border({ width: 1, color: Palette.border })
              }

              CommandPreview({
                title: t('tpl.preview'),
                hint: this.expectLabel(),
                text: this.previewText
              })

              if (this.missingText.length > 0) {
                Text(t('tpl.missingVar') + '：' + this.missingText)
                  .fontSize(11)
                  .fontColor(Palette.danger)
                  .width('100%')
                  .padding(10)
                  .borderRadius(Radius.control)
                  .backgroundColor('#2A1414')
              }

              Row({ space: 10 }) {
                ActionButton({
                  label: t('tpl.executeAll'),
                  tone: 'accent',
                  active: this.connected && this.authPrompt.length === 0 && this.missingText.length === 0 && this.previewText.length > 0,
                  onTap: () => {
                    this.openRun(false);
                  }
                })
                ActionButton({
                  label: t('tpl.stepRun'),
                  tone: 'ghost',
                  active: this.connected && this.authPrompt.length === 0 && this.missingText.length === 0 && this.previewText.length > 0,
                  onTap: () => {
                    this.openRun(true);
                  }
                })
              }
              .width('100%')

              if (!this.connected) {
                Text(t('config.needConnected'))
                  .fontSize(11)
                  .fontColor(Palette.warn)
                  .width('100%')
                  .padding(10)
                  .borderRadius(Radius.control)
                  .backgroundColor('#2A2410')
              }

              if (this.verifyItems.length > 0 || this.verifyLoading) {
                Column() {
                  VerifyResults({
                    items: this.verifyItems,
                    summaryText: this.verifySummaryText,
                    loading: this.verifyLoading
                  })
                }
                .width('100%')
                .padding(14)
                .borderRadius(Radius.card)
                .backgroundColor(Palette.card)
                .border({ width: 1, color: Palette.border })
              }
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

      if (this.showResume) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(Palette.overlay)
          Column({ space: 12 }) {
            Text(t('resume.title'))
              .fontSize(TextSize.section)
              .fontColor(Palette.text)
              .fontWeight(FontWeight.Bold)
              .width('100%')
            Text(this.resumeInfo)
              .fontSize(11)
              .fontColor(Palette.textSub)
              .lineHeight(17)
              .width('100%')
            ActionButton({
              label: t('resume.continue'),
              tone: 'accent',
              onTap: () => {
                this.resolveResume(false, false);
              }
            })
            ActionButton({
              label: t('resume.restart'),
              tone: 'primary',
              onTap: () => {
                this.resolveResume(true, false);
              }
            })
            ActionButton({
              label: t('resume.abort'),
              tone: 'danger',
              onTap: () => {
                this.resolveResume(false, true);
              }
            })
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

      if (this.showDiff) {
        DiffPreviewSheet({
          title: t('diff.title'),
          lines: this.diffLines,
          summaryText: this.diffSummaryText,
          loading: this.diffLoading,
          canConfirm: this.diffLines.length > 0,
          onConfirm: () => {
            this.showDiff = false;
            this.showRunConfirm = true;
          },
          onCancel: () => {
            this.showDiff = false;
          },
          onExport: () => {
            this.exportDiff();
          }
        })
      }

      if (this.showRunConfirm) {
        DangerSheet({
          title: t('common.confirmTitle'),
          message: t('tpl.runConfirm') + '\n\n' + this.truncatedPreview(),
          requireNote: false,
          confirmText: this.pendingStepMode ? t('tpl.stepRun') : t('tpl.executeAll'),
          onConfirm: (note: string) => {
            this.executeRun();
          },
          onCancel: () => {
            this.showRunConfirm = false;
          }
        })
      }

      if (this.showDeleteConfirm) {
        DangerSheet({
          title: t('tpl.deleteTemplate'),
          message: t('tpl.deleteWarn'),
          requireNote: false,
          confirmText: t('common.delete'),
          onConfirm: (note: string) => {
            this.deleteTemplate();
          },
          onCancel: () => {
            this.showDeleteConfirm = false;
          }
        })
      }

      if (this.showTask) {
        TaskOverlay({
          title: t('tpl.progress'),
          statusText: this.taskStatus,
          percent: this.percent,
          logText: this.taskLog,
          running: this.running,
          paused: this.paused,
          finished: this.finished,
          showStop: true,
          onStop: () => {
            this.stopTask();
          },
          onContinue: () => {
            this.continueTask();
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

  private truncatedPreview(): string {
    if (this.previewText.length > 1000) {
      return this.previewText.substring(0, 1000) + '\n…';
    }
    return this.previewText;
  }
}
