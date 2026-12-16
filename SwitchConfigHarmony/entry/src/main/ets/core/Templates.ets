import { CommandStep, ExpectRule, VariableDef } from '../common/Models';

export const BASELINE_CONTENT: string = [
  'system-view',
  'vlan {{mgmt_vlan}}',
  'name MGMT_VLAN',
  'quit',
  'interface Vlanif{{mgmt_vlan}}',
  'ip address {{mgmt_ip}} {{mask}}',
  'description MGMT',
  'quit',
  'acl number {{acl_number}}',
  'rule 5 permit source {{mgmt_net}} {{wildcard}}',
  'quit',
  'stelnet server enable',
  'rsa local-key-pair create',
  'aaa',
  'local-user {{ssh_user}} password cipher {{ssh_pwd}}',
  'local-user {{ssh_user}} service-type ssh',
  'local-user {{ssh_user}} privilege level 15',
  'quit',
  'ssh user {{ssh_user}} service-type stelnet',
  'ssh user {{ssh_user}} authentication-type password',
  '{{ssh_source}}',
  'user-interface vty 0 4',
  'authentication-mode aaa',
  'protocol inbound ssh',
  'idle-timeout 10',
  'acl {{acl_number}} inbound',
  'quit',
  'return',
  'save'
].join('\n');

export const BASELINE_VARIABLES: VariableDef[] = [
  { key: 'mgmt_vlan', label: '管理 VLAN', example: '10', defaultValue: '10', labelKey: 'config.mgmtVlan' },
  { key: 'mgmt_ip', label: '管理 IP', example: '192.168.10.2', defaultValue: '192.168.10.2', labelKey: 'config.ip' },
  { key: 'mask', label: '子网掩码', example: '255.255.255.0', defaultValue: '255.255.255.0', labelKey: 'config.mask' },
  { key: 'acl_number', label: 'ACL 编号', example: '2000', defaultValue: '2000', labelKey: 'config.aclNumber' },
  { key: 'mgmt_net', label: '管理网段', example: '192.168.10.0', defaultValue: '192.168.10.0', labelKey: 'config.mgmtNet' },
  { key: 'wildcard', label: '通配符掩码', example: '0.0.0.255', defaultValue: '0.0.0.255', labelKey: 'config.wildcard' },
  { key: 'ssh_user', label: 'SSH 用户名', example: 'netadmin', defaultValue: 'netadmin', labelKey: 'config.sshUser' },
  { key: 'ssh_pwd', label: 'SSH 密码', example: 'ChangeMe@2026', defaultValue: '', labelKey: 'config.sshPwd' },
  {
    key: 'ssh_source',
    label: 'SSH 源接口命令',
    example: 'ssh server source-interface Vlanif10',
    defaultValue: 'ssh server source-interface Vlanif10',
    labelKey: 'tpl.sshSource'
  }
];

export const AC_CONTENT: string = [
  'system-view',
  'sysname {{sysname}}',
  'vlan batch {{mgmt_vlan}} {{service_vlan}}',
  'dhcp enable',
  'ip pool {{pool_name}}',
  'network {{mgmt_net}} mask {{mask}}',
  'gateway-list {{mgmt_gateway}}',
  'quit',
  'interface Vlanif{{mgmt_vlan}}',
  'ip address {{mgmt_ip}} {{mask}}',
  'dhcp select global',
  'description MGMT',
  'quit',
  'interface {{uplink_port}}',
  'port link-type trunk',
  'port trunk allow-pass vlan {{mgmt_vlan}} {{service_vlan}}',
  'quit',
  'capwap source interface Vlanif{{mgmt_vlan}}',
  'wlan',
  'regulatory-domain-profile name {{reg_domain}}',
  'country-code {{country_code}}',
  'quit',
  'ap-group name {{ap_group}}',
  'regulatory-domain-profile {{reg_domain}}',
  'quit',
  'quit',
  'stelnet server enable',
  'rsa local-key-pair create',
  'aaa',
  'local-user {{ssh_user}} password cipher {{ssh_pwd}}',
  'local-user {{ssh_user}} service-type ssh',
  'local-user {{ssh_user}} privilege level 15',
  'quit',
  'ssh user {{ssh_user}} service-type stelnet',
  'ssh user {{ssh_user}} authentication-type password',
  '{{ssh_source}}',
  'user-interface vty 0 4',
  'authentication-mode aaa',
  'protocol inbound ssh',
  'idle-timeout 10',
  'quit',
  'return',
  'save'
].join('\n');

