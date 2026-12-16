import { fileIo } from '@kit.CoreFileKit';
import { getAppContext } from './AppContext';

function ensureDir(path: string): void {
  if (!fileIo.accessSync(path)) {
    fileIo.mkdirSync(path);
  }
}

export function backupsDir(): string {
  const path = getAppContext().filesDir + '/backups';
  ensureDir(path);
  return path;
}

export function logsDir(): string {
  const path = getAppContext().filesDir + '/logs';
  ensureDir(path);
  return path;
}

export function exportsDir(): string {
  const path = getAppContext().filesDir + '/exports';
  ensureDir(path);
  return path;
}

export function safeStamp(): string {
  const d = new Date();
  const y = d.getFullYear().toString();
  const m = (d.getMonth() + 1).toString().padStart(2, '0');
  const day = d.getDate().toString().padStart(2, '0');
  const hh = d.getHours().toString().padStart(2, '0');
  const mm = d.getMinutes().toString().padStart(2, '0');
  const ss = d.getSeconds().toString().padStart(2, '0');
  return y + m + day + '-' + hh + mm + ss;
}

export function writeTextFile(dir: string, fileName: string, content: string): string {
  ensureDir(dir);
  const path = dir + '/' + fileName;
  const file: fileIo.File = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
  try {
    fileIo.writeSync(file.fd, content);
  } finally {
    fileIo.closeSync(file.fd);
  }
  return path;
}

export function readTextFile(path: string): string {
  if (!fileIo.accessSync(path)) {
    return '';
  }
  return fileIo.readTextSync(path);
}

export function deleteFile(path: string): void {
  if (fileIo.accessSync(path)) {
    fileIo.unlinkSync(path);
  }
}

export function fileSize(path: string): number {
  if (!fileIo.accessSync(path)) {
    return 0;
  }
  const stat = fileIo.statSync(path);
  return stat.size;
}

export function saveLogFile(prefix: string, content: string): string {
  const fileName = prefix + '-' + safeStamp() + '.log';
  return writeTextFile(logsDir(), fileName, content);
}
