# SwitchConfig 交换机开局运维工具（蓝牙串口版）

## 可交付开发文档

| 项目 | 内容 |
| --- | --- |
| 产品名称 | SwitchConfig 交换机开局工具（蓝牙串口版） |
| 版本 | **V1.1（可交付版）** |
| 日期 | 2026-12-14 |
| 目标平台 | Android + iOS 双端 |
| 主连接方式 | BLE 蓝牙串口（Nordic UART Service / GATT 透传） |
| 备选连接 | USB 串口（仅 Android）、内网 SSH |
| 核心业务 | VLAN / VLANIF / SSH 安全基线 / 模板下发 / 配置备份 / 自动校验 / 多语言 / MCP AI 对接 |
| 目标设备 | 华为 VRP5 / VRP8 接入与汇聚交换机（S5700、S5735、S5755 等） |
| 目标用户 | 海外弱电现场工程师（多哥、埃塞等项目） |

---

## 修订记录（V1.0 → V1.1）

> 本节记录本次评审后的全部修改，便于需求方与开发团队对照。正文为修订后的最终内容。

| 编号 | 级别 | 章节 | V1.0 问题 | V1.1 修订 |
| --- | --- | --- | --- | --- |
| R-01 | P0 | 5.3 / 16.2 | 使用 Cisco 语法 `line vty 0 4` | 全文改为华为 VRP 命令 `user-interface vty 0 4`，并补充 `acl ... inbound` |
| R-02 | P0 | 4.1 / 16.1 | 误写"华为 Console 是 3.3V TTL，直连串口模块" | 更正为：华为 Console 口为 **RS-232 电平**，须经 MAX3232/SP3232 电平转换；明确 3.3V TTL 与 RS-232 不可直连；增加接线示意与现场验电步骤 |
| R-03 | P0 | 4.6 / 9 | 未处理 `---- More ----` 分页 | 新增分页处理规范：检测 `---- More ----` 自动发空格；长回显前置 `screen-length 0 temporary` |
| R-04 | P0 | 4.2 / 4.6 | 设计"业务层心跳字节"保活 | 删除业务层心跳（会被 VRP 当命令输入）；改为 BLE 链路层参数 + 断连检测重连 |
| R-05 | P0 | 11 | 技术路线摇摆（原生双端 vs Flutter） | **锁定 KMP 共享业务核心 + 原生 UI**，串口驱动各端原生；Flutter 列为备选并说明不选用理由 |
| R-06 | P0 | 4.4 / 4.3 | iOS SPP 表述绝对化；未处理大回显丢包 | 更正为：非 MFi 模块无法用经典 SPP，MFi 认证模块可经 External Accessory 使用；新增 MTU 协商、分片重组、逐屏拉取、重传策略 |
| R-07 | P1 | 9 / 16.2 | `rsa local-key-pair create` 交互式命令会卡死下发 | 命令引擎新增 **expect 交互步骤**（关键字匹配 + 输入 + 超时） |
| R-08 | P1 | 5.1 | 未考虑 Console 口登录认证 | 新增 Console 登录认证流程（password / aaa 两种） |
| R-09 | P1 | 4.6 | 超时 2000ms 一刀切 | 超时分级：快速命令 2s / display 大回显 15–30s / 密钥生成 60s |
| R-10 | P1 | 4.3 | Android 权限停留在旧版本 | 更新为 Android 12+ `BLUETOOTH_SCAN/CONNECT/ADVERTISE`，含 `neverForLocation` 说明 |
| R-11 | P1 | 7.3 | iOS UUID 当作硬件地址绑定 | 改为按 NUS 广播名 + 自定义厂商数据 + 设备序列号绑定，附重绑定流程 |
| R-12 | P1 | 16.2 | 基线模板缺 ACL 限制管理网段 | 补全 ACL 2000 + VTY `acl 2000 inbound` |
| R-13 | P1 | 10 | "SSH 仅内网"无判定规则；加密笼统；AI 命令未纳管 | 新增内网判定规则、Keystore/Keychain 加密方案、AI 命令强制过白名单+人工确认 |
| R-14 | P1 | 5.5 | 配置恢复机制未定义 | 定义 Console 逐条回放恢复流程、断点与强确认 |
| R-15 | P1 | 16.3 | 多语言术语表为空 | 补齐中/英/法术语表（含弱电与项目标签术语） |
| R-16 | P2 | 2.1 / 13 | V1.0 范围过大 | MVP 收敛：先 Android BLE 主链路 + 核心开局 + 校验；iOS、SSH、备份恢复按里程碑跟进 |
| R-17 | P2 | 7 | CoreData 与统一表结构冲突 | 统一 SQLite：Android Room，iOS GRDB.swift |
| R-18 | P2 | 12 | 缺核心逻辑测试与大回显稳定性测试 | 补充命令引擎/解析器单元测试、MTU/大回显/断连稳定性测试 |

---

## 1 项目概述

### 1.1 产品定位

现场口袋型交换机开局运维 App，Android / iOS 双端。**主通道：BLE 蓝牙串口（Console）**；辅助通道：USB 串口（仅 Android）、内网 SSH。用于接入/汇聚交换机初始化：管理 VLAN、端口 Access/Trunk、VLANIF、开启 STelnet/SSH、AAA/VTY 基线、配置备份、下发后自动校验、巡检、报告导出、AI 辅助排障。

