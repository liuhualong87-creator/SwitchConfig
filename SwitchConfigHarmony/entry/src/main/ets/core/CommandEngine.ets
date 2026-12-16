import { bleTransport, TransportListener } from './BleService';
import { checkCommand, WhitelistResult } from './Whitelist';
import { maskSecrets } from './Templates';
import {
  CommandStep, CommandResult, TaskProgress
} from '../common/Models';
import {
  hasPromptAtEnd, hasMoreMarker, countMoreMarkers, looksLikeAuthPrompt, authKind,
  stripAnsi, normalizeNewlines, detectVrpError, vrpErrorSummary, lastNonEmptyLine
} from './VrpParser';

const MAX_LOG: number = 400000;
const KEEP_LOG: number = 260000;

function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve: (value: void) => void) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

export interface SessionListener {
  onLog: (text: string) => void;
  onStateChange: (state: string) => void;
  onPaging: (pages: number) => void;
}

export class ConsoleSession implements TransportListener {
  private listener: SessionListener | null = null;
  private rawLog: string = '';
  private buffer: string = '';
  private connected: boolean = false;
  private busy: boolean = false;
  private taskActive: boolean = false;
  private stopped: boolean = false;
  private pagingCount: number = 0;
  private handledMore: number = 0;
  private deviceName: string = '';
  private deviceId: string = '';
  private continueResolver: (() => void) | null = null;
  private expectScanPos: number = 0;
  private lastOutput: string = '';
  private keepaliveTimer: number = -1;
  private intentionalClose: boolean = false;
  private reconnecting: boolean = false;
  private connecting: boolean = false;
  private lastUser: string = '';
  private lastPass: string = '';
  private loginFailures: number = 0;
  private static readonly MAX_LOGIN_FAILURES: number = 3;

  constructor() {
    bleTransport.setListener(this);
    AppStorage.setOrCreate<boolean>('bleConnected', false);
    AppStorage.setOrCreate<string>('bleDeviceName', '');
    AppStorage.setOrCreate<string>('bleDeviceId', '');
    AppStorage.setOrCreate<string>('authPrompt', '');
    AppStorage.setOrCreate<number>('pagingCount', 0);
    AppStorage.setOrCreate<string>('sessionState', 'idle');
    AppStorage.setOrCreate<number>('loginFailures', 0);
    AppStorage.setOrCreate<boolean>('loginLocked', false);
  }

  setListener(listener: SessionListener): void {
    this.listener = listener;
  }

  clearListener(): void {
    this.listener = null;
  }

  getRawLog(): string {
    return this.rawLog;
  }

  clearLog(): void {
    this.rawLog = '';
    if (this.listener !== null) {
      this.listener.onLog('');
    }
  }

  isConnected(): boolean {
    return this.connected;
  }

  isBusy(): boolean {
    return this.busy || this.taskActive;
  }

  getDeviceName(): string {
    return this.deviceName;
  }

  getDeviceId(): string {
    return this.deviceId;
  }

  getLastOutput(): string {
    return this.lastOutput;
  }

  isLoginLocked(): boolean {
    return this.loginFailures >= ConsoleSession.MAX_LOGIN_FAILURES;
  }

  getLoginFailures(): number {
    return this.loginFailures;
  }

  resetLoginLock(): void {
    this.loginFailures = 0;
    AppStorage.setOrCreate<number>('loginFailures', 0);
    AppStorage.setOrCreate<boolean>('loginLocked', false);
  }

