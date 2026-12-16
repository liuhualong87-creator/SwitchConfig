export class WhitelistResult {
  allowed: boolean = false;
  expertRequired: boolean = false;
  reason: string = '';

  constructor(allowed: boolean, expertRequired: boolean, reason: string) {
    this.allowed = allowed;
    this.expertRequired = expertRequired;
    this.reason = reason;
  }
}

const ALLOW_PATTERNS: string[] = [
  'display *',
  'ping *',
  'tracert *',
  'screen-length *',
  'system-view',
  'vlan *',
  'vlan batch *',
  'sysname *',
  'dhcp *',
  'dns *',
  'ip pool *',
  'arp *',
  'mac-address *',
  'snmp-agent *',
  'dot1x *',
  'authentication-profile *',
  'traffic-filter *',
  'qos *',
  'name *',
  'description *',
  'interface *',
  'ip address *',
  'ip route-static *',
  'quit',
  'return',
  'save',
  'stelnet server enable',
  'rsa local-key-pair create',
  'aaa',
  'local-user *',
  'ssh user *',
  'ssh server *',
  'ssh server-source *',
  'acl number *',
  'rule *',
  'user-interface vty 0 4',
  'user-interface *',
  'authentication-mode *',
  'set authentication password *',
  'super password *',
  'user privilege level *',
  'protocol inbound *',
  'idle-timeout *',
  'acl * inbound',
  'port link-type *',
  'port default vlan *',
  'port trunk *',
  'port hybrid *',
  'port *',
  'stp *',
  'lldp *',
  'ntp-service *',
  'clock timezone *',
  'header *',
  'info-center *',
  'dhcp enable',
  'dhcp select *',
  'network *',
  'gateway-list *',
  'dns-list *',
  'wlan',
  'ap-group *',
  'regulatory-domain-profile *',
  'country-code *',
  'capwap source *',
  'service-manage *',
  'firewall zone *',
  'add interface *',
  'security-policy',
  'rule name *',
  'source-zone *',
  'destination-zone *',
  'action *',
  'manager-user *',
  'password *',
  'service-type *',
  'level *'
];

const BLOCKED_PATTERNS: string[] = [
  'reboot',
  'reset *',
  'delete *',
  'format *',
  'startup *',
  'undo startup *',
  'factory-configuration *',
  'undo *'
];

function wildcardMatch(input: string, pattern: string): boolean {
  let regexText = '';
  for (let i = 0; i < pattern.length; i++) {
    const ch = pattern.charAt(i);
    if (ch === '*') {
      regexText += '.*';
    } else if ('\\^$.|?+()[]{}'.indexOf(ch) >= 0) {
      regexText += '\\' + ch;
    } else {
      regexText += ch;
    }
  }
  const regex = new RegExp('^' + regexText + '$', 'i');
  return regex.test(input);
}

export function isWhitelisted(command: string): boolean {
  const cmd = command.trim();
  if (cmd.length === 0) {
    return false;
  }
  for (let i = 0; i < BLOCKED_PATTERNS.length; i++) {
    if (wildcardMatch(cmd, BLOCKED_PATTERNS[i])) {
      return false;
    }
  }
  for (let i = 0; i < ALLOW_PATTERNS.length; i++) {
    if (wildcardMatch(cmd, ALLOW_PATTERNS[i])) {
      return true;
    }
  }
  return false;
}

export function isBlocked(command: string): boolean {
  const cmd = command.trim();
  for (let i = 0; i < BLOCKED_PATTERNS.length; i++) {
    if (wildcardMatch(cmd, BLOCKED_PATTERNS[i])) {
      return true;
    }
  }
  return false;
}

export function checkCommand(command: string, expertMode: boolean): WhitelistResult {
  const cmd = command.trim();
  if (cmd.length === 0) {
    return new WhitelistResult(false, false, 'empty');
  }
  if (isWhitelisted(cmd)) {
    return new WhitelistResult(true, false, '');
  }
  if (expertMode) {
    return new WhitelistResult(true, true, 'expert');
  }
  if (isBlocked(cmd)) {
    return new WhitelistResult(false, true, 'blocked');
  }
  return new WhitelistResult(false, false, 'unlisted');
}

export function filterAllowedCommands(commands: string[], expertMode: boolean): string[] {
  const blocked: string[] = [];
  for (let i = 0; i < commands.length; i++) {
    const result = checkCommand(commands[i], expertMode);
    if (!result.allowed) {
      blocked.push(commands[i]);
    }
  }
  return blocked;
}