### 1.2 使用场景

机房 / 工地现场，手机或平板通过 **BLE 蓝牙串口模块 + RS-232 电平转换板** 接交换机 Console 口；外网不可用时完全离线工作；支持中文 / English / Français 三语。

### 1.3 目标设备

华为 VRP5 / VRP8 S 系列接入、汇聚交换机（S5700、S5735、S5755 等）。

### 1.4 非本次范围（边界）

- 不做 eSight 类全网长期监控。
- V1.0 不支持固件升级、CSS / 堆叠复杂编排。
- 不支持公网直接访问交换机 SSH（仅允许内网 SSH）。
- 不支持无限制原始命令下发（默认开启命令白名单，专家模式可解锁，见第 10 章）。
- Console 调试仅建议前台使用（iOS 后台 BLE 不保证长连接）。

---

## 2 需求说明与范围界定

### 2.1 V1.1 MVP 交付范围（已收敛）

| 序号 | 需求 | 交付平台 | 说明 |
| --- | --- | --- | --- |
| 1 | BLE 蓝牙串口连接 Console（9600, 8N1, 无流控） | Android + iOS | 主链路，含分页与交互处理 |
| 2 | Console 口登录认证（password / aaa） | Android + iOS | R-08 新增 |
| 3 | VLAN 管理：新建/删除/描述，端口 Access/Trunk/Hybrid | Android + iOS | |
| 4 | VLANIF 配置：管理 IP、掩码、描述 | Android + iOS | |
| 5 | SSH/STelnet 安全基线（含 ACL 限制） | Android + iOS | 命令已按 VRP 修正 |
| 6 | 模板引擎：表单变量、命令预览、分步下发、停止机制 | Android + iOS | 含 expect 交互步骤 |
| 7 | 配置备份、本地保存、差异比对、恢复（强确认） | Android + iOS | 恢复流程见 5.5 |
| 8 | 下发后自动校验（display 解析 + 三语结论） | Android + iOS | |
| 9 | 会话日志、原始串口日志导出 | Android + iOS | |
| 10 | 项目、站点、设备档案管理 | Android + iOS | |
| 11 | 多语言：中文 / English / Français | Android + iOS | |
| 12 | 高危操作二次确认 + 全操作审计日志 | Android + iOS | |
| 13 | 基础巡检：CPU、内存、端口、告警、光模块 DDM | Android + iOS | |
| 14 | 连通性测试：Ping、SSH 连通测试 | Android + iOS（SSH 为备选通道） | |

### 2.2 二期需求（V2.0）

Excel 批量导入设备清单与批量开局；PDF 巡检报告导出；MCP 对接 WorkBuddy / 本地大模型；蓝牙断线自动重连与心跳保活增强。

### 2.3 三期需求（V3.0）

端侧本地小模型（离线 AI）；SFTP 文件传输；堆叠基础配置模板。

---

## 3 整体架构

采用 **离线优先（Offline First）**，本地计算为主，AI / 云端为可选扩展。

```
UI 层（KMP 共享业务 + 原生 UI）
├─ Android：Jetpack Compose
├─ iOS：SwiftUI
├─ 多语言资源、表单、命令预览、报告展示
└─ 蓝牙/SSH 连接管理 UI（扫描、配对、连接、串口日志）

业务核心层（Kotlin Multiplatform 共享模块 shared-core）
├─ 模板引擎：{{var_name}} 变量替换、命令组装
├─ VRP 命令白名单引擎
├─ 下发调度器：expect 交互、逐屏拉取、分步执行、失败终止
├─ VRP 回显解析器：提示符/分页/ANSI 过滤，提取状态
├─ 校验引擎：VLAN、VLANIF、SSH、ACL 校验
├─ 配置备份/比对/恢复逻辑
├─ 审计日志、文件管理抽象
└─ MCP Client（AI 对接，命令强制过白名单）

通信驱动层（各端原生实现，KMP expect/actual 抽象接口）
├─ Android：BLE GATT NUS + 经典 SPP（自选兼容）+ USB 串口
└─ iOS：CoreBluetooth NUS（不支持非 MFi 经典 SPP）

本地存储层（统一 SQLite 表结构）
├─ Android：Room
└─ iOS：GRDB.swift
└─ 本地文件：配置文本、串口日志、导出文件
```

### 3.1 技术路线决策（R-05，已锁定）

**决策：KMP 共享业务核心 + 原生 UI + 各端原生蓝牙驱动。**

理由：

1. 蓝牙串口底层（MTU 协商、notify 流控、断连重连、USB 串口）必须与平台深度绑定，Flutter 插件在这些细节上排坑成本高，且大回显场景易丢包。
2. 模板引擎、VRP 解析器、校验与白名单是纯逻辑，最适合用 KMP 共享，避免双端重复实现导致行为不一致（这是团队代码质量参差的高发区）。
3. 原生 UI（Compose / SwiftUI）保证三语排版与现场交互体验。
4. Flutter 方案保留为备选：若团队 KMP 经验不足且要求极短周期，可改用 Flutter + `flutter_blue_plus`，但需自行封装 NUS 流控与 expect 引擎，且 iOS 后台限制仍需原生处理。**本版本不采用。**

