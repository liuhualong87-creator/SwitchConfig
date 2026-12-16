import { Palette, Radius, TextSize, tint } from '../common/Theme';
import { t } from '../common/I18n';
import { CheckItem, DiffLine } from '../common/Models';

@Component
export struct PageHeader {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop showBack: boolean = true;
  @StorageLink('bleConnected') connected: boolean = false;
  @StorageLink('lang') lang: string = 'zh';
  onBack: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      if (this.showBack) {
        Button() {
          Text('‹')
            .fontSize(28)
            .fontColor(Palette.text)
            .fontWeight(FontWeight.Medium)
            .margin({ bottom: 3 })
        }
        .width(40)
        .height(40)
        .borderRadius(12)
        .backgroundColor(Palette.card)
        .border({ width: 1, color: Palette.border })
        .onClick(() => {
          this.onBack();
        })
      }
      Column({ space: 3 }) {
        Text(this.title)
          .fontSize(TextSize.title)
          .fontColor(Palette.text)
          .fontWeight(FontWeight.Bold)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(TextSize.tiny)
            .fontColor(Palette.textFaint)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Row({ space: 6 }) {
        Row()
          .width(7)
          .height(7)
          .borderRadius(4)
          .backgroundColor(this.connected ? Palette.ok : Palette.textFaint)
        Text(this.connected ? t('common.connected') : t('common.disconnected'))
          .fontSize(TextSize.tiny)
          .fontColor(this.connected ? Palette.ok : Palette.textFaint)
      }
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.connected ? '#1A2E32' : Palette.cardAlt)
      .border({ width: 1, color: this.connected ? '#1F5B52' : Palette.border })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
  }
}

@Component
export struct StatusPill {
  @Prop text: string = '';
  @Prop tone: string = 'info';
  @StorageLink('lang') lang: string = 'zh';

  private bg(): string {
    if (this.tone === 'ok') {
      return '#12352E';
    }
    if (this.tone === 'warn') {
      return '#3A2E12';
    }
    if (this.tone === 'danger') {
      return '#3B1B1D';
    }
    if (this.tone === 'muted') {
      return Palette.cardAlt;
    }
    return '#122A3A';
  }

  private fg(): string {
    if (this.tone === 'ok') {
      return Palette.ok;
    }
    if (this.tone === 'warn') {
      return Palette.warn;
    }
    if (this.tone === 'danger') {
      return Palette.danger;
    }
    if (this.tone === 'muted') {
      return Palette.textFaint;
    }
    return Palette.cyan;
  }

  build() {
    Text(this.text)
      .fontSize(TextSize.tiny)
      .fontColor(this.fg())
      .padding({ left: 8, right: 8, top: 3, bottom: 3 })
      .borderRadius(Radius.pill)
      .backgroundColor(this.bg())
      .border({ width: 1, color: tint(this.fg(), '55') })
  }
}

@Component
export struct SectionTitle {
  @Prop text: string = '';
  @Prop hint: string = '';
  @StorageLink('lang') lang: string = 'zh';

  build() {
    Row() {
      Row()
        .width(3)
        .height(16)
        .borderRadius(2)
        .backgroundColor(Palette.accent)
      Text(this.text)
        .fontSize(TextSize.section)
        .fontColor(Palette.text)
        .fontWeight(FontWeight.Medium)
        .margin({ left: 8 })
      Blank()
      if (this.hint.length > 0) {
        Text(this.hint)
          .fontSize(TextSize.tiny)
          .fontColor(Palette.textFaint)
      }
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }
}

@Component
export struct ActionTile {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop glyph: string = '';
  @Prop accent: string = '#2DD4BF';
  @StorageLink('lang') lang: string = 'zh';
  onTap: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Text(this.glyph)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.accent)
        .width(42)
        .height(42)
        .textAlign(TextAlign.Center)
        .borderRadius(13)
        .backgroundColor(tint(this.accent, '1A'))
        .border({ width: 1, color: tint(this.accent, '40') })
      Column({ space: 3 }) {
        Text(this.title)
          .fontSize(TextSize.body)
          .fontColor(Palette.text)
          .fontWeight(FontWeight.Medium)
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(TextSize.tiny)
            .fontColor(Palette.textFaint)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('›')
        .fontSize(22)
        .fontColor(Palette.textFaint)
    }
    .width('100%')
    .padding(14)
    .borderRadius(Radius.card)
    .backgroundColor(Palette.card)
    .border({ width: 1, color: Palette.border })
    .onClick(() => {
      this.onTap();
    })
  }
}

