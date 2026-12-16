import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { getAppContext } from './AppContext';
import { ProjectRecord, SiteRecord, DeviceRecord, TemplateRecord, BackupRecord, AuditRecord, SerialLogRecord, CheckpointRecord, TopoNodeRecord, LicenseRecord, AssetRecord } from './Models';

const DB_NAME: string = 'switchconfig.db';

const SQL_PROJECT: string = 'CREATE TABLE IF NOT EXISTS project (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, country TEXT, remark TEXT, create_time TEXT)';
const SQL_SITE: string = 'CREATE TABLE IF NOT EXISTS site (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, project_id INTEGER, name TEXT, location TEXT)';
const SQL_DEVICE: string = 'CREATE TABLE IF NOT EXISTS device (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, site_id INTEGER, name TEXT, bluetooth_name TEXT, ' +
  'bluetooth_manufacturer_data TEXT, serial_no TEXT, management_ip TEXT, vlan_id INTEGER, remark TEXT)';
const SQL_TEMPLATE: string = 'CREATE TABLE IF NOT EXISTS template (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, content TEXT, variables TEXT, steps TEXT, type TEXT)';
const SQL_BACKUP: string = 'CREATE TABLE IF NOT EXISTS config_backup (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, device_id INTEGER, file_path TEXT, version_note TEXT, backup_time TEXT)';
const SQL_AUDIT: string = 'CREATE TABLE IF NOT EXISTS audit_log (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, device_id INTEGER, operate_type TEXT, command_content TEXT, ' +
  'operator TEXT, operate_time TEXT, result TEXT, remark TEXT)';
const SQL_CHECKPOINT: string = 'CREATE TABLE IF NOT EXISTS task_checkpoint (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, task_name TEXT, device_name TEXT, total INTEGER, ' +
  'next_index INTEGER, commands TEXT, created_time TEXT)';
const SQL_BATCH_TASK: string = 'CREATE TABLE IF NOT EXISTS batch_task (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT, total INTEGER, status TEXT, created_time TEXT)';
const SQL_BATCH_ITEM: string = 'CREATE TABLE IF NOT EXISTS batch_task_item (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, task_id INTEGER, device_name TEXT, ble_name TEXT, ' +
  'status TEXT, detail TEXT, updated_time TEXT)';
const SQL_DIFF: string = 'CREATE TABLE IF NOT EXISTS diff_record (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, task_name TEXT, added INTEGER, removed INTEGER, ' +
  'file_path TEXT, created_time TEXT)';
const SQL_DB_BACKUP: string = 'CREATE TABLE IF NOT EXISTS db_backup_record (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, file_path TEXT, size INTEGER, created_time TEXT)';
const SQL_LICENSE: string = 'CREATE TABLE IF NOT EXISTS license_info (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, device_id INTEGER, device_name TEXT, total INTEGER, ' +
  'expired INTEGER, expiring INTEGER, notes TEXT, checked_time TEXT)';
const SQL_ASSET: string = 'CREATE TABLE IF NOT EXISTS asset_record (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, model TEXT, serial_no TEXT, warranty TEXT, ' +
  'remark TEXT, created_time TEXT)';
const SQL_TOPO: string = 'CREATE TABLE IF NOT EXISTS topo_node (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, node_type TEXT, parent TEXT, link_type TEXT, ' +
  'remark TEXT, created_time TEXT)';
const SQL_SERIAL_LOG: string = 'CREATE TABLE IF NOT EXISTS serial_log (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, file_path TEXT, device_id INTEGER, time TEXT, size INTEGER)';

export class AppDatabase {
  private context: common.UIAbilityContext | null = null;
  private store: relationalStore.RdbStore | null = null;
  private initPromise: Promise<void> | null = null;

  configure(context: common.UIAbilityContext): void {
    this.context = context;
  }

  async ensureReady(): Promise<relationalStore.RdbStore> {
    if (this.store !== null) {
      return this.store;
    }
    if (this.initPromise === null) {
      this.initPromise = this.initStore();
    }
    await this.initPromise;
    if (this.store === null) {
      throw new Error('Database is not ready');
    }
    return this.store;
  }