---

## 4 蓝牙串口核心方案（重点）

### 4.1 硬件规范与电平转换（R-02，关键修订）

**采购规格：**

- 协议：BLE 4.0 / 5.0，支持 Nordic UART Service（NUS）GATT 服务。
- 串口侧：TTL UART 3.3V，默认 9600, 8N1, 无流控，波特率可 AT 配置。
- 供电：独立供电（推荐）或从 Console 取电需确认电流余量。
- **电平转换（强制）：华为 S 系列交换机 Console 口为 RS-232 电平（RJ45，常见 ±5~±12V），不是 3.3V TTL。BLE 串口模块的 TTL 引脚不可直接接 Console，必须经 RS-232 ↔ TTL 电平转换芯片（MAX3232 / SP3232 / 兼容型号）。**
- **严禁：5V TTL 直接接入；RS-232 直接接入 TTL 引脚；带电插拔。违反将损坏蓝牙模块或交换机 Console 口。**
- 采购形态：优先采购"BLE NUS 模块 + 板载 MAX3232 + RJ45 Console 线"的一体化成品；若分体采购，须在规格书中明确电平转换板。

**接线示意：**

```
交换机 Console(RJ45, RS-232) ──Console线──> [MAX3232 电平转换板 RS-232 侧]
[MAX3232 TTL 侧 TX/RX/GND] ──> [BLE NUS 模块 TTL 侧 RX/TX/GND] ──BLE──> 手机
```

注意 TX↔RX 交叉，GND 共地。华为 Console RJ45 引脚定义以设备硬件手册为准；现场须先用万用表/串口工具确认电平再接线。

### 4.2 BLE GATT 服务定义（双端统一协议）

| 项目 | UUID | 属性 |
| --- | --- | --- |
| Service | `6E400001-B5A3-F393-E0A9-E50E24DCCA9E` | NUS 主服务 |
| TX Characteristic | `6E400002-B5A3-F393-E0A9-E50E24DCCA9E` | App → 模块 → 交换机，Write / Write-No-Response |
| RX Characteristic | `6E400003-B5A3-F393-E0A9-E50E24DCCA9E` | 交换机 → 模块 → App，Notify |

数据规则：

1. 串口数据透传，不做业务协议封装；VRP 原始字符流直接转发。
2. 默认 MTU 23（有效 20 字节）；连接后主动协商更大 MTU（Android `requestMtu(517)`，iOS 自动协商，通常有效 182 字节）。底层负责分包拼包，业务层按字节流处理。
3. 换行：华为 Console 命令以 `\r\n` 结束；App 自动补 `\r\n`。
4. 超时：串口读超时、连接超时可配置（分级见 4.6）。
5. 保活：**不在业务层向串口发送心跳字节**（会被 VRP 当作命令输入）。改为 BLE 链路层连接参数优化 + 断连检测重连（见 4.8）。

### 4.3 大回显流控与分片重组（R-06，新增）

问题：NUS notify 无应用层流控，`display current-configuration` 等大回显（数十 KB）在 20 字节 MTU 下需上千包，易因缓冲区溢出丢包。

策略（双端统一）：

1. **MTU 协商**：连接后立即协商最大 MTU，减少包数。
2. **接收端环形缓冲**：notify 回调只做入队，解析在独立线程/协程，避免阻塞 BLE 回调。
3. **逐屏拉取（分页模式）**：不关闭分页时，检测 `---- More ----` 后发空格逐屏取，天然限流。
4. **整屏重传**：对 `display` 类命令，若检测到回显不完整（无结束提示符或字节数异常），重发整条命令并重新开始收集。
5. **关闭分页场景**：大配置读取时先发 `screen-length 0 temporary`，配合超时 30s 与"收尾提示符"判定完整性。
6. **异常字节标记**：日志中记录校验异常与乱码字节位置，便于现场定位波特率/电平问题。

### 4.4 Android 蓝牙能力

1. 扫描 BLE 设备与（可选）经典蓝牙设备；按 NUS UUID 或广播名过滤。
2. 主方案 BLE NUS；兼容方案经典 SPP（HC-05/06，需 `android.bluetooth.BluetoothSocket`），仅作老模块兜底。
3. 配对、保存已配对设备、断线自动重连。
4. 原始串口日志实时展示、滚动、暂停、清空。
5. 权限（R-10 更新）：

| Android 版本 | 所需权限 |
| --- | --- |
| 12 / API 31 及以上 | `BLUETOOTH_SCAN`、`BLUETOOTH_CONNECT`、`BLUETOOTH_ADVERTISE`；若声明 `android:usesPermissionFlags="neverForLocation"`，扫描 BLE 不需位置权限 |
| 11 / API 30 及以下 | `BLUETOOTH`、`BLUETOOTH_ADMIN`、`ACCESS_FINE_LOCATION`（BLE 扫描必需） |

运行时动态申请，拒绝时给出明确引导文案（三语）。

### 4.5 iOS 蓝牙限制与方案（R-06，修订）

