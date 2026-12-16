import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { t } from '../common/I18n';
import { Palette, Radius, TextSize, tint } from '../common/Theme';
import { appDb } from '../common/Store';
import { AuditRecord } from '../common/Models';
import { auditLabel } from '../common/Audit';
import {
  ActionButton, EmptyState, MetricCard, SectionTitle, StatusPill
} from '../components/CommonViews';

const HERO_COLORS: Array<[ResourceColor, number]> = [
  ['#123049', 0.0],
  ['#0D1E31', 0.62],
  ['#0B1726', 1.0]
];

@Component
struct QuickTile {
  @Prop glyph: string = '';
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop accent: string = '#2DD4BF';
  @StorageLink('lang') lang: string = 'zh';
  onTap: () => void = () => {};

  build() {
    Column({ space: 8 }) {
      Row() {
        Text(this.glyph)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.accent)
          .width(36)
          .height(36)
          .textAlign(TextAlign.Center)
          .borderRadius(11)
          .backgroundColor(tint(this.accent, '18'))
          .border({ width: 1, color: tint(this.accent, '3D') })
        Blank()
        Text('›')
          .fontSize(18)
          .fontColor(Palette.textFaint)
      }
      .width('100%')

      Text(this.title)
        .fontSize(TextSize.body)
        .fontColor(Palette.text)
        .fontWeight(FontWeight.Medium)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Text(this.subtitle)
        .fontSize(10)
        .fontColor(Palette.textFaint)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .padding(13)
    .layoutWeight(1)
    .height(118)
    .borderRadius(Radius.card)
    .backgroundColor(Palette.card)
    .border({ width: 1, color: Palette.border })
    .onClick(() => {
      this.onTap();
    })
  }
}

@Entry
@Component
struct Index {
  @StorageLink('lang') lang: string = 'zh';
  @StorageLink('bleConnected') connected: boolean = false;
  @StorageLink('bleDeviceName') bleName: string = '';
  @State projectCount: number = 0;
  @State deviceCount: number = 0;
  @State backupCount: number = 0;
  @State auditCount: number = 0;
  @State recent: AuditRecord[] = [];
  @State loading: boolean = true;

  aboutToAppear(): void {
    this.loadStats();
  }

  onPageShow(): void {
    this.loadStats();
  }

  private async loadStats(): Promise<void> {
    try {
      const projects = await appDb.listProjects();
      const devices = await appDb.listDevices();
      const backups = await appDb.listBackups();
      const audits = await appDb.countAudits();
      this.projectCount = projects.length;
      this.deviceCount = devices.length;
      this.backupCount = backups.length;
      this.auditCount = audits;
      this.recent = await appDb.listAudits(3);
      this.loading = false;
    } catch (error) {
      this.loading = false;
    }
  }

  private openPage(url: string): void {
    router.pushUrl({ url: url }).catch((error: BusinessError) => {
      console.error('pushUrl failed: ' + error.message);
    });
  }

  private firstLine(text: string): string {
    const idx = text.indexOf('\n');
    if (idx > 0) {
      return text.substring(0, idx);
    }
    return text;
  }

  private shortTime(iso: string): string {
    if (iso.length >= 16) {
      return iso.substring(5, 16).replace('T', ' ');
    }
    return iso;
  }

  @Builder
  quickTile(glyph: string, title: string, subtitle: string, accent: string, url: string) {
    QuickTile({
      glyph: glyph,
      title: title,
      subtitle: subtitle,
      accent: accent,
      onTap: () => {
        this.openPage(url);
      }
    })
  }