@Component
export struct MetricCard {
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop accent: string = '#2DD4BF';
  @StorageLink('lang') lang: string = 'zh';

  build() {
    Column({ space: 6 }) {
      Text(this.value)
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.accent)
        .maxLines(1)
      Text(this.label)
        .fontSize(TextSize.tiny)
        .fontColor(Palette.textSub)
        .maxLines(1)
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .layoutWeight(1)
    .borderRadius(Radius.card)
    .backgroundColor(Palette.card)
    .border({ width: 1, color: Palette.border })
  }
}

@Component
export struct ActionButton {
  @Prop label: string = '';
  @Prop tone: string = 'primary';
  @Prop active: boolean = true;
  @Prop compact: boolean = false;
  @StorageLink('lang') lang: string = 'zh';
  onTap: () => void = () => {};

  private bgColor(): string {
    if (!this.active) {
      return '#172437';
    }
    if (this.tone === 'danger') {
      return '#7F1D1D';
    }
    if (this.tone === 'warn') {
      return '#5C4410';
    }
    if (this.tone === 'ghost') {
      return Palette.card;
    }
    if (this.tone === 'accent') {
      return Palette.accent;
    }
    return '#0E7490';
  }

  private fgColor(): string {
    if (!this.active) {
      return Palette.textFaint;
    }
    if (this.tone === 'accent') {
      return '#04231F';
    }
    if (this.tone === 'ghost') {
      return Palette.textSub;
    }
    return Palette.text;
  }

  build() {
    Button(this.label)
      .type(ButtonType.Normal)
      .fontSize(this.compact ? TextSize.small : TextSize.body)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.fgColor())
      .backgroundColor(this.bgColor())
      .borderRadius(Radius.control)
      .border({
        width: this.tone === 'ghost' ? 1 : 0,
        color: Palette.borderStrong
      })
      .height(this.compact ? 36 : 46)
      .padding({ left: this.compact ? 14 : 18, right: this.compact ? 14 : 18 })
      .enabled(this.active)
      .onClick(() => {
        if (this.active) {
          this.onTap();
        }
      })
  }
}

@Component
export struct FieldLabel {
  @Prop text: string = '';
  @Prop required: boolean = false;
  @StorageLink('lang') lang: string = 'zh';

  build() {
    Row({ space: 4 }) {
      Text(this.text)
        .fontSize(TextSize.small)
        .fontColor(Palette.textSub)
      if (this.required) {
        Text('*')
          .fontSize(TextSize.small)
          .fontColor(Palette.danger)
      }
    }
    .width('100%')
    .margin({ bottom: 6 })
  }
}

@Component
export struct EmptyState {
  @Prop text: string = '';
  @Prop glyph: string = '∅';
  @StorageLink('lang') lang: string = 'zh';

  build() {
    Column({ space: 10 }) {
      Text(this.glyph)
        .fontSize(34)
        .fontColor(Palette.textFaint)
      Text(this.text)
        .fontSize(TextSize.small)
        .fontColor(Palette.textFaint)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ top: 28, bottom: 28 })
  }
}

