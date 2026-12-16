# SwitchConfig HarmonyOS 更新日志

版本号：`versionName`（语义版本）+ `versionCode`（构建号），见 `AppScope/app.json5` 与 `oh-package.json5`。

## 1.1.1（构建号 111）— 2026-12-16
Bug 修复 + 安全加固版本。

- **[P0] 模板渲染 `$` 注入修复**（`entry/src/main/ets/core/Templates.ets`）：
  `renderTemplate` 改用回调形式 `text.replace(regex, (): string => value)`，
  避免替换值中的 `$&`/`$1` 等被当作替换模式导致内容损坏。
- **[P0] BLE MTU 协商 + 动态分片**（`entry/src/main/ets/core/BleService.ets`）：
  新增 `negotiateMtu()`，连接后 `setBLEMtu(517)` 并按实际生效值计算分片（钳制 20–180 字节），
  替换固定 120 字节硬编码，解决大回显丢包与吞吐低下。
- **[P1] 系统行密钥脱敏**（`entry/src/main/ets/core/CommandEngine.ets`）：
  `systemLine` 统一经 `maskSecrets()` 处理，避免密码/密钥明文入日志。
- **[P1] 登录防爆破锁定**（`entry/src/main/ets/core/CommandEngine.ets`）：
  连续失败计数（上限 3），超限锁定并拒绝后续登录/下发；`connect()` 成功后重置；状态同步 AppStorage。
- **[P2] 双向认证提示清理**（`entry/src/main/ets/core/CommandEngine.ets`）：
  `onData` 恢复正常提示符时清除 authPrompt，与 Android 对齐。
- **[P2] 登录态守卫**（`entry/src/main/ets/core/CommandEngine.ets`）：
  `runCommand`/`runSteps` 未登录或锁定态直接返回失败。
- **[P2] BLE 写串行化**（`entry/src/main/ets/core/BleService.ets`）：
  `write()` 经 `writeQueue` Promise 链串行写入，每片前复检连接状态。
- **[P2] 并发连接守卫**（`entry/src/main/ets/core/BleService.ets`）：
  新增 `connecting` 标志，重复连接抛 `BLE_CONNECT_BUSY`；连接前 `stopScan()`；断开时重置状态。
- **[附加] 连接期自动重连抑制**（`entry/src/main/ets/core/CommandEngine.ets`）：
  `ConsoleSession` 新增 `connecting` 标志，连接中不触发 `tryAutoReconnect()`。

## 1.1.0（构建号 110）— 2026-12-14
- 初始可交付版本，详见仓库根目录 `SwitchConfig_DevDoc_V1.1.md`。
