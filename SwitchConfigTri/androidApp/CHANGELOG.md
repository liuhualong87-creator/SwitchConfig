# SwitchConfig Android 更新日志

版本号：`versionName`（语义版本）+ `versionCode`（构建号），见 `androidApp/build.gradle.kts`。

## 1.1.1（构建号 111）— 2026-12-16
Bug 修复 + 安全加固版本（版本同步）。

- 本轮三端代码评审未发现 Android 端需修复的缺陷：
  白名单校验、`buildSteps`、`matchDeviceModel`、`VrpParser` 与其余端一致且实现稳健。
- 仅同步版本号至 1.1.1（构建号 111），与 HarmonyOS / iOS 保持一致。

## 1.1.0（构建号 110）— 2026-12-14
- 初始可交付版本，详见仓库根目录 `SwitchConfig_DevDoc_V1.1.md`。
