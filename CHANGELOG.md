# SwitchConfig 更新日志（CHANGELOG）

本文件记录 SwitchConfig 三端客户端（HarmonyOS / Android / iOS）的版本演进。
版本号规则：`versionName`（语义版本，如 `1.1.1`）+ `versionCode`（构建号，如 `111`）。

> 说明：三端共享同一业务核心与命令协议，版本号保持同步递增。
> 各平台专属的更新说明同时写入各自工程目录下的 `CHANGELOG.md`。

---

## 1.1.1（构建号 111）— 2026-12-16

本次为 **Bug 修复 + 安全加固** 版本，聚焦蓝牙透传稳定性、命令下发安全与登录防爆破。
Android 端本轮未发现需修复的问题（实现最稳健），仅同步版本号。

### HarmonyOS（ArkTS/ETS）
- **[P0] 模板渲染 `$` 注入修复**（`core/Templates.ets`）：`renderTemplate` 原用 `text.replace(regex, value)`，
  当替换值含 `$&`、`$1` 等特殊序列时会被当作替换模式导致内容损坏；改为回调形式
  `text.replace(regex, (): string => value)`，使替换值按字面量写入。
- **[P0] BLE MTU 协商 + 分片**（`core/BleService.ets`）：新增 `negotiateMtu()`，连接后调用
  `setBLEMtu(517)` 并按实际生效值动态计算分片大小（`negotiatedMtu-3`，钳制在 20–180 字节），
  替换原先固定 120 字节硬编码，解决大回显丢包与吞吐低下。
- **[P1] 系统行密钥脱敏**（`core/CommandEngine.ets`）：`systemLine` 输出统一经 `maskSecrets()` 处理，
  避免密码/密钥明文出现在日志区。
- **[P1] 登录防爆破锁定**（`core/CommandEngine.ets`）：新增连续失败计数（`MAX_LOGIN_FAILURES=3`），
  超限后锁定并拒绝后续登录/下发；`connect()` 成功后重置计数；状态同步到 AppStorage。
- **[P2] 双向认证提示清理**（`core/CommandEngine.ets`）：`onData` 恢复正常提示符时清除 authPrompt，
  与 Android 行为对齐。
- **[P2] 登录态守卫**（`core/CommandEngine.ets`）：`runCommand`/`runSteps` 在未登录或锁定态直接返回失败，
  避免未认证下发。
- **[P2] BLE 写串行化**（`core/BleService.ets`）：`write()` 通过 `writeQueue` Promise 链串行写入，
  每片写入前复检连接状态，避免并发写乱序。
- **[P2] 并发连接守卫**（`core/BleService.ets`）：新增 `connecting` 标志，连接进行中重复连接抛
  `BLE_CONNECT_BUSY`；连接前 `stopScan()`；断开时重置 `connecting`/`negotiatedMtu`。
- **[附加] 连接期自动重连抑制**（`core/CommandEngine.ets`）：`ConsoleSession` 新增 `connecting` 标志，
  正在（重）连接时不触发 `tryAutoReconnect()`，避免连接抖动期重复重连。

### Android（Kotlin/Compose）
- 本轮评审未发现需修复的缺陷（白名单、buildSteps、matchDeviceModel、VrpParser 与其余端一致且稳健）。
- 仅同步版本号至 1.1.1（构建号 111）。

### iOS（Swift/SwiftUI）
- **[P1] 系统行密钥脱敏**（`ConsoleSession.swift`）：`systemLine` 输出经 `Vrp.shared.maskSecrets(text:)` 处理。
- **[P3] 后台观察者生命周期**（`BleCentral.swift`）：`activate()` 保存观察者句柄，新增 `deactivate()`
  移除观察者并释放 central，避免重复注册与泄漏。
- **[P3] BLE 写串行化**（`BleCentral.swift`）：`write()` 通过 `writeQueue` Task 链串行写入，
  每片写入前复检连接状态，避免并发写乱序。

---

## 1.1.0（构建号 110）— 2026-12-14

- KMP 共享业务核心 + 三端原生 UI 架构落地。
- BLE 蓝牙串口（Nordic UART Service / GATT 透传）主链路。
- VLAN / VLANIF / SSH 安全基线 / 模板下发 / 配置备份 / 自动校验 / 多语言 / MCP AI 对接。
- 详见 `SwitchConfig_DevDoc_V1.1.md` 修订记录（R-01 ~ R-16）。
