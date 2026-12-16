import { CheckItem, DiffLine, VerifySummary } from '../common/Models';

const PROMPT_REGEX: RegExp = /^[<\[][A-Za-z0-9_.~-]+[>\]]$/;
const MORE_REGEX: RegExp = /----\s*More\s*----/i;
const ANSI_REGEX: RegExp = /\x1B\[[0-9;?]*[ -/]*[@-~]/g;

export function vrpErrorSummary(raw: string): string {
  const clean = normalizeNewlines(stripAnsi(raw));
  const lines = clean.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const t = lines[i].trim();
    const lower = t.toLowerCase();
    if (lower.length === 0) {
      continue;
    }
    if (lower.startsWith('error:') || lower.startsWith('error ') ||
      lower.indexOf('% unrecognized') >= 0 ||
      lower.indexOf('% wrong parameter') >= 0 ||
      lower.startsWith('wrong parameter') ||
      lower.startsWith('incomplete command') ||
      lower.startsWith('too many parameters') ||
      lower.startsWith('ambiguous command') ||
      lower.startsWith('invalid input') ||
      lower.indexOf('conflict') >= 0 ||
      lower.indexOf('can not find') >= 0 ||
      lower.indexOf('cannot find') >= 0 ||
      lower.indexOf('already exist') >= 0 ||
      lower.indexOf('existed') >= 0 ||
      lower.indexOf('not exist') >= 0 ||
      lower.indexOf('permission denied') >= 0) {
      return t;
    }
  }
  return '';
}

export function detectVrpError(raw: string): string {
  return vrpErrorSummary(raw);
}

export function stripAnsi(text: string): string {
  return text.replace(ANSI_REGEX, '');
}

export function normalizeNewlines(text: string): string {
  return text.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
}

export function lastNonEmptyLine(text: string): string {
  const clean = normalizeNewlines(stripAnsi(text));
  const lines = clean.split('\n');
  for (let i = lines.length - 1; i >= 0; i--) {
    const line = lines[i].trim();
    if (line.length > 0) {
      return line;
    }
  }
  return '';
}

export function isPromptLine(line: string): boolean {
  return PROMPT_REGEX.test(line.trim());
}

export function hasPromptAtEnd(text: string): boolean {
  return isPromptLine(lastNonEmptyLine(text));
}

export function hasMoreMarker(text: string): boolean {
  return MORE_REGEX.test(stripAnsi(text));
}

export function countMoreMarkers(text: string): number {
  const matches = stripAnsi(text).match(/----\s*More\s*----/gi);
  if (matches === null) {
    return 0;
  }
  return matches.length;
}

export function looksLikeAuthPrompt(text: string): boolean {
  const tail = text.toLowerCase();
  return tail.indexOf('username:') >= 0 || tail.indexOf('password:') >= 0 ||
    tail.indexOf('login:') >= 0;
}

export function authKind(text: string): string {
  const tail = text.toLowerCase();
  if (tail.lastIndexOf('username:') > tail.lastIndexOf('password:')) {
    return 'aaa';
  }
  if (tail.indexOf('password:') >= 0) {
    return 'password';
  }
  return '';
}

export function promptName(text: string): string {
  const line = lastNonEmptyLine(text);
  if (!isPromptLine(line)) {
    return '';
  }
  return line.substring(1, line.length - 1);
}

export class VersionInfo {
  model: string = '';
  version: string = '';
}

export function parseVersionInfo(raw: string): VersionInfo {
  const info = new VersionInfo();
  const text = normalizeNewlines(stripAnsi(raw));
  const vrp = text.match(/VRP\s*\(R\)\s*software[,\s]+Version\s+([^\s,]+)\s*\(([^)]+)\)/i);
  if (vrp !== null) {
    info.version = vrp[1].trim();
    const inner = vrp[2].trim();
    const parts = inner.split(/\s+/);
    if (parts.length > 0) {
      info.model = parts[0];
    }
    if (parts.length > 1) {
      info.version = parts[1];
    }
  }
  if (info.model.length === 0) {
    const series = text.match(/\b(?:S|CE|AC|USG|AR)\d{3,4}[A-Z0-9-]*\b/i);
    if (series !== null) {
      info.model = series[0];
    }
  }
  if (info.version.length === 0) {
    const ver = text.match(/\bV\d{3}R\d{3}C\d{2}[A-Z0-9]*\b/i);
    if (ver !== null) {
      info.version = ver[0];
    }
  }
  return info;
}

