import { router } from '@kit.ArkUI';
import { t } from '../common/I18n';
import { Palette, Radius, TextSize } from '../common/Theme';
import { TopoNodeRecord } from '../common/Models';
import { appDb } from '../common/Store';
import { exportsDir, safeStamp, writeTextFile } from '../common/Files';
import {
  ActionButton, EmptyState, FormInput, PageHeader, SectionTitle, StatusPill
} from '../components/CommonViews';

@Entry
@Component
struct TopologyPage {
  @StorageLink('lang') lang: string = 'zh';
  @State nodes: TopoNodeRecord[] = [];
  @State name: string = '';
  @State nodeType: string = 'switch';
  @State parent: string = '';
  @State linkType: string = 'uplink';
  @State remark: string = '';
  @State loading: boolean = false;
  @State dragId: number = 0;
  @State dragX: number = 0;
  @State dragY: number = 0;
  @State canvasW: number = 340;
  private dragStartX: number = 0;
  private dragStartY: number = 0;
  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private back(): void {
    router.back();
  }

  private async load(): Promise<void> {
    try {
      this.nodes = await appDb.listTopoNodes();
    } catch (error) {
      this.nodes = [];
    }
    setTimeout(() => {
      this.drawLinks();
    }, 120);
  }

  private nodeX(node: TopoNodeRecord): number {
    return node.id === this.dragId ? this.dragX : node.x;
  }

  private nodeY(node: TopoNodeRecord): number {
    return node.id === this.dragId ? this.dragY : node.y;
  }

  private nodeWidth(): number {
    return 96;
  }

  private nodeHeight(): number {
    return 42;
  }

  private drawLinks(): void {
    if (!this.canvasReady) {
      return;
    }
    const ctx = this.canvasCtx;
    ctx.clearRect(0, 0, this.canvasW, 420);
    ctx.strokeStyle = '#3A6A72';
    ctx.lineWidth = 1;
    for (let i = 0; i < this.nodes.length; i++) {
      const child = this.nodes[i];
      if (child.parent.length === 0) {
        continue;
      }
      let parent: TopoNodeRecord | null = null;
      for (let j = 0; j < this.nodes.length; j++) {
        if (this.nodes[j].name === child.parent) {
          parent = this.nodes[j];
          break;
        }
      }
      if (parent === null) {
        continue;
      }
      const cx = this.nodeX(child) + this.nodeWidth() / 2;
      const cy = this.nodeY(child) + this.nodeHeight() / 2;
      const px = this.nodeX(parent) + this.nodeWidth() / 2;
      const py = this.nodeY(parent) + this.nodeHeight() / 2;
      ctx.beginPath();
      ctx.moveTo(cx, cy);
      ctx.lineTo(px, py);
      ctx.stroke();
    }
  }

  private fillColor(type: string): string {
    if (type === 'ac') {
      return '#231B3A';
    }
    if (type === 'firewall') {
      return '#2A1414';
    }
    if (type === 'router') {
      return '#122A3A';
    }
    return '#0F2A28';
  }

  private clamp(value: number, min: number, max: number): number {
    if (value < min) {
      return min;
    }
    if (value > max) {
      return max;
    }
    return value;
  }