  onData(text: string): void {
    this.buffer += text;
    this.appendLog(text);
    if (this.buffer.length > 30000 && !this.busy) {
      this.buffer = this.buffer.substring(this.buffer.length - 8000);
    }
    const tail = this.buffer.substring(Math.max(0, this.buffer.length - 240));
    // Two-way auth-prompt tracking: clear the prompt once the device returns
    // to a normal shell prompt, otherwise set it when an auth prompt appears.
    // Without the clear branch the prompt could stay stale after a manual
    // navigation or a re-prompt that never went through login().
    if (hasPromptAtEnd(tail)) {
      const current = AppStorage.get<string>('authPrompt');
      if (current !== undefined && current.length > 0 && looksLikeAuthPrompt(tail) === false) {
        AppStorage.setOrCreate<string>('authPrompt', '');
      }
    } else if (looksLikeAuthPrompt(tail)) {
      const kind = authKind(tail);
      if (kind.length > 0) {
        const current = AppStorage.get<string>('authPrompt');
        if (current === undefined || current !== kind) {
          AppStorage.setOrCreate<string>('authPrompt', kind);
        }
      }
    }
  }

  onConnectionChange(connected: boolean, name: string): void {
    this.connected = connected;
    AppStorage.setOrCreate<boolean>('bleConnected', connected);
    if (connected) {
      AppStorage.setOrCreate<string>('bleDeviceName', name);
      this.deviceName = name;
      this.appendLog('\n[BLE] connected: ' + name + '\n');
      if (this.listener !== null) {
        this.listener.onStateChange('connected');
      }
    } else {
      this.appendLog('\n[BLE] disconnected\n');
      AppStorage.setOrCreate<boolean>('modelDetected', false);
      this.stopKeepalive();
      if (this.listener !== null) {
        this.listener.onStateChange('disconnected');
      }
      if (!this.intentionalClose && !this.reconnecting && !this.connecting) {
        this.tryAutoReconnect();
      }
    }
  }

  private async tryAutoReconnect(): Promise<void> {
    const enabled = AppStorage.get<boolean>('autoReconnect');
    if (enabled !== true || this.deviceId.length === 0) {
      return;
    }
    this.reconnecting = true;
    const attemptsRaw = AppStorage.get<number>('reconnectAttempts');
    const attempts = attemptsRaw === undefined ? 3 : attemptsRaw;
    const intervalRaw = AppStorage.get<number>('reconnectIntervalMs');
    const interval = intervalRaw === undefined ? 3000 : intervalRaw;
    for (let i = 0; i < attempts; i++) {
      if (this.intentionalClose) {
        this.reconnecting = false;
        return;
      }
      this.systemLine('Auto reconnect ' + (i + 1).toString() + '/' + attempts.toString());
      await delay(interval);
      try {
        await bleTransport.connect(this.deviceId, this.deviceName);
        this.connected = true;
        AppStorage.setOrCreate<boolean>('bleConnected', true);
        this.systemLine('Auto reconnect success');
        this.scheduleKeepalive();
        if (this.listener !== null) {
          this.listener.onStateChange('connected');
        }
        await delay(600);
        const auth = AppStorage.get<string>('authPrompt');
        if (auth !== undefined && auth.length > 0 && this.lastPass.length > 0) {
          this.systemLine('Auto login after reconnect');
          await this.login(this.lastUser, this.lastPass, auth);
        }
        this.reconnecting = false;
        return;
      } catch (error) {
        this.connected = false;
      }
    }
    this.systemLine('Auto reconnect failed');
    this.reconnecting = false;
  }

  private scheduleKeepalive(): void {
    const enabled = AppStorage.get<boolean>('keepaliveEnabled');
    if (enabled !== true || !this.connected) {
      return;
    }
    this.stopKeepalive();
    const intervalRaw = AppStorage.get<number>('keepaliveIntervalMs');
    const interval = intervalRaw === undefined ? 60000 : intervalRaw;
    this.keepaliveTimer = setTimeout(() => {
      this.keepaliveTick();
    }, interval);
  }

  private keepaliveTick(): void {
    this.keepaliveTimer = -1;
    const enabled = AppStorage.get<boolean>('keepaliveEnabled');
    if (enabled !== true || !this.connected) {
      return;
    }
    if (this.isBusy()) {
      this.scheduleKeepalive();
      return;
    }
    this.busy = true;
    const step: CommandStep = {
      command: 'display clock', expects: [], timeoutMs: 5000, note: 'keepalive'
    };
    this.performStep(step).then(() => {
      this.busy = false;
      this.scheduleKeepalive();
    }).catch(() => {
      this.busy = false;
      this.scheduleKeepalive();
    });
  }

