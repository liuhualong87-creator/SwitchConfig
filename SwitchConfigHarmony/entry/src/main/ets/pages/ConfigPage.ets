import { router } from '@kit.ArkUI';
import { t, tf, errorLabel } from '../common/I18n';
import { Palette, Radius, TextSize } from '../common/Theme';
import { CheckItem, DiffLine, TaskProgress, VerifySummary } from '../common/Models';
import { consoleSession } from '../core/CommandEngine';
import { buildSteps, renderTemplate, BASELINE_CONTENT, RenderResult, maskSecrets } from '../core/Templates';
import { buildPlannedDiff, cleanConfigOutput, maskToWildcard, summarizeDiff } from '../core/VrpParser';
import { exportsDir, safeStamp, writeTextFile } from '../common/Files';
import { filterAllowedCommands } from '../core/Whitelist';
import { verifyBaseline, VerifyReport } from '../core/Validator';
import { ensureDeviceModel } from '../core/DeviceDetect';
import { writeAudit } from '../common/Audit';
import { appDb } from '../common/Store';
import {
  ActionButton, CommandPreview, DangerSheet, DiffPreviewSheet, FormInput, PageHeader,
  TaskOverlay, VerifyResults
} from '../components/CommonViews';

class ConfigPlan {
  commands: string[] = [];
  auditType: string = 'config';
  highRisk: boolean = false;
  vlanId: number = 0;
  acl: number = 0;
}

@Entry
@Component
struct ConfigPage {
  @StorageLink('lang') lang: string = 'zh';
  @StorageLink('bleConnected') connected: boolean = false;
  @StorageLink('authPrompt') authPrompt: string = '';
  @StorageLink('expertMode') expertMode: boolean = false;
  @StorageLink('autoVerify') autoVerify: boolean = true;
  @StorageLink('fastTimeout') fastTimeout: number = 2000;
  @StorageLink('displayTimeout') displayTimeout: number = 30000;
  @StorageLink('keygenTimeout') keygenTimeout: number = 60000;
  @StorageLink('saveTimeout') saveTimeout: number = 15000;
  @State tab: string = 'vlan';

  @State vlanAction: string = 'create';
  @State vlanId: string = '10';
  @State vlanName: string = 'MGMT_VLAN';

  @State portRange: string = '1';
  @State portMode: string = 'access';
  @State portPvid: string = '10';
  @State portAllowed: string = '10';
  @State portTagged: string = '';
  @State portUntagged: string = '';
  @StorageLink('ifPrefix') ifPrefix: string = 'GigabitEthernet0/0/';

  @State vlanifId: string = '10';
  @State vlanifIp: string = '192.168.10.2';
  @State vlanifMask: string = '255.255.255.0';
  @State vlanifDesc: string = 'MGMT';
  @State vlanifGateway: string = '';

  @State mgmtVlan: string = '10';
  @State mgmtIp: string = '192.168.10.2';
  @State mgmtMask: string = '255.255.255.0';
  @State aclNumber: string = '2000';
  @State mgmtNet: string = '192.168.10.0';
  @State wildcard: string = '0.0.0.255';
  @State autoWildcard: boolean = true;
  @State sshUser: string = 'netadmin';
  @State sshPwd: string = '';
  @State sshGateway: string = '';
  @State sshSource: string = 'ssh server source-interface Vlanif10';

  @State applyConsole: boolean = true;
  @State consolePwd: string = '';
  @State applySuper: boolean = false;
  @State superPwd: string = '';
  @State applyAdmin: boolean = false;
  @State adminUser: string = 'netadmin';
  @State adminPwd: string = '';

  @State previewText: string = '';
  @State verifyItems: CheckItem[] = [];
  @State verifySummaryText: string = '';
  @State verifyLoading: boolean = false;

  @StorageLink('diffBeforeDeploy') diffBeforeDeploy: boolean = true;
  @State showDiff: boolean = false;
  @State diffLoading: boolean = false;
  @State diffLines: DiffLine[] = [];
  @State diffSummaryText: string = '';
  @State showConfirm: boolean = false;
  @State confirmMessage: string = '';
  @State confirmRequireNote: boolean = false;

  @State showTask: boolean = false;
  @State running: boolean = false;
  @State finished: boolean = false;
  @State percent: number = 0;
  @State taskLog: string = '';
  @State taskStatus: string = '';

  private pendingPlan: ConfigPlan = new ConfigPlan();

