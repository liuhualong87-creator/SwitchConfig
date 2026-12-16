# SwitchConfig iOS 更新日志

版本号：`MARKETING_VERSION`（语义版本）+ `CURRENT_PROJECT_VERSION`（构建号），
见 `project.yml`、`SwitchConfig/Info.plist` 与 `SwitchConfig.xcodeproj/project.pbxproj`。

## 1.1.1（构建号 111）— 2026-12-16
Bug 修复 + 安全加固版本。

- **[P1] 系统行密钥脱敏**（`SwitchConfig/ConsoleSession.swift`）：
  `systemLine` 输出经 `Vrp.shared.maskSecrets(text:)` 处理，避免密码/密钥明文入日志。
- **[P3] 后台观察者生命周期**（`SwitchConfig/BleCentral.swift`）：
  `activate()` 保存观察者句柄，新增 `deactivate()` 移除观察者并释放 central，
  避免重复注册与内存泄漏。
- **[P3] BLE 写串行化**（`SwitchConfig/BleCentral.swift`）：
  `write()` 经 `writeQueue` Task 链串行写入，每片前复检连接状态，避免并发写乱序。

## 1.1.0（构建号 110）— 2026-12-14
- 初始可交付版本，详见仓库根目录 `SwitchConfig_DevDoc_V1.1.md`。