  private stopKeepalive(): void {
    if (this.keepaliveTimer >= 0) {
      clearTimeout(this.keepaliveTimer);
      this.keepaliveTimer = -1;
    }
  }

  private appendLog(text: string): void {
    if (text.length === 0) {
      return;
    }
    this.rawLog += text;
    if (this.rawLog.length > MAX_LOG) {
      this.rawLog = this.rawLog.substring(this.rawLog.length - KEEP_LOG);
    }
    if (this.listener !== null) {
      this.listener.onLog(text);
    }
  }

  private systemLine(text: string): void {
    // Mask secrets centrally so any system message (including expect-send
    // content that may carry a password) never leaks plaintext into the log.
    this.appendLog('\n[' + maskSecrets(text) + ']\n');
  }

  async connect(deviceId: string, deviceName: string): Promise<void> {
    this.deviceId = deviceId;
    this.deviceName = deviceName;
    this.rawLog = '';
    this.buffer = '';
    this.intentionalClose = false;
    this.reconnecting = false;
    // Suppress auto-reconnect while we are (re)connecting: bleTransport.connect()
    // internally calls disconnect(), which fires onConnectionChange(false) and
    // would otherwise kick off a competing auto-reconnect loop.
    this.connecting = true;
    this.resetLoginLock();
    try {
      await bleTransport.connect(deviceId, deviceName);
    } finally {
      this.connecting = false;
    }
    this.connected = true;
    AppStorage.setOrCreate<boolean>('bleConnected', true);
    AppStorage.setOrCreate<string>('bleDeviceName', deviceName);
    AppStorage.setOrCreate<string>('bleDeviceId', deviceId);
    AppStorage.setOrCreate<string>('authPrompt', '');
    this.systemLine('Connected ' + deviceName);
    try {
      await bleTransport.write('\r');
    } catch (error) {
      this.systemLine('Wake failed');
    }
    await delay(1500);
    this.scheduleKeepalive();
  }

  async reconnect(): Promise<boolean> {
    if (this.deviceId.length === 0) {
      return false;
    }
    try {
      await this.connect(this.deviceId, this.deviceName);
      this.systemLine('Reconnected. Verify state with display current-configuration');
      return true;
    } catch (error) {
      this.systemLine('Reconnect failed');
      return false;
    }
  }

  async disconnect(): Promise<void> {
    this.intentionalClose = true;
    this.stopKeepalive();
    await bleTransport.disconnect();
    this.connected = false;
    AppStorage.setOrCreate<boolean>('bleConnected', false);
    AppStorage.setOrCreate<boolean>('modelDetected', false);
  }

  private async sendText(text: string): Promise<void> {
    await bleTransport.write(text);
  }

