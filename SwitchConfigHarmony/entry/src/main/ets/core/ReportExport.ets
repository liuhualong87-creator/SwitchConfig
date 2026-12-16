import { t } from '../common/I18n';
import { CheckItem } from '../common/Models';
import { exportsDir, safeStamp, writeTextFile } from '../common/Files';
import { normalizeNewlines, stripAnsi } from './VrpParser';

export class PortRow {
  port: string = '';
  linkType: string = '';
  pvid: string = '';
  tagged: string = '';
  untagged: string = '';
  description: string = '';
  location: string = '';
}

export function parsePortConfig(configText: string): PortRow[] {
  const text = normalizeNewlines(stripAnsi(configText));
  const lines = text.split('\n');
  const rows: PortRow[] = [];
  let current: PortRow | null = null;
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i].replace(/\s+$/, '');
    const trimmed = line.trim();
    if (trimmed.length === 0) {
      continue;
    }
    if (trimmed.indexOf('interface ') === 0) {
      if (current !== null) {
        rows.push(current);
      }
      const port = trimmed.substring('interface '.length).trim();
      current = new PortRow();
      current.port = port;
      continue;
    }
    if (trimmed === '#' || trimmed === '!') {
      if (current !== null) {
        rows.push(current);
        current = null;
      }
      continue;
    }
    if (current === null) {
      continue;
    }
    if (trimmed.indexOf('port link-type ') === 0) {
      current.linkType = trimmed.substring('port link-type '.length).trim();
    } else if (trimmed.indexOf('port default vlan ') === 0) {
      current.pvid = trimmed.substring('port default vlan '.length).trim();
    } else if (trimmed.indexOf('port trunk pvid vlan ') === 0) {
      current.pvid = trimmed.substring('port trunk pvid vlan '.length).trim();
    } else if (trimmed.indexOf('port hybrid pvid vlan ') === 0) {
      current.pvid = trimmed.substring('port hybrid pvid vlan '.length).trim();
    } else if (trimmed.indexOf('port trunk allow-pass vlan ') === 0) {
      current.tagged = trimmed.substring('port trunk allow-pass vlan '.length).trim();
    } else if (trimmed.indexOf('port hybrid tagged vlan ') === 0) {
      current.tagged = trimmed.substring('port hybrid tagged vlan '.length).trim();
    } else if (trimmed.indexOf('port hybrid untagged vlan ') === 0) {
      current.untagged = trimmed.substring('port hybrid untagged vlan '.length).trim();
    } else if (trimmed.indexOf('description ') === 0) {
      current.description = trimmed.substring('description '.length).trim();
    }
  }
  if (current !== null) {
    rows.push(current);
  }
  return rows;
}

function csvCell(value: string): string {
  if (value.indexOf(',') >= 0 || value.indexOf('"') >= 0 || value.indexOf('\n') >= 0) {
    return '"' + value.split('"').join('""') + '"';
  }
  return value;
}

export function exportPortCsv(configText: string, locationMap: Map<string, string>): string {
  const rows = parsePortConfig(configText);
  let content = '\uFEFF';
  content += t('rep.port') + ',' + t('rep.linkType') + ',' + t('rep.pvid') + ',' +
    t('rep.tagged') + ',' + t('rep.untagged') + ',' + t('rep.desc') + ',' + t('rep.location') + '\n';
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    const location = locationMap.get(row.port);
    content += csvCell(row.port) + ',' + csvCell(row.linkType) + ',' + csvCell(row.pvid) + ',' +
      csvCell(row.tagged) + ',' + csvCell(row.untagged) + ',' + csvCell(row.description) + ',' +
      csvCell(location === undefined ? row.location : location) + '\n';
  }
  return writeTextFile(exportsDir(), 'ports-' + safeStamp() + '.csv', content);
}

export function exportPortExcel(configText: string, locationMap: Map<string, string>): string {
  const rows = parsePortConfig(configText);
  let html = '<html><head><meta charset="utf-8"></head><body><table border="1">';
  html += '<tr><th>' + esc(t('rep.port')) + '</th><th>' + esc(t('rep.linkType')) + '</th><th>' +
    esc(t('rep.pvid')) + '</th><th>' + esc(t('rep.tagged')) + '</th><th>' + esc(t('rep.untagged')) + '</th><th>' +
    esc(t('rep.desc')) + '</th><th>' + esc(t('rep.location')) + '</th></tr>';
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    const location = locationMap.get(row.port);
    html += '<tr><td>' + esc(row.port) + '</td><td>' + esc(row.linkType) + '</td><td>' + esc(row.pvid) +
      '</td><td>' + esc(row.tagged) + '</td><td>' + esc(row.untagged) + '</td><td>' + esc(row.description) +
      '</td><td>' + esc(location === undefined ? row.location : location) + '</td></tr>';
  }
  html += '</table></body></html>';
  return writeTextFile(exportsDir(), 'ports-' + safeStamp() + '.xls', html);
}

function esc(value: string): string {
  return value.split('&').join('&amp;').split('<').join('&lt;').split('>').join('&gt;');
}

export class ReportMeta {
  deviceName: string = '';
  model: string = '';
  version: string = '';
  operator: string = '';
}

export function exportAcceptanceReport(meta: ReportMeta, items: CheckItem[]): string {
  const generated = new Date().toISOString();
  let html = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>' + esc(t('rep.title')) + '</title>';
  html += '<style>body{font-family:-apple-system,Helvetica,Arial,sans-serif;margin:28px;color:#1d2939;}';
  html += 'h1{font-size:20px;}table{border-collapse:collapse;width:100%;margin-top:10px;}';
  html += 'th,td{border:1px solid #ccd3dd;padding:6px 8px;font-size:12px;text-align:left;}';
  html += 'th{background:#f2f5f9;} .pass{color:#0f8a5f;} .warn{color:#b58105;} .fail{color:#c0392b;}</style></head><body>';
  html += '<h1>' + esc(t('rep.title')) + '</h1>';
  html += '<p>' + esc(t('rep.device')) + ': ' + esc(meta.deviceName) + '<br/>';
  html += esc(t('rep.model')) + ': ' + esc(meta.model) + '<br/>';
  html += esc(t('rep.version')) + ': ' + esc(meta.version) + '<br/>';
  html += esc(t('rep.operator')) + ': ' + esc(meta.operator) + '<br/>';
  html += esc(t('rep.generated')) + ': ' + esc(generated) + '</p>';
  html += '<table><tr><th>' + esc(t('rep.item')) + '</th><th>' + esc(t('common.status')) + '</th><th>' +
    esc(t('rep.detail')) + '</th></tr>';
  let pass = 0;
  let warn = 0;
  let fail = 0;
  let unknown = 0;
  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    if (item.status === 'pass') {
      pass++;
    } else if (item.status === 'warn') {
      warn++;
    } else if (item.status === 'fail') {
      fail++;
    } else {
      unknown++;
    }
    html += '<tr><td>' + esc(item.name) + '</td><td class="' + item.status + '">' + esc(item.status) + '</td><td>' +
      esc(item.detail) + '</td></tr>';
  }
  html += '</table>';
  html += '<p>' + esc(t('rep.summary')) + ': ' + pass.toString() + ' / ' + warn.toString() + ' / ' +
    fail.toString() + ' / ' + unknown.toString() + '</p>';
  html += '<p>' + esc(t('rep.footer')) + '</p></body></html>';
  return writeTextFile(exportsDir(), 'acceptance-' + safeStamp() + '.html', html);
}
