import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { t, errorLabel } from '../common/I18n';
import { Palette, Radius, TextSize } from '../common/Theme';
import { CommandResult } from '../common/Models';
import { consoleSession, SessionListener } from '../core/CommandEngine';
import { ensureDeviceModel } from '../core/DeviceDetect';
import { appDb } from '../common/Store';
import { fileSize, saveLogFile } from '../common/Files';
import { writeAudit } from '../common/Audit';
import { ActionButton, PageHeader, StatusPill } from '../components/CommonViews';

@Entry
@Component
struct TerminalPage {
  @StorageLink('lang') lang: string = 'zh';
  @StorageLink('bleConnected') connected: boolean = false;
  @StorageLink('bleDeviceName') deviceName: string = '';
  @StorageLink('authPrompt') authPrompt: string = '';
  @StorageLink('pagingCount') pagingCount: number = 0;
  @StorageLink('expertMode') expertMode: boolean = false;
  @StorageLink('fastTimeout') fastTimeout: number = 2000;
  @StorageLink('displayTimeout') displayTimeout: number = 30000;
  @StorageLink('keygenTimeout') keygenTimeout: number = 60000;
  @State rawText: string = '';
  @State input: string = '';
  @State sending: boolean = false;
  @State username: string = '';
  @State password: string = '';
  @State loginError: string = '';
  @State loginBusy: boolean = false;
  @State loginFailures: number = 0;
  @State autoScroll: boolean = true;
  @State stateHint: string = '';
  private scroller: Scroller = new Scroller();

  private listener: SessionListener = {
    onLog: (text: string) => {
      this.appendLog(text);
    },
    onStateChange: (state: string) => {
      if (state === 'disconnected') {
        this.stateHint = t('term.disconnectedHint');
      }
    },
    onPaging: (pages: number) => {
      if (this.autoScroll) {
        this.scrollToBottom();
      }
    }
  };

  aboutToAppear(): void {
    consoleSession.setListener(this.listener);
    this.rawText = consoleSession.getRawLog();
    if (this.rawText.length === 0 && this.connected) {
      this.appendLog(t('term.welcome') + '\n');
    }
    this.scrollToBottom();
  }

