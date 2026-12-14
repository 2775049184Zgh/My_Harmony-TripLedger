# 记账（TripLedger）

一款基于 **HarmonyOS（Stage 模型 · ArkTS + ArkUI）** 打造的纯单机、零联网个人极简记账应用。  
围绕 **日常月度预算控制**、**出差垫付 / 报销回款与净补助隔离** 以及 **端侧离线语音记账** 场景设计，专注秒开秒记与本地隐私存储。

---

## 核心功能

- **四场景清晰隔离记账**
  - **日常支出**：计入月度日常预算考核（餐饮、交通、日用、网购、社交人情、居住水电、娱乐、其他）。
  - **出差垫付**：独立累计入「待报销垫付池」，不占用当月日常消费预算（支持住宿、交通、餐饮等分类）。
  - **报销到账核销**：一次性到账金额自动拆分为「冲抵垫付本金」与「净得纯出差补助」，避免垫付回款虚增个人真实收入。
  - **真实净收入**：记录工资、出差补助、绩效奖金等真实入账。
- **月度预算与待报销看板**
  - 首页实时展示本月剩余预算、预算消耗进度与当前待报销垫付余额。
  - 支持快速切换任意月份、按场景（全部 / 日常 / 出差 / 收入）筛选明细、点击编辑与左滑删除。
- **端侧离线语音记账**
  - 集成 HarmonyOS CoreSpeechKit 纯端侧离线语音识别（`online: 1`），支持长按悬浮 `+` 按钮直接说话记账。
  - 本地规则解析金额、收支场景、消费分类、日期与备注并自动回填表单，可在设置页自由开关。
- **月度 / 年度统计与储蓄率分析**
  - 计算真实储蓄率：`储蓄率 = (真实净收入 - 日常支出) ÷ 真实净收入`（不包含出差垫付回款本金）。
  - 支持自定义储蓄率目标、分类支出排行与年度 12 个月收支趋势视图。
- **纯本地隐私存储与 CSV 备份**
  - 使用 `@kit.ArkData`（RelationalStore SQLite + Preferences）纯本地持久化，不申请网络权限、无任何后端服务。
  - 支持通过系统 `DocumentViewPicker` 一键导出带 UTF-8 BOM 的 CSV 账单文件，可直接用 Excel / WPS 打开。

---

## 技术栈与项目结构

- **语言与框架**：ArkTS、ArkUI（Stage 模型）
- **本地存储**：RelationalStore（SQLite）、Preferences
- **系统能力**：CoreSpeechKit（离线语音识别）、CoreFileKit（CSV 文件导出）、ArkUI 光学玻璃材质与粒子动效

```text
TripLedger/
├── AppScope/                          # 应用级配置与分层图标资源
├── entry/
│   └── src/main/
│       ├── module.json5               # 模块配置与麦克风权限声明
│       ├── ets/
│       │   ├── entryability/          # 应用入口与生命周期管理
│       │   ├── model/                 # 账单、分类、统计数据模型
│       │   ├── database/              # SQLite (RdbHelper) 与偏好存储 (PreferenceHelper)
│       │   ├── viewmodel/             # 月度/年度看板聚合与业务逻辑
│       │   ├── pages/                 # 明细首页 (Index)、统计页 (StatisticsPage)、设置页 (SettingsPage)
│       │   ├── components/            # 记账弹窗、预算卡片、账单条目、月份切换与粒子动效
│       │   └── utils/                 # 离线语音服务、语音解析器、日期工具、CSV 导出工具
│       └── resources/                 # 图标、文案、颜色与主题资源
├── build-profile.json5                # 工程构建配置
├── oh-package.json5                   # 依赖声明
├── LICENSE                            # MIT 开源许可协议
└── README.md
```

---

## 构建与运行

### 环境要求
- **IDE**：DevEco Studio（支持 HarmonyOS 6 / 7，SDK `26.0.0` ~ `26.0.1`）
- **设备**：HarmonyOS 真机或模拟器（离线语音识别需在支持 CoreSpeechKit 的真机上体验）

### 本地运行步骤
1. 克隆本仓库：
   ```bash
   git clone git@github.com:2775049184Zgh/My_Harmony-TripLedger.git
   ```
2. 使用 **DevEco Studio** 打开项目根目录，等待 `ohpm` 与 `hvigor` 自动同步依赖。
3. 在 DevEco Studio 中打开 `File -> Project Structure -> Signing Configs` 配置你自己的本地调试签名（本地 `.sign/` 目录及证书文件已加入 `.gitignore`，不会被提交到仓库）。
4. 连接真机或启动模拟器，点击 **Run** 编译安装即可。

---

## 隐私与权限说明

- **零网络权限**：本应用不声明 `ohos.permission.INTERNET`，所有账单和预算配置仅保存在设备本地沙箱中。
- **麦克风权限（`ohos.permission.MICROPHONE`）**：仅在用户主动触发语音记账时按需申请，用于端侧离线语音转文字，音频不上传至任何服务器。

---

## 许可协议

本项目采用 [MIT License](./LICENSE) 开源许可协议，详情请查阅 `LICENSE` 文件。
