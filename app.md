# 项目名称：极简攒钱记账（HarmonyOS NEXT 单机版）

## 1. 项目概述与开发目标
- **目标平台**：HarmonyOS NEXT（API 12+，纯血鸿蒙，Stage 模型）
- **开发语言与框架**：ArkTS + ArkUI（声明式 UI）
- **核心定位**：无后端、零联网依赖、秒开秒记的个人极简记账工具。针对“日常消费控制”与“出差垫付/补贴隔离”场景设计，重点强化**月度预算剩余监控**与**储蓄率统计**。
- **工程要求**：代码结构清晰、严格遵循 ArkTS 静态类型检查规范（禁止使用 `any`、`unknown` 及运行时动态修改对象结构），所有组件与数据库操作需具备完整的错误处理。

---

## 2. 推荐目录结构
请在 `entry/src/main/ets/` 下按以下模块组织代码：

```text
entry/src/main/ets/
├── entryability/
│   └── EntryAbility.ets          # 应用入口，初始化 RdbStore 与 Preferences
├── model/
│   └── BillModel.ets             # 账单数据结构、分类枚举、场景枚举定义
├── database/
│   ├── RdbHelper.ets             # RelationalStore (SQLite) 单例封装与 CRUD/统计查询
│   └── PreferenceHelper.ets      # 用户偏好配置（月度日常预算上限、储蓄目标）
├── viewmodel/
│   └── BillViewModel.ets         # 页面状态聚合、月度收支与预算计算逻辑
├── components/
│   ├── BudgetHeaderCard.ets      # 首页顶部：本月预算剩余进度条 + 出差垫付独立统计卡片
│   ├── BillRecordItem.ets        # 账单列表项组件（支持左滑删除）
│   └── AddBillSheet.ets          # 记账半模态弹窗（场景切换 + 分类网格 + 带加减运算的数字键盘）
├── pages/
│   ├── Index.ets                 # 主入口页面（包含底部 Tabs：明细 / 统计）
│   └── StatisticsPage.ets        # 统计与备份页面（储蓄率看板、分类排行、CSV 导出）
└── utils/
    ├── DateUtil.ets              # 时间戳格式化、获取指定月份起止时间戳工具
    └── CsvExportUtil.ets         # 账单序列化为 CSV 并调用 DocumentViewPicker 导出
```

---

## 3. 数据层设计规范

### 3.1 数据模型 (`model/BillModel.ets`)
```typescript
export enum BillType {
  EXPENSE = 0, // 支出
  INCOME = 1   // 收入
}

export enum BillScene {
  DAILY = 'daily',                 // 日常消费（计入月度预算考核）
  BUSINESS_TRIP = 'business_trip', // 出差垫付/补贴（独立统计，不占用日常预算）
  SAVINGS = 'savings'              // 储蓄转入/工资入账
}

export interface BillRecord {
  id?: number;
  amount: number;        // 金额（元，保留两位小数）
  type: BillType;
  category: string;      // 分类名称（如：餐饮、交通、住宿、网购、人情、工资、补贴）
  scene: BillScene;
  remark: string;        // 备注
  recordDate: number;    // 账单发生时间戳（毫秒）
  createTime: number;    // 创建时间戳（毫秒）
}

export interface CategoryStat {
  category: string;
  totalAmount: number;
  percentage: number;
}
```

### 3.2 本地关系型数据库 (`database/RdbHelper.ets`)
使用 `@ohos.data.relationalStore` 创建本地数据库 `MinimalLedger.db`：
- **建表 SQL**：
  ```sql
  CREATE TABLE IF NOT EXISTS bill_records (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    amount REAL NOT NULL,
    type INTEGER NOT NULL,
    category TEXT NOT NULL,
    scene TEXT DEFAULT 'daily',
    remark TEXT,
    record_date INTEGER NOT NULL,
    create_time INTEGER NOT NULL
  );
  CREATE INDEX IF NOT EXISTS idx_date_scene ON bill_records(record_date, scene);
  ```
- **必须实现的数据库方法**：
  1. `initRdb(context: common.Context): Promise<void>`：在 `EntryAbility.onCreate` 中初始化并建表。
  2. `insertBill(bill: BillRecord): Promise<number>`：插入单条账单。
  3. `deleteBill(id: number): Promise<number>`：根据 ID 删除账单。
  4. `queryBillsByMonth(year: number, month: number): Promise<BillRecord[]>`：查询指定月份的所有账单，按 `record_date DESC, id DESC` 排序。
  5. `getMonthlySummary(year: number, month: number)`：通过 SQL `SUM` 聚合返回当月：
     - `dailyExpense`：`type = 0 AND scene = 'daily'` 的总支出
     - `tripExpense`：`type = 0 AND scene = 'business_trip'` 的出差垫付总额
     - `totalIncome`：`type = 1` 的总收入
  6. `getCategoryRanking(year: number, month: number, scene: BillScene): Promise<CategoryStat[]>`：按分类 `GROUP BY` 统计支出排行。
  7. `queryAllBills(): Promise<BillRecord[]>`：导出全量 CSV 时使用。

