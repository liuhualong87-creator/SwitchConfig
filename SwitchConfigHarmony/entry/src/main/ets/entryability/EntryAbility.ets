import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { setAppContext } from '../common/AppContext';
import { appDb } from '../common/Store';
import { loadAndApplySettings } from '../common/Settings';

const TAG: string = 'SwitchConfig';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, TAG, 'EntryAbility onCreate');
    setAppContext(this.context);
    appDb.configure(this.context);
    AppStorage.setOrCreate<string>('lang', 'zh');
    AppStorage.setOrCreate<boolean>('bleConnected', false);
    AppStorage.setOrCreate<string>('bleDeviceName', '');
    AppStorage.setOrCreate<string>('bleDeviceId', '');
    AppStorage.setOrCreate<string>('authPrompt', '');
    AppStorage.setOrCreate<number>('pagingCount', 0);
    AppStorage.setOrCreate<boolean>('expertMode', false);
    AppStorage.setOrCreate<number>('fastTimeout', 2000);
    AppStorage.setOrCreate<number>('displayTimeout', 30000);
    AppStorage.setOrCreate<number>('keygenTimeout', 60000);
    AppStorage.setOrCreate<number>('saveTimeout', 15000);
    AppStorage.setOrCreate<boolean>('autoReconnect', true);
    AppStorage.setOrCreate<number>('reconnectAttempts', 3);
    AppStorage.setOrCreate<number>('reconnectIntervalMs', 3000);
    AppStorage.setOrCreate<boolean>('keepaliveEnabled', false);
    AppStorage.setOrCreate<number>('keepaliveIntervalMs', 60000);
    AppStorage.setOrCreate<boolean>('diffBeforeDeploy', true);
    AppStorage.setOrCreate<boolean>('auditHashChain', true);
    AppStorage.setOrCreate<string>('operator', 'engineer');
    AppStorage.setOrCreate<boolean>('autoVerify', true);
    AppStorage.setOrCreate<number>('activeDeviceId', 0);
    AppStorage.setOrCreate<string>('activeDeviceProfileName', '');
    AppStorage.setOrCreate<string>('sessionState', 'idle');
    AppStorage.setOrCreate<string>('deviceModelId', 's5700');
    AppStorage.setOrCreate<string>('ifPrefix', 'GigabitEthernet0/0/');
    AppStorage.setOrCreate<boolean>('modelDetected', false);
    AppStorage.setOrCreate<string>('detectedModelName', '');
    AppStorage.setOrCreate<string>('detectedVersion', '');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    setAppContext(this.context);
    appDb.configure(this.context);
    this.prepare(windowStage);
  }

  private async prepare(windowStage: window.WindowStage): Promise<void> {
    try {
      await loadAndApplySettings();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'settings load failed: %{public}s', err.message);
    }
    appDb.ensureReady().catch((error: BusinessError) => {
      hilog.error(0x0000, TAG, 'db init failed: %{public}s', error.message);
    });
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        hilog.error(0x0000, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(0x0000, TAG, 'loadContent succeeded');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(0x0000, TAG, 'EntryAbility onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(0x0000, TAG, 'EntryAbility onForeground');
  }

  onBackground(): void {
    hilog.info(0x0000, TAG, 'EntryAbility onBackground');
  }
}
