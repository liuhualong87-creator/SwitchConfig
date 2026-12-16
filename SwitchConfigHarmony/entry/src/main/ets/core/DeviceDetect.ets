import { consoleSession } from './CommandEngine';
import { DeviceModel, getDeviceModel, matchDeviceModel } from './Templates';
import { parseVersionInfo, VersionInfo } from './VrpParser';

export function currentModel(): DeviceModel {
  const id = AppStorage.get<string>('deviceModelId');
  if (id === undefined || id.length === 0) {
    return getDeviceModel('s5700');
  }
  return getDeviceModel(id);
}

export function detectedModelName(): string {
  const name = AppStorage.get<string>('detectedModelName');
  if (name === undefined) {
    return '';
  }
  return name;
}

export function detectedVersion(): string {
  const version = AppStorage.get<string>('detectedVersion');
  if (version === undefined) {
    return '';
  }
  return version;
}

export function isModelDetected(): boolean {
  const flag = AppStorage.get<boolean>('modelDetected');
  return flag === true;
}

export function resetModelDetection(): void {
  AppStorage.setOrCreate<boolean>('modelDetected', false);
  AppStorage.setOrCreate<string>('detectedModelName', '');
  AppStorage.setOrCreate<string>('detectedVersion', '');
}

export async function detectDeviceModel(displayTimeout: number): Promise<DeviceModel | null> {
  if (!consoleSession.isConnected()) {
    return null;
  }
  const result = await consoleSession.runCommand('display version', displayTimeout);
  if (!result.success) {
    return null;
  }
  const info: VersionInfo = parseVersionInfo(result.output);
  if (info.model.length === 0) {
    return null;
  }
  const model = matchDeviceModel(info.model);
  AppStorage.setOrCreate<string>('deviceModelId', model.id);
  AppStorage.setOrCreate<string>('ifPrefix', model.ifPrefix);
  AppStorage.setOrCreate<string>('detectedModelName', info.model);
  AppStorage.setOrCreate<string>('detectedVersion', info.version);
  AppStorage.setOrCreate<boolean>('modelDetected', true);
  return model;
}

export async function ensureDeviceModel(displayTimeout: number): Promise<DeviceModel | null> {
  if (isModelDetected()) {
    return currentModel();
  }
  return await detectDeviceModel(displayTimeout);
}
