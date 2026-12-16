import { preferences } from '@kit.ArkData';
import { getAppContext } from './AppContext';
import { AppSettings } from './Models';

const PREF_NAME: string = 'switchconfig_settings';

export class SettingsService {
  private prefs: preferences.Preferences | null = null;

  private async store(): Promise<preferences.Preferences> {
    if (this.prefs !== null) {
      return this.prefs;
    }
    const options: preferences.Options = { name: PREF_NAME };
    const p = await preferences.getPreferences(getAppContext(), options);
    this.prefs = p;
    return p;
  }

  async load(): Promise<AppSettings> {
    const result = new AppSettings();
    try {
      const p = await this.store();
      const lang = await p.get('lang', 'zh');
      if (typeof lang === 'string' && lang.length > 0) {
        result.lang = lang;
      }
      const fast = await p.get('fastTimeout', 2000);
      if (typeof fast === 'number') {
        result.fastTimeout = fast;
      }
      const display = await p.get('displayTimeout', 30000);
      if (typeof display === 'number') {
        result.displayTimeout = display;
      }
      const keygen = await p.get('keygenTimeout', 60000);
      if (typeof keygen === 'number') {
        result.keygenTimeout = keygen;
      }
      const saveTo = await p.get('saveTimeout', 15000);
      if (typeof saveTo === 'number') {
        result.saveTimeout = saveTo;
      }
      const autoReconnect = await p.get('autoReconnect', true);
      if (typeof autoReconnect === 'boolean') {
        result.autoReconnect = autoReconnect;
      }
      const reconnectAttempts = await p.get('reconnectAttempts', 3);
      if (typeof reconnectAttempts === 'number') {
        result.reconnectAttempts = reconnectAttempts;
      }
      const reconnectIntervalMs = await p.get('reconnectIntervalMs', 3000);
      if (typeof reconnectIntervalMs === 'number') {
        result.reconnectIntervalMs = reconnectIntervalMs;
      }
      const keepaliveEnabled = await p.get('keepaliveEnabled', false);
      if (typeof keepaliveEnabled === 'boolean') {
        result.keepaliveEnabled = keepaliveEnabled;
      }
      const keepaliveIntervalMs = await p.get('keepaliveIntervalMs', 60000);
      if (typeof keepaliveIntervalMs === 'number') {
        result.keepaliveIntervalMs = keepaliveIntervalMs;
      }
      const diffBeforeDeploy = await p.get('diffBeforeDeploy', true);
      if (typeof diffBeforeDeploy === 'boolean') {
        result.diffBeforeDeploy = diffBeforeDeploy;
      }
      const auditHashChain = await p.get('auditHashChain', true);
      if (typeof auditHashChain === 'boolean') {
        result.auditHashChain = auditHashChain;
      }
      const expert = await p.get('expertMode', false);
      if (typeof expert === 'boolean') {
        result.expertMode = expert;
      }
      const operator = await p.get('operator', 'engineer');
      if (typeof operator === 'string' && operator.length > 0) {
        result.operator = operator;
      }
      const verify = await p.get('autoVerify', true);
      if (typeof verify === 'boolean') {
        result.autoVerify = verify;
      }
    } catch (error) {
      return result;
    }
    return result;
  }

  async save(settings: AppSettings): Promise<void> {
    const p = await this.store();
    await p.put('lang', settings.lang);
    await p.put('fastTimeout', settings.fastTimeout);
    await p.put('displayTimeout', settings.displayTimeout);
    await p.put('keygenTimeout', settings.keygenTimeout);
    await p.put('saveTimeout', settings.saveTimeout);
    await p.put('autoReconnect', settings.autoReconnect);
    await p.put('reconnectAttempts', settings.reconnectAttempts);
    await p.put('reconnectIntervalMs', settings.reconnectIntervalMs);
    await p.put('keepaliveEnabled', settings.keepaliveEnabled);
    await p.put('keepaliveIntervalMs', settings.keepaliveIntervalMs);
    await p.put('diffBeforeDeploy', settings.diffBeforeDeploy);
    await p.put('auditHashChain', settings.auditHashChain);
    await p.put('expertMode', settings.expertMode);
    await p.put('operator', settings.operator);
    await p.put('autoVerify', settings.autoVerify);
    await p.flush();
  }
}

export function applySettings(settings: AppSettings): void {
  AppStorage.setOrCreate<string>('lang', settings.lang);
  AppStorage.setOrCreate<boolean>('expertMode', settings.expertMode);
  AppStorage.setOrCreate<number>('fastTimeout', settings.fastTimeout);
  AppStorage.setOrCreate<number>('displayTimeout', settings.displayTimeout);
  AppStorage.setOrCreate<number>('keygenTimeout', settings.keygenTimeout);
  AppStorage.setOrCreate<number>('saveTimeout', settings.saveTimeout);
  AppStorage.setOrCreate<boolean>('autoReconnect', settings.autoReconnect);
  AppStorage.setOrCreate<number>('reconnectAttempts', settings.reconnectAttempts);
  AppStorage.setOrCreate<number>('reconnectIntervalMs', settings.reconnectIntervalMs);
  AppStorage.setOrCreate<boolean>('keepaliveEnabled', settings.keepaliveEnabled);
  AppStorage.setOrCreate<number>('keepaliveIntervalMs', settings.keepaliveIntervalMs);
  AppStorage.setOrCreate<boolean>('diffBeforeDeploy', settings.diffBeforeDeploy);
  AppStorage.setOrCreate<boolean>('auditHashChain', settings.auditHashChain);
  AppStorage.setOrCreate<string>('operator', settings.operator);
  AppStorage.setOrCreate<boolean>('autoVerify', settings.autoVerify);
}

export async function loadAndApplySettings(): Promise<AppSettings> {
  const service = new SettingsService();
  const settings = await service.load();
  applySettings(settings);
  return settings;
}

export const settingsService: SettingsService = new SettingsService();