export const AC_VARIABLES: VariableDef[] = [
  { key: 'sysname', label: '设备名称', example: 'AC-01', defaultValue: 'AC-01', labelKey: 'tpl.sysname' },
  { key: 'mgmt_vlan', label: '管理 VLAN', example: '10', defaultValue: '10', labelKey: 'config.mgmtVlan' },
  { key: 'service_vlan', label: '业务 VLAN', example: '20', defaultValue: '20', labelKey: 'tpl.serviceVlan' },
  { key: 'mgmt_ip', label: '管理 IP', example: '192.168.10.2', defaultValue: '192.168.10.2', labelKey: 'config.ip' },
  { key: 'mask', label: '子网掩码', example: '255.255.255.0', defaultValue: '255.255.255.0', labelKey: 'config.mask' },
  { key: 'mgmt_net', label: '管理网段', example: '192.168.10.0', defaultValue: '192.168.10.0', labelKey: 'config.mgmtNet' },
  { key: 'mgmt_gateway', label: '网关地址', example: '192.168.10.1', defaultValue: '192.168.10.1', labelKey: 'tpl.gateway' },
  { key: 'pool_name', label: 'DHCP 地址池', example: 'MGMT_POOL', defaultValue: 'MGMT_POOL', labelKey: 'tpl.poolName' },
  {
    key: 'uplink_port',
    label: '上行接口',
    example: 'GigabitEthernet0/0/1',
    defaultValue: 'GigabitEthernet0/0/1',
    labelKey: 'tpl.uplinkPort'
  },
  { key: 'reg_domain', label: '射频域模板', example: 'CN-DOMAIN', defaultValue: 'CN-DOMAIN', labelKey: 'tpl.regDomain' },
  { key: 'country_code', label: '国家码', example: 'cn', defaultValue: 'cn', labelKey: 'tpl.countryCode' },
  { key: 'ap_group', label: 'AP 组', example: 'default', defaultValue: 'default', labelKey: 'tpl.apGroup' },
  { key: 'ssh_user', label: 'SSH 用户名', example: 'netadmin', defaultValue: 'netadmin', labelKey: 'config.sshUser' },
  { key: 'ssh_pwd', label: 'SSH 密码', example: 'ChangeMe@2026', defaultValue: '', labelKey: 'config.sshPwd' },
  {
    key: 'ssh_source',
    label: 'SSH 源接口命令',
    example: 'ssh server source-interface Vlanif10',
    defaultValue: 'ssh server source-interface Vlanif10',
    labelKey: 'tpl.sshSource'
  }
];

export const FW_CONTENT: string = [
  'system-view',
  'sysname {{sysname}}',
  'interface {{mgmt_port}}',
  'ip address {{mgmt_ip}} {{mask}}',
  'service-manage https permit',
  'service-manage ssh permit',
  'service-manage ping permit',
  'quit',
  'interface {{wan_port}}',
  'ip address {{wan_ip}} {{wan_mask}}',
  'quit',
  'firewall zone trust',
  'add interface {{mgmt_port}}',
  'quit',
  'firewall zone untrust',
  'add interface {{wan_port}}',
  'quit',
  'security-policy',
  'rule name trust_to_untrust',
  'source-zone trust',
  'destination-zone untrust',
  'action permit',
  'quit',
  'quit',
  'ip route-static 0.0.0.0 0.0.0.0 {{wan_gateway}}',
  'aaa',
  'manager-user {{ssh_user}}',
  'password cipher {{ssh_pwd}}',
  'service-type ssh',
  'level 15',
  'quit',
  'quit',
  'stelnet server enable',
  'ssh user {{ssh_user}} authentication-type password',
  'ssh user {{ssh_user}} service-type stelnet',
  'user-interface vty 0 4',
  'authentication-mode aaa',
  'protocol inbound ssh',
  'quit',
  'return',
  'save'
].join('\n');

