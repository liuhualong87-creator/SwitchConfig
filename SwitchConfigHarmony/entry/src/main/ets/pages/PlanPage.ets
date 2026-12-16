import { router } from '@kit.ArkUI';
import { t } from '../common/I18n';
import { Palette, Radius, TextSize } from '../common/Theme';
import { appDb } from '../common/Store';
import { CommandPreview, FormInput, FormTextArea, PageHeader } from '../components/CommonViews';

@Entry
@Component
struct PlanPage {
  @StorageLink('lang') lang: string = 'zh';
  @State templateName: string = 'PLAN_IMPORT';
  @State vlanText: string = '10,MGMT_VLAN\n20,SERVICE';
  @State portText: string = 'GigabitEthernet0/0/1,access,10,UPLINK\nGigabitEthernet0/0/2,trunk,10,TRUNK,10 20';
  @State preview: string = '';
  @State saving: boolean = false;
  @State issues: string[] = [];

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private vlanIdSet(): Set<string> {
    const set: Set<string> = new Set<string>();
    const lines = this.vlanText.split('\n');
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim();
      if (line.length === 0) {
        continue;
      }
      const cells = line.split(',');
      if (cells.length > 0) {
        set.add(cells[0].trim());
      }
    }
    return set;
  }

  private expandAllowed(text: string): string[] {
    const ids: string[] = [];
    const tokens = text.split(' ');
    for (let i = 0; i < tokens.length; i++) {
      const token = tokens[i].trim();
      if (token.length === 0) {
        continue;
      }
      const toIndex = token.toLowerCase().indexOf('to');
      if (toIndex > 0) {
        const start = Number(token.substring(0, toIndex).trim());
        const end = Number(token.substring(toIndex + 2).trim());
        if (!isNaN(start) && !isNaN(end) && end >= start && end - start < 200) {
          for (let v = start; v <= end; v++) {
            ids.push(v.toString());
          }
        }
      } else {
        ids.push(token);
      }
    }
    return ids;
  }

  private validatePlan(): string[] {
    const issues: string[] = [];
    const ids: string[] = [];
    const vlanLines = this.vlanText.split('\n');
    for (let i = 0; i < vlanLines.length; i++) {
      const line = vlanLines[i].trim();
      if (line.length === 0) {
        continue;
      }
      const cells = line.split(',');
      const id = cells.length > 0 ? cells[0].trim() : '';
      if (id.length === 0) {
        continue;
      }
      const num = Number(id);
      if (isNaN(num) || num < 1 || num > 4094) {
        issues.push(t('plan.badVlan') + '：' + id);
        continue;
      }
      if (ids.indexOf(id) >= 0) {
        issues.push(t('plan.dupVlan') + '：' + id);
      }
      ids.push(id);
    }
    const vlanSet = this.vlanIdSet();
    const ports: string[] = [];
    const portLines = this.portText.split('\n');
    for (let i = 0; i < portLines.length; i++) {
      const line = portLines[i].trim();
      if (line.length === 0) {
        continue;
      }
      const cells = line.split(',');
      const port = cells.length > 0 ? cells[0].trim() : '';
      if (port.length === 0) {
        continue;
      }
      if (ports.indexOf(port) >= 0) {
        issues.push(t('plan.dupPort') + '：' + port);
      }
      ports.push(port);
      const mode = cells.length > 1 ? cells[1].trim() : 'access';
      if (mode !== 'access' && mode !== 'trunk') {
        issues.push(t('plan.badMode') + '：' + port + ' ' + mode);
      }
      const pvid = cells.length > 2 ? cells[2].trim() : '';
      if (pvid.length > 0 && vlanSet.size > 0 && !vlanSet.has(pvid)) {
        issues.push(t('plan.pvidMissing') + '：' + port + ' vlan ' + pvid);
      }
      const allowed = cells.length > 4 ? cells[4].trim() : '';
      if (allowed.length > 0 && vlanSet.size > 0) {
        const expanded = this.expandAllowed(allowed);
        for (let k = 0; k < expanded.length; k++) {
          if (!vlanSet.has(expanded[k])) {
            issues.push(t('plan.allowedMissing') + '：' + port + ' vlan ' + expanded[k]);
          }
        }
      }
    }
    return issues;
  }

  private buildConfig(): string {
    const commands: string[] = ['system-view'];
    const vlanLines = this.vlanText.split('\n');
    for (let i = 0; i < vlanLines.length; i++) {
      const line = vlanLines[i].trim();
      if (line.length === 0) {
        continue;
      }
      const cells = line.split(',');
      const id = cells.length > 0 ? cells[0].trim() : '';
      if (id.length === 0) {
        continue;
      }
      commands.push('vlan ' + id);
      if (cells.length > 1 && cells[1].trim().length > 0) {
        commands.push('name ' + cells[1].trim());
      }
      commands.push('quit');
    }
    const portLines = this.portText.split('\n');
    for (let i = 0; i < portLines.length; i++) {
      const line = portLines[i].trim();
      if (line.length === 0) {
        continue;
      }
      const cells = line.split(',');
      const port = cells.length > 0 ? cells[0].trim() : '';
      if (port.length === 0) {
        continue;
      }
      const mode = cells.length > 1 ? cells[1].trim() : 'access';
      const pvid = cells.length > 2 ? cells[2].trim() : '';
      const desc = cells.length > 3 ? cells[3].trim() : '';
      const allowed = cells.length > 4 ? cells[4].trim() : '';
      commands.push('interface ' + port);
      if (mode === 'trunk') {
        commands.push('port link-type trunk');
        if (pvid.length > 0) {
          commands.push('port trunk pvid vlan ' + pvid);
        }
        if (allowed.length > 0) {
          commands.push('port trunk allow-pass vlan ' + allowed);
        }
      } else {
        commands.push('port link-type access');
        if (pvid.length > 0) {
          commands.push('port default vlan ' + pvid);
        }
      }
      if (desc.length > 0) {
        commands.push('description ' + desc);
      }
      commands.push('quit');
    }
    commands.push('return');
    commands.push('save');
    return commands.join('\n');
  }

  private generate(): void {
    this.issues = this.validatePlan();
    if (this.issues.length > 0) {
      this.preview = '';
      this.toast(t('plan.fixIssues'));
      return;
    }
    this.preview = this.buildConfig();
  }

  private async saveAsTemplate(): Promise<void> {
    if (this.preview.length === 0) {
      this.generate();
    }
    const name = this.templateName.trim();
    if (name.length === 0 || this.preview.length === 0) {
      this.toast(t('tpl.nameRequired'));
      return;
    }
    this.saving = true;
    try {
      await appDb.addTemplate(name, this.preview, '', '', 'plan');
      this.toast(t('tpl.saved'));
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
    this.saving = false;
  }

  build() {
    Column() {
      PageHeader({
        title: t('plan.title'),
        subtitle: t('plan.subtitle'),
        onBack: () => {
          this.back();
        }
      })

      Scroll() {
        Column({ space: 12 }) {
          Column({ space: 10 }) {
            Text(t('plan.hint'))
              .fontSize(10)
              .fontColor(Palette.textFaint)
              .lineHeight(16)
              .width('100%')
            FormTextArea({
              label: t('plan.vlanPlan'),
              placeholder: '10,MGMT_VLAN',
              value: this.vlanText,
              areaHeight: 90,
              onChange: (value: string) => {
                this.vlanText = value;
              }
            })
            FormTextArea({
              label: t('plan.portPlan'),
              placeholder: 'port,mode,pvid,desc,allowed',
              value: this.portText,
              areaHeight: 110,
              onChange: (value: string) => {
                this.portText = value;
              }
            })
          }
          .width('100%')
          .padding(14)
          .borderRadius(Radius.card)
          .backgroundColor(Palette.card)
          .border({ width: 1, color: Palette.border })

          if (this.issues.length > 0) {
            Column({ space: 4 }) {
              ForEach(this.issues, (issue: string, index: number) => {
                Text('• ' + issue)
                  .fontSize(10)
                  .fontColor(Palette.danger)
                  .width('100%')
              }, (issue: string, index: number) => index.toString() + issue)
            }
            .width('100%')
            .padding(10)
            .borderRadius(Radius.control)
            .backgroundColor('#2A1414')
          }

          CommandPreview({
            title: t('plan.preview'),
            hint: this.preview.length > 0 ? '' : t('config.noCommands'),
            text: this.preview
          })

          Row({ space: 10 }) {
            Text(t('plan.generate'))
              .fontSize(TextSize.small)
              .fontColor('#04231F')
              .fontWeight(FontWeight.Bold)
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .borderRadius(Radius.control)
              .backgroundColor(Palette.accent)
              .onClick(() => {
                this.generate();
              })
            Text(t('plan.saveTemplate'))
              .fontSize(TextSize.small)
              .fontColor(Palette.accent)
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .borderRadius(Radius.control)
              .backgroundColor('#0F2A28')
              .onClick(() => {
                if (!this.saving) {
                  this.saveAsTemplate();
                }
              })
          }
          .width('100%')

          FormInput({
            label: t('tpl.name'),
            placeholder: 'PLAN_IMPORT',
            value: this.templateName,
            onChange: (value: string) => {
              this.templateName = value;
            }
          })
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
