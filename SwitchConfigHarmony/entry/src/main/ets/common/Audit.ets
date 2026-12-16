import { appDb } from './Store';
import { maskSecrets } from '../core/Templates';
import { t } from './I18n';
import { AuditRecord } from './Models';

export class AuditVerifyResult {
  total: number = 0;
  valid: number = 0;
  brokenId: number = 0;
  ok: boolean = true;
}

export function auditLabel(type: string): string {
  const key = 'audit.' + type;
  const value = t(key);
  if (value === key) {
    return type;
  }
  return value;
}

function fnv1a(text: string): string {
  let hash = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) {
    hash = hash ^ text.charCodeAt(i);
    hash = hash + ((hash << 1) + (hash << 4) + (hash << 7) + (hash << 8) + (hash << 24));
    hash = hash >>> 0;
  }
  return ('00000000' + hash.toString(16)).slice(-8);
}

function payloadOf(deviceId: number, operateType: string, content: string, operator: string,
  time: string, result: string, remark: string): string {
  return deviceId.toString() + '|' + operateType + '|' + content + '|' + operator + '|' +
    time + '|' + result + '|' + remark;
}

export function computeAuditHash(prevHash: string, deviceId: number, operateType: string,
  content: string, operator: string, time: string, result: string, remark: string): string {
  return fnv1a(prevHash + '|' + payloadOf(deviceId, operateType, content, operator, time, result, remark));
}

export async function writeAudit(operateType: string, commands: string[], result: string,
  remark: string): Promise<void> {
  try {
    const operatorRaw = AppStorage.get<string>('operator');
    const operator = operatorRaw === undefined ? 'engineer' : operatorRaw;
    const deviceRaw = AppStorage.get<number>('activeDeviceId');
    const deviceId = deviceRaw === undefined ? 0 : deviceRaw;
    const joined = maskSecrets(commands.join('\n'));
    const time = new Date().toISOString();
    const enabled = AppStorage.get<boolean>('auditHashChain');
    let hash = '';
    if (enabled !== false) {
      const prev = await appDb.lastAuditHash();
      hash = computeAuditHash(prev, deviceId, operateType, joined, operator, time, result, remark);
    }
    await appDb.addAudit(deviceId, operateType, joined, operator, time, result, remark, hash);
  } catch (error) {
    console.error('audit write failed');
  }
}

export async function verifyAuditChain(): Promise<AuditVerifyResult> {
  const result = new AuditVerifyResult();
  const list: AuditRecord[] = await appDb.listAuditsAsc();
  result.total = list.length;
  let prev = '';
  for (let i = 0; i < list.length; i++) {
    const item = list[i];
    const stored = item.auditHash === undefined ? '' : item.auditHash;
    if (stored.length === 0) {
      prev = '';
      continue;
    }
    const expected = computeAuditHash(prev, item.deviceId, item.operateType, item.commandContent,
      item.operator, item.operateTime, item.result, item.remark);
    if (expected !== stored) {
      result.ok = false;
      result.brokenId = item.id;
      return result;
    }
    result.valid++;
    prev = stored;
  }
  return result;
}