  async login(username: string, password: string, kind: string): Promise<boolean> {
    if (this.isLoginLocked()) {
      this.systemLine('Login locked after repeated failures');
      return false;
    }
    if (password.length === 0) {
      return false;
    }
    if (kind === 'aaa' && username.length === 0) {
      return false;
    }
    this.systemLine('Login (' + kind + ')');
    try {
      if (kind === 'aaa') {
        await this.sendText(username + '\r');
        for (let i = 0; i < 10; i++) {
          await delay(250);
          const mid = this.buffer.substring(Math.max(0, this.buffer.length - 160)).toLowerCase();
          if (mid.indexOf('password:') >= 0) {
            break;
          }
        }
        await this.sendText(password + '\r');
      } else {
        await this.sendText(password + '\r');
      }
      await delay(1600);
      const tail = this.buffer.substring(Math.max(0, this.buffer.length - 200));
      if (hasPromptAtEnd(this.buffer)) {
        AppStorage.setOrCreate<string>('authPrompt', '');
        this.lastUser = username;
        this.lastPass = password;
        this.loginFailures = 0;
        AppStorage.setOrCreate<number>('loginFailures', 0);
        AppStorage.setOrCreate<boolean>('loginLocked', false);
        this.systemLine('Login submitted');
        return true;
      }
      if (looksLikeAuthPrompt(tail)) {
        AppStorage.setOrCreate<string>('authPrompt', authKind(tail));
        this.loginFailures = this.loginFailures + 1;
        AppStorage.setOrCreate<number>('loginFailures', this.loginFailures);
        if (this.isLoginLocked()) {
          AppStorage.setOrCreate<boolean>('loginLocked', true);
        }
        this.systemLine('Login failed (' + this.loginFailures.toString() + '/' +
          ConsoleSession.MAX_LOGIN_FAILURES.toString() + ')');
        return false;
      }
      AppStorage.setOrCreate<string>('authPrompt', '');
      this.lastUser = username;
      this.lastPass = password;
      this.loginFailures = 0;
      AppStorage.setOrCreate<number>('loginFailures', 0);
      AppStorage.setOrCreate<boolean>('loginLocked', false);
      this.systemLine('Login submitted');
      return true;
    } catch (error) {
      this.loginFailures = this.loginFailures + 1;
      AppStorage.setOrCreate<number>('loginFailures', this.loginFailures);
      if (this.isLoginLocked()) {
        AppStorage.setOrCreate<boolean>('loginLocked', true);
      }
      return false;
    }
  }

  private whitelistGate(command: string): CommandResult | null {
    const expert = AppStorage.get<boolean>('expertMode');
    const isExpert = expert === true;
    const check: WhitelistResult = checkCommand(command, isExpert);
    if (check.allowed) {
      return null;
    }
    const failure: CommandResult = {
      command: command,
      success: false,
      output: '',
      elapsedMs: 0,
      pages: 0,
      error: 'whitelist'
    };
    this.systemLine('Blocked by whitelist: ' + command);
    return failure;
  }

  async runCommand(command: string, timeoutMs: number): Promise<CommandResult> {
    const cmd = command.trim();
    if (cmd.length === 0) {
      return this.failureResult(cmd, 'empty', 0);
    }
    if (!this.connected) {
      return this.failureResult(cmd, 'notConnected', 0);
    }
    if (this.isLoginLocked()) {
      return this.failureResult(cmd, 'login', 0);
    }
    const auth = AppStorage.get<string>('authPrompt');
    if (auth !== undefined && auth.length > 0) {
      return this.failureResult(cmd, 'login', 0);
    }
    if (this.isBusy()) {
      return this.failureResult(cmd, 'busy', 0);
    }
    const gate = this.whitelistGate(cmd);
    if (gate !== null) {
      return gate;
    }
    this.busy = true;
    this.stopped = false;
    AppStorage.setOrCreate<string>('sessionState', 'running');
    const step: CommandStep = {
      command: cmd,
      expects: [],
      timeoutMs: timeoutMs,
      note: ''
    };
    try {
      const result = await this.performStep(step);
      return result;
    } finally {
      this.busy = false;
      AppStorage.setOrCreate<string>('sessionState', 'idle');
    }
  }

  private async softReturn(): Promise<void> {
    if (!this.connected) {
      return;
    }
    const prompt = lastNonEmptyLine(this.buffer);
    if (prompt.length === 0 || prompt.charAt(0) !== '[') {
      return;
    }
    this.buffer = '';
    try {
      await this.sendText('return\r\n');
    } catch (error) {
      return;
    }
    const deadline = Date.now() + 1500;
    while (Date.now() < deadline) {
      if (hasPromptAtEnd(this.buffer)) {
        return;
      }
      await delay(80);
    }
  }