export function cleanConfigOutput(raw: string, command: string): string {
  const clean = normalizeNewlines(stripAnsi(raw));
  const lines = clean.split('\n');
  const result: string[] = [];
  let started = false;
  for (let i = 0; i < lines.length; i++) {
    const original = lines[i];
    const line = original.replace(/\s+$/, '');
    const trimmed = line.trim();
    if (!started) {
      if (trimmed === command.trim() ||
        (trimmed.length > command.trim().length && trimmed.endsWith(command.trim()))) {
        continue;
      }
      if (trimmed.length === 0) {
        continue;
      }
      if (isPromptLine(trimmed)) {
        continue;
      }
      if (trimmed.indexOf('display current-configuration') === 0) {
        continue;
      }
      if (trimmed.startsWith('Warning:') || trimmed.startsWith('Info:')) {
        continue;
      }
      started = true;
    }
    if (isPromptLine(trimmed)) {
      continue;
    }
    if (trimmed.indexOf('---- More ----') >= 0) {
      continue;
    }
    result.push(line);
  }
  while (result.length > 0 && result[result.length - 1].trim().length === 0) {
    result.pop();
  }
  return result.join('\n');
}

export function parseVlanPresence(raw: string, vlanId: number): boolean {
  const text = normalizeNewlines(stripAnsi(raw));
  const idText = vlanId.toString();
  const lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (line.indexOf('VID') >= 0 && line.indexOf('Status') >= 0) {
      continue;
    }
    if (line === idText) {
      return true;
    }
    const tokens = line.split(/\s+/);
    if (tokens.length >= 2 && tokens[0] === idText) {
      const rest = line.toLowerCase();
      if (rest.indexOf('enable') >= 0 || rest.indexOf('disable') >= 0 || rest.indexOf('common') >= 0 ||
        rest.indexOf('vlan') >= 0) {
        return true;
      }
    }
  }
  return false;
}

export function parseVlanifState(raw: string, vlanId: number): string {
  const text = normalizeNewlines(stripAnsi(raw));
  if (text.toLowerCase().indexOf('vlanif' + vlanId.toString()) < 0) {
    return 'missing';
  }
  const lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (line.toLowerCase().indexOf('current state') >= 0) {
      if (line.toUpperCase().indexOf('UP') >= 0 && line.toUpperCase().indexOf('DOWN') < 0) {
        return 'up';
      }
      return 'down';
    }
    if (line.toLowerCase().indexOf('line protocol current state') >= 0) {
      if (line.toUpperCase().indexOf('UP') >= 0) {
        return 'up';
      }
      return 'down';
    }
  }
  if (text.indexOf('Internet Address is') >= 0 || text.indexOf('ip address') >= 0) {
    return 'up';
  }
  return 'unknown';
}

export function extractIpAddress(raw: string): string {
  const text = normalizeNewlines(stripAnsi(raw));
  const match = text.match(/Internet Address is\s+([0-9.]+)\/([0-9]+)/i);
  if (match !== null) {
    return match[1] + '/' + match[2];
  }
  const match2 = text.match(/Internet Address is\s+([0-9.]+)\s+([0-9.]+)/i);
  if (match2 !== null) {
    return match2[1] + ' ' + match2[2];
  }
  return '';
}

export function parseSshEnabled(raw: string): string {
  const text = normalizeNewlines(stripAnsi(raw)).toLowerCase();
  if (text.indexOf('stelnet server') >= 0) {
    if (text.indexOf('disabled') >= 0 || text.indexOf('disable') >= 0) {
      return 'disabled';
    }
    if (text.indexOf('enabled') >= 0 || text.indexOf('enable') >= 0) {
      return 'enabled';
    }
  }
  if (text.indexOf('ssh server is enabled') >= 0) {
    return 'enabled';
  }
  if (text.indexOf('ssh server is disabled') >= 0) {
    return 'disabled';
  }
  return 'unknown';
}