  private async addNode(): Promise<void> {
    const name = this.name.trim();
    if (name.length === 0) {
      this.toast(t('topo.nameRequired'));
      return;
    }
    this.loading = true;
    try {
      const count = this.nodes.length;
      const x = 16 + (count % 3) * 112;
      const y = 16 + Math.floor(count / 3) * 76;
      await appDb.addTopoNode(name, this.nodeType, this.parent.trim(), this.linkType, this.remark.trim(), x, y);
      this.name = '';
      this.parent = '';
      this.remark = '';
      await this.load();
      this.toast(t('common.success'));
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
    this.loading = false;
  }

  private async removeNode(id: number): Promise<void> {
    try {
      await appDb.deleteTopoNode(id);
      await this.load();
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private async exportTopo(): Promise<void> {
    let content = '# ' + t('topo.title') + '\n';
    content += 'name,type,parent,link,remark\n';
    for (let i = 0; i < this.nodes.length; i++) {
      const n = this.nodes[i];
      content += n.name + ',' + n.nodeType + ',' + n.parent + ',' + n.linkType + ',' + n.remark + '\n';
    }
    try {
      const path = writeTextFile(exportsDir(), 'topology-' + safeStamp() + '.csv', content);
      this.toast(t('rep.exported') + '：' + path);
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private typeLabel(type: string): string {
    if (type === 'switch') {
      return t('topo.switch');
    }
    if (type === 'ac') {
      return 'AC';
    }
    if (type === 'firewall') {
      return t('tpl.fwName');
    }
    return 'AR';
  }

  @Builder
  typeChip(key: string, label: string) {
    Text(label)
      .fontSize(10)
      .fontColor(this.nodeType === key ? '#04231F' : Palette.textSub)
      .padding({ left: 8, right: 8, top: 6, bottom: 6 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.nodeType === key ? Palette.accent : Palette.cardAlt)
      .border({ width: 1, color: this.nodeType === key ? Palette.accent : Palette.border })
      .onClick(() => {
        this.nodeType = key;
      })
  }

  @Builder
  linkChip(key: string, label: string) {
    Text(label)
      .fontSize(10)
      .fontColor(this.linkType === key ? '#04231F' : Palette.textSub)
      .padding({ left: 8, right: 8, top: 6, bottom: 6 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.linkType === key ? Palette.cyan : Palette.cardAlt)
      .border({ width: 1, color: this.linkType === key ? Palette.cyan : Palette.border })
      .onClick(() => {
        this.linkType = key;
      })
  }

  build() {
    Column() {
      PageHeader({
        title: t('topo.title'),
        subtitle: t('topo.subtitle'),
        onBack: () => {
          this.back();
        }
      })

      Scroll() {
        Column({ space: 12 }) {
          Column({ space: 10 }) {
            FormInput({
              label: t('topo.node'),
              placeholder: 'SW1 / AC1 / FW1',
              value: this.name,
              required: true,
              onChange: (value: string) => {
                this.name = value;
              }
            })
            Text(t('topo.type'))
              .fontSize(TextSize.small)
              .fontColor(Palette.textSub)
              .width('100%')
            Row({ space: 8 }) {
              this.typeChip('switch', t('topo.switch'))
              this.typeChip('ac', 'AC')
              this.typeChip('firewall', 'FW')
              this.typeChip('router', 'AR')
              Blank()
            }
            .width('100%')
            FormInput({
              label: t('topo.parent'),
              placeholder: 'SW-CORE',
              value: this.parent,
              onChange: (value: string) => {
                this.parent = value;
              }
            })
            Text(t('topo.link'))
              .fontSize(TextSize.small)
              .fontColor(Palette.textSub)
              .width('100%')
            Row({ space: 8 }) {
              this.linkChip('uplink', t('topo.uplink'))
              this.linkChip('trunk', 'Trunk')
              this.linkChip('access', 'Access')
              Blank()
            }
            .width('100%')
            FormInput({
              label: t('common.note'),
              placeholder: 'GE0/0/1',
              value: this.remark,
              onChange: (value: string) => {
                this.remark = value;
              }
            })
            Row({ space: 10 }) {
              ActionButton({
                label: t('common.add'),
                tone: 'primary',
                active: !this.loading,
                onTap: () => {
                  this.addNode();
                }
              })
              ActionButton({
                label: t('topo.export'),
                tone: 'ghost',
                active: this.nodes.length > 0,
                onTap: () => {
                  this.exportTopo();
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

          if (this.nodes.length > 0) {
            Column({ space: 6 }) {
              Text(t('topo.canvasHint'))
                .fontSize(10)
                .fontColor(Palette.textFaint)
                .width('100%')
              Stack({ alignContent: Alignment.TopStart }) {
                Canvas(this.canvasCtx)
                  .width('100%')
                  .height(420)
                  .onReady(() => {
                    this.canvasReady = true;
                    this.drawLinks();
                  })
                  .onAreaChange((oldValue: Area, newValue: Area) => {
                    const width = Number(newValue.width);
                    if (!isNaN(width) && width > 0) {
                      this.canvasW = width;
                      this.drawLinks();
                    }
                  })
                ForEach(this.nodes, (node: TopoNodeRecord) => {
                  Column({ space: 2 }) {
                    Text(node.name)
                      .fontSize(10)
                      .fontColor(Palette.text)
                      .fontWeight(FontWeight.Medium)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(this.typeLabel(node.nodeType))
                      .fontSize(9)
                      .fontColor(Palette.textFaint)
                  }
                  .width(this.nodeWidth())
                  .height(this.nodeHeight())
                  .justifyContent(FlexAlign.Center)
                  .padding({ left: 6, right: 6 })
                  .borderRadius(10)
                  .backgroundColor(this.fillColor(node.nodeType))
                  .border({ width: 1, color: this.dragId === node.id ? Palette.accent : Palette.border })
                  .position({ x: this.nodeX(node), y: this.nodeY(node) })
                  .gesture(
                    PanGesture({ direction: PanDirection.All, distance: 4 })
                      .onActionStart(() => {
                        this.dragId = node.id;
                        this.dragStartX = this.nodeX(node);
                        this.dragStartY = this.nodeY(node);
                        this.dragX = this.dragStartX;
                        this.dragY = this.dragStartY;
                      })
                      .onActionUpdate((event: GestureEvent) => {
                        this.dragX = this.clamp(this.dragStartX + event.offsetX, 0, this.canvasW - this.nodeWidth());
                        this.dragY = this.clamp(this.dragStartY + event.offsetY, 0, 420 - this.nodeHeight());
                        this.drawLinks();
                      })
                      .onActionEnd(() => {
                        const id = this.dragId;
                        const x = this.dragX;
                        const y = this.dragY;
                        this.dragId = 0;
                        appDb.updateTopoPosition(id, x, y).then(() => {
                          this.load();
                        }).catch(() => {
                          console.error('topo position save failed');
                        });
                      })
                  )
                }, (node: TopoNodeRecord) => node.id.toString())
              }
              .width('100%')
              .height(420)
              .borderRadius(Radius.control)
              .backgroundColor(Palette.terminalBg)
              .border({ width: 1, color: Palette.border })
            }
            .width('100%')
          }

          if (this.nodes.length === 0) {
            EmptyState({ text: t('topo.empty'), glyph: '⌘' })
          } else {
            SectionTitle({ text: t('topo.title'), hint: this.nodes.length.toString() + ' ' + t('common.items') })
            Column({ space: 8 }) {
              ForEach(this.nodes, (node: TopoNodeRecord) => {
                Row({ space: 8 }) {
                  Column({ space: 3 }) {
                    Text(node.name + ' · ' + this.typeLabel(node.nodeType))
                      .fontSize(TextSize.small)
                      .fontColor(Palette.text)
                      .fontWeight(FontWeight.Medium)
                    Text((node.parent.length > 0 ? node.parent : '-') + ' · ' + node.linkType +
                      (node.remark.length > 0 ? ' · ' + node.remark : ''))
                      .fontSize(10)
                      .fontColor(Palette.textFaint)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  StatusPill({ text: node.linkType, tone: 'info' })
                  Text(t('common.delete'))
                    .fontSize(10)
                    .fontColor(Palette.danger)
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                    .borderRadius(5)
                    .backgroundColor('#2A1414')
                    .onClick(() => {
                      this.removeNode(node.id);
                    })
                }
                .width('100%')
                .padding(12)
                .borderRadius(Radius.control)
                .backgroundColor(Palette.cardAlt)
                .border({ width: 1, color: Palette.border })
              }, (node: TopoNodeRecord) => node.id.toString())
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