  aboutToAppear(): void {
    this.refreshPreview();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private num(value: string): number {
    const n = Number(value.trim());
    if (isNaN(n)) {
      return 0;
    }
    return n;
  }

  private validVlanId(value: string): boolean {
    const n = this.num(value);
    return n >= 1 && n <= 4094 && Math.floor(n) === n;
  }

  private validAcl(value: string): boolean {
    const n = this.num(value);
    return n >= 2000 && n <= 3999 && Math.floor(n) === n;
  }

  private validIp(value: string): boolean {
    const text = value.trim();
    const parts = text.split('.');
    if (parts.length !== 4) {
      return false;
    }
    for (let i = 0; i < parts.length; i++) {
      const n = Number(parts[i]);
      if (isNaN(n) || n < 0 || n > 255 || Math.floor(n) !== n || parts[i].length === 0) {
        return false;
      }
    }
    return true;
  }

  private expandPorts(spec: string): number[] {
    const result: number[] = [];
    const parts = spec.split(',');
    for (let i = 0; i < parts.length; i++) {
      const part = parts[i].trim();
      if (part.length === 0) {
        continue;
      }
      const dash = part.indexOf('-');
      if (dash > 0) {
        const start = Number(part.substring(0, dash).trim());
        const end = Number(part.substring(dash + 1).trim());
        if (isNaN(start) || isNaN(end) || start <= 0 || end < start || end > 96) {
          continue;
        }
        for (let p = start; p <= end; p++) {
          if (result.indexOf(p) < 0) {
            result.push(p);
          }
        }
      } else {
        const single = Number(part);
        if (!isNaN(single) && single > 0 && single <= 96 && result.indexOf(single) < 0) {
          result.push(single);
        }
      }
    }
    result.sort((a: number, b: number) => a - b);
    return result;
  }

  private refreshPreview(): void {
    const plan = this.buildPlan();
    if (this.tab === 'password') {
      this.previewText = maskSecrets(plan.commands.join('\n'));
    } else {
      this.previewText = plan.commands.join('\n');
    }
  }

  private buildPlan(): ConfigPlan {
    const plan = new ConfigPlan();
    if (this.tab === 'vlan') {
      this.buildVlanPlan(plan);
    } else if (this.tab === 'port') {
      this.buildPortPlan(plan);
    } else if (this.tab === 'vlanif') {
      this.buildVlanifPlan(plan);
    } else if (this.tab === 'password') {
      this.buildPasswordPlan(plan);
    } else {
      this.buildSshPlan(plan);
    }
    return plan;
  }

  private buildVlanPlan(plan: ConfigPlan): void {
    if (!this.validVlanId(this.vlanId)) {
      return;
    }
    const id = this.num(this.vlanId).toString();
    const name = this.vlanName.trim();
    const commands: string[] = ['system-view'];
    if (this.vlanAction === 'delete') {
      commands.push('undo vlan ' + id);
      plan.highRisk = true;
    } else {
      if (this.vlanAction === 'rename' && name.length === 0) {
        return;
      }
      commands.push('vlan ' + id);
      if (name.length > 0) {
        commands.push('name ' + name);
      }
      commands.push('quit');
    }
    commands.push('return');
    commands.push('save');
    plan.commands = commands;
    plan.vlanId = this.vlanAction === 'delete' ? 0 : this.num(this.vlanId);
    plan.acl = 0;
  }

  private buildPortPlan(plan: ConfigPlan): void {
    const ports = this.expandPorts(this.portRange);
    if (ports.length === 0) {
      return;
    }
    const commands: string[] = ['system-view'];
    const pvid = this.num(this.portPvid);
    if (this.portMode === 'access' && !this.validVlanId(this.portPvid)) {
      return;
    }
    if (this.portMode === 'trunk' && this.portAllowed.trim().length === 0) {
      return;
    }
    for (let i = 0; i < ports.length; i++) {
      commands.push('interface ' + this.ifPrefix + ports[i].toString());
      if (this.portMode === 'access') {
        commands.push('port link-type access');
        commands.push('port default vlan ' + pvid.toString());
      } else if (this.portMode === 'trunk') {
        commands.push('port link-type trunk');
        if (this.validVlanId(this.portPvid)) {
          commands.push('port trunk pvid vlan ' + pvid.toString());
        }
        commands.push('port trunk allow-pass vlan ' + this.portAllowed.trim());
      } else {
        commands.push('port link-type hybrid');
        if (this.validVlanId(this.portPvid)) {
          commands.push('port hybrid pvid vlan ' + pvid.toString());
        }
        if (this.portTagged.trim().length > 0) {
          commands.push('port hybrid tagged vlan ' + this.portTagged.trim());
        }
        if (this.portUntagged.trim().length > 0) {
          commands.push('port hybrid untagged vlan ' + this.portUntagged.trim());
        }
      }
      commands.push('quit');
    }
    commands.push('return');
    commands.push('save');
    plan.commands = commands;
    plan.vlanId = this.portMode === 'access' ? pvid : 0;
    plan.acl = 0;
  }

  private buildVlanifPlan(plan: ConfigPlan): void {
    if (!this.validVlanId(this.vlanifId) || !this.validIp(this.vlanifIp) || !this.validIp(this.vlanifMask)) {
      return;
    }
    if (this.vlanifGateway.trim().length > 0 && !this.validIp(this.vlanifGateway)) {
      return;
    }
    const id = this.num(this.vlanifId).toString();
    const commands: string[] = ['system-view'];
    commands.push('interface Vlanif' + id);
    commands.push('ip address ' + this.vlanifIp.trim() + ' ' + this.vlanifMask.trim());
    if (this.vlanifDesc.trim().length > 0) {
      commands.push('description ' + this.vlanifDesc.trim());
    }
    commands.push('quit');
    if (this.vlanifGateway.trim().length > 0) {
      commands.push('ip route-static 0.0.0.0 0.0.0.0 ' + this.vlanifGateway.trim());
    }
    commands.push('return');
    commands.push('save');
    plan.commands = commands;
    plan.highRisk = true;
    plan.vlanId = this.num(this.vlanifId);
    plan.acl = 0;
  }

  private buildSshPlan(plan: ConfigPlan): void {
    if (!this.validVlanId(this.mgmtVlan) || !this.validIp(this.mgmtIp) || !this.validIp(this.mgmtMask)) {
      return;
    }
    if (!this.validIp(this.mgmtNet) || !this.validAcl(this.aclNumber)) {
      return;
    }
    if (!this.validIp(this.wildcard)) {
      return;
    }
    if (this.sshUser.trim().length === 0 || this.sshPwd.trim().length === 0) {
      return;
    }
    if (this.sshGateway.trim().length > 0 && !this.validIp(this.sshGateway)) {
      return;
    }
    const values: Map<string, string> = new Map<string, string>();
    values.set('mgmt_vlan', this.num(this.mgmtVlan).toString());
    values.set('mgmt_ip', this.mgmtIp.trim());
    values.set('mask', this.mgmtMask.trim());
    values.set('acl_number', this.num(this.aclNumber).toString());
    values.set('mgmt_net', this.mgmtNet.trim());
    values.set('wildcard', this.wildcard.trim());
    values.set('ssh_user', this.sshUser.trim());
    values.set('ssh_pwd', this.sshPwd.trim());
    if (this.sshSource.trim().length === 0) {
      return;
    }
    values.set('ssh_source', this.sshSource.trim());
    const rendered: RenderResult = renderTemplate(BASELINE_CONTENT, values);
    if (rendered.missing.length > 0) {
      return;
    }
    let content = rendered.text;
    if (this.sshGateway.trim().length > 0) {
      content = content.replace('\nreturn\nsave', '\nip route-static 0.0.0.0 0.0.0.0 ' + this.sshGateway.trim() + '\nreturn\nsave');
    }
    const lines = content.split('\n');
    const commands: string[] = [];
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim();
      if (line.length > 0) {
        commands.push(line);
      }
    }
    plan.commands = commands;
    plan.highRisk = true;
    plan.vlanId = this.num(this.mgmtVlan);
    plan.acl = this.num(this.aclNumber);
  }

