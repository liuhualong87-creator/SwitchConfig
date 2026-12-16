import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { getAppContext } from '../common/AppContext';
import { exportsDir, safeStamp } from '../common/Files';
import { appDb } from '../common/Store';
import { t } from '../common/I18n';

const MAGIC: string = 'SCDB1:';
const IV_SIZE: number = 16;
const SALT: string = 'SwitchConfig-Offline-Backup';

function bytesOf(text: string): Uint8Array {
  const encoder = new util.TextEncoder();
  return encoder.encodeInto(text);
}

function textOf(bytes: Uint8Array): string {
  const decoder = new util.TextDecoder();
  return decoder.decodeToString(bytes);
}

function base64Of(bytes: Uint8Array): string {
  const helper = new util.Base64Helper();
  return helper.encodeToStringSync(bytes);
}

function bytesOfBase64(text: string): Uint8Array {
  const helper = new util.Base64Helper();
  return helper.decodeSync(text);
}

async function deriveKey(password: string): Promise<cryptoFramework.SymKey> {
  const md = cryptoFramework.createMd('SHA256');
  await md.update({ data: bytesOf(SALT + '|' + password) });
  const digest = await md.digest();
  const generator = cryptoFramework.createSymKeyGenerator('AES256');
  return await generator.convertKey({ data: digest.data });
}

function randomIv(): Uint8Array {
  const rand = cryptoFramework.createRandom();
  const blob = rand.generateRandomSync(IV_SIZE);
  return blob.data;
}

function concatBytes(a: Uint8Array, b: Uint8Array): Uint8Array {
  const out = new Uint8Array(a.length + b.length);
  out.set(a, 0);
  out.set(b, a.length);
  return out;
}

async function encryptBytes(plain: Uint8Array, password: string): Promise<Uint8Array> {
  const key = await deriveKey(password);
  const iv = randomIv();
  const cipher = cryptoFramework.createCipher('AES256|CBC|PKCS7');
  const params: cryptoFramework.IvParamsSpec = {
    algName: 'IvParamsSpec',
    iv: { data: iv }
  };
  await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, key, params);
  const output = await cipher.doFinal({ data: plain });
  return concatBytes(iv, output.data);
}

async function decryptBytes(payload: Uint8Array, password: string): Promise<Uint8Array> {
  const key = await deriveKey(password);
  const iv = payload.slice(0, IV_SIZE);
  const body = payload.slice(IV_SIZE);
  const cipher = cryptoFramework.createCipher('AES256|CBC|PKCS7');
  const params: cryptoFramework.IvParamsSpec = {
    algName: 'IvParamsSpec',
    iv: { data: iv }
  };
  await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, key, params);
  const output = await cipher.doFinal({ data: body });
  return output.data;
}

function readBytes(path: string): Uint8Array {
  const stat = fileIo.statSync(path);
  const buffer = new ArrayBuffer(stat.size);
  const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
  try {
    fileIo.readSync(file.fd, buffer);
  } finally {
    fileIo.closeSync(file);
  }
  return new Uint8Array(buffer);
}

function writeBytes(path: string, bytes: Uint8Array): void {
  const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
  try {
    fileIo.writeSync(file.fd, bytes.buffer);
  } finally {
    fileIo.closeSync(file);
  }
}

function dbDir(): string {
  const dir = getAppContext().databaseDir;
  return dir === undefined ? exportsDir() : dir;
}

function joinPath(dir: string, name: string): string {
  if (dir.endsWith('/')) {
    return dir + name;
  }
  return dir + '/' + name;
}

export async function exportDatabase(password: string): Promise<string> {
  const tempName = 'sc-export-' + safeStamp() + '.db';
  await appDb.backupDatabase(tempName);
  const tempPath = joinPath(dbDir(), tempName);
  const raw = readBytes(tempPath);
  try {
    fileIo.unlinkSync(tempPath);
  } catch (error) {
    console.error('remove temp backup failed');
  }
  const outPath = exportsDir() + '/scdb-' + safeStamp() + '.scdb';
  if (password.length > 0) {
    const encrypted = await encryptBytes(raw, password);
    writeBytes(outPath, bytesOf(MAGIC + base64Of(encrypted)));
  } else {
    writeBytes(outPath, raw);
  }
  const size = fileIo.statSync(outPath).size;
  await appDb.addDbBackupRecord(outPath, size);
  return outPath;
}

export async function importDatabase(path: string, password: string): Promise<void> {
  const raw = readBytes(path);
  let dbBytes: Uint8Array = raw;
  if (raw.length > MAGIC.length) {
    const head = textOf(raw.slice(0, MAGIC.length));
    if (head === MAGIC) {
      if (password.length === 0) {
        throw new Error(t('db.needPassword'));
      }
      const decoded = bytesOfBase64(textOf(raw.slice(MAGIC.length)));
      dbBytes = await decryptBytes(decoded, password);
    }
  }
  const restoreName = 'sc-restore-' + safeStamp() + '.db';
  const restorePath = joinPath(dbDir(), restoreName);
  writeBytes(restorePath, dbBytes);
  await appDb.restoreDatabase(restoreName);
}