1. CoreBluetooth **只支持 BLE**。非 MFi 认证的经典蓝牙 SPP 模块（HC-05/HC-06 等）在 iOS 上无法使用。
2. 补充说明：Apple 的 External Accessory（MFi）框架可支持经典蓝牙 SPP，但需 MFi 认证模块与资格审批，成本高、周期长，本项目不采用。**因此采购必须选择支持 NUS 的 BLE 模块。**
3. 权限：`NSBluetoothAlwaysUsageDescription`、`NSLocalNetworkUsageDescription`（SSH 用）。
4. 后台限制：App 切后台后 BLE 连接不保证维持，串口数据可能中断。**产品约束：Console 调试仅前台使用**，不做后台串口长连接承诺。
5. iOS 不支持普通 USB 串口（需 MFi 配件），V1.1 放弃 iOS USB 串口。

### 4.6 串口交互规则（VRP Console，含 R-03/R-04/R-09）

1. **发送**：命令 + `\r\n`。
2. **提示符**：用户视图 `<Huawei>`，系统视图 `[Huawei]`，设备名可变为 `<SW-ACC-01>` / `[SW-ACC-01]`。以提示符作为命令执行完成标记。
3. **分页处理（R-03）**：回显中出现 `---- More ----` 时，调度器自动发送空格（0x20）继续下一屏，直到出现结束提示符。长回显命令可前置 `screen-length 0 temporary`（读取完成后可恢复 `screen-length 24`）。
4. **交互命令（expect，R-07）**：对 `rsa local-key-pair create`、`y/n` 确认等，引擎按"关键字匹配 → 输入 → 再匹配"的 expect 步骤处理，禁止裸发后直接等提示符。
5. **下发调度器**：发送一条 → 处理分页/交互 → 等待提示符 → 成功则下一条；失败则终止并提示。
6. **超时分级（R-09）**：

| 命令类型 | 默认超时 |
| --- | --- |
| 快速配置命令（vlan、interface、ip address 等） | 2000 ms |
| `display` 类大回显（current-configuration、vlan 等） | 15000–30000 ms（可配） |
| `rsa local-key-pair create` 等密钥生成 | 60000 ms（可配） |

超时标记失败、暂停下发并提示工程师；所有超时值在设置页可覆盖。

7. **回显过滤**：原始日志原样保存；解析引擎单独过滤 ANSI 转义序列（`\x1b[...`）、提取关键信息。

### 4.7 设备绑定策略（R-11）

BLE 的 iOS `CBPeripheral.identifier` 不是硬件地址且跨设备/重装会变化，Android 使用 MAC 地址但可能随机化。绑定策略：

1. 主绑定键：NUS 模块广播的 **Device Name**（采购时统一烧录唯一名，如 `SC-BCL21-<SN>`）。
2. 辅绑定键：模块广播的 **Manufacturer Data**（写入模块序列号散列）。
3. 设备档案中记录 `bluetooth_name`、`bluetooth_manufacturer_data`、`serial_no`；连接时按名称+厂商数据匹配。
4. 提供"重新绑定"流程：现场更换模块时，重新扫描并确认后更新档案，写入审计日志。

### 4.8 蓝牙串口故障处理

| 场景 | 提示 / 处理 |
| --- | --- |
| 连接失败 | 提示：模块未上电 / 未配对 / UUID 不匹配 / 距离过远 / 电平接反 |
| 中途断连 | 弹窗提示，支持一键重连；重连后提示当前命令执行状态不确定，建议先 `display current-configuration` 核对 |
| 乱码 | 提示检查波特率（9600 为主）、电平转换（RS-232 ↔ TTL）、接线（TX/RX 交叉、共地）、是否 3.3V |
| 模块休眠 | 提供 AT 配置页关闭休眠；下发前先发任意回车唤醒并确认提示符 |
| 大回显丢包 | 自动降 MTU 重试 / 改用逐屏拉取；日志标记异常字节位置 |

---

## 5 功能模块详细需求

### 5.1 连接管理模块

1. 蓝牙扫描、列表、按 NUS 过滤、连接参数（波特率/数据位/停止位/校验/流控）。
2. 设备档案绑定（见 4.7）。
3. **Console 登录认证（R-08）**：连接后若设备要求认证，自动识别 `Password:` / `Username:` 提示，支持保存的凭据或现场输入：
   - password 模式：输入 Console 密码回车。
   - aaa 模式：输入用户名、密码。
   - 登录失败 3 次锁定并提示。
4. 备选连接：Android USB 串口（CH340/CH9102, OTG）；双端内网 SSH（IP/端口/账号密码或密钥）。
5. 连接状态与原始串口终端面板；会话保存与日志导出。

### 5.2 VLAN 与端口配置模块

1. VLAN 列表：新增、删除、修改描述。
2. 批量端口选择（如 G0/0/1~24）。
3. 端口模式：Access（PVID）、Trunk（允许 VLAN 列表、PVID）、Hybrid（tagged/untagged）。
4. VLANIF 创建：接口编号、IP、掩码、描述。
5. 命令预览面板，支持手动编辑（受白名单约束）。

### 5.3 SSH 安全基线模块（核心，命令已按 VRP 修正）

表单变量：管理 VLAN ID、管理网段/掩码、网关、SSH 用户名、密码、权限等级、ACL 编号。

自动组装命令序列（与 16.2 模板一致）：