export function parseVtyAuth(raw: string): string {
  const text = normalizeNewlines(stripAnsi(raw));
  const lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const lower = line.toLowerCase();
    if (lower.indexOf('authentication mode') >= 0 || lower.indexOf('authentication-mode') >= 0) {
      if (line.toUpperCase().indexOf('AAA') >= 0) {
        return 'aaa';
      }
      return 'other';
    }
  }
  return 'unknown';
}

export function countAclRules(raw: string): number {
  const text = normalizeNewlines(stripAnsi(raw));
  const lines = text.split('\n');
  let count = 0;
  for (let i = 0; i < lines.length; i++) {
    const lower = lines[i].trim().toLowerCase();
    if (lower.indexOf('rule ') === 0 || lower.indexOf('rule') === 0 && lower.indexOf('permit') > 0) {
      count++;
    }
  }
  return count;
}

export function countSshSessions(raw: string): number {
  const text = normalizeNewlines(stripAnsi(raw));
  const lines = text.split('\n');
  let count = 0;
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if (line.length > 0 && line.indexOf(':') >= 0 && line.indexOf('+') >= 0) {
      count++;
    }
  }
  return count;
}

export function buildDiff(oldText: string, newText: string): DiffLine[] {
  const oldLines = normalizeNewlines(oldText).split('\n');
  const newLines = normalizeNewlines(newText).split('\n');
  const result: DiffLine[] = [];
  if (oldLines.length > 1200 || newLines.length > 1200) {
    return buildSimpleDiff(oldLines, newLines);
  }
  const rows = oldLines.length + 1;
  const cols = newLines.length + 1;
  const table: Int32Array = new Int32Array(rows * cols);
  for (let i = oldLines.length - 1; i >= 0; i--) {
    for (let j = newLines.length - 1; j >= 0; j--) {
      if (oldLines[i] === newLines[j]) {
        table[i * cols + j] = table[(i + 1) * cols + j + 1] + 1;
      } else {
        const down = table[(i + 1) * cols + j];
        const right = table[i * cols + j + 1];
        table[i * cols + j] = down > right ? down : right;
      }
    }
  }
  let i = 0;
  let j = 0;
  while (i < oldLines.length && j < newLines.length) {
    if (oldLines[i] === newLines[j]) {
      const same: DiffLine = { type: 'same', text: oldLines[i] };
      result.push(same);
      i++;
      j++;
    } else if (table[(i + 1) * cols + j] >= table[i * cols + j + 1]) {
      const removed: DiffLine = { type: 'removed', text: oldLines[i] };
      result.push(removed);
      i++;
    } else {
      const added: DiffLine = { type: 'added', text: newLines[j] };
      result.push(added);
      j++;
    }
  }
  while (i < oldLines.length) {
    const removed: DiffLine = { type: 'removed', text: oldLines[i] };
    result.push(removed);
    i++;
  }
  while (j < newLines.length) {
    const added: DiffLine = { type: 'added', text: newLines[j] };
    result.push(added);
    j++;
  }
  return result;
}

function buildSimpleDiff(oldLines: string[], newLines: string[]): DiffLine[] {
  const result: DiffLine[] = [];
  const newSet: Set<string> = new Set<string>();
  for (let i = 0; i < newLines.length; i++) {
    newSet.add(newLines[i]);
  }
  const oldSet: Set<string> = new Set<string>();
  for (let i = 0; i < oldLines.length; i++) {
    oldSet.add(oldLines[i]);
    if (!newSet.has(oldLines[i])) {
      const removed: DiffLine = { type: 'removed', text: oldLines[i] };
      result.push(removed);
    }
  }
  for (let i = 0; i < newLines.length; i++) {
    if (!oldSet.has(newLines[i])) {
      const added: DiffLine = { type: 'added', text: newLines[i] };
      result.push(added);
    }
  }
  return result;
}

export function summarizeDiff(lines: DiffLine[]): VerifySummary {
  const summary = new VerifySummary();
  for (let i = 0; i < lines.length; i++) {
    if (lines[i].type === 'added') {
      summary.passCount++;
    } else if (lines[i].type === 'removed') {
      summary.failCount++;
    } else {
      summary.warnCount++;
    }
  }
  return summary;
}

export function buildVerifySummary(items: CheckItem[]): VerifySummary {
  const summary = new VerifySummary();
  for (let i = 0; i < items.length; i++) {
    if (items[i].status === 'pass') {
      summary.passCount++;
    } else if (items[i].status === 'warn') {
      summary.warnCount++;
    } else if (items[i].status === 'fail') {
      summary.failCount++;
    } else {
      summary.unknownCount++;
    }
  }
  return summary;
}

