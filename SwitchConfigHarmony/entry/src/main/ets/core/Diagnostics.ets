import { normalizeNewlines, stripAnsi } from './VrpParser';

export class DdmAlert {
  port: string = '';
  value: string = '';
  reason: string = '';
}

export function parseDdmAlerts(raw: string): DdmAlert[] {
  const text = normalizeNewlines(stripAnsi(raw));
  const lines = text.split('\n');
  const alerts: DdmAlert[] = [];
  let currentPort = '';
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const portMatch = line.match(/((?:GigabitEthernet|XGigabitEthernet|Eth-Trunk|GE|XGE)[0-9/.:]+)/i);
    if (portMatch !== null) {
      currentPort = portMatch[1];
    }
    const powerMatches = line.match(/-?\d+(?:\.\d+)?\s*dBm/gi);
    if (powerMatches === null) {
      continue;
    }
    for (let j = 0; j < powerMatches.length; j++) {
      const token = powerMatches[j];
      const value = Number(token.toLowerCase().replace('dbm', '').trim());
      if (isNaN(value)) {
        continue;
      }
      if (value < -25 || value > 5) {
        const alert = new DdmAlert();
        alert.port = currentPort.length > 0 ? currentPort : '-';
        alert.value = token;
        alert.reason = value < -25 ? 'RX/TX power too low' : 'RX/TX power too high';
        alerts.push(alert);
      }
    }
  }
  return alerts;
}

export function isLocalStandby(raw: string): boolean {
  const text = normalizeNewlines(stripAnsi(raw));
  const lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const lower = line.toLowerCase();
    if (lower.indexOf('standby') >= 0 || lower.indexOf('slave') >= 0) {
      if (line.indexOf('*') >= 0 || lower.indexOf('local') >= 0 || lower.indexOf('current') >= 0) {
        return true;
      }
    }
  }
  return false;
}

export class ApSummary {
  total: number = 0;
  online: number = 0;
  offline: number = 0;
  offlineNames: string[] = [];
}

export function parseApSummary(raw: string): ApSummary {
  const summary = new ApSummary();
  const text = normalizeNewlines(stripAnsi(raw));
  const lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (line.length === 0) {
      continue;
    }
    const lower = line.toLowerCase();
    if (lower.indexOf('ap name') >= 0 || lower.indexOf('ap id') >= 0 || lower.indexOf('----') >= 0) {
      continue;
    }
    const tokens = line.split(/\s+/);
    if (tokens.length < 5) {
      continue;
    }
    if (lower.indexOf('total') >= 0 && lower.indexOf(':') >= 0) {
      continue;
    }
    let state = '';
    for (let j = 0; j < tokens.length; j++) {
      const token = tokens[j].toLowerCase();
      if (token === 'nor' || token === 'normal') {
        state = 'online';
        break;
      }
      if (token === 'fault' || token === 'offline' || token === 'down' || token === 'idle') {
        state = 'offline';
        break;
      }
    }
    if (state.length === 0) {
      continue;
    }
    summary.total++;
    if (state === 'online') {
      summary.online++;
    } else {
      summary.offline++;
      if (summary.offlineNames.length < 10) {
        summary.offlineNames.push(tokens[0]);
      }
    }
  }
  return summary;
}

export class LicenseSummary {
  expired: number = 0;
  expiring: number = 0;
  total: number = 0;
  notes: string[] = [];
}

export function parseLicenseSummary(raw: string): LicenseSummary {
  const summary = new LicenseSummary();
  const text = normalizeNewlines(stripAnsi(raw));
  const lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (line.length === 0) {
      continue;
    }
    const lower = line.toLowerCase();
    if (lower.indexOf('license') >= 0 && lower.indexOf('total') >= 0) {
      const numMatch = line.match(/(\d+)/);
      if (numMatch !== null) {
        summary.total = Number(numMatch[1]);
      }
    }
    if (lower.indexOf('expired') >= 0 && lower.indexOf('not') < 0) {
      summary.expired++;
      if (summary.notes.length < 10) {
        summary.notes.push(line);
      }
      continue;
    }
    const daysMatch = lower.match(/(\d+)\s*days?\s*(left|remaining)/);
    if (daysMatch !== null) {
      const days = Number(daysMatch[1]);
      if (days <= 90) {
        summary.expiring++;
        if (summary.notes.length < 10) {
          summary.notes.push(line);
        }
      }
    }
  }
  return summary;
}