  private passwordIssue(): string {
    if (!this.applyConsole && !this.applySuper && !this.applyAdmin) {
      return 'config.passwordEmpty';
    }
    if (this.applyConsole) {
      const value = this.consolePwd.trim();
      if (value.length === 0) {
        return 'config.passwordEmpty';
      }
      if (value.length < 8) {
        return 'config.passwordTooShort';
      }
    }
    if (this.applySuper) {
      const value = this.superPwd.trim();
      if (value.length === 0) {
        return 'config.passwordEmpty';
      }
      if (value.length < 8) {
        return 'config.passwordTooShort';
      }
    }
    if (this.applyAdmin) {
      if (this.adminUser.trim().length === 0) {
        return 'config.passwordEmpty';
      }
      const value = this.adminPwd.trim();
      if (value.length === 0) {
        return 'config.passwordEmpty';
      }
      if (value.length < 8) {
        return 'config.passwordTooShort';
      }
    }
    return '';
  }

  private buildPasswordPlan(plan: ConfigPlan): void {
    if (this.passwordIssue().length > 0) {
      return;
    }
    const commands: string[] = ['system-view'];
    if (this.applyConsole) {
      commands.push('user-interface console 0');
      commands.push('authentication-mode password');
      commands.push('set authentication password cipher ' + this.consolePwd.trim());
      commands.push('user privilege level 15');
      commands.push('idle-timeout 10');
      commands.push('quit');
    }
    if (this.applySuper) {
      commands.push('super password cipher ' + this.superPwd.trim());
    }
    if (this.applyAdmin) {
      const user = this.adminUser.trim();
      commands.push('aaa');
      commands.push('local-user ' + user + ' password cipher ' + this.adminPwd.trim());
      commands.push('local-user ' + user + ' privilege level 15');
      commands.push('local-user ' + user + ' service-type telnet ssh');
      commands.push('quit');
    }
    commands.push('return');
    commands.push('save');
    plan.commands = commands;
    plan.highRisk = true;
    plan.vlanId = 0;
    plan.acl = 0;
  }