export class AlarmSummary {
  critical: number = 0;
  major: number = 0;
  minor: number = 0;
  warning: number = 0;

  total(): number {
    return this.critical + this.major + this.minor + this.warning;
  }
}

export function parseAlarmSeverity(raw: string): AlarmSummary {
  const summary = new AlarmSummary();
  const text = normalizeNewlines(stripAnsi(raw)).toLowerCase();
  const lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (line.indexOf('critical') >= 0) {
      summary.critical++;
    } else if (line.indexOf('major') >= 0) {
      summary.major++;
    } else if (line.indexOf('minor') >= 0) {
      summary.minor++;
    } else if (line.indexOf('warning') >= 0) {
      summary.warning++;
    }
  }
  return summary;
}

export function buildPlannedDiff(currentConfig: string, targetConfig: string): DiffLine[] {
  const currentLines = normalizeNewlines(stripAnsi(currentConfig)).split('\n');
  const currentSet: Set<string> = new Set<string>();
  for (let i = 0; i < currentLines.length; i++) {
    const line = currentLines[i].trim();
    if (line.length > 0) {
      currentSet.add(line);
    }
  }
  const targetLines = normalizeNewlines(stripAnsi(targetConfig)).split('\n');
  const result: DiffLine[] = [];
  for (let i = 0; i < targetLines.length; i++) {
    const line = targetLines[i].trim();
    if (line.length === 0) {
      continue;
    }
    if (line === 'system-view' || line === 'quit' || line === 'return') {
      continue;
    }
    if (currentSet.has(line)) {
      const same: DiffLine = { type: 'same', text: line };
      result.push(same);
    } else if (line.indexOf('undo ') === 0) {
      const removed: DiffLine = { type: 'removed', text: line };
      result.push(removed);
    } else {
      const added: DiffLine = { type: 'added', text: line };
      result.push(added);
    }
  }
  return result;
}

export function extractConfigCommands(configText: string): string[] {
  const lines = normalizeNewlines(configText).split('\n');
  const commands: string[] = [];
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].replace(/\s+$/, '');
    const trimmed = line.trim();
    if (trimmed.length === 0) {
      continue;
    }
    if (trimmed.indexOf('#') === 0 || trimmed.indexOf('!') === 0) {
      continue;
    }
    if (trimmed.indexOf('display ') === 0 || trimmed.indexOf('screen-length') === 0) {
      continue;
    }
    if (trimmed.indexOf('---- More ----') >= 0) {
      continue;
    }
    if (isPromptLine(trimmed)) {
      continue;
    }
    if (trimmed === 'return' || trimmed === 'quit') {
      continue;
    }
    commands.push(trimmed);
  }
  return commands;
}

export function truncate(text: string, max: number): string {
  if (text.length <= max) {
    return text;
  }
  return text.substring(0, max) + '\n…';
}

export function excerptForDisplay(raw: string, max: number): string {
  const clean = normalizeNewlines(stripAnsi(raw)).trim();
  if (clean.length <= max) {
    return clean;
  }
  return clean.substring(0, max) + '\n…';
}

export function countLines(text: string): number {
  if (text.length === 0) {
    return 0;
  }
  return normalizeNewlines(text).split('\n').length;
}

export function isPrivateIp(ip: string): boolean {
  const match = ip.match(/^(\d+)\.(\d+)\.(\d+)\.(\d+)$/);
  if (match === null) {
    return false;
  }
  const a = Number(match[1]);
  const b = Number(match[2]);
  if (a === 10) {
    return true;
  }
  if (a === 172 && b >= 16 && b <= 31) {
    return true;
  }
  if (a === 192 && b === 168) {
    return true;
  }
  if (a === 127) {
    return true;
  }
  return false;
}

export function maskToWildcard(mask: string): string {
  const parts = mask.split('.');
  if (parts.length !== 4) {
    return '';
  }
  const result: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    const value = Number(parts[i]);
    if (isNaN(value) || value < 0 || value > 255) {
      return '';
    }
    result.push((255 - value).toString());
  }
  return result.join('.');
}