  build() {
    Column() {
      Row({ space: 11 }) {
        Text('SC')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#04231F')
          .width(42)
          .height(42)
          .textAlign(TextAlign.Center)
          .borderRadius(13)
          .backgroundColor(Palette.accent)
        Column({ space: 2 }) {
          Text(t('app.name'))
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.text)
          Text(t('app.tagline'))
            .fontSize(10)
            .fontColor(Palette.textFaint)
            .maxLines(1)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Button() {
          Text('SET')
            .fontSize(10)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.textSub)
        }
        .width(40)
        .height(40)
        .borderRadius(12)
        .backgroundColor(Palette.card)
        .border({ width: 1, color: Palette.border })
        .onClick(() => {
          this.openPage('pages/SettingsPage');
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 8 })

      Scroll() {
        Column({ space: 14 }) {
          Column({ space: 12 }) {
            Row({ space: 8 }) {
              StatusPill({
                text: this.connected ? t('common.connected') : t('common.disconnected'),
                tone: this.connected ? 'ok' : 'muted'
              })
              StatusPill({ text: t('home.offline'), tone: 'info' })
              Blank()
              Text('BLE NUS')
                .fontSize(10)
                .fontColor(Palette.textFaint)
            }
            .width('100%')

            Column({ space: 5 }) {
              Text(t('home.title'))
                .fontSize(28)
                .fontWeight(FontWeight.Bold)
                .fontColor(Palette.text)
                .width('100%')
              Text(t('home.subtitle'))
                .fontSize(TextSize.small)
                .fontColor(Palette.textSub)
                .width('100%')
            }
            .width('100%')

            Row() {
              Column({ space: 3 }) {
                Text(t('home.activeDevice'))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
                Text(this.bleName.length > 0 ? this.bleName : t('home.noDevice'))
                  .fontSize(TextSize.body)
                  .fontColor(this.bleName.length > 0 ? Palette.accent : Palette.textSub)
                  .fontWeight(FontWeight.Medium)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Row({ space: 8 }) {
                ActionButton({
                  label: t('home.scan'),
                  tone: 'primary',
                  compact: true,
                  onTap: () => {
                    this.openPage('pages/BluetoothPage');
                  }
                })
                ActionButton({
                  label: t('home.terminal'),
                  tone: 'ghost',
                  compact: true,
                  onTap: () => {
                    this.openPage('pages/TerminalPage');
                  }
                })
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .borderRadius(20)
          .linearGradient({
            angle: 135,
            colors: HERO_COLORS
          })
          .border({ width: 1, color: '#20405C' })

          SectionTitle({ text: t('home.stats'), hint: t('home.quickActions') })
          Row({ space: 9 }) {
            MetricCard({ label: t('home.projects'), value: this.projectCount.toString(), accent: Palette.cyan })
            MetricCard({ label: t('home.deviceCount'), value: this.deviceCount.toString(), accent: Palette.accent })
            MetricCard({ label: t('home.backupCount'), value: this.backupCount.toString(), accent: Palette.purple })
            MetricCard({ label: t('home.auditCount'), value: this.auditCount.toString(), accent: Palette.warn })
          }
          .width('100%')

          SectionTitle({ text: t('home.quickActions'), hint: '' })
          Row({ space: 10 }) {
            this.quickTile('BLE', t('home.scan'), t('ble.subtitle'), Palette.cyan, 'pages/BluetoothPage')
            this.quickTile('TERM', t('home.terminal'), t('term.subtitle'), Palette.accent, 'pages/TerminalPage')
          }
          .width('100%')
          Row({ space: 10 }) {
            this.quickTile('VLAN', t('home.commission'), t('config.subtitle'), Palette.blue, 'pages/ConfigPage')
            this.quickTile('TPL', t('home.templates'), t('tpl.subtitle'), Palette.purple, 'pages/TemplatePage')
          }
          .width('100%')
          Row({ space: 10 }) {
            this.quickTile('BAT', t('batch.title'), t('batch.subtitle'), Palette.accent, 'pages/BatchPage')
            this.quickTile('BAK', t('home.backup'), t('bak.subtitle'), Palette.warn, 'pages/BackupPage')
          }
          .width('100%')
          Row({ space: 10 }) {
            this.quickTile('INS', t('home.inspect'), t('ins.subtitle'), Palette.ok, 'pages/InspectPage')
            this.quickTile('DEV', t('home.devices'), t('dev.subtitle'), Palette.cyan, 'pages/DevicesPage')
          }
          .width('100%')
          Row({ space: 10 }) {
            this.quickTile('CMP', t('cmp.title'), t('cmp.subtitle'), Palette.ok, 'pages/CompliancePage')
            this.quickTile('ASSET', t('asset.title'), t('asset.subtitle'), Palette.warn, 'pages/AssetPage')
          }
          .width('100%')
          Row({ space: 10 }) {
            this.quickTile('TOPO', t('topo.title'), t('topo.subtitle'), Palette.cyan, 'pages/TopologyPage')
            this.quickTile('PLAN', t('plan.title'), t('plan.subtitle'), Palette.purple, 'pages/PlanPage')
          }
          .width('100%')
          Row({ space: 10 }) {
            this.quickTile('SET', t('home.settings'), t('set.subtitle'), Palette.textSub, 'pages/SettingsPage')
          }
          .width('100%')

          Row() {
            Row()
              .width(3)
              .height(16)
              .borderRadius(2)
              .backgroundColor(Palette.accent)
            Text(t('home.recentAudit'))
              .fontSize(TextSize.section)
              .fontColor(Palette.text)
              .fontWeight(FontWeight.Medium)
              .margin({ left: 8 })
            Blank()
            Text(t('home.viewAll'))
              .fontSize(TextSize.tiny)
              .fontColor(Palette.cyan)
              .onClick(() => {
                this.openPage('pages/SettingsPage');
              })
          }
          .width('100%')

          Column() {
            if (this.recent.length === 0) {
              EmptyState({ text: t('home.emptyAudit'), glyph: '◌' })
            } else {
              ForEach(this.recent, (item: AuditRecord) => {
                Row({ space: 10 }) {
                  Column({ space: 4 }) {
                    Row({ space: 6 }) {
                      Text(auditLabel(item.operateType))
                        .fontSize(10)
                        .fontColor(Palette.cyan)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(4)
                        .backgroundColor('#122A3A')
                      Text(item.result === 'success' ? t('common.success') : t('common.failed'))
                        .fontSize(10)
                        .fontColor(item.result === 'success' ? Palette.ok : Palette.danger)
                    }
                    Text(this.firstLine(item.commandContent).length > 0 ? this.firstLine(item.commandContent) : '-')
                      .fontSize(TextSize.small)
                      .fontColor(Palette.textSub)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .fontFamily('monospace')
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Text(this.shortTime(item.operateTime))
                    .fontSize(10)
                    .fontColor(Palette.textFaint)
                }
                .width('100%')
                .padding({ top: 10, bottom: 10 })
                .border({ width: { bottom: 1 }, color: Palette.border })
              }, (item: AuditRecord) => item.id.toString())
            }
          }
          .width('100%')
          .padding({ left: 14, right: 14 })
          .borderRadius(Radius.card)
          .backgroundColor(Palette.card)
          .border({ width: 1, color: Palette.border })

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
              Text(t('home.safety'))
                .fontSize(TextSize.small)
                .fontWeight(FontWeight.Medium)
                .fontColor(Palette.warn)
              Blank()
            }
            .width('100%')
            Text(t('home.safetyText'))
              .fontSize(11)
              .fontColor(Palette.textSub)
              .lineHeight(18)
              .width('100%')
          }
          .width('100%')
          .padding(14)
          .borderRadius(Radius.card)
          .backgroundColor('#1A160C')
          .border({ width: 1, color: '#4A3A12' })

          Text('SwitchConfig V1.1 · BLE NUS · 9600 8N1 · ' + t('home.offline'))
            .fontSize(10)
            .fontColor(Palette.textFaint)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 4, bottom: 18 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 24 })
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