export const FW_VARIABLES: VariableDef[] = [
  { key: 'sysname', label: '设备名称', example: 'FW-01', defaultValue: 'FW-01', labelKey: 'tpl.sysname' },
  {
    key: 'mgmt_port',
    label: '管理口',
    example: 'GigabitEthernet1/0/1',
    defaultValue: 'GigabitEthernet1/0/1',
    labelKey: 'tpl.mgmtPort'
  },
  { key: 'mgmt_ip', label: '管理 IP', example: '192.168.10.1', defaultValue: '192.168.10.1', labelKey: 'config.ip' },
  { key: 'mask', label: '子网掩码', example: '255.255.255.0', defaultValue: '255.255.255.0', labelKey: 'config.mask' },
  {
    key: 'wan_port',
    label: '外网口',
    example: 'GigabitEthernet1/0/2',
    defaultValue: 'GigabitEthernet1/0/2',
    labelKey: 'tpl.wanPort'
  },
  { key: 'wan_ip', label: 'WAN 口 IP', example: '203.0.113.2', defaultValue: '203.0.113.2', labelKey: 'tpl.wanIp' },
  {
    key: 'wan_mask',
    label: 'WAN 子网掩码',
    example: '255.255.255.0',
    defaultValue: '255.255.255.0',
    labelKey: 'tpl.wanMask'
  },
  {
    key: 'wan_gateway',
    label: 'WAN 网关',
    example: '203.0.113.1',
    defaultValue: '203.0.113.1',
    labelKey: 'tpl.wanGateway'
  },
  { key: 'ssh_user', label: 'SSH 用户名', example: 'netadmin', defaultValue: 'netadmin', labelKey: 'config.sshUser' },
  { key: 'ssh_pwd', label: 'SSH 密码', example: 'ChangeMe@2026', defaultValue: '', labelKey: 'config.sshPwd' }
];

export const ROUTER_CONTENT: string = [
  'system-view',
  'sysname {{sysname}}',
  'vlan batch {{mgmt_vlan}}',
  'interface Vlanif{{mgmt_vlan}}',
  'ip address {{mgmt_ip}} {{mask}}',
  'quit',
  'interface {{lan_port}}',
  'port link-type access',
  'port default vlan {{mgmt_vlan}}',
  'quit',
  'dhcp enable',
  'ip pool {{pool_name}}',
  'network {{mgmt_net}} mask {{mask}}',
  'gateway-list {{mgmt_gateway}}',
  'dns-list {{dns}}',
  'quit',
  'ip route-static 0.0.0.0 0.0.0.0 {{gateway}}',
  'stelnet server enable',
  'rsa local-key-pair create',
  'aaa',
  'local-user {{ssh_user}} password cipher {{ssh_pwd}}',
  'local-user {{ssh_user}} service-type ssh',
  'local-user {{ssh_user}} privilege level 15',
  'quit',
  'ssh user {{ssh_user}} service-type stelnet',
  'ssh user {{ssh_user}} authentication-type password',
  '{{ssh_source}}',
  'user-interface vty 0 4',
  'authentication-mode aaa',
  'protocol inbound ssh',
  'quit',
  'return',
  'save'
].join('\n');

export const ROUTER_VARIABLES: VariableDef[] = [
  { key: 'sysname', label: '设备名称', example: 'AR-01', defaultValue: 'AR-01', labelKey: 'tpl.sysname' },
  { key: 'mgmt_vlan', label: '管理 VLAN', example: '10', defaultValue: '10', labelKey: 'config.mgmtVlan' },
  {
    key: 'lan_port',
    label: 'LAN 接口',
    example: 'GigabitEthernet0/0/1',
    defaultValue: 'GigabitEthernet0/0/1',
    labelKey: 'tpl.lanPort'
  },
  { key: 'mgmt_ip', label: '管理 IP', example: '192.168.10.1', defaultValue: '192.168.10.1', labelKey: 'config.ip' },
  { key: 'mask', label: '子网掩码', example: '255.255.255.0', defaultValue: '255.255.255.0', labelKey: 'config.mask' },
  { key: 'mgmt_net', label: '管理网段', example: '192.168.10.0', defaultValue: '192.168.10.0', labelKey: 'config.mgmtNet' },
  { key: 'mgmt_gateway', label: '网关地址', example: '192.168.10.1', defaultValue: '192.168.10.1', labelKey: 'tpl.gateway' },
  { key: 'pool_name', label: 'DHCP 地址池', example: 'LAN_POOL', defaultValue: 'LAN_POOL', labelKey: 'tpl.poolName' },
  { key: 'dns', label: 'DNS 服务器', example: '114.114.114.114', defaultValue: '114.114.114.114', labelKey: 'tpl.dns' },
  { key: 'gateway', label: '默认网关', example: '192.168.10.254', defaultValue: '192.168.10.254', labelKey: 'config.gateway' },
  { key: 'ssh_user', label: 'SSH 用户名', example: 'netadmin', defaultValue: 'netadmin', labelKey: 'config.sshUser' },
  { key: 'ssh_pwd', label: 'SSH 密码', example: 'ChangeMe@2026', defaultValue: '', labelKey: 'config.sshPwd' },
  {
    key: 'ssh_source',
    label: 'SSH 源接口命令',
    example: 'ssh server source-interface Vlanif10',
    defaultValue: 'ssh server source-interface Vlanif10',
    labelKey: 'tpl.sshSource'
  }
];

