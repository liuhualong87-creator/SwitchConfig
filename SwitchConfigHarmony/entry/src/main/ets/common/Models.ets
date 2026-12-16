export interface ProjectRecord {
  id: number;
  name: string;
  country: string;
  remark: string;
  createTime: string;
}

export interface SiteRecord {
  id: number;
  projectId: number;
  name: string;
  location: string;
}

export interface DeviceRecord {
  id: number;
  siteId: number;
  name: string;
  bluetoothName: string;
  bluetoothManufacturerData: string;
  serialNo: string;
  managementIp: string;
  vlanId: number;
  remark: string;
}

export interface TemplateRecord {
  id: number;
  name: string;
  content: string;
  variables: string;
  steps: string;
  type: string;
}

export interface BackupRecord {
  id: number;
  deviceId: number;
  filePath: string;
  versionNote: string;
  backupTime: string;
}

export interface AuditRecord {
  id: number;
  deviceId: number;
  operateType: string;
  commandContent: string;
  operator: string;
  operateTime: string;
  result: string;
  remark: string;
  auditHash?: string;
}

export interface LicenseRecord {
  id: number;
  deviceId: number;
  deviceName: string;
  total: number;
  expired: number;
  expiring: number;
  notes: string;
  checkedTime: string;
}

export interface AssetRecord {
  id: number;
  name: string;
  model: string;
  serialNo: string;
  warranty: string;
  remark: string;
  createdTime: string;
}

export interface TopoNodeRecord {
  id: number;
  name: string;
  nodeType: string;
  parent: string;
  linkType: string;
  remark: string;
  createdTime: string;
  x: number;
  y: number;
}

export interface CheckpointRecord {
  id: number;
  taskName: string;
  deviceName: string;
  total: number;
  nextIndex: number;
  commands: string;
  createdTime: string;
}

export interface SerialLogRecord {
  id: number;
  filePath: string;
  deviceId: number;
  time: string;
  size: number;
}

export interface ExpectRule {
  match: string;
  send: string;
  then: string;
}

export interface CommandStep {
  command: string;
  expects: ExpectRule[];
  timeoutMs: number;
  note: string;
}

export interface CommandResult {
  command: string;
  success: boolean;
  output: string;
  elapsedMs: number;
  pages: number;
  error: string;
}

export interface CheckItem {
  key: string;
  name: string;
  status: string;
  detail: string;
  raw: string;
}

export interface DiffLine {
  type: string;
  text: string;
}

export interface VariableDef {
  key: string;
  label: string;
  example: string;
  defaultValue: string;
  labelKey?: string;
}

export interface ScanDeviceItem {
  deviceId: string;
  name: string;
  rssi: number;
  manufacturerData: string;
  connectable: boolean;
}

export interface TaskProgress {
  index: number;
  total: number;
  command: string;
  state: string;
  detail: string;
}

export class AppSettings {
  lang: string = 'zh';
  fastTimeout: number = 2000;
  displayTimeout: number = 30000;
  keygenTimeout: number = 60000;
  saveTimeout: number = 15000;
  expertMode: boolean = false;
  operator: string = 'engineer';
  autoVerify: boolean = true;
  autoReconnect: boolean = true;
  reconnectAttempts: number = 3;
  reconnectIntervalMs: number = 3000;
  keepaliveEnabled: boolean = false;
  keepaliveIntervalMs: number = 60000;
  diffBeforeDeploy: boolean = true;
  auditHashChain: boolean = true;
}

export class LoginPrompt {
  kind: string = '';
  text: string = '';
}

export class DiffSummary {
  added: number = 0;
  removed: number = 0;
  unchanged: number = 0;
}

export class VerifySummary {
  passCount: number = 0;
  warnCount: number = 0;
  failCount: number = 0;
  unknownCount: number = 0;
}