  async runSteps(steps: CommandStep[], onProgress: (progress: TaskProgress) => void,
    stepMode: boolean): Promise<CommandResult[]> {
    const results: CommandResult[] = [];
    if (this.isBusy()) {
      const busy = this.failureResult('', 'busy', 0);
      return [busy];
    }
    if (!this.connected) {
      const off = this.failureResult('', 'notConnected', 0);
      return [off];
    }
    if (this.isLoginLocked()) {
      const locked = this.failureResult('', 'login', 0);
      return [locked];
    }
    const auth = AppStorage.get<string>('authPrompt');
    if (auth !== undefined && auth.length > 0) {
      const needLogin = this.failureResult('', 'login', 0);
      return [needLogin];
    }
    this.taskActive = true;
    this.busy = true;
    this.stopped = false;
    AppStorage.setOrCreate<string>('sessionState', 'running');
    let aborted = false;
    try {
      if (steps.length > 0 && steps[0].command === 'system-view') {
        await this.softReturn();
      }
      for (let i = 0; i < steps.length; i++) {
        if (this.stopped) {
          aborted = true;
          break;
        }
        const step = steps[i];
        const running: TaskProgress = {
          index: i, total: steps.length, command: step.command, state: 'running', detail: ''
        };
        onProgress(running);
        const gate = this.whitelistGate(step.command);
        let result: CommandResult;
        if (gate !== null) {
          result = gate;
        } else {
          result = await this.performStep(step);
        }
        results.push(result);
        const state = result.success ? 'success' : 'failed';
        const detail = result.success ? '' : result.error;
        const finished: TaskProgress = {
          index: i, total: steps.length, command: step.command, state: state, detail: detail
        };
        onProgress(finished);
        if (!result.success) {
          aborted = true;
          break;
        }
        if (stepMode && i < steps.length - 1) {
          const paused: TaskProgress = {
            index: i, total: steps.length, command: '', state: 'paused', detail: ''
          };
          onProgress(paused);
          await this.waitForContinue();
          if (this.stopped) {
            aborted = true;
            break;
          }
        }
      }
    } finally {
      this.taskActive = false;
      this.busy = false;
      this.continueResolver = null;
      AppStorage.setOrCreate<string>('sessionState', aborted ? 'stopped' : 'idle');
    }
    return results;
  }

  private waitForContinue(): Promise<void> {
    return new Promise<void>((resolve: (value: void) => void) => {
      this.continueResolver = () => {
        resolve();
      };
    });
  }

  continueTask(): void {
    if (this.continueResolver !== null) {
      const resolver = this.continueResolver;
      this.continueResolver = null;
      resolver();
    }
  }

  requestStop(): void {
    this.stopped = true;
    this.continueTask();
  }

  private failureResult(command: string, error: string, elapsed: number): CommandResult {
    const result: CommandResult = {
      command: command,
      success: false,
      output: '',
      elapsedMs: elapsed,
      pages: 0,
      error: error
    };
    return result;
  }