export class BuiltinTemplate {
  id: string;
  nameKey: string;
  descKey: string;
  content: string;
  variables: VariableDef[];
  verifyKind: string;

  constructor(id: string, nameKey: string, descKey: string, content: string,
    variables: VariableDef[], verifyKind: string) {
    this.id = id;
    this.nameKey = nameKey;
    this.descKey = descKey;
    this.content = content;
    this.variables = variables;
    this.verifyKind = verifyKind;
  }
}

export const BUILTIN_TEMPLATES: BuiltinTemplate[] = [
  new BuiltinTemplate('switch', 'tpl.baselineName', 'tpl.baselineDesc',
    BASELINE_CONTENT, BASELINE_VARIABLES, 'switch'),
  new BuiltinTemplate('ac', 'tpl.acName', 'tpl.acDesc', AC_CONTENT, AC_VARIABLES, 'ac'),
  new BuiltinTemplate('firewall', 'tpl.fwName', 'tpl.fwDesc', FW_CONTENT, FW_VARIABLES, 'firewall'),
  new BuiltinTemplate('router', 'tpl.routerName', 'tpl.routerDesc',
    ROUTER_CONTENT, ROUTER_VARIABLES, 'router')
];

export class DeviceModel {
  id: string;
  label: string;
  family: string;
  ifPrefix: string;
  sshSource: string;
  dialect: string;

  constructor(id: string, label: string, family: string, ifPrefix: string,
    sshSource: string, dialect: string) {
    this.id = id;
    this.label = label;
    this.family = family;
    this.ifPrefix = ifPrefix;
    this.sshSource = sshSource;
    this.dialect = dialect;
  }
}

export const DEVICE_MODELS: DeviceModel[] = [
  new DeviceModel('s2700', 'S2700 / S3700', 'switch', 'Ethernet0/0/',
    'ssh server source-interface Vlanif{{mgmt_vlan}}', 'VRP5'),
  new DeviceModel('s5700', 'S5700 / S5720 / S5735', 'switch', 'GigabitEthernet0/0/',
    'ssh server source-interface Vlanif{{mgmt_vlan}}', 'VRP5'),
  new DeviceModel('s6700', 'S6700 / S6720 (10GE)', 'switch', 'XGigabitEthernet0/0/',
    'ssh server-source -i Vlanif{{mgmt_vlan}}', 'VRP8'),
  new DeviceModel('s7700', 'S7700 / S9700 / S12700', 'switch', 'GigabitEthernet0/0/',
    'ssh server-source all-interface', 'VRP8'),
  new DeviceModel('ac6005', 'AC6005 / AC6605', 'ac', 'GigabitEthernet0/0/',
    'ssh server source-interface Vlanif{{mgmt_vlan}}', 'V200'),
  new DeviceModel('usg6000', 'USG6000 / USG6000E', 'firewall', 'GigabitEthernet1/0/',
    '', 'USG'),
  new DeviceModel('ar', 'AR1200 / AR2200 / AR6000', 'router', 'GigabitEthernet0/0/',
    'ssh server source-interface Vlanif{{mgmt_vlan}}', 'VRP5')
];

export function getDeviceModel(id: string): DeviceModel {
  for (let i = 0; i < DEVICE_MODELS.length; i++) {
    if (DEVICE_MODELS[i].id === id) {
      return DEVICE_MODELS[i];
    }
  }
  return DEVICE_MODELS[1];
}

export function matchDeviceModel(series: string): DeviceModel {
  const text = series.toUpperCase().trim();
  if (text.indexOf('AC') === 0 || text.indexOf('ACU') === 0) {
    return getDeviceModel('ac6005');
  }
  if (text.indexOf('USG') === 0) {
    return getDeviceModel('usg6000');
  }
  if (text.indexOf('AR') === 0) {
    return getDeviceModel('ar');
  }
  if (text.indexOf('S27') === 0 || text.indexOf('S37') === 0 || text.indexOf('S17') === 0) {
    return getDeviceModel('s2700');
  }
  if (text.indexOf('S67') === 0) {
    return getDeviceModel('s6700');
  }
  if (text.indexOf('S77') === 0 || text.indexOf('S79') === 0 || text.indexOf('S97') === 0 ||
    text.indexOf('S127') === 0 || text.indexOf('CE') === 0) {
    return getDeviceModel('s7700');
  }
  return getDeviceModel('s5700');
}

