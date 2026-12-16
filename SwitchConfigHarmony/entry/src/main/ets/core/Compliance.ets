import { normalizeNewlines, stripAnsi } from './VrpParser';

export class ComplianceRule {
  id: string = '';
  nameKey: string = '';
  severity: string = 'fail';

  constructor(id: string, nameKey: string, severity: string) {
    this.id = id;
    this.nameKey = nameKey;
    this.severity = severity;
  }
}

export class ComplianceItem {
  id: string = '';
  name: string = '';
  status: string = 'unknown';
  detail: string = '';
  remediation: string[] = [];
}

export const COMPLIANCE_RULES: ComplianceRule[] = [
  new ComplianceRule('telnet', 'cmp.telnet', 'fail'),
  new ComplianceRule('ssh', 'cmp.ssh', 'fail'),
  new ComplianceRule('vtyAaa', 'cmp.vtyAaa', 'fail'),
  new ComplianceRule('cipher', 'cmp.cipher', 'fail'),
  new ComplianceRule('vtyAcl', 'cmp.vtyAcl', 'warn'),
  new ComplianceRule('http', 'cmp.http', 'warn'),
  new ComplianceRule('snmp', 'cmp.snmp', 'warn'),
  new ComplianceRule('ntp', 'cmp.ntp', 'warn')
];

function hasLine(text: string, needle: string): boolean {
  return text.indexOf(needle) >= 0;
}

export function evaluateCompliance(configText: string): ComplianceItem[] {
  const text = normalizeNewlines(stripAnsi(configText)).toLowerCase();
  const items: ComplianceItem[] = [];
  for (let i = 0; i < COMPLIANCE_RULES.length; i++) {
    const rule = COMPLIANCE_RULES[i];
    const item = new ComplianceItem();
    item.id = rule.id;
    item.name = rule.nameKey;
    if (rule.id === 'telnet') {
      if (hasLine(text, 'telnet server enable') || hasLine(text, 'protocol inbound all') ||
        hasLine(text, 'protocol inbound telnet')) {
        item.status = 'fail';
        item.remediation = ['undo telnet server enable', 'user-interface vty 0 4', 'protocol inbound ssh', 'quit'];
      } else {
        item.status = 'pass';
      }
    } else if (rule.id === 'ssh') {
      if (hasLine(text, 'stelnet server enable') || hasLine(text, 'ssh server enable')) {
        item.status = 'pass';
      } else {
        item.status = 'fail';
        item.remediation = ['stelnet server enable', 'rsa local-key-pair create'];
      }
    } else if (rule.id === 'vtyAaa') {
      if (hasLine(text, 'authentication-mode aaa')) {
        item.status = 'pass';
      } else {
        item.status = 'fail';
        item.remediation = ['user-interface vty 0 4', 'authentication-mode aaa', 'quit'];
      }
    } else if (rule.id === 'cipher') {
      if (hasLine(text, 'password simple')) {
        item.status = 'fail';
        item.remediation = ['# 重新配置所有 local-user 密码为 cipher / irreversible-cipher'];
      } else if (hasLine(text, 'password cipher') || hasLine(text, 'irreversible-cipher')) {
        item.status = 'pass';
      } else {
        item.status = 'unknown';
      }
    } else if (rule.id === 'vtyAcl') {
      if (hasLine(text, 'inbound')) {
        item.status = 'pass';
      } else {
        item.status = 'warn';
        item.remediation = ['acl number 2000', 'rule 5 permit source <mgmt-net> <wildcard>', 'quit',
          'user-interface vty 0 4', 'acl 2000 inbound', 'quit'];
      }
    } else if (rule.id === 'http') {
      if (hasLine(text, 'http server enable') || hasLine(text, 'http secure-server enable')) {
        item.status = 'warn';
        item.remediation = ['undo http server enable', 'undo http secure-server enable'];
      } else {
        item.status = 'pass';
      }
    } else if (rule.id === 'snmp') {
      if (hasLine(text, 'snmp-agent community')) {
        item.status = 'fail';
        item.remediation = ['undo snmp-agent community read <community>', '# 改用 SNMPv3 usm-user'];
      } else if (hasLine(text, 'snmp-agent usm-user')) {
        item.status = 'pass';
      } else {
        item.status = 'unknown';
      }
    } else if (rule.id === 'ntp') {
      if (hasLine(text, 'ntp-service')) {
        item.status = 'pass';
      } else {
        item.status = 'warn';
        item.remediation = ['ntp-service unicast-server <ntp-server>'];
      }
    }
    items.push(item);
  }
  return items;
}

export function complianceScore(items: ComplianceItem[]): number {
  if (items.length === 0) {
    return 0;
  }
  let score = 0;
  for (let i = 0; i < items.length; i++) {
    if (items[i].status === 'pass') {
      score += 100;
    } else if (items[i].status === 'warn') {
      score += 50;
    }
  }
  return Math.floor(score / items.length);
}

export function buildRemediation(items: ComplianceItem[]): string {
  const lines: string[] = ['system-view'];
  for (let i = 0; i < items.length; i++) {
    if (items[i].status === 'pass' || items[i].remediation.length === 0) {
      continue;
    }
    const script = items[i].remediation;
    for (let j = 0; j < script.length; j++) {
      lines.push(script[j]);
    }
  }
  lines.push('return');
  lines.push('save');
  return lines.join('\n');
}