  private async performStep(step: CommandStep): Promise<CommandResult> {
    const start = Date.now();
    this.buffer = '';
    this.handledMore = 0;
    this.pagingCount = 0;
    this.expectScanPos = 0;
    AppStorage.setOrCreate<number>('pagingCount', 0);
    const expert = AppStorage.get<boolean>('expertMode');
    if (expert === true) {
      this.systemLine('Expert: ' + maskSecrets(step.command));
    } else {
      this.systemLine('$ ' + maskSecrets(step.command));
    }
    try {
      await this.sendText(step.command + '\r\n');
    } catch (error) {
      return this.failureResult(step.command, 'write', Date.now() - start);
    }
    const deadline = start + step.timeoutMs;
    if (step.expects.length > 0) {
      for (let i = 0; i < step.expects.length; i++) {
        const outcome = await this.waitForExpect(step.expects[i].match, step.expects[i].send, deadline);
        if (outcome === 'timeout') {
          return this.failureResult(step.command, 'timeout', Date.now() - start);
        }
        if (outcome === 'stopped') {
          return this.failureResult(step.command, 'stopped', Date.now() - start);
        }
        if (outcome === 'disconnected') {
          return this.failureResult(step.command, 'notConnected', Date.now() - start);
        }
        if (outcome === 'login') {
          return this.failureResult(step.command, 'login', Date.now() - start);
        }
        if (outcome === 'done') {
          const doneResult: CommandResult = {
            command: step.command,
            success: true,
            output: this.buffer,
            elapsedMs: Date.now() - start,
            pages: this.pagingCount,
            error: ''
          };
          this.lastOutput = this.buffer;
          const doneSummary = vrpErrorSummary(this.buffer);
          if (doneSummary.length > 0) {
            doneResult.success = false;
            doneResult.error = 'vrpError: ' + doneSummary;
          }
          return doneResult;
        }
      }
    }
    const promptOutcome = await this.waitForPrompt(deadline);
    if (promptOutcome === 'ok') {
      const result: CommandResult = {
        command: step.command,
        success: true,
        output: this.buffer,
        elapsedMs: Date.now() - start,
        pages: this.pagingCount,
        error: ''
      };
      this.lastOutput = this.buffer;
      const summary = vrpErrorSummary(this.buffer);
      if (summary.length > 0) {
        result.success = false;
        result.error = 'vrpError: ' + summary;
      }
      return result;
    }
    return this.failureResult(step.command, promptOutcome, Date.now() - start);
  }

  private async waitForPrompt(deadline: number): Promise<string> {
    while (Date.now() < deadline) {
      if (this.stopped) {
        return 'stopped';
      }
      if (!this.connected) {
        return 'notConnected';
      }
      const auth = AppStorage.get<string>('authPrompt');
      if (auth !== undefined && auth.length > 0) {
        return 'login';
      }
      await this.handlePaging();
      if (hasPromptAtEnd(this.buffer)) {
        return 'ok';
      }
      await delay(80);
    }
    return 'timeout';
  }

  private async waitForExpect(pattern: string, send: string, deadline: number): Promise<string> {
    let regex: RegExp | null = null;
    try {
      regex = new RegExp(pattern, 'i');
    } catch (error) {
      regex = null;
    }
    while (Date.now() < deadline) {
      if (this.stopped) {
        return 'stopped';
      }
      if (!this.connected) {
        return 'disconnected';
      }
      const auth = AppStorage.get<string>('authPrompt');
      if (auth !== undefined && auth.length > 0) {
        return 'login';
      }
      await this.handlePaging();
      const tail = this.buffer.substring(this.expectScanPos);
      let matched = false;
      if (regex !== null) {
        matched = regex.test(tail);
      } else {
        matched = tail.toLowerCase().indexOf(pattern.toLowerCase()) >= 0;
      }
      if (matched) {
        this.expectScanPos = this.buffer.length;
        if (send.length > 0) {
          this.systemLine('expect matched, input: ' + send.trim());
          try {
            await this.sendText(send);
          } catch (error) {
            return 'disconnected';
          }
          await delay(250);
        }
        return 'matched';
      }
      if (hasPromptAtEnd(this.buffer)) {
        return 'done';
      }
      await delay(80);
    }
    return 'timeout';
  }

  private async handlePaging(): Promise<void> {
    if (!hasMoreMarker(this.buffer)) {
      return;
    }
    const seen = countMoreMarkers(this.buffer);
    if (seen <= this.handledMore) {
      return;
    }
    this.handledMore = seen;
    this.pagingCount++;
    AppStorage.setOrCreate<number>('pagingCount', this.pagingCount);
    if (this.listener !== null) {
      this.listener.onPaging(this.pagingCount);
    }
    try {
      await this.sendText(' ');
    } catch (error) {
      return;
    }
    await delay(120);
  }

  stripForDisplay(raw: string): string {
    return normalizeNewlines(stripAnsi(raw));
  }
}

export const consoleSession: ConsoleSession = new ConsoleSession();