@Component
export struct DangerSheet {
  @Prop title: string = '';
  @Prop message: string = '';
  @Prop requireNote: boolean = true;
  @Prop confirmText: string = '';
  @Prop cancelText: string = '';
  @State note: string = '';
  @StorageLink('lang') lang: string = 'zh';
  onConfirm: (note: string) => void = (note: string) => {};
  onCancel: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(Palette.overlay)
        .onClick(() => {
          this.onCancel();
        })
      Column({ space: 14 }) {
        Row({ space: 8 }) {
          Text('!')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.danger)
            .width(24)
            .height(24)
            .textAlign(TextAlign.Center)
            .borderRadius(12)
            .backgroundColor('#3B1B1D')
          Text(this.title.length > 0 ? this.title : t('common.confirmTitle'))
            .fontSize(TextSize.section)
            .fontColor(Palette.text)
            .fontWeight(FontWeight.Bold)
            .layoutWeight(1)
        }
        .width('100%')

        Scroll() {
          Text(this.message)
            .fontSize(TextSize.small)
            .fontColor(Palette.textSub)
            .lineHeight(20)
            .width('100%')
        }
        .width('100%')
        .height(150)
        .scrollBar(BarState.Auto)

        if (this.requireNote) {
          Column() {
            TextInput({ placeholder: t('common.notePlaceholder'), text: this.note })
              .fontSize(TextSize.small)
              .fontColor(Palette.text)
              .placeholderColor(Palette.textFaint)
              .backgroundColor(Palette.cardAlt)
              .borderRadius(Radius.control)
              .border({ width: 1, color: Palette.borderStrong })
              .height(44)
              .maxLength(200)
              .onChange((value: string) => {
                this.note = value;
              })
          }
          .width('100%')
        }

        Row({ space: 10 }) {
          Button(this.cancelText.length > 0 ? this.cancelText : t('common.cancel'))
            .type(ButtonType.Normal)
            .fontSize(TextSize.body)
            .fontColor(Palette.textSub)
            .backgroundColor(Palette.cardAlt)
            .border({ width: 1, color: Palette.border })
            .borderRadius(Radius.control)
            .height(44)
            .layoutWeight(1)
            .onClick(() => {
              this.onCancel();
            })
          Button(this.confirmText.length > 0 ? this.confirmText : t('common.confirm'))
            .type(ButtonType.Normal)
            .fontSize(TextSize.body)
            .fontColor('#FEE2E2')
            .backgroundColor(this.requireNote && this.note.trim().length === 0 ? '#4C1D1D' : '#B91C1C')
            .borderRadius(Radius.control)
            .height(44)
            .layoutWeight(1)
            .enabled(!(this.requireNote && this.note.trim().length === 0))
            .onClick(() => {
              if (!this.requireNote || this.note.trim().length > 0) {
                this.onConfirm(this.note.trim());
              }
            })
        }
        .width('100%')
      }
      .width('88%')
      .constraintSize({ maxWidth: 520 })
      .padding(20)
      .borderRadius(Radius.card)
      .backgroundColor(Palette.card)
      .border({ width: 1, color: Palette.borderStrong })
      .shadow({ radius: 30, color: '#99000000', offsetY: 10 })
    }
    .width('100%')
    .height('100%')
  }
}