- `system-view`
- `vlan {{mgmt_vlan}}` / `name MGMT_VLAN`
- `interface Vlanif{{mgmt_vlan}}` / `ip address {{mgmt_ip}} {{mask}}` / `description ...`
- `stelnet server enable`
- `rsa local-key-pair create`（expect 交互，R-07）
- `aaa` 下本地用户、`service-type ssh`、`privilege level 15`
- `ssh user {{ssh_user}} service-type stelnet`、`authentication-type password`
- `user-interface vty 0 4`（R-01，非 `line vty`）：`authentication-mode aaa`、`protocol inbound ssh`、`idle-timeout 10`、`acl {{acl_number}} inbound`
- `acl number {{acl_number}}` + `rule permit source {{mgmt_net}} {{wildcard}}`
- `ssh server source-interface Vlanif{{mgmt_vlan}}`（部分 VRP 版本为 `ssh server source-address`，解析器按版本分支处理）

下发前预览、expect 步骤标注；下发后自动校验（见 5.6）。

### 5.4 模板引擎与任务下发

1. 模板库：内置"接入交换机开局基线模板"，支持新建、复制、编辑。
2. 模板变量：`{{var_name}}` 表单渲染；变量为空时阻止下发并提示（三语）。
3. 下发模式：单步执行 / 全部执行。
4. 下发控制：遇错停止、暂停、继续、终止；expect 步骤人工介入。
5. 命令白名单：默认开启；专家模式开关（写审计）解锁原始命令输入。
6. 下发任务日志（含每步耗时、回显摘要、分页次数）。

### 5.5 配置备份、比对、恢复（R-14 补全恢复机制）

1. **备份**：`screen-length 0 temporary` → `display current-configuration` → 保存本地，记录站点/设备/时间/版本备注。
2. **比对**：两份配置差异高亮（VLAN、端口、VLANIF、SSH、ACL）。
3. **恢复（高危）**：
   - 二次弹窗确认，强制填写备注，写审计日志。
   - 流程：预览待恢复命令清单 → 白名单校验 → 逐条经 Console 回放（带分页/交互处理）→ 每步确认提示符 → 失败立即停止。
   - 恢复前自动生成当前配置备份作为回滚点。
   - 支持断点续传；恢复完成后提示执行 `display current-configuration` 人工核对。
   - 明确：不采用"整文件粘贴"方式（VRP Console 下易丢字符），采用逐条命令回放。

### 5.6 自动校验引擎

下发后自动执行：`display vlan`、`display interface Vlanif XX`、`display ssh server status`、`display ssh server session`、`display user-interface vty 0 4`、`display acl {{acl_number}}`。

解析回显，输出结论：成功 / 警告 / 失败，附原因（中/英/法）。支持手动触发校验任务。解析失败时给出"回显格式无法识别 + 原始片段"，不静默通过。

### 5.7 巡检模块

一键巡检：CPU（`display cpu-usage`）、内存（`display memory-usage`）、端口状态（`display interface brief`）、告警（`display alarm active`）、光模块 DDM（`display transceiver diagnosis interface`）。V1.1 保存巡检记录，V2.0 导出 PDF。

### 5.8 项目与站点管理

新建项目（国家/工地，如"多哥大学城"）；站点、设备档案（位置、标签、备注、蓝牙绑定信息）；筛选与搜索。

### 5.9 多语言

资源文件：中文 / English / Français。所有提示、校验结论、按钮、报告文字纳入资源文件；弱电术语与项目标签术语对齐（见 16.3）。

### 5.10 AI MCP 对接（V2.0 预留）

App 作为 MCP Client，权限分级：

- 只读查询类（display）：AI 可调用，仍记录审计。
- 配置下发类：必须人工确认。
- **安全网关（R-13）**：AI 生成/返回的任何命令在执行前强制过白名单引擎，专家模式开关不自动放行 AI 命令；`submit_config_task` 必须有人类确认回调。

能力：按站点规划生成模板、解读报错、给出整改命令。

---

## 6 页面清单与交互说明

| 序号 | 页面 | 关键交互 |
| --- | --- | --- |
| 1 | 首页 | 项目选择、新建开局任务、最近连接设备、快速扫描蓝牙 |
| 2 | 蓝牙扫描页 | BLE 设备列表（按 NUS 过滤）、扫描、连接、参数配置、绑定设备档案 |
| 3 | 终端串口页 | 原始日志、发送框、分页自动继续提示、暂停、清空、导出；Console 登录弹窗 |
| 4 | 开局配置主页（Tab） | VLAN / 端口 / VLANIF / SSH 基线 |
| 5 | 模板管理页 | 模板列表、编辑、变量编辑、expect 步骤配置 |
| 6 | 任务下发页 | 命令预览（含交互步骤标注）、执行进度、校验结果 |
| 7 | 配置管理页 | 备份列表、比对、恢复（强确认+备注） |
| 8 | 巡检页 | 巡检执行、结果展示 |
| 9 | 设备档案页 | 档案编辑、蓝牙绑定/重绑定、序列号 |
| 10 | 设置页 | 语言、串口默认参数、超时配置、专家模式、蓝牙参数、审计日志查看 |
| 11 | AI 助手页（V2.0） | 模板生成、报错解读、整改建议（命令强制审核） |

---

## 7 数据库设计（双端统一 SQLite 表结构）