  private async initStore(): Promise<void> {
    if (this.context === null) {
      this.context = getAppContext();
    }
    const config: relationalStore.StoreConfig = {
      name: DB_NAME,
      securityLevel: relationalStore.SecurityLevel.S1
    };
    const store = await relationalStore.getRdbStore(this.context, config);
    await store.executeSql(SQL_PROJECT);
    await store.executeSql(SQL_SITE);
    await store.executeSql(SQL_DEVICE);
    await store.executeSql(SQL_TEMPLATE);
    await store.executeSql(SQL_BACKUP);
    await store.executeSql(SQL_AUDIT);
    await store.executeSql(SQL_SERIAL_LOG);
    await store.executeSql(SQL_CHECKPOINT);
    await store.executeSql(SQL_BATCH_TASK);
    await store.executeSql(SQL_BATCH_ITEM);
    await store.executeSql(SQL_DIFF);
    await store.executeSql(SQL_DB_BACKUP);
    await store.executeSql(SQL_TOPO);
    await store.executeSql(SQL_LICENSE);
    await store.executeSql(SQL_ASSET);
    await this.migrate(store);
    this.store = store;
  }

  private async migrate(store: relationalStore.RdbStore): Promise<void> {
    try {
      await store.executeSql('ALTER TABLE audit_log ADD COLUMN audit_hash TEXT');
    } catch (error) {
      console.info('audit_hash column already exists');
    }
    try {
      await store.executeSql('ALTER TABLE topo_node ADD COLUMN x INTEGER DEFAULT 0');
    } catch (error) {
      console.info('topo_node x already exists');
    }
    try {
      await store.executeSql('ALTER TABLE topo_node ADD COLUMN y INTEGER DEFAULT 0');
    } catch (error) {
      console.info('topo_node y already exists');
    }
  }