  private async deploy(): Promise<void> {
    if (this.authPrompt.length > 0) {
      this.toast(t('err.loginRequired'));
      return;
    }
    if (!this.connected) {
      this.toast(t('common.connectFirst'));
      return;
    }
    const detected = await ensureDeviceModel(this.displayTimeout);
    if (detected !== null) {
      this.refreshPreview();
    }
    if (this.tab === 'password') {
      const issue = this.passwordIssue();
      if (issue.length > 0) {
        this.toast(t(issue));
        return;
      }
    }
    const plan = this.buildPlan();
    if (plan.commands.length === 0) {
      this.toast(t('config.noCommands'));
      return;
    }
    const blocked = filterAllowedCommands(plan.commands, this.expertMode);
    if (blocked.length > 0) {
      if (!this.expertMode) {
        this.toast(t('common.expertModeRequired') + '：' + blocked[0]);
      } else {
        this.toast(t('common.blockedByWhitelist') + '：' + blocked[0]);
      }
      return;
    }
    this.pendingPlan = plan;
    if (this.diffBeforeDeploy) {
      await this.loadDiffPreview(plan);
      return;
    }
    this.showConfirmForPlan(plan);
  }

  private async loadDiffPreview(plan: ConfigPlan): Promise<void> {
    this.showDiff = true;
    this.diffLoading = true;
    this.diffLines = [];
    this.diffSummaryText = '';
    const result = await consoleSession.runCommand('display current-configuration', this.displayTimeout);
    if (!result.success) {
      this.diffLoading = false;
      this.showDiff = false;
      this.toast(t('diff.readFailed'));
      this.showConfirmForPlan(plan);
      return;
    }
    const current = cleanConfigOutput(result.output, 'display current-configuration');
    const lines = buildPlannedDiff(current, plan.commands.join('\n'));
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
      await appDb.addDiffRecord(t('config.title'), addedCount, removedCount, path);
      this.toast(t('diff.exported') + '：' + path);
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private showConfirmForPlan(plan: ConfigPlan): void {
    let message = plan.commands.join('\n');
    if (this.tab === 'password') {
      message = maskSecrets(message);
    }
    if (message.length > 1200) {
      message = message.substring(0, 1200) + '\n…';
    }
    if (this.tab === 'vlan' && this.vlanAction === 'delete') {
      message = t('config.deleteVlanWarn') + '\n\n' + message;
    }
    this.confirmMessage = message;
    this.confirmRequireNote = plan.highRisk;
    this.showConfirm = true;
  }

  private onConfirmDeploy(note: string): void {
    const plan = this.pendingPlan;
    this.showConfirm = false;
    this.runPlan(plan, note);
  }

  private appendTask(line: string): void {
    const safe = this.tab === 'password' ? maskSecrets(line) : line;
    let text = this.taskLog + safe + '\n';
    if (text.length > 24000) {
      text = text.substring(text.length - 18000);
    }
    this.taskLog = text;
  }

  private async runPlan(plan: ConfigPlan, note: string): Promise<void> {
    this.showTask = true;
    this.running = true;
    this.finished = false;
    this.percent = 0;
    this.taskLog = '';
    this.taskStatus = t('config.progress');
    this.appendTask('> ' + plan.commands.length.toString() + ' ' + t('config.commands'));
    const steps = buildSteps(plan.commands.join('\n'), this.fastTimeout, this.displayTimeout, this.keygenTimeout, this.saveTimeout);
    if (steps.length === 0) {
      this.running = false;
      this.finished = true;
      this.taskStatus = t('config.deployFailed');
      return;
    }
    const results = await consoleSession.runSteps(steps, (progress: TaskProgress) => {
      if (progress.state === 'running') {
        this.taskStatus = tf('tpl.stepOf', [(progress.index + 1).toString(), progress.total.toString()]);
        this.appendTask('→ ' + progress.command);
      } else if (progress.state === 'success') {
        this.percent = Math.floor((progress.index + 1) * 100 / progress.total);
        this.appendTask('✓ ' + progress.command);
      } else if (progress.state === 'failed') {
        this.appendTask('✗ ' + progress.command + ' · ' + errorLabel(progress.detail));
        this.taskStatus = t('config.stepFailed');
      }
    }, false);
    let success = results.length === steps.length;
    for (let i = 0; i < results.length; i++) {
      if (!results[i].success) {
        success = false;
      }
    }
    this.running = false;
    if (success) {
      this.percent = 100;
      this.taskStatus = t('config.deploySuccess');
      this.appendTask('✓ ' + t('config.deploySuccess'));
    } else {
      this.taskStatus = t('config.deployFailed');
      this.appendTask('✗ ' + t('config.deployFailed'));
    }
    await writeAudit(plan.auditType, plan.commands, success ? 'success' : 'failed', note);
    if (success && this.autoVerify && plan.vlanId > 0) {
      await this.runVerifyInline(plan.vlanId, plan.acl);
    }
    this.finished = true;
    this.running = false;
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
    this.taskStatus = t('common.done');
    await writeAudit('query', ['display vlan', 'display interface Vlanif' + vlanId.toString()], 'success', 'verification');
  }

  private async manualVerify(): Promise<void> {
    if (this.authPrompt.length > 0) {
      this.toast(t('err.loginRequired'));
      return;
    }
    const plan = this.buildPlan();
    if (plan.vlanId <= 0) {
      this.toast(t('config.noCommands'));
      return;
    }
    if (!this.connected) {
      this.toast(t('common.connectFirst'));
      return;
    }
    this.verifyLoading = true;
    this.verifyItems = [];
    this.verifySummaryText = '';
    const report = await verifyBaseline(plan.vlanId, plan.acl, this.displayTimeout,
      (name: string, index: number, total: number) => {
        this.verifyLoading = true;
      });
    this.verifyItems = report.items;
    this.verifySummaryText = this.summaryText(report.summary);
    this.verifyLoading = false;
  }

  private summaryText(summary: VerifySummary): string {
    return t('verify.pass') + ' ' + summary.passCount.toString() + ' · ' +
      t('verify.warn') + ' ' + summary.warnCount.toString() + ' · ' +
      t('verify.fail') + ' ' + summary.failCount.toString() + ' · ' +
      t('verify.unknown') + ' ' + summary.unknownCount.toString();
  }

  private stopTask(): void {
    consoleSession.requestStop();
    this.taskStatus = t('common.stopped');
  }

  private closeTask(): void {
    this.showTask = false;
    this.refreshPreview();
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
        this.verifyItems = [];
        this.verifySummaryText = '';
        this.refreshPreview();
      })
  }

  @Builder
  vlanActionChip(key: string, label: string) {
    Text(label)
      .fontSize(10)
      .fontColor(this.vlanAction === key ? '#04231F' : Palette.textSub)
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.vlanAction === key ? Palette.accent : Palette.cardAlt)
      .border({ width: 1, color: this.vlanAction === key ? Palette.accent : Palette.border })
      .onClick(() => {
        this.vlanAction = key;
        this.refreshPreview();
      })
  }

  @Builder
  modeChip(key: string, label: string) {
    Text(label)
      .fontSize(10)
      .fontColor(this.portMode === key ? '#04231F' : Palette.textSub)
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.portMode === key ? Palette.accent : Palette.cardAlt)
      .border({ width: 1, color: this.portMode === key ? Palette.accent : Palette.border })
      .onClick(() => {
        this.portMode = key;
        this.refreshPreview();
      })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        PageHeader({
          title: t('config.title'),
          subtitle: t('config.subtitle'),
          onBack: () => {
            this.back();
          }
        })

        Column() {
          Row({ space: 4 }) {
            this.tabItem('vlan', t('config.vlan'))
            this.tabItem('port', t('config.port'))
            this.tabItem('vlanif', t('config.vlanif'))
            this.tabItem('ssh', t('config.ssh'))
            this.tabItem('password', t('config.password'))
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
            if (this.tab === 'vlan') {
              Column({ space: 12 }) {
                Row({ space: 8 }) {
                  this.vlanActionChip('create', t('config.createVlan'))
                  this.vlanActionChip('rename', t('config.renameVlan'))
                  this.vlanActionChip('delete', t('config.deleteVlan'))
                  Blank()
                }
                .width('100%')
                FormInput({
                  label: t('config.vlanId'),
                  placeholder: '1-4094',
                  value: this.vlanId,
                  required: true,
                  numeric: true,
                  onChange: (value: string) => {
                    this.vlanId = value;
                    this.refreshPreview();
                  }
                })
                if (this.vlanAction !== 'delete') {
                  FormInput({
                    label: t('config.vlanName'),
                    placeholder: 'MGMT_VLAN',
                    value: this.vlanName,
                    required: this.vlanAction === 'rename',
                    onChange: (value: string) => {
                      this.vlanName = value;
                      this.refreshPreview();
                    }
                  })
                }
                if (this.vlanAction === 'delete') {
                  Text(t('config.deleteVlanWarn'))
                    .fontSize(11)
                    .fontColor(Palette.warn)
                    .lineHeight(17)
                    .width('100%')
                    .padding(10)
                    .borderRadius(Radius.control)
                    .backgroundColor('#2A2410')
                }
              }
              .width('100%')
              .padding(14)
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })
            } else if (this.tab === 'port') {
              Column({ space: 12 }) {
                Row({ space: 8 }) {
                  this.modeChip('access', t('config.access'))
                  this.modeChip('trunk', t('config.trunk'))
                  this.modeChip('hybrid', t('config.hybrid'))
                  Blank()
                }
                .width('100%')
                FormInput({
                  label: t('config.portRange'),
                  placeholder: '1-8',
                  value: this.portRange,
                  required: true,
                  helper: t('config.portHint'),
                  onChange: (value: string) => {
                    this.portRange = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.interface'),
                  placeholder: 'GigabitEthernet0/0/',
                  value: this.ifPrefix,
                  required: true,
                  onChange: (value: string) => {
                    this.ifPrefix = value;
                    this.refreshPreview();
                  }
                })
                if (this.portMode !== 'access') {
                  FormInput({
                    label: t('config.pvid'),
                    placeholder: '10',
                    value: this.portPvid,
                    numeric: true,
                    onChange: (value: string) => {
                      this.portPvid = value;
                      this.refreshPreview();
                    }
                  })
                } else {
                  FormInput({
                    label: t('config.pvid'),
                    placeholder: '10',
                    value: this.portPvid,
                    required: true,
                    numeric: true,
                    onChange: (value: string) => {
                      this.portPvid = value;
                      this.refreshPreview();
                    }
                  })
                }
                if (this.portMode === 'trunk') {
                  FormInput({
                    label: t('config.allowedVlans'),
                    placeholder: '10 20 30',
                    value: this.portAllowed,
                    required: true,
                    helper: t('config.vlanListHint'),
                    onChange: (value: string) => {
                      this.portAllowed = value;
                      this.refreshPreview();
                    }
                  })
                }
                if (this.portMode === 'hybrid') {
                  FormInput({
                    label: t('config.taggedVlans'),
                    placeholder: '10 20',
                    value: this.portTagged,
                    onChange: (value: string) => {
                      this.portTagged = value;
                      this.refreshPreview();
                    }
                  })
                  FormInput({
                    label: t('config.untaggedVlans'),
                    placeholder: '30',
                    value: this.portUntagged,
                    onChange: (value: string) => {
                      this.portUntagged = value;
                      this.refreshPreview();
                    }
                  })
                }
              }
              .width('100%')
              .padding(14)
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })
            } else if (this.tab === 'vlanif') {
              Column({ space: 12 }) {
                FormInput({
                  label: t('config.vlanId'),
                  placeholder: '10',
                  value: this.vlanifId,
                  required: true,
                  numeric: true,
                  onChange: (value: string) => {
                    this.vlanifId = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.ip'),
                  placeholder: '192.168.10.2',
                  value: this.vlanifIp,
                  required: true,
                  onChange: (value: string) => {
                    this.vlanifIp = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.mask'),
                  placeholder: '255.255.255.0',
                  value: this.vlanifMask,
                  required: true,
                  onChange: (value: string) => {
                    this.vlanifMask = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.gateway'),
                  placeholder: '192.168.10.1',
                  value: this.vlanifGateway,
                  onChange: (value: string) => {
                    this.vlanifGateway = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.desc'),
                  placeholder: 'MGMT',
                  value: this.vlanifDesc,
                  onChange: (value: string) => {
                    this.vlanifDesc = value;
                    this.refreshPreview();
                  }
                })
              }
              .width('100%')
              .padding(14)
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })
            } else if (this.tab === 'ssh') {
              Column({ space: 12 }) {
                Text(t('config.sshBaselineDesc'))
                  .fontSize(11)
                  .fontColor(Palette.textSub)
                  .lineHeight(17)
                  .width('100%')
                FormInput({
                  label: t('config.mgmtVlan'),
                  placeholder: '10',
                  value: this.mgmtVlan,
                  required: true,
                  numeric: true,
                  onChange: (value: string) => {
                    this.mgmtVlan = value;
                    this.sshSource = 'ssh server source-interface Vlanif' + value.trim();
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.ip'),
                  placeholder: '192.168.10.2',
                  value: this.mgmtIp,
                  required: true,
                  onChange: (value: string) => {
                    this.mgmtIp = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.mask'),
                  placeholder: '255.255.255.0',
                  value: this.mgmtMask,
                  required: true,
                  onChange: (value: string) => {
                    this.mgmtMask = value;
                    if (this.autoWildcard) {
                      this.wildcard = maskToWildcard(value);
                    }
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.gateway'),
                  placeholder: '192.168.10.1',
                  value: this.sshGateway,
                  onChange: (value: string) => {
                    this.sshGateway = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.aclNumber'),
                  placeholder: '2000',
                  value: this.aclNumber,
                  required: true,
                  numeric: true,
                  onChange: (value: string) => {
                    this.aclNumber = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.mgmtNet'),
                  placeholder: '192.168.10.0',
                  value: this.mgmtNet,
                  required: true,
                  onChange: (value: string) => {
                    this.mgmtNet = value;
                    this.refreshPreview();
                  }
                })
                Row({ space: 10 }) {
                  Column({ space: 4 }) {
                    Text(t('config.wildcard'))
                      .fontSize(TextSize.small)
                      .fontColor(Palette.textSub)
                    Text(this.autoWildcard ? t('config.wildcardAuto') : t('config.wildcard'))
                      .fontSize(10)
                      .fontColor(Palette.textFaint)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.autoWildcard })
                    .selectedColor(Palette.accent)
                    .switchPointColor('#062A26')
                    .onChange((isOn: boolean) => {
                      this.autoWildcard = isOn;
                      if (isOn) {
                        this.wildcard = maskToWildcard(this.mgmtMask);
                      }
                      this.refreshPreview();
                    })
                }
                .width('100%')
                FormInput({
                  label: t('config.wildcard'),
                  placeholder: '0.0.0.255',
                  value: this.wildcard,
                  required: true,
                  onChange: (value: string) => {
                    this.wildcard = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.sshUser'),
                  placeholder: 'netadmin',
                  value: this.sshUser,
                  required: true,
                  onChange: (value: string) => {
                    this.sshUser = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('config.sshPwd'),
                  placeholder: 'ChangeMe@2026',
                  value: this.sshPwd,
                  required: true,
                  password: true,
                  helper: t('config.sshPwdHint'),
                  onChange: (value: string) => {
                    this.sshPwd = value;
                    this.refreshPreview();
                  }
                })
                FormInput({
                  label: t('tpl.sshSource'),
                  placeholder: 'ssh server source-interface Vlanif10',
                  value: this.sshSource,
                  required: true,
                  helper: 'VRP8: ssh server source-address ' + this.mgmtIp,
                  onChange: (value: string) => {
                    this.sshSource = value;
                    this.refreshPreview();
                  }
                })
              }
              .width('100%')
              .padding(14)
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })
            } else {
              Column({ space: 12 }) {
                Text(t('config.passwordDesc'))
                  .fontSize(11)
                  .fontColor(Palette.textSub)
                  .lineHeight(17)
                  .width('100%')
                Row({ space: 10 }) {
                  Column({ space: 4 }) {
                    Text(t('config.applyConsole'))
                      .fontSize(TextSize.small)
                      .fontColor(Palette.textSub)
                    Text(t('config.consoleAutoLogin'))
                      .fontSize(10)
                      .fontColor(Palette.textFaint)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.applyConsole })
                    .selectedColor(Palette.accent)
                    .switchPointColor('#062A26')
                    .onChange((isOn: boolean) => {
                      this.applyConsole = isOn;
                      this.refreshPreview();
                    })
                }
                .width('100%')
                if (this.applyConsole) {
                  FormInput({
                    label: t('config.consolePwd'),
                    placeholder: 'ChangeMe@2026',
                    value: this.consolePwd,
                    required: true,
                    password: true,
                    onChange: (value: string) => {
                      this.consolePwd = value;
                      this.refreshPreview();
                    }
                  })
                }
                Row({ space: 10 }) {
                  Column({ space: 4 }) {
                    Text(t('config.applySuper'))
                      .fontSize(TextSize.small)
                      .fontColor(Palette.textSub)
                    Text(t('config.superPwd'))
                      .fontSize(10)
                      .fontColor(Palette.textFaint)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.applySuper })
                    .selectedColor(Palette.accent)
                    .switchPointColor('#062A26')
                    .onChange((isOn: boolean) => {
                      this.applySuper = isOn;
                      this.refreshPreview();
                    })
                }
                .width('100%')
                if (this.applySuper) {
                  FormInput({
                    label: t('config.superPwd'),
                    placeholder: 'ChangeMe@2026',
                    value: this.superPwd,
                    required: true,
                    password: true,
                    onChange: (value: string) => {
                      this.superPwd = value;
                      this.refreshPreview();
                    }
                  })
                }
                Row({ space: 10 }) {
                  Column({ space: 4 }) {
                    Text(t('config.applyAdmin'))
                      .fontSize(TextSize.small)
                      .fontColor(Palette.textSub)
                    Text(t('config.adminUser'))
                      .fontSize(10)
                      .fontColor(Palette.textFaint)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.applyAdmin })
                    .selectedColor(Palette.accent)
                    .switchPointColor('#062A26')
                    .onChange((isOn: boolean) => {
                      this.applyAdmin = isOn;
                      this.refreshPreview();
                    })
                }
                .width('100%')
                if (this.applyAdmin) {
                  FormInput({
                    label: t('config.adminUser'),
                    placeholder: 'netadmin',
                    value: this.adminUser,
                    required: true,
                    onChange: (value: string) => {
                      this.adminUser = value;
                      this.refreshPreview();
                    }
                  })
                  FormInput({
                    label: t('config.adminPwd'),
                    placeholder: 'ChangeMe@2026',
                    value: this.adminPwd,
                    required: true,
                    password: true,
                    onChange: (value: string) => {
                      this.adminPwd = value;
                      this.refreshPreview();
                    }
                  })
                }
                Text(t('config.passwordHint'))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
                  .lineHeight(16)
                  .width('100%')
              }
              .width('100%')
              .padding(14)
              .borderRadius(Radius.card)
              .backgroundColor(Palette.card)
              .border({ width: 1, color: Palette.border })
            }

            CommandPreview({
              title: t('config.preview'),
              hint: this.previewText.length > 0 ? '' : t('config.noCommands'),
              text: this.previewText
            })

            Row({ space: 10 }) {
              ActionButton({
                label: t('config.run'),
                tone: 'accent',
                active: this.connected && this.authPrompt.length === 0 && this.previewText.length > 0,
                onTap: () => {
                  this.deploy();
                }
              })
              ActionButton({
                label: t('config.validate'),
                tone: 'ghost',
                active: this.connected && this.authPrompt.length === 0 && this.previewText.length > 0 && this.tab !== 'password',
                onTap: () => {
                  this.manualVerify();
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

      if (this.showDiff) {
        DiffPreviewSheet({
          title: t('diff.title'),
          lines: this.diffLines,
          summaryText: this.diffSummaryText,
          loading: this.diffLoading,
          canConfirm: this.diffLines.length > 0,
          onConfirm: () => {
            this.showDiff = false;
            this.showConfirmForPlan(this.pendingPlan);
          },
          onCancel: () => {
            this.showDiff = false;
          },
          onExport: () => {
            this.exportDiff();
          }
        })
      }

      if (this.showConfirm) {
        DangerSheet({
          title: this.confirmRequireNote ? t('common.highRisk') : t('common.confirmTitle'),
          message: this.confirmMessage,
          requireNote: this.confirmRequireNote,
          confirmText: t('common.execute'),
          onConfirm: (note: string) => {
            this.onConfirmDeploy(note);
          },
          onCancel: () => {
            this.showConfirm = false;
          }
        })
      }

      if (this.showTask) {
        TaskOverlay({
          title: t('config.progress'),
          statusText: this.taskStatus,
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
