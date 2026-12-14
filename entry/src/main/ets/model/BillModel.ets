export enum BillType {
  EXPENSE = 0, // 支出
  INCOME = 1   // 收入 / 回款
}

export enum BillScene {
  DAILY = 'daily',                 // 日常消费（计入月度预算考核）
  BUSINESS_TRIP = 'business_trip', // 出差垫付（累计入待报销池，不占用日常预算）
  TRIP_REIMBURSE = 'trip_reimburse', // 出差垫付回款（冲抵历史垫付本金，不重复计入个人净收入）
  SAVINGS = 'savings'              // 真实净收入（固定工资、净出差补助、绩效奖金等）
}

export const CATEGORY_SALARY: string = '工资';
export const CATEGORY_TRIP_SUBSIDY: string = '出差补助';
export const CATEGORY_TRIP_REIMBURSE: string = '垫付回款';

export interface BillRecord {
  id?: number;
  amount: number;        // 金额（元，保留两位小数）
  type: BillType;
  category: string;      // 分类名称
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

export interface MonthlySummary {
  dailyExpense: number;      // 本月日常支出
  tripExpense: number;       // 本月新增出差垫付
  tripReimbursed: number;    // 本月冲抵垫付回款（本金回收，非净收入）
  salaryIncome: number;      // 本月固定工资
  tripSubsidyIncome: number; // 本月纯出差补助（净收入）
  otherIncome: number;       // 本月奖金与其他收入
  totalIncome: number;       // 本月真实净收入（工资 + 净补助 + 奖金/其他，不含垫付回款）
}

export interface TripReimburseAccountSummary {
  totalTripExpense: number;     // 历史累计出差垫付
  totalTripReimbursed: number;  // 历史累计垫付回款
  pendingReimbursement: number; // 当前待报销垫付余额（公司欠款）
  yearTripExpense: number;      // 本年累计出差垫付
  yearTripReimbursed: number;   // 本年累计已回款本金
  yearTripSubsidy: number;      // 本年累计净赚出差补助
}

export interface AnnualSavingsSummary {
  year: number;
  yearDailyExpense: number;
  yearSalaryIncome: number;
  yearTripSubsidy: number;
  yearOtherIncome: number;
  yearRealIncome: number;
  yearNetBalance: number;
  yearSavingsRate: number | null;
}

export interface MonthlyTrendPoint {
  month: number;        // 1 - 12
  dailyExpense: number; // 当月日常支出
  realIncome: number;   // 当月真实净收入（不含回款本金）
  tripExpense: number;  // 当月出差垫付
}

export interface ReimbursementSettlementInput {
  totalReceived: number;      // 银行卡实际一次性到账总额
  reimbursePrincipal: number; // 冲抵垫付本金
  netSubsidy: number;         // 净得纯出差补助
  recordDate: number;
  remark: string;
}

export interface DailyBillGroup {
  dateKey: string;       // YYYY-MM-DD
  dateLabel: string;     // 例如：12月13日 周日
  dailyExpenseSum: number;
  tripExpenseSum: number;
  reimburseSum: number;
  incomeSum: number;
  records: BillRecord[];
}

export interface CategoryMeta {
  name: string;
  icon: Resource;
  color: string;
  bgColor: string;
}

export const DAILY_EXPENSE_CATEGORIES: CategoryMeta[] = [
  { name: '餐饮', icon: $r('app.media.ic_cat_food'), color: '#EA580C', bgColor: '#FFF3E8' },
  { name: '交通', icon: $r('app.media.ic_cat_transport'), color: '#2563EB', bgColor: '#EAF2FF' },
  { name: '日用', icon: $r('app.media.ic_cat_daily'), color: '#0891B2', bgColor: '#E6F9FC' },
  { name: '网购', icon: $r('app.media.ic_cat_shopping'), color: '#DB2777', bgColor: '#FCECF4' },
  { name: '社交人情', icon: $r('app.media.ic_cat_social'), color: '#DC2626', bgColor: '#FEECEC' },
  { name: '居住水电', icon: $r('app.media.ic_cat_housing'), color: '#7C3AED', bgColor: '#F3EEFF' },
  { name: '娱乐', icon: $r('app.media.ic_cat_fun'), color: '#D97706', bgColor: '#FEF6E4' },
  { name: '其他', icon: $r('app.media.ic_cat_other'), color: '#4B5563', bgColor: '#F1F3F6' }
];

export const TRIP_EXPENSE_CATEGORIES: CategoryMeta[] = [
  { name: '餐饮', icon: $r('app.media.ic_cat_food'), color: '#EA580C', bgColor: '#FFF3E8' },
  { name: '交通', icon: $r('app.media.ic_cat_transport'), color: '#2563EB', bgColor: '#EAF2FF' },
  { name: '住宿', icon: $r('app.media.ic_cat_hotel'), color: '#4F46E5', bgColor: '#EEF0FF' },
  { name: '日用', icon: $r('app.media.ic_cat_daily'), color: '#0891B2', bgColor: '#E6F9FC' },
  { name: '网购', icon: $r('app.media.ic_cat_shopping'), color: '#DB2777', bgColor: '#FCECF4' },
  { name: '社交人情', icon: $r('app.media.ic_cat_social'), color: '#DC2626', bgColor: '#FEECEC' },
  { name: '娱乐', icon: $r('app.media.ic_cat_fun'), color: '#D97706', bgColor: '#FEF6E4' },
  { name: '其他', icon: $r('app.media.ic_cat_other'), color: '#4B5563', bgColor: '#F1F3F6' }
];

export const INCOME_CATEGORIES: CategoryMeta[] = [
  { name: CATEGORY_SALARY, icon: $r('app.media.ic_cat_salary'), color: '#059669', bgColor: '#E7F8F1' },
  { name: CATEGORY_TRIP_SUBSIDY, icon: $r('app.media.ic_cat_subsidy'), color: '#0284C7', bgColor: '#E8F6FE' },
  { name: '绩效奖金', icon: $r('app.media.ic_cat_bonus'), color: '#D97706', bgColor: '#FEF6E4' },
  { name: '其他收入', icon: $r('app.media.ic_income'), color: '#16A34A', bgColor: '#EAF9EE' }
];

export const REIMBURSE_CATEGORY_META: CategoryMeta = {
  name: CATEGORY_TRIP_REIMBURSE,
  icon: $r('app.media.ic_reimburse'),
  color: '#0284C7',
  bgColor: '#E6F4FE'
};

export function getCategoriesForScene(scene: BillScene): CategoryMeta[] {
  if (scene === BillScene.BUSINESS_TRIP) {
    return TRIP_EXPENSE_CATEGORIES;
  }
  if (scene === BillScene.SAVINGS) {
    return INCOME_CATEGORIES;
  }
  return DAILY_EXPENSE_CATEGORIES;
}

export function getCategoryMeta(category: string): CategoryMeta {
  if (category === CATEGORY_TRIP_REIMBURSE) {
    return REIMBURSE_CATEGORY_META;
  }
  if (category === '出差补贴') {
    return INCOME_CATEGORIES[1];
  }
  const allLists: CategoryMeta[][] = [
    DAILY_EXPENSE_CATEGORIES,
    TRIP_EXPENSE_CATEGORIES,
    INCOME_CATEGORIES
  ];
  for (let i = 0; i < allLists.length; i++) {
    const list: CategoryMeta[] = allLists[i];
    for (let j = 0; j < list.length; j++) {
      if (list[j].name === category) {
        return list[j];
      }
    }
  }
  return { name: category, icon: $r('app.media.ic_cat_other'), color: '#4B5563', bgColor: '#F1F3F6' };
}

export function getSceneLabel(scene: BillScene): string {
  switch (scene) {
    case BillScene.DAILY:
      return '日常消费';
    case BillScene.BUSINESS_TRIP:
      return '出差垫付';
    case BillScene.TRIP_REIMBURSE:
      return '出差回款';
    case BillScene.SAVINGS:
      return '真实收入';
    default:
      return '日常消费';
  }
}

export function getBillTypeLabel(type: BillType): string {
  return type === BillType.INCOME ? '收入' : '支出';
}

export function roundMoney(value: number): number {
  if (!Number.isFinite(value)) {
    return 0;
  }
  const sign: number = value < 0 ? -1 : 1;
  const rounded: number = Math.round((Math.abs(value) + Number.EPSILON) * 100) / 100;
  return rounded === 0 ? 0 : sign * rounded;
}

export function formatMoney(value: number): string {
  const safeVal: number = Number.isFinite(value) ? value : 0;
  return safeVal.toFixed(2);
}