  async addProject(name: string, country: string, remark: string, createTime: string): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'name': name,
      'country': country,
      'remark': remark,
      'create_time': createTime
    };
    return await store.insert('project', values);
  }

  async listProjects(): Promise<ProjectRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('project');
    predicates.orderByDesc('id');
    const rs = await store.query(predicates, ['id', 'name', 'country', 'remark', 'create_time']);
    const list: ProjectRecord[] = [];
    while (rs.goToNextRow()) {
      const item: ProjectRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        name: rs.getString(rs.getColumnIndex('name')),
        country: rs.getString(rs.getColumnIndex('country')),
        remark: rs.getString(rs.getColumnIndex('remark')),
        createTime: rs.getString(rs.getColumnIndex('create_time'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async deleteProject(id: number): Promise<void> {
    const store = await this.ensureReady();
    const args: Array<relationalStore.ValueType> = [id];
    await store.executeSql('DELETE FROM project WHERE id = ?', args);
  }

  async addSite(projectId: number, name: string, location: string): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'project_id': projectId,
      'name': name,
      'location': location
    };
    return await store.insert('site', values);
  }

  async listSites(projectId: number): Promise<SiteRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('site');
    predicates.equalTo('project_id', projectId);
    predicates.orderByAsc('id');
    const rs = await store.query(predicates, ['id', 'project_id', 'name', 'location']);
    const list: SiteRecord[] = [];
    while (rs.goToNextRow()) {
      const item: SiteRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        projectId: rs.getLong(rs.getColumnIndex('project_id')),
        name: rs.getString(rs.getColumnIndex('name')),
        location: rs.getString(rs.getColumnIndex('location'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async listAllSites(): Promise<SiteRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('site');
    predicates.orderByAsc('id');
    const rs = await store.query(predicates, ['id', 'project_id', 'name', 'location']);
    const list: SiteRecord[] = [];
    while (rs.goToNextRow()) {
      const item: SiteRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        projectId: rs.getLong(rs.getColumnIndex('project_id')),
        name: rs.getString(rs.getColumnIndex('name')),
        location: rs.getString(rs.getColumnIndex('location'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async deleteSite(id: number): Promise<void> {
    const store = await this.ensureReady();
    const args: Array<relationalStore.ValueType> = [id];
    await store.executeSql('DELETE FROM site WHERE id = ?', args);
  }

  async addDevice(device: DeviceRecord): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'site_id': device.siteId,
      'name': device.name,
      'bluetooth_name': device.bluetoothName,
      'bluetooth_manufacturer_data': device.bluetoothManufacturerData,
      'serial_no': device.serialNo,
      'management_ip': device.managementIp,
      'vlan_id': device.vlanId,
      'remark': device.remark
    };
    return await store.insert('device', values);
  }

  async updateDeviceBinding(id: number, bluetoothName: string, manufacturerData: string): Promise<void> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'bluetooth_name': bluetoothName,
      'bluetooth_manufacturer_data': manufacturerData
    };
    const predicates = new relationalStore.RdbPredicates('device');
    predicates.equalTo('id', id);
    await store.update(values, predicates);
  }

  async listDevices(): Promise<DeviceRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('device');
    predicates.orderByDesc('id');
    const columns: string[] = [
      'id', 'site_id', 'name', 'bluetooth_name', 'bluetooth_manufacturer_data',
      'serial_no', 'management_ip', 'vlan_id', 'remark'
    ];
    const rs = await store.query(predicates, columns);
    const list: DeviceRecord[] = [];
    while (rs.goToNextRow()) {
      const item: DeviceRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        siteId: rs.getLong(rs.getColumnIndex('site_id')),
        name: rs.getString(rs.getColumnIndex('name')),
        bluetoothName: rs.getString(rs.getColumnIndex('bluetooth_name')),
        bluetoothManufacturerData: rs.getString(rs.getColumnIndex('bluetooth_manufacturer_data')),
        serialNo: rs.getString(rs.getColumnIndex('serial_no')),
        managementIp: rs.getString(rs.getColumnIndex('management_ip')),
        vlanId: rs.getLong(rs.getColumnIndex('vlan_id')),
        remark: rs.getString(rs.getColumnIndex('remark'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async listDevicesBySite(siteId: number): Promise<DeviceRecord[]> {
    const all = await this.listDevices();
    const list: DeviceRecord[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].siteId === siteId) {
        list.push(all[i]);
      }
    }
    return list;
  }

  async deleteDevice(id: number): Promise<void> {
    const store = await this.ensureReady();
    const args: Array<relationalStore.ValueType> = [id];
    await store.executeSql('DELETE FROM device WHERE id = ?', args);
  }

  async addTemplate(name: string, content: string, variables: string, steps: string, type: string): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'name': name,
      'content': content,
      'variables': variables,
      'steps': steps,
      'type': type
    };
    return await store.insert('template', values);
  }

  async listTemplates(): Promise<TemplateRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('template');
    predicates.orderByDesc('id');
    const rs = await store.query(predicates, ['id', 'name', 'content', 'variables', 'steps', 'type']);
    const list: TemplateRecord[] = [];
    while (rs.goToNextRow()) {
      const item: TemplateRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        name: rs.getString(rs.getColumnIndex('name')),
        content: rs.getString(rs.getColumnIndex('content')),
        variables: rs.getString(rs.getColumnIndex('variables')),
        steps: rs.getString(rs.getColumnIndex('steps')),
        type: rs.getString(rs.getColumnIndex('type'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async deleteTemplate(id: number): Promise<void> {
    const store = await this.ensureReady();
    const args: Array<relationalStore.ValueType> = [id];
    await store.executeSql('DELETE FROM template WHERE id = ?', args);
  }

  async updateTemplate(id: number, name: string, content: string, variables: string,
    steps: string, type: string): Promise<void> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'name': name,
      'content': content,
      'variables': variables,
      'steps': steps,
      'type': type
    };
    const predicates = new relationalStore.RdbPredicates('template');
    predicates.equalTo('id', id);
    await store.update(values, predicates);
  }

  async addBackup(deviceId: number, filePath: string, versionNote: string, backupTime: string): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'device_id': deviceId,
      'file_path': filePath,
      'version_note': versionNote,
      'backup_time': backupTime
    };
    return await store.insert('config_backup', values);
  }

  async listBackups(): Promise<BackupRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('config_backup');
    predicates.orderByDesc('id');
    const rs = await store.query(predicates, ['id', 'device_id', 'file_path', 'version_note', 'backup_time']);
    const list: BackupRecord[] = [];
    while (rs.goToNextRow()) {
      const item: BackupRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        deviceId: rs.getLong(rs.getColumnIndex('device_id')),
        filePath: rs.getString(rs.getColumnIndex('file_path')),
        versionNote: rs.getString(rs.getColumnIndex('version_note')),
        backupTime: rs.getString(rs.getColumnIndex('backup_time'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async deleteBackup(id: number): Promise<void> {
    const store = await this.ensureReady();
    const args: Array<relationalStore.ValueType> = [id];
    await store.executeSql('DELETE FROM config_backup WHERE id = ?', args);
  }

  async addAudit(deviceId: number, operateType: string, commandContent: string, operator: string,
    operateTime: string, result: string, remark: string, auditHash: string): Promise<number> {
    const store = await this.ensureReady();
    let content = commandContent;
    if (content.length > 8000) {
      content = content.substring(0, 8000) + '...';
    }
    const values: relationalStore.ValuesBucket = {
      'device_id': deviceId,
      'operate_type': operateType,
      'command_content': content,
      'operator': operator,
      'operate_time': operateTime,
      'result': result,
      'remark': remark,
      'audit_hash': auditHash
    };
    return await store.insert('audit_log', values);
  }

  async listAudits(limit: number): Promise<AuditRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('audit_log');
    predicates.orderByDesc('id');
    predicates.limitAs(limit);
    const columns: string[] = [
      'id', 'device_id', 'operate_type', 'command_content', 'operator', 'operate_time', 'result', 'remark',
      'audit_hash'
    ];
    const rs = await store.query(predicates, columns);
    const list: AuditRecord[] = [];
    while (rs.goToNextRow()) {
      const item: AuditRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        deviceId: rs.getLong(rs.getColumnIndex('device_id')),
        operateType: rs.getString(rs.getColumnIndex('operate_type')),
        commandContent: rs.getString(rs.getColumnIndex('command_content')),
        operator: rs.getString(rs.getColumnIndex('operator')),
        operateTime: rs.getString(rs.getColumnIndex('operate_time')),
        result: rs.getString(rs.getColumnIndex('result')),
        remark: rs.getString(rs.getColumnIndex('remark')),
        auditHash: rs.getString(rs.getColumnIndex('audit_hash'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async lastAuditHash(): Promise<string> {
    const store = await this.ensureReady();
    const rs = await store.querySql('SELECT audit_hash FROM audit_log ORDER BY id DESC LIMIT 1');
    let hash = '';
    if (rs.goToFirstRow()) {
      hash = rs.getString(rs.getColumnIndex('audit_hash'));
    }
    rs.close();
    return hash;
  }

  async listAuditsAsc(): Promise<AuditRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('audit_log');
    predicates.orderByAsc('id');
    const columns: string[] = [
      'id', 'device_id', 'operate_type', 'command_content', 'operator', 'operate_time', 'result', 'remark',
      'audit_hash'
    ];
    const rs = await store.query(predicates, columns);
    const list: AuditRecord[] = [];
    while (rs.goToNextRow()) {
      const item: AuditRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        deviceId: rs.getLong(rs.getColumnIndex('device_id')),
        operateType: rs.getString(rs.getColumnIndex('operate_type')),
        commandContent: rs.getString(rs.getColumnIndex('command_content')),
        operator: rs.getString(rs.getColumnIndex('operator')),
        operateTime: rs.getString(rs.getColumnIndex('operate_time')),
        result: rs.getString(rs.getColumnIndex('result')),
        remark: rs.getString(rs.getColumnIndex('remark')),
        auditHash: rs.getString(rs.getColumnIndex('audit_hash'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async saveCheckpoint(taskName: string, deviceName: string, total: number, nextIndex: number,
    commands: string): Promise<void> {
    const store = await this.ensureReady();
    await store.executeSql('DELETE FROM task_checkpoint');
    const values: relationalStore.ValuesBucket = {
      'task_name': taskName,
      'device_name': deviceName,
      'total': total,
      'next_index': nextIndex,
      'commands': commands,
      'created_time': new Date().toISOString()
    };
    await store.insert('task_checkpoint', values);
  }

  async getCheckpoint(): Promise<CheckpointRecord | null> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('task_checkpoint');
    predicates.orderByDesc('id');
    predicates.limitAs(1);
    const rs = await store.query(predicates,
      ['id', 'task_name', 'device_name', 'total', 'next_index', 'commands', 'created_time']);
    let record: CheckpointRecord | null = null;
    if (rs.goToFirstRow()) {
      record = {
        id: rs.getLong(rs.getColumnIndex('id')),
        taskName: rs.getString(rs.getColumnIndex('task_name')),
        deviceName: rs.getString(rs.getColumnIndex('device_name')),
        total: rs.getLong(rs.getColumnIndex('total')),
        nextIndex: rs.getLong(rs.getColumnIndex('next_index')),
        commands: rs.getString(rs.getColumnIndex('commands')),
        createdTime: rs.getString(rs.getColumnIndex('created_time'))
      };
    }
    rs.close();
    return record;
  }

  async clearCheckpoint(): Promise<void> {
    const store = await this.ensureReady();
    await store.executeSql('DELETE FROM task_checkpoint');
  }

  async createBatchTask(kind: string, total: number): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'kind': kind,
      'total': total,
      'status': 'running',
      'created_time': new Date().toISOString()
    };
    return await store.insert('batch_task', values);
  }

  async addBatchItem(taskId: number, deviceName: string, bleName: string): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'task_id': taskId,
      'device_name': deviceName,
      'ble_name': bleName,
      'status': 'waiting',
      'detail': '',
      'updated_time': new Date().toISOString()
    };
    return await store.insert('batch_task_item', values);
  }

  async updateBatchItem(id: number, status: string, detail: string): Promise<void> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'status': status,
      'detail': detail,
      'updated_time': new Date().toISOString()
    };
    const predicates = new relationalStore.RdbPredicates('batch_task_item');
    predicates.equalTo('id', id);
    await store.update(values, predicates);
  }

  async finishBatchTask(id: number, status: string): Promise<void> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = { 'status': status };
    const predicates = new relationalStore.RdbPredicates('batch_task');
    predicates.equalTo('id', id);
    await store.update(values, predicates);
  }

  async addDiffRecord(taskName: string, added: number, removed: number, filePath: string): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'task_name': taskName,
      'added': added,
      'removed': removed,
      'file_path': filePath,
      'created_time': new Date().toISOString()
    };
    return await store.insert('diff_record', values);
  }

  async addDbBackupRecord(filePath: string, size: number): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'file_path': filePath,
      'size': size,
      'created_time': new Date().toISOString()
    };
    return await store.insert('db_backup_record', values);
  }

  async backupDatabase(destName: string): Promise<void> {
    const store = await this.ensureReady();
    await store.backup(destName);
  }

  async restoreDatabase(srcName: string): Promise<void> {
    const store = await this.ensureReady();
    await store.restore(srcName);
  }

  async addTopoNode(name: string, nodeType: string, parent: string, linkType: string,
    remark: string, x: number, y: number): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'name': name,
      'node_type': nodeType,
      'parent': parent,
      'link_type': linkType,
      'remark': remark,
      'created_time': new Date().toISOString(),
      'x': x,
      'y': y
    };
    return await store.insert('topo_node', values);
  }

  async updateTopoPosition(id: number, x: number, y: number): Promise<void> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = { 'x': x, 'y': y };
    const predicates = new relationalStore.RdbPredicates('topo_node');
    predicates.equalTo('id', id);
    await store.update(values, predicates);
  }

  async listTopoNodes(): Promise<TopoNodeRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('topo_node');
    predicates.orderByAsc('id');
    const rs = await store.query(predicates,
      ['id', 'name', 'node_type', 'parent', 'link_type', 'remark', 'created_time', 'x', 'y']);
    const list: TopoNodeRecord[] = [];
    while (rs.goToNextRow()) {
      const item: TopoNodeRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        name: rs.getString(rs.getColumnIndex('name')),
        nodeType: rs.getString(rs.getColumnIndex('node_type')),
        parent: rs.getString(rs.getColumnIndex('parent')),
        linkType: rs.getString(rs.getColumnIndex('link_type')),
        remark: rs.getString(rs.getColumnIndex('remark')),
        createdTime: rs.getString(rs.getColumnIndex('created_time')),
        x: rs.getLong(rs.getColumnIndex('x')),
        y: rs.getLong(rs.getColumnIndex('y'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async deleteTopoNode(id: number): Promise<void> {
    const store = await this.ensureReady();
    const args: Array<relationalStore.ValueType> = [id];
    await store.executeSql('DELETE FROM topo_node WHERE id = ?', args);
  }

  async addLicenseRecord(deviceId: number, deviceName: string, total: number, expired: number,
    expiring: number, notes: string): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'device_id': deviceId,
      'device_name': deviceName,
      'total': total,
      'expired': expired,
      'expiring': expiring,
      'notes': notes,
      'checked_time': new Date().toISOString()
    };
    return await store.insert('license_info', values);
  }

  async listLicenseRecords(limit: number): Promise<LicenseRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('license_info');
    predicates.orderByDesc('id');
    predicates.limitAs(limit);
    const rs = await store.query(predicates,
      ['id', 'device_id', 'device_name', 'total', 'expired', 'expiring', 'notes', 'checked_time']);
    const list: LicenseRecord[] = [];
    while (rs.goToNextRow()) {
      const item: LicenseRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        deviceId: rs.getLong(rs.getColumnIndex('device_id')),
        deviceName: rs.getString(rs.getColumnIndex('device_name')),
        total: rs.getLong(rs.getColumnIndex('total')),
        expired: rs.getLong(rs.getColumnIndex('expired')),
        expiring: rs.getLong(rs.getColumnIndex('expiring')),
        notes: rs.getString(rs.getColumnIndex('notes')),
        checkedTime: rs.getString(rs.getColumnIndex('checked_time'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async addAsset(name: string, model: string, serialNo: string, warranty: string,
    remark: string): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'name': name,
      'model': model,
      'serial_no': serialNo,
      'warranty': warranty,
      'remark': remark,
      'created_time': new Date().toISOString()
    };
    return await store.insert('asset_record', values);
  }

  async listAssets(): Promise<AssetRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('asset_record');
    predicates.orderByDesc('id');
    const rs = await store.query(predicates,
      ['id', 'name', 'model', 'serial_no', 'warranty', 'remark', 'created_time']);
    const list: AssetRecord[] = [];
    while (rs.goToNextRow()) {
      const item: AssetRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        name: rs.getString(rs.getColumnIndex('name')),
        model: rs.getString(rs.getColumnIndex('model')),
        serialNo: rs.getString(rs.getColumnIndex('serial_no')),
        warranty: rs.getString(rs.getColumnIndex('warranty')),
        remark: rs.getString(rs.getColumnIndex('remark')),
        createdTime: rs.getString(rs.getColumnIndex('created_time'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }

  async deleteAsset(id: number): Promise<void> {
    const store = await this.ensureReady();
    const args: Array<relationalStore.ValueType> = [id];
    await store.executeSql('DELETE FROM asset_record WHERE id = ?', args);
  }

  async countAudits(): Promise<number> {
    const store = await this.ensureReady();
    const rs = await store.querySql('SELECT COUNT(*) AS c FROM audit_log');
    let count = 0;
    if (rs.goToFirstRow()) {
      count = rs.getLong(rs.getColumnIndex('c'));
    }
    rs.close();
    return count;
  }

  async addSerialLog(filePath: string, deviceId: number, time: string, size: number): Promise<number> {
    const store = await this.ensureReady();
    const values: relationalStore.ValuesBucket = {
      'file_path': filePath,
      'device_id': deviceId,
      'time': time,
      'size': size
    };
    return await store.insert('serial_log', values);
  }

  async listSerialLogs(limit: number): Promise<SerialLogRecord[]> {
    const store = await this.ensureReady();
    const predicates = new relationalStore.RdbPredicates('serial_log');
    predicates.orderByDesc('id');
    predicates.limitAs(limit);
    const rs = await store.query(predicates, ['id', 'file_path', 'device_id', 'time', 'size']);
    const list: SerialLogRecord[] = [];
    while (rs.goToNextRow()) {
      const item: SerialLogRecord = {
        id: rs.getLong(rs.getColumnIndex('id')),
        filePath: rs.getString(rs.getColumnIndex('file_path')),
        deviceId: rs.getLong(rs.getColumnIndex('device_id')),
        time: rs.getString(rs.getColumnIndex('time')),
        size: rs.getLong(rs.getColumnIndex('size'))
      };
      list.push(item);
    }
    rs.close();
    return list;
  }
}

export const appDb: AppDatabase = new AppDatabase();