> R-17：Android 用 Room，iOS 用 GRDB.swift，字段名与类型保持一致。

### 7.1 project 项目表

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| id | INTEGER PK | 主键 |
| name | TEXT | 项目名称 |
| country | TEXT | 国家（多哥/埃塞等） |
| remark | TEXT | 备注 |
| create_time | TEXT | 创建时间（ISO 8601） |

### 7.2 site 站点表

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| id | INTEGER PK | 主键 |
| project_id | INTEGER FK | 外键 → project.id |
| name | TEXT | 站点名称 |
| location | TEXT | 位置描述 |

### 7.3 device 设备档案表（R-11 修订）

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| id | INTEGER PK | 主键 |
| site_id | INTEGER FK | 外键 → site.id |
| name | TEXT | 设备名称（如 SW-ACC-01） |
| bluetooth_name | TEXT | NUS 模块广播名（主绑定键） |
| bluetooth_manufacturer_data | TEXT | 广播厂商数据（辅助绑定键） |
| serial_no | TEXT | 交换机序列号 |
| management_ip | TEXT | 管理 IP |
| vlan_id | INTEGER | 管理 VLAN |
| remark | TEXT | 标签备注 |

### 7.4 template 模板表

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| id | INTEGER PK | 主键 |
| name | TEXT | 模板名称 |
| content | TEXT | 原始模板文本（含 `{{var}}`） |
| variables | TEXT | JSON 变量定义 |
| steps | TEXT | JSON 步骤定义（含 expect 步骤） |
| type | TEXT | 基线模板 / 自定义模板 |

### 7.5 config_backup 配置备份表

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| id | INTEGER PK | 主键 |
| device_id | INTEGER FK | 外键 → device.id |
| file_path | TEXT | 本地配置文件路径 |
| version_note | TEXT | 版本备注 |
| backup_time | TEXT | 备份时间 |

### 7.6 audit_log 审计日志（append-only）

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| id | INTEGER PK | 主键 |
| device_id | INTEGER FK | 外键 → device.id |
| operate_type | TEXT | 下发/备份/恢复/查询/专家模式/AI 命令 |
| command_content | TEXT | 命令内容 |
| operator | TEXT | 操作人 |
| operate_time | TEXT | 时间 |
| result | TEXT | 成功/失败 |
| remark | TEXT | 高危操作备注 |

### 7.7 serial_log 串口日志表

原始串口日志优先落文件；数据库只保存索引（文件路径、设备、时间、大小）。

---

## 8 接口规范

### 8.1 内部业务接口（shared-core，双端共用）

1. `connectBLE(identifier, baudRate)`：连接 BLE 串口（各端 actual 实现）。
2. `sendCommand(cmd, timeoutTier)`：下发单条命令，处理分页/交互，返回回显。
3. `parseVlanResult(rawText)`：解析 `display vlan` 回显。
4. `parseSshStatus(rawText)`：解析 SSH server / VTY / ACL 状态。
5. `renderTemplate(templateStr, varsJson)`：变量渲染，含 expect 步骤展开。
6. `backupConfig()`：备份当前配置（自动关闭分页）。
7. `diffConfig(fileA, fileB)`：配置比对。
8. `restoreConfig(steps, onStepConfirm)`：逐条回放恢复。

### 8.2 MCP 接口（V2.0，给 AI Agent）

```
tool: get_device_info          # 只读
tool: run_display_command      # 只读，审计记录
tool: generate_config_template # 生成后仍过白名单
tool: submit_config_task       # 必须人类确认回调
```

---

## 9 命令引擎与 VRP 解析器规范

1. 变量标记：`{{var_name}}`。示例：

```
system-view
vlan {{mgmt_vlan}}
name MGMT_VLAN
interface Vlanif{{mgmt_vlan}}
ip address {{mgmt_ip}} {{mask}}
stelnet server enable
user-interface vty 0 4
authentication-mode aaa
protocol inbound ssh
```

2. **提示符正则**：`^[<\[][\w-]+[>\]]\s*$`，匹配 `<Huawei>` / `[Huawei]` / `<SW-ACC-01>` / `[SW-ACC-01]`。
3. **分页**：匹配 `---- More ----`，自动发送单个空格；统计分页次数写入任务日志。
4. **expect 交互步骤（R-07）**：步骤定义示例：

```json
{
  "type": "expect",
  "command": "rsa local-key-pair create",
  "expects": [
    { "match": "Input the modulus size", "send": "\r" },
    { "match": "[Y/N]", "send": "y\r" },
    { "match": "success|Created", "then": "next" }
  ],
  "timeoutMs": 60000
}
```

5. **白名单**：配置安全命令清单（见 16.4）；不在清单内默认拦截，专家模式放行并记录审计。AI 命令不受专家模式豁免。
6. **解析器容错**：兼容 VRP5 / VRP8 输出差异（如 `ssh server source-interface` 与 `ssh server source-address`、`display user-interface` 输出格式），版本标记分支处理；无法识别时输出原始片段并标"未知"。

---

## 10 安全策略

