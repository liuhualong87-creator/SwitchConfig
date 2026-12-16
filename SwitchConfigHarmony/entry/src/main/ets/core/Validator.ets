import { CheckItem, VerifySummary, CommandResult } from '../common/Models';
import { tf, errorLabel } from '../common/I18n';
import {
  parseVlanPresence, parseVlanifState, extractIpAddress, parseSshEnabled, parseVtyAuth,
  countAclRules, excerptForDisplay, buildVerifySummary
} from './VrpParser';
import { consoleSession } from './CommandEngine';

export class VerifyReport {
  items: CheckItem[] = [];
  summary: VerifySummary = new VerifySummary();
  rawAll: string = '';
}

function makeItem(key: string, name: string, status: string, detail: string, raw: string): CheckItem {
  const item: CheckItem = {
    key: key,
    name: name,
    status: status,
    detail: detail,
    raw: raw
  };
  return item;
}

export async function verifyBaseline(vlanId: number, aclNumber: number,
  displayTimeout: number, onStep: (name: string, index: number, total: number) => void): Promise<VerifyReport> {
  const report = new VerifyReport();
  if (!consoleSession.isConnected()) {
    return report;
  }
  const items: CheckItem[] = [];
  const total = aclNumber > 0 ? 5 : 2;

  onStep(tf('verify.vlan', []), 1, total);
  const vlanResult = await consoleSession.runCommand('display vlan', displayTimeout);
  const vlanRaw = excerptForDisplay(vlanResult.output, 400);
  if (!vlanResult.success) {
    items.push(makeItem('vlan', tf('verify.vlan', []), 'fail', errorLabel(vlanResult.error), vlanRaw));
  } else if (parseVlanPresence(vlanResult.output, vlanId)) {
    items.push(makeItem('vlan', tf('verify.vlan', []), 'pass', tf('verify.vlanOk', [vlanId.toString()]), vlanRaw));
  } else {
    items.push(makeItem('vlan', tf('verify.vlan', []), 'fail', tf('verify.vlanMissing', [vlanId.toString()]), vlanRaw));
  }

  onStep(tf('verify.vlanif', []), 2, total);
  const vlanifCmd = 'display interface Vlanif' + vlanId.toString();
  const vlanifResult = await consoleSession.runCommand(vlanifCmd, displayTimeout);
  const vlanifRaw = excerptForDisplay(vlanifResult.output, 400);
  if (!vlanifResult.success) {
    items.push(makeItem('vlanif', tf('verify.vlanif', []), 'fail', errorLabel(vlanifResult.error), vlanifRaw));
  } else {
    const state = parseVlanifState(vlanifResult.output, vlanId);
    if (state === 'up') {
      const ip = extractIpAddress(vlanifResult.output);
      items.push(makeItem('vlanif', tf('verify.vlanif', []), 'pass',
        tf('verify.vlanifUp', [vlanId.toString(), ip]), vlanifRaw));
    } else if (state === 'missing') {
      items.push(makeItem('vlanif', tf('verify.vlanif', []), 'fail', tf('verify.vlanifMissing', [vlanId.toString()]), vlanifRaw));
    } else if (state === 'down') {
      items.push(makeItem('vlanif', tf('verify.vlanif', []), 'warn', tf('verify.vlanifDown', [vlanId.toString()]), vlanifRaw));
    } else {
      items.push(makeItem('vlanif', tf('verify.vlanif', []), 'unknown', tf('verify.parseUnknown', []), vlanifRaw));
    }
  }

  if (aclNumber > 0) {
    onStep(tf('verify.ssh', []), 3, total);
    const sshResult = await consoleSession.runCommand('display ssh server status', displayTimeout);
    const sshRaw = excerptForDisplay(sshResult.output, 400);
    if (!sshResult.success) {
      items.push(makeItem('ssh', tf('verify.ssh', []), 'fail', errorLabel(sshResult.error), sshRaw));
    } else {
      const state = parseSshEnabled(sshResult.output);
      if (state === 'enabled') {
        items.push(makeItem('ssh', tf('verify.ssh', []), 'pass', tf('verify.sshEnabled', []), sshRaw));
      } else if (state === 'disabled') {
        items.push(makeItem('ssh', tf('verify.ssh', []), 'fail', tf('verify.sshDisabled', []), sshRaw));
      } else {
        items.push(makeItem('ssh', tf('verify.ssh', []), 'unknown', tf('verify.parseUnknown', []), sshRaw));
      }
    }

    onStep(tf('verify.vty', []), 4, total);
    const vtyResult = await consoleSession.runCommand('display user-interface vty 0 4', displayTimeout);
    const vtyRaw = excerptForDisplay(vtyResult.output, 400);
    if (!vtyResult.success) {
      items.push(makeItem('vty', tf('verify.vty', []), 'fail', errorLabel(vtyResult.error), vtyRaw));
    } else {
      const mode = parseVtyAuth(vtyResult.output);
      if (mode === 'aaa') {
        items.push(makeItem('vty', tf('verify.vty', []), 'pass', tf('verify.vtyAaa', []), vtyRaw));
      } else if (mode === 'other') {
        items.push(makeItem('vty', tf('verify.vty', []), 'fail', tf('verify.vtyNotAaa', []), vtyRaw));
      } else {
        items.push(makeItem('vty', tf('verify.vty', []), 'unknown', tf('verify.parseUnknown', []), vtyRaw));
      }
    }

    onStep(tf('verify.acl', []), 5, total);
    const aclCmd = 'display acl ' + aclNumber.toString();
    const aclResult = await consoleSession.runCommand(aclCmd, displayTimeout);
    const aclRaw = excerptForDisplay(aclResult.output, 400);
    if (!aclResult.success) {
      items.push(makeItem('acl', tf('verify.acl', []), 'fail', errorLabel(aclResult.error), aclRaw));
    } else {
      const rules = countAclRules(aclResult.output);
      if (rules > 0) {
        items.push(makeItem('acl', tf('verify.acl', []), 'pass',
          tf('verify.aclRules', [aclNumber.toString(), rules.toString()]), aclRaw));
      } else {
        items.push(makeItem('acl', tf('verify.acl', []), 'warn', tf('verify.aclEmpty', [aclNumber.toString()]), aclRaw));
      }
    }
  }

  let raw = '';
  for (let i = 0; i < items.length; i++) {
    raw += items[i].raw + '\n';
  }
  report.items = items;
  report.summary = buildVerifySummary(items);
  report.rawAll = raw;
  return report;
}

export function resultFailureReason(result: CommandResult): string {
  return result.error;
}
