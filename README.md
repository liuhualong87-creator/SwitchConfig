<div align="center">

# SwitchConfig

**交换机开局运维工具（蓝牙串口版）** · **Switch Config — BLE Serial Console Tool for Network Switches** · **Outil de configuration d'interrupteurs (Console série BLE)**

[中文](#中文) · [English](#english) · [Français](#français)

</div>

---

<a name="中文"></a>
## 中文

现场口袋型交换机开局运维 App，支持 **HarmonyOS / Android / iOS** 三端。
主通道为 **BLE 蓝牙串口（Console）**，辅助通道为 USB 串口（仅 Android）与内网 SSH。
用于华为 VRP5 / VRP8 接入、汇聚交换机（S5700、S5735、S5755 等）的初始化开局：
管理 VLAN、端口 Access/Trunk、VLANIF、STelnet/SSH、AAA/VTY 安全基线、配置备份、
下发后自动校验、巡检报告导出，以及 MCP AI 辅助排障。支持中文 / English / Français 三语。

### 目录结构

| 目录 | 平台 | 技术栈 |
| --- | --- | --- |
| `SwitchConfigHarmony/` | HarmonyOS | ArkTS / ETS |
| `SwitchConfigTri/androidApp/` | Android | Kotlin / Jetpack Compose |
| `SwitchConfigTri/iosApp/` | iOS | Swift / SwiftUI |
| `SwitchConfigTri/shared-core/` | 共享业务核心 | Kotlin Multiplatform（KMP） |

- 详细设计与修订记录见 [`SwitchConfig_DevDoc_V1.1.md`](./SwitchConfig_DevDoc_V1.1.md)。
- 版本演进与各端维护内容见 [`CHANGELOG.md`](./CHANGELOG.md)（各端子工程内亦有独立 `CHANGELOG.md`）。

### 版本

当前版本 **1.1.1**（构建号 111）。

### 安全说明

- 签名库（`*.jks` / `*.keystore`）与签名配置（`keystore.properties`）、
  本机 SDK 路径（`local.properties`）均已通过 `.gitignore` 排除，**不会提交到仓库**。
- 如需本地打包 Android release，请自行在 `SwitchConfigTri/` 下创建 `keystore.properties`
  与对应签名库（参见 `androidApp/build.gradle.kts` 中的读取逻辑）。

---

<a name="english"></a>
## English

A pocket-sized on-site switch provisioning and operations app for **HarmonyOS / Android / iOS**.
The primary channel is the **BLE Bluetooth serial console**; secondary channels are USB serial
(Android only) and LAN SSH. It is used to initialize Huawei VRP5 / VRP8 access and aggregation
switches (S5700, S5735, S5755, etc.): management VLAN, port Access/Trunk, VLANIF, STelnet/SSH,
AAA/VTY security baselines, configuration backup, automatic post-deployment validation,
inspection report export, and MCP AI-assisted troubleshooting. Available in Chinese / English / French.

### Project layout

| Directory | Platform | Stack |
| --- | --- | --- |
| `SwitchConfigHarmony/` | HarmonyOS | ArkTS / ETS |
| `SwitchConfigTri/androidApp/` | Android | Kotlin / Jetpack Compose |
| `SwitchConfigTri/iosApp/` | iOS | Swift / SwiftUI |
| `SwitchConfigTri/shared-core/` | Shared business core | Kotlin Multiplatform (KMP) |

- See [`SwitchConfig_DevDoc_V1.1.md`](./SwitchConfig_DevDoc_V1.1.md) for the detailed design and revision history.
- See [`CHANGELOG.md`](./CHANGELOG.md) for version history and per-platform maintenance notes (each sub-project also has its own `CHANGELOG.md`).

### Version

Current version **1.1.1** (build 111).

### Security notes

- Signing keystores (`*.jks` / `*.keystore`), signing config (`keystore.properties`), and the
  local SDK path (`local.properties`) are excluded via `.gitignore` and are **not committed**.
- To build an Android release locally, create `keystore.properties` and the matching keystore
  under `SwitchConfigTri/` yourself (see the loading logic in `androidApp/build.gradle.kts`).

---

<a name="français"></a>
## Français

Une application de poche pour la mise en service et l'exploitation d'interrupteurs sur site,
compatible **HarmonyOS / Android / iOS**. Le canal principal est la **console série Bluetooth (BLE)** ;
les canaux secondaires sont le série USB (Android uniquement) et le SSH en réseau local. Elle sert à
initialiser les interrupteurs d'accès et d'agrégation Huawei VRP5 / VRP8 (S5700, S5735, S5755, etc.) :
VLAN de gestion, ports Access/Trunk, VLANIF, STelnet/SSH, bases de sécurité AAA/VTY, sauvegarde de
configuration, validation automatique après déploiement, export de rapports d'inspection et assistance
au dépannage par IA MCP. Disponible en chinois / anglais / français.

### Structure du projet

| Répertoire | Plateforme | Stack |
| --- | --- | --- |
| `SwitchConfigHarmony/` | HarmonyOS | ArkTS / ETS |
| `SwitchConfigTri/androidApp/` | Android | Kotlin / Jetpack Compose |
| `SwitchConfigTri/iosApp/` | iOS | Swift / SwiftUI |
| `SwitchConfigTri/shared-core/` | Noyau métier partagé | Kotlin Multiplatform (KMP) |

- Voir [`SwitchConfig_DevDoc_V1.1.md`](./SwitchConfig_DevDoc_V1.1.md) pour la conception détaillée et l'historique des révisions.
- Voir [`CHANGELOG.md`](./CHANGELOG.md) pour l'historique des versions et les notes de maintenance par plateforme (chaque sous-projet possède également son propre `CHANGELOG.md`).

### Version

Version actuelle **1.1.1** (build 111).

### Notes de sécurité

- Les keystores de signature (`*.jks` / `*.keystore`), la configuration de signature
  (`keystore.properties`) et le chemin du SDK local (`local.properties`) sont exclus via `.gitignore`
  et ne sont **pas commités**.
- Pour compiler une version Android en local, créez vous-même `keystore.properties` et le keystore
  correspondant sous `SwitchConfigTri/` (voir la logique de chargement dans `androidApp/build.gradle.kts`).

---

## 许可证 / License / Licence

本项目基于 **MIT License** 开源，详见 [`LICENSE`](./LICENSE)。
Released under the **MIT License**. See [`LICENSE`](./LICENSE).
Ce projet est sous licence **MIT**. Voir [`LICENSE`](./LICENSE).