1. **高危操作**（恢复配置、修改管理 VLANIF、删除 VLAN、开启专家模式）：二次弹窗确认，强制填写备注，写审计日志。
2. **密码**：本地加密存储，Android 用 Keystore、iOS 用 Keychain，不落明文；SSH 密码、蓝牙模块 AT 密码同样加密。
3. **日志**：串口原始日志默认保存，可关闭；可导出留痕。
4. **网络边界（R-13）**：禁止公网直接下发配置。SSH 仅内网——判定规则：
   - 目标 IP 属于 RFC1918 私网段，或用户配置的站点内网段白名单；
   - 或设备处于已认证的 VPN 通道内（由站点配置标记）。
   - 不满足时禁止 SSH 连接并提示。
5. **专家模式**：独立开关，开启写审计日志；AI 命令不因其豁免。
6. **蓝牙链路**：NUS 为明文透传，仅作现场本地 Console 链路，不对外暴露；模块侧建议启用配对 PIN。
7. **AI 安全网关**：AI 生成/返回命令一律过白名单，配置类必须人工确认回调后才执行。

---

## 11 双端技术选型

### Android

- 语言：Kotlin；UI：Jetpack Compose。
- 蓝牙：BLE GATT NUS 自研驱动（`android.bluetooth.le`）；经典 SPP 兼容；usb-serial-for-android（USB 串口）。
- 业务核心：KMP shared-core。
- 数据库：Room。日志：Okio。
- 打包：APK，企业内网分发，不强制 Google Play。

### iOS

- 语言：Swift；UI：SwiftUI。
- 蓝牙：CoreBluetooth，自研 NUS 驱动；不支持非 MFi 经典 SPP，不支持普通 USB 串口。
- 业务核心：KMP shared-core（作为 framework 接入）。
- 数据库：GRDB.swift（统一 SQLite）。
- 分发：企业证书 IPA。

### 备选评估

Flutter + `flutter_blue_plus`：一套业务代码双端，BLE 插件支持 NUS；缺点是大回显流控、expect 引擎、断连重连需自行封装，iOS 后台限制仍需原生处理。**本版本不采用**（见 3.1）。

---

## 12 测试方案

### 12.1 硬件测试

1. BLE NUS 模块兼容性（BCL21 等）。
2. **电平测试（R-02）**：测量 Console 口电平、确认经电平转换后TTL侧为3.3V；严禁 5V/直连；校验 TX/RX 交叉与共地。
3. 波特率测试：9600 为主，覆盖可配波特率。
4. 距离、断连、重连测试；MTU 协商验证。

### 12.2 模拟器预测试

eNSP Pro 模拟交换机；App 蓝牙串口接"蓝牙↔虚拟串口"工具，预跑所有模板，验证命令引擎、解析器、分页与 expect。

### 12.3 真机交换机测试

S5700 / S5735 真机完整开局：VLAN、VLANIF、SSH 基线、分页、expect、校验、备份、恢复。

### 12.4 单元测试与稳定性测试（R-18，新增）

- `shared-core` 单元测试：模板渲染、变量校验、提示符/分页/ANSI 过滤、expect 状态机、白名单、diff 算法。
- 大回显稳定性：连续读取 `display current-configuration` N 次，校验零丢包；20 字节 MTU 与协商后 MTU 对比。
- 断连稳定性：下发中断连、恢复后状态提示是否正确。

### 12.5 多语言与异常测试

法语提示与术语检查；异常场景：蓝牙中途断开、命令超时、分页卡住、IP 冲突、ACL 拦截 SSH、模板变量为空、expect 输入超时、Console 登录失败。

---

## 13 版本迭代计划

| 版本 | 周期 | 交付内容 |
| --- | --- | --- |
| V1.1 MVP | 主版本 | Android + iOS BLE 主链路；Console 登录；VLAN/VLANIF/SSH 基线（VRP 正确命令+ACL）；模板下发+expect+分页；备份/比对/恢复；自动校验；审计日志；中英法；基础巡检；内网 SSH 备选 |
| V2.0 | 迭代 1 | Excel 批量导入、PDF 巡检报告、MCP 对接、断线重连与保活增强 |
| V3.0 | 迭代 2 | 端侧小模型、SFTP、堆叠模板 |

---

## 14 交付物清单（V1.1）

1. Android APK。
2. iOS IPA（企业证书分发）。
3. 本开发文档（V1.1）。
4. 接口文档、数据库文档（含表结构 DDL）。
5. 内置模板文件（华为开局基线，VRP 正确命令 + ACL + expect）。
6. 测试报告（含硬件电平测试、大回显稳定性测试）。
7. 用户操作手册（中/英/法）。
8. **蓝牙串口模块采购规格书（含电平转换强制要求，见 16.1）。**

---

## 15 风险与规避方案

| 风险 | 说明 | 规避方案 |
| --- | --- | --- |
| iOS 不支持非 MFi SPP | HC-05/06 等在 iOS 不可用 | 强制采购 NUS BLE 模块，写入采购规范（16.1） |
| Console 电平不匹配（R-02） | RS-232 直连 TTL 会烧模块/设备 | 强制 MAX3232 电平转换，现场验电，禁 5V 直连 |
| 大回显丢包 | NUS 无流控，20 字节分包易丢 | MTU 协商、逐屏拉取、整屏重传、环形缓冲（4.3） |
| 分页卡死 | `---- More ----` 未处理导致超时 | 自动发空格 + 前置关闭分页（4.6 / 9） |
| 交互命令卡死 | 密钥生成等需人工确认 | expect 步骤引擎（9） |
| iOS 后台 BLE 断连 | 苹果后台限制 | 产品约束：Console 调试仅前台 |
| VRP 版本差异 | VRP5/VRP8 输出不同 | 解析器版本分支，测试用例分开维护 |
| 误下发高危命令 | 现场误操作 | 白名单、二次确认、审计、专家模式默认关闭 |
| 蓝牙模块休眠 | 长时间无数据休眠 | AT 配置页关闭休眠；下发前唤醒并确认提示符 |