@Component
export struct TaskOverlay {
  @Prop title: string = '';
  @Prop statusText: string = '';
  @Prop percent: number = 0;
  @Prop logText: string = '';
  @Prop running: boolean = false;
  @Prop paused: boolean = false;
  @Prop finished: boolean = false;
  @Prop showStop: boolean = true;
  @StorageLink('lang') lang: string = 'zh';
  onStop: () => void = () => {};
  onContinue: () => void = () => {};
  onClose: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(Palette.overlay)
      Column({ space: 12 }) {
        Row() {
          Column({ space: 3 }) {
            Text(this.title)
              .fontSize(TextSize.section)
              .fontColor(Palette.text)
              .fontWeight(FontWeight.Bold)
            Text(this.statusText)
              .fontSize(TextSize.tiny)
              .fontColor(Palette.textSub)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          if (this.finished) {
            Button(t('common.close'))
              .type(ButtonType.Normal)
              .fontSize(TextSize.small)
              .fontColor(Palette.textSub)
              .backgroundColor(Palette.cardAlt)
              .borderRadius(Radius.control)
              .height(34)
              .onClick(() => {
                this.onClose();
              })
          }
        }
        .width('100%')

        Progress({ value: this.percent, total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(6)
          .color(this.finished ? Palette.ok : Palette.accent)
          .backgroundColor('#142235')

        Scroll() {
          Text(this.logText.length > 0 ? this.logText : t('term.noLog'))
            .fontSize(11)
            .fontFamily('monospace')
            .fontColor(this.logText.length > 0 ? '#B8D9D2' : Palette.textFaint)
            .lineHeight(17)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
        .width('100%')
        .height(220)
        .padding(10)
        .borderRadius(Radius.control)
        .backgroundColor(Palette.terminalBg)
        .border({ width: 1, color: Palette.border })
        .scrollBar(BarState.Auto)

        Row({ space: 10 }) {
          if (this.paused) {
            Button(t('common.start'))
              .type(ButtonType.Normal)
              .fontSize(TextSize.small)
              .fontColor('#04231F')
              .backgroundColor(Palette.accent)
              .borderRadius(Radius.control)
              .height(40)
              .layoutWeight(1)
              .onClick(() => {
                this.onContinue();
              })
          }
          if (this.running || this.paused) {
            if (this.showStop) {
              Button(t('common.stop'))
                .type(ButtonType.Normal)
                .fontSize(TextSize.small)
                .fontColor('#FEE2E2')
                .backgroundColor('#7F1D1D')
                .borderRadius(Radius.control)
                .height(40)
                .layoutWeight(1)
                .onClick(() => {
                  this.onStop();
                })
            }
          }
        }
        .width('100%')
      }
      .width('92%')
      .constraintSize({ maxWidth: 640 })
      .padding(18)
      .borderRadius(Radius.card)
      .backgroundColor(Palette.card)
      .border({ width: 1, color: Palette.borderStrong })
      .shadow({ radius: 30, color: '#99000000', offsetY: 10 })
    }
    .width('100%')
    .height('100%')
  }
}

@Component
export struct FormInput {
  @Prop label: string = '';
  @Prop placeholder: string = '';
  @Prop value: string = '';
  @Prop required: boolean = false;
  @Prop numeric: boolean = false;
  @Prop password: boolean = false;
  @Prop helper: string = '';
  @StorageLink('lang') lang: string = 'zh';
  onChange: (value: string) => void = (value: string) => {};

  build() {
    Column() {
      FieldLabel({ text: this.label, required: this.required })
      TextInput({ placeholder: this.placeholder, text: this.value })
        .type(this.password ? InputType.Password : (this.numeric ? InputType.Number : InputType.Normal))
        .fontSize(TextSize.small)
        .fontColor(Palette.text)
        .placeholderColor(Palette.textFaint)
        .backgroundColor(Palette.cardAlt)
        .borderRadius(Radius.control)
        .border({ width: 1, color: Palette.borderStrong })
        .height(44)
        .width('100%')
        .onChange((value: string) => {
          this.onChange(value);
        })
      if (this.helper.length > 0) {
        Text(this.helper)
          .fontSize(10)
          .fontColor(Palette.textFaint)
          .lineHeight(15)
          .width('100%')
          .margin({ top: 4 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct FormTextArea {
  @Prop label: string = '';
  @Prop placeholder: string = '';
  @Prop value: string = '';
  @Prop required: boolean = false;
  @Prop areaHeight: number = 220;
  @StorageLink('lang') lang: string = 'zh';
  onChange: (value: string) => void = (value: string) => {};

  build() {
    Column() {
      FieldLabel({ text: this.label, required: this.required })
      TextArea({ placeholder: this.placeholder, text: this.value })
        .fontSize(TextSize.small)
        .fontColor(Palette.text)
        .placeholderColor(Palette.textFaint)
        .backgroundColor(Palette.cardAlt)
        .borderRadius(Radius.control)
        .border({ width: 1, color: Palette.borderStrong })
        .height(this.areaHeight)
        .width('100%')
        .onChange((value: string) => {
          this.onChange(value);
        })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct CommandPreview {
  @Prop title: string = '';
  @Prop hint: string = '';
  @Prop text: string = '';
  @StorageLink('lang') lang: string = 'zh';

  build() {
    Column({ space: 8 }) {
      Row() {
        Text(this.title.length > 0 ? this.title : t('config.preview'))
          .fontSize(TextSize.small)
          .fontColor(Palette.textSub)
          .fontWeight(FontWeight.Medium)
        Blank()
        if (this.hint.length > 0) {
          Text(this.hint)
            .fontSize(10)
            .fontColor(Palette.textFaint)
        }
      }
      .width('100%')
      Scroll() {
        Text(this.text.length > 0 ? this.text : t('config.noCommands'))
          .fontSize(11)
          .fontFamily('monospace')
          .fontColor(this.text.length > 0 ? '#BFE3DC' : Palette.textFaint)
          .lineHeight(17)
          .width('100%')
      }
      .width('100%')
      .height(160)
      .padding(10)
      .borderRadius(Radius.control)
      .backgroundColor(Palette.terminalBg)
      .border({ width: 1, color: Palette.border })
      .scrollBar(BarState.Auto)
    }
    .width('100%')
  }
}

@Component
export struct VerifyResults {
  @Prop items: CheckItem[] = [];
  @Prop summaryText: string = '';
  @Prop loading: boolean = false;
  @StorageLink('lang') lang: string = 'zh';

  private statusColor(status: string): string {
    if (status === 'pass') {
      return Palette.ok;
    }
    if (status === 'warn') {
      return Palette.warn;
    }
    if (status === 'fail') {
      return Palette.danger;
    }
    return Palette.textFaint;
  }

  private statusText(status: string): string {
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

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(t('config.validate'))
          .fontSize(TextSize.small)
          .fontColor(Palette.textSub)
          .fontWeight(FontWeight.Medium)
        Blank()
        if (this.loading) {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(Palette.accent)
        }
      }
      .width('100%')
      if (this.summaryText.length > 0) {
        Text(this.summaryText)
          .fontSize(11)
          .fontColor(Palette.textSub)
          .width('100%')
      }
      ForEach(this.items, (item: CheckItem) => {
        Column({ space: 5 }) {
          Row({ space: 8 }) {
            Text(this.statusText(item.status))
              .fontSize(10)
              .fontColor(this.statusColor(item.status))
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(4)
              .backgroundColor(tint(this.statusColor(item.status), '1F'))
            Text(item.name)
              .fontSize(TextSize.small)
              .fontColor(Palette.text)
              .fontWeight(FontWeight.Medium)
            Blank()
          }
          .width('100%')
          Text(item.detail)
            .fontSize(11)
            .fontColor(Palette.textSub)
            .lineHeight(16)
            .width('100%')
          if (item.raw.length > 0) {
            Text(item.raw)
              .fontSize(10)
              .fontFamily('monospace')
              .fontColor(Palette.textFaint)
              .lineHeight(15)
              .maxLines(4)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .padding(8)
              .borderRadius(8)
              .backgroundColor(Palette.cardAlt)
          }
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
        .border({ width: { bottom: 1 }, color: Palette.border })
      }, (item: CheckItem) => item.key)
    }
    .width('100%')
  }
}

@Component
export struct DiffPreviewSheet {
  @Prop title: string = '';
  @Prop lines: DiffLine[] = [];
  @Prop summaryText: string = '';
  @Prop loading: boolean = false;
  @Prop canConfirm: boolean = true;
  @StorageLink('lang') lang: string = 'zh';
  @State onlyChanged: boolean = true;
  onConfirm: () => void = () => {};
  onCancel: () => void = () => {};
  onExport: () => void = () => {};

  private visibleLines(): DiffLine[] {
    if (!this.onlyChanged) {
      return this.lines;
    }
    const list: DiffLine[] = [];
    for (let i = 0; i < this.lines.length; i++) {
      if (this.lines[i].type !== 'same') {
        list.push(this.lines[i]);
      }
    }
    return list;
  }

  private lineColor(type: string): string {
    if (type === 'added') {
      return Palette.ok;
    }
    if (type === 'removed') {
      return Palette.danger;
    }
    return Palette.textFaint;
  }

  private linePrefix(type: string): string {
    if (type === 'added') {
      return '+ ';
    }
    if (type === 'removed') {
      return '- ';
    }
    return '  ';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(Palette.overlay)
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Text(this.title.length > 0 ? this.title : t('diff.title'))
            .fontSize(TextSize.section)
            .fontColor(Palette.text)
            .fontWeight(FontWeight.Bold)
          Blank()
          Text(this.onlyChanged ? t('diff.onlyChanged') : t('diff.allLines'))
            .fontSize(10)
            .fontColor(Palette.accent)
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(6)
            .backgroundColor('#0F2A28')
            .onClick(() => {
              this.onlyChanged = !this.onlyChanged;
            })
        }
        .width('100%')
        if (this.summaryText.length > 0) {
          Text(this.summaryText)
            .fontSize(10)
            .fontColor(Palette.textSub)
            .width('100%')
        }
        Column() {
          if (this.loading) {
            Row({ space: 8 }) {
              LoadingProgress()
                .width(16)
                .height(16)
                .color(Palette.accent)
              Text(t('diff.loading'))
                .fontSize(11)
                .fontColor(Palette.accent)
            }
            .width('100%')
            .padding(10)
          } else if (this.visibleLines().length === 0) {
            Text(t('diff.empty'))
              .fontSize(11)
              .fontColor(Palette.textFaint)
              .padding(10)
              .width('100%')
          } else {
            Scroll() {
              Column() {
                ForEach(this.visibleLines(), (line: DiffLine, index: number) => {
                  Text(this.linePrefix(line.type) + line.text)
                    .fontSize(10)
                    .fontFamily('monospace')
                    .fontColor(this.lineColor(line.type))
                    .lineHeight(15)
                    .width('100%')
                }, (line: DiffLine, index: number) => index.toString() + line.type + line.text)
              }
              .width('100%')
            }
            .width('100%')
            .height(300)
            .padding(8)
            .borderRadius(Radius.control)
            .backgroundColor(Palette.terminalBg)
            .border({ width: 1, color: Palette.border })
            .scrollBar(BarState.Auto)
          }
        }
        .width('100%')
        Row({ space: 10 }) {
          ActionButton({
            label: t('diff.export'),
            tone: 'ghost',
            active: !this.loading,
            onTap: () => {
              this.onExport();
            }
          })
          ActionButton({
            label: t('common.cancel'),
            tone: 'ghost',
            onTap: () => {
              this.onCancel();
            }
          })
          ActionButton({
            label: t('common.confirm'),
            tone: 'accent',
            active: this.canConfirm && !this.loading,
            onTap: () => {
              this.onConfirm();
            }
          })
        }
        .width('100%')
      }
      .width('92%')
      .constraintSize({ maxWidth: 720 })
      .padding(16)
      .borderRadius(Radius.card)
      .backgroundColor(Palette.card)
      .border({ width: 1, color: Palette.borderStrong })
      .shadow({ radius: 30, color: '#99000000', offsetY: 10 })
    }
    .width('100%')
    .height('100%')
  }
}
