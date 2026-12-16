import { router } from '@kit.ArkUI';
import { t } from '../common/I18n';
import { Palette, Radius, TextSize } from '../common/Theme';
import { consoleSession } from '../core/CommandEngine';
import { cleanConfigOutput } from '../core/VrpParser';
import { buildRemediation, complianceScore, ComplianceItem, evaluateCompliance } from '../core/Compliance';
import { appDb } from '../common/Store';
import { writeAudit } from '../common/Audit';
import { exportsDir, safeStamp, writeTextFile } from '../common/Files';
import {
  ActionButton, EmptyState, PageHeader, SectionTitle, StatusPill
} from '../components/CommonViews';

@Entry
@Component
struct CompliancePage {
  @StorageLink('lang') lang: string = 'zh';
  @StorageLink('bleConnected') connected: boolean = false;
  @StorageLink('displayTimeout') displayTimeout: number = 30000;
  @State scanning: boolean = false;
  @State scanned: boolean = false;
  @State score: number = 0;
  @State items: ComplianceItem[] = [];
  @State summaryText: string = '';

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private async scan(): Promise<void> {
    if (!this.connected) {
      this.toast(t('common.connectFirst'));
      return;
    }
    this.scanning = true;
    const result = await consoleSession.runCommand('display current-configuration', this.displayTimeout);
    if (!result.success) {
      this.scanning = false;
      this.toast(t('diff.readFailed'));
      return;
    }
    const config = cleanConfigOutput(result.output, 'display current-configuration');
    const items = evaluateCompliance(config);
    this.items = items;
    this.score = complianceScore(items);
    let passCount = 0;
    let warnCount = 0;
    let failCount = 0;
    for (let i = 0; i < items.length; i++) {
      if (items[i].status === 'pass') {
        passCount++;
      } else if (items[i].status === 'warn') {
        warnCount++;
      } else if (items[i].status === 'fail') {
        failCount++;
      }
    }
    this.summaryText = t('verify.pass') + ' ' + passCount.toString() + ' · ' + t('verify.warn') + ' ' +
      warnCount.toString() + ' · ' + t('verify.fail') + ' ' + failCount.toString();
    this.scanned = true;
    this.scanning = false;
    await writeAudit('query', ['display current-configuration'], 'success', 'compliance score ' + this.score.toString());
    this.toast(t('cmp.done'));
  }

  private async exportScript(): Promise<void> {
    if (this.items.length === 0) {
      this.toast(t('common.noData'));
      return;
    }
    try {
      const script = buildRemediation(this.items);
      const path = writeTextFile(exportsDir(), 'remediation-' + safeStamp() + '.txt', script);
      await appDb.addDiffRecord('compliance', 0, 0, path);
      this.toast(t('rep.exported') + '：' + path);
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private statusLabel(status: string): string {
    if (status === 'pass') {
      return t('verify.pass');
    }
    if (status === 'warn') {
      return t('verify.warn');
    }
    if (status === 'fail') {
      return t('verify.fail');
    }
    return t('verify.unknown');
  }

  private statusTone(status: string): string {
    if (status === 'pass') {
      return 'ok';
    }
    if (status === 'warn') {
      return 'warn';
    }
    if (status === 'fail') {
      return 'danger';
    }
    return 'info';
  }

  build() {
    Column() {
      PageHeader({
        title: t('cmp.title'),
        subtitle: t('cmp.subtitle'),
        onBack: () => {
          this.back();
        }
      })

      Scroll() {
        Column({ space: 12 }) {
          Column({ space: 10 }) {
            Row({ space: 10 }) {
              Column({ space: 3 }) {
                Text(t('cmp.score'))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
                Text(this.score.toString())
                  .fontSize(30)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.score >= 80 ? Palette.ok : (this.score >= 60 ? Palette.warn : Palette.danger))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              if (this.scanned) {
                StatusPill({ text: this.summaryText, tone: 'info' })
              }
            }
            .width('100%')
            Text(t('cmp.hint'))
              .fontSize(10)
              .fontColor(Palette.textFaint)
              .lineHeight(16)
              .width('100%')
            Row({ space: 10 }) {
              ActionButton({
                label: this.scanning ? t('cmp.scanning') : t('cmp.scan'),
                tone: 'accent',
                active: this.connected && !this.scanning,
                onTap: () => {
                  this.scan();
                }
              })
              ActionButton({
                label: t('cmp.exportScript'),
                tone: 'ghost',
                active: this.items.length > 0,
                onTap: () => {
                  this.exportScript();
                }
              })
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .borderRadius(Radius.card)
          .backgroundColor(Palette.card)
          .border({ width: 1, color: Palette.border })

          if (this.items.length === 0) {
            EmptyState({ text: t('cmp.noResult'), glyph: '✓' })
          } else {
            SectionTitle({ text: t('cmp.rules'), hint: this.items.length.toString() + ' ' + t('common.items') })
            Column({ space: 8 }) {
              ForEach(this.items, (item: ComplianceItem) => {
                Column({ space: 6 }) {
                  Row({ space: 8 }) {
                    Text(t(item.name))
                      .fontSize(TextSize.small)
                      .fontColor(Palette.text)
                      .fontWeight(FontWeight.Medium)
                      .layoutWeight(1)
                    StatusPill({ text: this.statusLabel(item.status), tone: this.statusTone(item.status) })
                  }
                  .width('100%')
                  if (item.remediation.length > 0) {
                    Text(item.remediation.join('\n'))
                      .fontSize(10)
                      .fontFamily('monospace')
                      .fontColor(Palette.textSub)
                      .lineHeight(15)
                      .width('100%')
                      .padding(8)
                      .borderRadius(Radius.control)
                      .backgroundColor(Palette.terminalBg)
                  }
                }
                .width('100%')
                .padding(12)
                .borderRadius(Radius.control)
                .backgroundColor(Palette.cardAlt)
                .border({ width: 1, color: Palette.border })
              }, (item: ComplianceItem) => item.id)
            }
            .width('100%')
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