  aboutToDisappear(): void {
    consoleSession.clearListener();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2200 });
  }

  private appendLog(text: string): void {
    if (text.length === 0) {
      return;
    }
    let combined = this.rawText + text;
    if (combined.length > 220000) {
      combined = combined.substring(combined.length - 160000);
    }
    this.rawText = combined;
    if (this.autoScroll) {
      this.scrollToBottom();
    }
  }

  private scrollToBottom(): void {
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Bottom);
    }, 50);
  }

  private timeoutFor(cmd: string): number {
    const lower = cmd.toLowerCase();
    if (lower.indexOf('display ') === 0 || lower.indexOf('ping ') === 0 || lower.indexOf('tracert ') === 0) {
      return this.displayTimeout;
    }
    if (lower.indexOf('rsa local-key-pair create') === 0) {
      return this.keygenTimeout;
    }
    if (lower === 'save') {
      return Math.max(this.fastTimeout, 15000);
    }
    return this.fastTimeout;
  }

  private async sendManual(): Promise<void> {
    const cmd = this.input.trim();
    if (cmd.length === 0) {
      this.toast(t('err.needCommand'));
      return;
    }
    if (!this.connected) {
      this.toast(t('common.connectFirst'));
      return;
    }
    if (this.sending) {
      return;
    }
    this.sending = true;
    this.input = '';
    try {
      const result: CommandResult = await consoleSession.runCommand(cmd, this.timeoutFor(cmd));
      if (result.success) {
        await writeAudit('terminal', [cmd], 'success', result.pages.toString() + ' pages');
      } else if (result.error === 'whitelist') {
        await writeAudit('terminal', [cmd], 'failed', 'blocked by whitelist');
        this.toast(this.expertMode ? t('err.invalidCommand') : t('common.expertModeRequired'));
      } else {
        await writeAudit('terminal', [cmd], 'failed', result.error);
        if (result.error === 'busy') {
          this.toast(t('err.busy'));
        } else if (result.error === 'timeout') {
          this.toast(t('term.timeout'));
        } else if (result.error !== 'login') {
          this.toast(t('term.sendFailed') + '：' + errorLabel(result.error));
        }
      }
    } catch (error) {
      this.toast(t('err.sendFailed'));
    } finally {
      this.sending = false;
    }
  }

  private async submitLogin(): Promise<void> {
    if (this.loginFailures >= 3) {
      this.loginError = t('term.loginLocked');
      return;
    }
    if (this.password.length === 0) {
      this.loginError = t('common.pleaseInput') + ' ' + t('term.password');
      return;
    }
    if (this.authPrompt === 'aaa' && this.username.length === 0) {
      this.loginError = t('common.pleaseInput') + ' ' + t('term.username');
      return;
    }
    this.loginBusy = true;
    this.loginError = '';
    try {
      const ok = await consoleSession.login(this.username, this.password, this.authPrompt);
      if (ok) {
        this.password = '';
        this.loginError = '';
        this.loginFailures = 0;
        this.toast(t('common.success'));
        const model = await ensureDeviceModel(this.displayTimeout);
        if (model !== null) {
          this.toast(t('model.detected') + '：' + model.label);
        }
      } else {
        this.loginFailures++;
        this.loginError = this.loginFailures >= 3 ? t('term.loginLocked') : t('term.loginFailed');
      }
    } catch (error) {
      this.loginError = t('term.loginFailed');
    } finally {
      this.loginBusy = false;
    }
  }

  private clearScreen(): void {
    consoleSession.clearLog();
    this.rawText = '';
    this.toast(t('common.success'));
  }

  private async exportLog(): Promise<void> {
    try {
      const content = consoleSession.getRawLog();
      const path = saveLogFile('serial', content);
      const size = fileSize(path);
      const deviceRaw = AppStorage.get<number>('activeDeviceId');
      const deviceId = deviceRaw === undefined ? 0 : deviceRaw;
      await appDb.addSerialLog(path, deviceId, new Date().toISOString(), size);
      this.toast(t('term.exported') + '：' + path);
    } catch (error) {
      this.toast(t('common.operationFailed'));
    }
  }

  private async reconnect(): Promise<void> {
    this.stateHint = '';
    this.loginFailures = 0;
    this.loginError = '';
    const ok = await consoleSession.reconnect();
    if (ok) {
      this.toast(t('term.reconnected'));
      this.stateHint = t('term.stateUncertain');
    } else {
      this.toast(t('term.reconnect') + ' ' + t('common.failed'));
    }
  }

  private goScan(): void {
    router.pushUrl({ url: 'pages/BluetoothPage' }).catch((error: BusinessError) => {
      console.error('pushUrl failed: ' + error.message);
    });
  }

  private back(): void {
    router.back();
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        PageHeader({
          title: t('term.title'),
          subtitle: t('term.subtitle'),
          onBack: () => {
            this.back();
          }
        })

        Column({ space: 8 }) {
          Row({ space: 8 }) {
            StatusPill({
              text: this.connected ? (this.deviceName.length > 0 ? this.deviceName : t('common.connected')) : t('common.disconnected'),
              tone: this.connected ? 'ok' : 'danger'
            })
            StatusPill({
              text: t('term.paging') + ' ' + this.pagingCount.toString(),
              tone: 'info'
            })
            if (this.expertMode) {
              StatusPill({ text: t('common.expertMode'), tone: 'warn' })
            }
            Blank()
            if (!this.connected) {
              ActionButton({
                label: t('term.reconnect'),
                tone: 'ghost',
                compact: true,
                onTap: () => {
                  this.reconnect();
                }
              })
            }
          }
          .width('100%')

          if (this.stateHint.length > 0) {
            Text(this.stateHint)
              .fontSize(10)
              .fontColor(Palette.warn)
              .lineHeight(16)
              .width('100%')
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 2, bottom: 8 })

        Column() {
          Row({ space: 8 }) {
            Text(t('term.rawLog'))
              .fontSize(10)
              .fontColor(Palette.textFaint)
            Blank()
            Text(this.rawText.length.toString() + ' ' + t('term.bytes'))
              .fontSize(10)
              .fontColor(Palette.textFaint)
            Text(this.autoScroll ? 'AUTO' : 'HOLD')
              .fontSize(10)
              .fontColor(this.autoScroll ? Palette.ok : Palette.warn)
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .borderRadius(4)
              .backgroundColor(this.autoScroll ? '#12352E' : '#3A2E12')
              .onClick(() => {
                this.autoScroll = !this.autoScroll;
                if (this.autoScroll) {
                  this.scrollToBottom();
                }
              })
            Text('CLR')
              .fontSize(10)
              .fontColor(Palette.cyan)
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .borderRadius(4)
              .backgroundColor('#122A3A')
              .onClick(() => {
                this.clearScreen();
              })
            Text('EXP')
              .fontSize(10)
              .fontColor(Palette.accent)
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .borderRadius(4)
              .backgroundColor('#0F2A28')
              .onClick(() => {
                this.exportLog();
              })
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 8, bottom: 6 })

          Scroll(this.scroller) {
            Text(this.rawText.length > 0 ? this.rawText : t('term.noLog'))
              .fontSize(11)
              .fontFamily('monospace')
              .fontColor(this.rawText.length > 0 ? '#BFE3DC' : Palette.textFaint)
              .lineHeight(17)
              .width('100%')
              .textAlign(TextAlign.Start)
              .padding({ left: 10, right: 10, bottom: 10 })
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Auto)
          .backgroundColor(Palette.terminalBg)
        }
        .layoutWeight(1)
        .width('100%')
        .margin({ left: 16, right: 16 })
        .borderRadius(Radius.card)
        .border({ width: 1, color: Palette.border })
        .backgroundColor(Palette.terminalBg)

        if (!this.connected) {
          Column({ space: 8 }) {
            Text(t('term.noConnection'))
              .fontSize(TextSize.small)
              .fontColor(Palette.textSub)
            ActionButton({
              label: t('home.scan'),
              tone: 'primary',
              onTap: () => {
                this.goScan();
              }
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 4 })
        } else {
          Row({ space: 8 }) {
            TextInput({ placeholder: t('term.inputPlaceholder'), text: this.input })
              .fontSize(TextSize.small)
              .fontColor(Palette.text)
              .placeholderColor(Palette.textFaint)
              .backgroundColor(Palette.card)
              .borderRadius(Radius.control)
              .border({ width: 1, color: Palette.borderStrong })
              .height(44)
              .layoutWeight(1)
              .enterKeyType(EnterKeyType.Send)
              .onChange((value: string) => {
                this.input = value;
              })
              .onSubmit((enterKey: EnterKeyType) => {
                this.sendManual();
              })
            Button(this.sending ? '...' : t('term.send'))
              .type(ButtonType.Normal)
              .fontSize(TextSize.small)
              .fontWeight(FontWeight.Medium)
              .fontColor('#04231F')
              .backgroundColor(this.sending ? Palette.accentDeep : Palette.accent)
              .borderRadius(Radius.control)
              .height(44)
              .padding({ left: 18, right: 18 })
              .enabled(!this.sending)
              .onClick(() => {
                this.sendManual();
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 8 })
        }

        Row({ space: 6 }) {
          Text(t('term.autoPaging'))
            .fontSize(10)
            .fontColor(Palette.textFaint)
          Text('·')
            .fontSize(10)
            .fontColor(Palette.textFaint)
          Text(t('term.tryWake'))
            .fontSize(10)
            .fontColor(Palette.textFaint)
          Blank()
          Text(t('app.name') + ' V1.1')
            .fontSize(10)
            .fontColor(Palette.textFaint)
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 8 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Palette.bg)

      if (this.authPrompt.length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(Palette.overlay)
          Column({ space: 12 }) {
            Row({ space: 8 }) {
              Text('ID')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor('#04231F')
                .width(34)
                .height(34)
                .textAlign(TextAlign.Center)
                .borderRadius(10)
                .backgroundColor(Palette.accent)
              Column({ space: 2 }) {
                Text(t('term.loginTitle'))
                  .fontSize(TextSize.section)
                  .fontColor(Palette.text)
                  .fontWeight(FontWeight.Bold)
                Text(this.authPrompt === 'aaa' ? t('term.authAaa') : t('term.authPassword'))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
              }
              .alignItems(HorizontalAlign.Start)
              Blank()
            }
            .width('100%')

            Text(t('term.loginHint'))
              .fontSize(11)
              .fontColor(Palette.textSub)
              .lineHeight(17)
              .width('100%')

            if (this.authPrompt === 'aaa') {
              Column({ space: 4 }) {
                Text(t('term.username'))
                  .fontSize(10)
                  .fontColor(Palette.textFaint)
                  .width('100%')
                TextInput({ placeholder: t('term.username'), text: this.username })
                  .fontSize(TextSize.small)
                  .fontColor(Palette.text)
                  .backgroundColor(Palette.cardAlt)
                  .borderRadius(Radius.control)
                  .border({ width: 1, color: Palette.borderStrong })
                  .height(42)
                  .onChange((value: string) => {
                    this.username = value;
                  })
              }
              .width('100%')
            }

            Column({ space: 4 }) {
              Text(t('term.password'))
                .fontSize(10)
                .fontColor(Palette.textFaint)
                .width('100%')
              TextInput({ placeholder: t('term.password'), text: this.password })
                .type(InputType.Password)
                .fontSize(TextSize.small)
                .fontColor(Palette.text)
                .backgroundColor(Palette.cardAlt)
                .borderRadius(Radius.control)
                .border({ width: 1, color: Palette.borderStrong })
                .height(42)
                .onChange((value: string) => {
                  this.password = value;
                })
            }
            .width('100%')

            if (this.loginError.length > 0) {
              Text(this.loginError)
                .fontSize(11)
                .fontColor(Palette.danger)
                .width('100%')
            }

            Row({ space: 10 }) {
              Button(t('term.submit'))
                .type(ButtonType.Normal)
                .fontSize(TextSize.small)
                .fontColor('#04231F')
                .backgroundColor(Palette.accent)
                .borderRadius(Radius.control)
                .height(42)
                .layoutWeight(1)
                .enabled(!this.loginBusy && this.loginFailures < 3)
                .onClick(() => {
                  this.submitLogin();
                })
              Button(t('common.close'))
                .type(ButtonType.Normal)
                .fontSize(TextSize.small)
                .fontColor(Palette.textSub)
                .backgroundColor(Palette.cardAlt)
                .border({ width: 1, color: Palette.border })
                .borderRadius(Radius.control)
                .height(42)
                .layoutWeight(1)
                .onClick(() => {
                  AppStorage.setOrCreate<string>('authPrompt', '');
                  this.loginError = '';
                })
            }
            .width('100%')
          }
          .width('88%')
          .constraintSize({ maxWidth: 480 })
          .padding(18)
          .borderRadius(Radius.card)
          .backgroundColor(Palette.card)
          .border({ width: 1, color: Palette.borderStrong })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}