### 3.3 轻量配置存储 (`database/PreferenceHelper.ets`)
使用 `@ohos.data.preferences` 存储以下配置：
- `monthly_daily_budget`：默认 `4500`（元），代表每月日常消费预算上限。
- 点击首页预算卡片中的“设置预算”按钮时，可弹窗修改该数值并持久化。

---

## 4. 核心页面与交互规范

### 4.1 首页（明细 Tab - `pages/Index.ets`）
1. **顶部月份选择器**：支持 `< 2026年12月 >` 切换查看历史月份流水。
2. **预算与出差双看板 (`BudgetHeaderCard.ets`)**：
   - **主卡片（日常预算监控）**：显示 `本月日常剩余可用 = 月预算上限 - dailyExpense`。配合原生 `Progress` 进度条，剩余比例 > 30% 显示主题蓝色/绿色，剩余比例 <= 30% 变为橙色预警，超支变为红色。
   - **副卡片（出差流水隔离）**：并排展示 `本月出差垫付` 与 `本月总收入`，确保出差消费不干扰日常省钱心态。
3. **账单流水列表**：
   - 使用 `List` + `ListItemGroup` 按日期（如 `12月13日 周日`）分组渲染，组头显示当日日常支出小计。
   - 列表项支持 `swipeAction` 左滑出现红色“删除”按钮，删除后实时刷新顶部看板数据。
4. **悬浮记账按钮**：右下角圆形 `+` 按钮，点击通过 `.bindSheet()` 拉起高度约 `75%` 的半模态记账面板。

### 4.2 极速记账半模态弹窗 (`components/AddBillSheet.ets`)
要求 3 秒内完成单手记账操作：
1. **顶部场景分段控制器 (`SegmentButton` 或自定义 Tabs)**：
   - `日常支出` (`type=EXPENSE, scene=DAILY`)
   - `出差垫付` (`type=EXPENSE, scene=BUSINESS_TRIP`)
   - `收入/补贴` (`type=INCOME, scene=SAVINGS`)
2. **分类网格 (`Grid`)**：
   - 支出默认分类：`餐饮`、`交通`、`日用`、`网购`、`社交人情`、`居住水电`、`娱乐`、`其他`。
   - 收入默认分类：`工资`、`出差补贴`、`绩效奖金`、`其他收入`。
3. **日期与备注栏**：默认选中“今天”，点击可唤起 `DatePickerDialog` 补记历史账单；右侧提供单行 `TextInput` 输入备注。
4. **自定义计算器数字键盘**：
   - 布局：`1-9`、`0`、`.`、`删除(退格)`、`+`、`-`、`确定(保存)`。
   - **运算逻辑**：支持输入简单加减表达式（例如输入 `25.5+12`），屏幕实时显示算式与计算结果；当表达式包含 `+` 或 `-` 时，右下角按钮显示 `=`，点击计算结果；计算完成后按钮变为 `保存`，点击校验金额 `> 0` 后写入 SQLite 并关闭弹窗。

### 4.3 统计与导出页 (`pages/StatisticsPage.ets`)
1. **月度储蓄率看板**：
   - 计算公式：`储蓄率 = ((本月总收入 - 本月日常支出) / 本月总收入) * 100%`（若本月无收入则显示 `--`）。
   - 直观展示本月净结余金额，对比“65% 储蓄率目标”给出状态提示。
2. **日常消费分类排行榜**：
   - 筛选 `scene = 'daily'` 的支出，使用横向 `Progress` 条展示各分类金额与占比，从高到低排列。
3. **一键导出 CSV 备份**：
   - 点击“导出账单 (CSV)”按钮，调用 `@ohos.file.picker` 的 `DocumentViewPicker.save()` 让用户选择保存路径。
   - 生成带 UTF-8 BOM 头（`\uFEFF`）的 CSV 文本（防止 Excel 打开中文乱码），包含列：`日期,收支类型,场景,分类,金额,备注`。

---

## 5. 给 AI 助手（Agy）的分步执行指令
请按以下 4 个阶段依次生成代码，每完成一个阶段确保无 ArkTS 编译报错后再进入下一步：
1. **阶段一**：创建 `model/BillModel.ets`、`utils/DateUtil.ets`、`database/PreferenceHelper.ets` 和 `database/RdbHelper.ets`，完成底层数据存储与 SQL 聚合逻辑。
2. **阶段二**：编写 `components/AddBillSheet.ets`，重点完善自定义数字键盘的加减法表达式求值状态机与分类切换逻辑。
3. **阶段三**：编写 `components/BudgetHeaderCard.ets`、`components/BillRecordItem.ets` 与 `pages/Index.ets`，实现首页月度切换、预算进度条预警、流水按日分组及左滑删除。
4. **阶段四**：编写 `utils/CsvExportUtil.ets` 与 `pages/StatisticsPage.ets`，接入底部导航栏并联调全流程。
```

### 给你的使用小建议：
把上面整份文档发给 Agy 时，可以附带一句提示词：
> **“请严格按照这份 PRD 文档的目录结构和 ArkTS 规范，先执行【阶段一】，生成数据模型与数据库封装层代码。”**

按阶段一步步让它生成并放进 DevEco Studio 里编译，比一次性让它吐出十几个文件更容易跑通、也更容易排查小报错。如果在真机调试或某个组件报错时，直接把报错日志贴回来就行。