export function getBuiltinTemplate(id: string): BuiltinTemplate {
  for (let i = 0; i < BUILTIN_TEMPLATES.length; i++) {
    if (BUILTIN_TEMPLATES[i].id === id) {
      return BUILTIN_TEMPLATES[i];
    }
  }
  return BUILTIN_TEMPLATES[0];
}

export class RenderResult {
  text: string = '';
  missing: string[] = [];
  variables: string[] = [];
}

export function extractVariables(content: string): string[] {
  const regex = /\{\{\s*([A-Za-z0-9_]+)\s*\}\}/g;
  const names: string[] = [];
  let match = regex.exec(content);
  while (match !== null) {
    const key = match[1];
    if (names.indexOf(key) < 0) {
      names.push(key);
    }
    match = regex.exec(content);
  }
  return names;
}

export function renderTemplate(content: string, values: Map<string, string>): RenderResult {
  const result = new RenderResult();
  const names = extractVariables(content);
  result.variables = names;
  let text = content;
  for (let i = 0; i < names.length; i++) {
    const key = names[i];
    let value = '';
    const found = values.get(key);
    if (found !== undefined) {
      value = found.trim();
    }
    if (value.length === 0) {
      result.missing.push(key);
    }
    const regex = new RegExp('\\{\\{\\s*' + key + '\\s*\\}\\}', 'g');
    // Use a replacer callback so that '$' characters in the value are treated
    // literally. A plain string replacement would interpret '$&', '$1', '$`'
    // etc. as substitution patterns and corrupt the rendered config.
    text = text.replace(regex, (): string => value);
  }
  result.text = text;
  return result;
}

function rsaExpects(): ExpectRule[] {
  const rules: ExpectRule[] = [];
  const modulus: ExpectRule = {
    match: 'Input the (bits in the )?modulus|modulus size',
    send: '\r',
    then: 'next'
  };
  rules.push(modulus);
  const confirm: ExpectRule = {
    match: '\\[Y/N\\]',
    send: 'y\r',
    then: 'next'
  };
  rules.push(confirm);
  const success: ExpectRule = {
    match: 'success|Success|Created',
    send: '',
    then: 'next'
  };
  rules.push(success);
  return rules;
}

function saveExpects(): ExpectRule[] {
  const confirm: ExpectRule = {
    match: 'Are you sure to continue',
    send: 'y\r',
    then: 'next'
  };
  return [confirm];
}

export function buildSteps(content: string, fastTimeout: number, displayTimeout: number,
  keygenTimeout: number, saveTimeout: number): CommandStep[] {
  const lines = content.split('\n');
  const steps: CommandStep[] = [];
  for (let i = 0; i < lines.length; i++) {
    const raw = lines[i].replace(/\s+$/, '');
    const command = raw.trim();
    if (command.length === 0) {
      continue;
    }
    if (command.indexOf('#') === 0 || command.indexOf('!') === 0) {
      continue;
    }
    let timeout = fastTimeout;
    let expects: ExpectRule[] = [];
    let note = '';
    if (command.indexOf('rsa local-key-pair create') === 0) {
      timeout = keygenTimeout;
      expects = rsaExpects();
      note = 'RSA key generation';
    } else if (command === 'save') {
      timeout = saveTimeout > 0 ? saveTimeout : Math.max(fastTimeout, 15000);
      expects = saveExpects();
      note = 'Save configuration';
    } else if (command.indexOf('display ') === 0) {
      timeout = displayTimeout;
      note = 'Display';
    } else if (command.indexOf('screen-length') === 0) {
      timeout = fastTimeout;
    }
    const step: CommandStep = {
      command: command,
      expects: expects,
      timeoutMs: timeout,
      note: note
    };
    steps.push(step);
  }
  return steps;
}

export function maskSecrets(text: string): string {
  let masked = text.replace(/(password\s+(?:cipher|irreversible-cipher|simple)\s+)(\S+)/gi, '$1******');
  masked = masked.replace(/(local-user\s+\S+\s+password\s+cipher\s+)(\S+)/gi, '$1******');
  return masked;
}

export function baselineValues(): Map<string, string> {
  const map: Map<string, string> = new Map<string, string>();
  for (let i = 0; i < BASELINE_VARIABLES.length; i++) {
    map.set(BASELINE_VARIABLES[i].key, BASELINE_VARIABLES[i].defaultValue);
  }
  return map;
}

export function variableLabel(key: string): string {
  for (let i = 0; i < BASELINE_VARIABLES.length; i++) {
    if (BASELINE_VARIABLES[i].key === key) {
      return BASELINE_VARIABLES[i].label;
    }
  }
  return key;
}