---

## 16 附录

### 16.1 推荐蓝牙串口模块采购规格（R-02 修订）

**必备条件：**

- BLE 5.0，支持 Nordic UART Service（NUS）GATT。
- **TTL UART 3.3V 串口侧 + 板载 RS-232 电平转换（MAX3232/SP3232 或同等）× 或配套转换板**。
- 支持 AT 指令修改名称、波特率、休眠参数。
- 广播名唯一可烧录（如 `SC-BCL21-<SN>`），支持 Manufacturer Data 写入序列号。
- 推荐型号参考：BCL21（含电平转换版本）、nRF52832 NUS 串口模块 + MAX3232 转换板。

**禁用：** HC-05 / HC-06（经典 SPP，iOS 不可用）；无电平转换的纯 TTL 模块直接接 Console；5V TTL 模块。

### 16.2 华为开局基线命令模板（V1.1 修正版）

> 变更：`line vty` → `user-interface vty 0 4`；补充 ACL；`rsa` 标注 expect；`ssh source` 兼容分支。

```
system-view
vlan {{mgmt_vlan}}
name MGMT_VLAN
interface Vlanif{{mgmt_vlan}}
ip address {{mgmt_ip}} {{mask}}
description MGMT
quit
#
acl number {{acl_number}}
rule 5 permit source {{mgmt_net}} {{wildcard}}
quit
#
stelnet server enable
rsa local-key-pair create
# expect: "Input the modulus size" -> \r ; "[Y/N]" -> y\r ; "success" -> next
#
aaa
local-user {{ssh_user}} password cipher {{ssh_pwd}}
local-user {{ssh_user}} service-type ssh
local-user {{ssh_user}} privilege level 15
quit
#
ssh user {{ssh_user}} service-type stelnet
ssh user {{ssh_user}} authentication-type password
ssh server source-interface Vlanif{{mgmt_vlan}}
# VRP8 部分版本: ssh server source-address {{mgmt_ip}}
#
user-interface vty 0 4
authentication-mode aaa
protocol inbound ssh
idle-timeout 10
acl {{acl_number}} inbound
quit
#
return
save
```

变量清单：`mgmt_vlan`、`mgmt_ip`、`mask`、`acl_number`、`mgmt_net`、`wildcard`、`ssh_user`、`ssh_pwd`。

### 16.3 多语言术语表（R-15 补齐）

| 中文 | English | Français |
| --- | --- | --- |
| 交换机 | Switch | Commutateur |
| 蓝牙串口 | Bluetooth serial | Port série Bluetooth |
| 串口 / 波特率 | Serial port / Baud rate | Port série / Débit en bauds |
| 管理 VLAN | Management VLAN | VLAN de gestion |
| 端口 / 接入 / 干道 | Port / Access / Trunk | Port / Access / Trunk |
| 配置备份 | Configuration backup | Sauvegarde de configuration |
| 配置恢复 | Configuration restore | Restauration de configuration |
| 巡检 | Inspection | Inspection |
| 高危操作 | High-risk operation | Opération à haut risque |
| 审计日志 | Audit log | Journal d'audit |
| 提示符 | Prompt | Invite |
| 分页 | Paging | Pagination |
| 校验 | Verification | Vérification |
| 基线 | Baseline | Ligne de base |
| 模板 | Template | Modèle |
| 告警 | Alarm | Alarme |
| 光模块 | Optical module | Module optique |
| 掉线 / 重连 | Disconnect / Reconnect | Déconnexion / Reconnection |
| 弱电 | Extra-low voltage (ELV) | Très basse tension (TBT) |
| 门禁 / 安防 | Access control / Security | Contrôle d'accès / Sécurité |
| 消防电 / 语音 / BMS | Fire alarm / Voice / BMS | Alarme incendie / Voix / GTB |

### 16.4 命令白名单参考清单（初始）

安全只读：`display *`、`ping *`、`tracert *`。

安全配置（按模板变量约束）：`system-view`、`vlan <id>`、`name <text>`、`interface Vlanif<id>`、`ip address <ip> <mask>`、`description <text>`、`quit`、`return`、`save`、`stelnet server enable`、`rsa local-key-pair create`、`aaa`、`local-user *`、`ssh user *`、`ssh server source-interface *`、`ssh server source-address *`、`acl number <id>`、`rule * permit source *`、`user-interface vty 0 4`、`authentication-mode aaa`、`protocol inbound ssh`、`idle-timeout <n>`、`acl <id> inbound`、`screen-length 0 temporary`、`screen-length 24`。

默认拦截：`reboot`、`reset *`、`delete *`、`undo *`（专家模式放行）、任意未列出命令。

---

> 文档结束 · V1.1 可交付版 · 2026-12-14
