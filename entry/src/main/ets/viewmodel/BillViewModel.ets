import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AnnualSavingsSummary,
  BillRecord,
  BillScene,
  BillType,
  CATEGORY_TRIP_REIMBURSE,
  CATEGORY_TRIP_SUBSIDY,
  CategoryStat,
  DailyBillGroup,
  MonthlySummary,
  MonthlyTrendPoint,
  ReimbursementSettlementInput,
  TripReimburseAccountSummary,
  formatMoney,
  roundMoney
} from '../model/BillModel';
import { RdbHelper } from '../database/RdbHelper';
import {
  AppSettings,
  DEFAULT_MONTHLY_DAILY_BUDGET,
  DEFAULT_SAVINGS_RATE_TARGET,
  PreferenceHelper
} from '../database/PreferenceHelper';
import { DateUtil } from '../utils/DateUtil';

const DOMAIN: number = 0x0001;
const TAG: string = 'BillViewModel';

export interface MonthlyDashboardData {
  budgetLimit: number;
  savingsRateTarget: number;
  summary: MonthlySummary;
  tripAccount: TripReimburseAccountSummary;
  annualSavings: AnnualSavingsSummary;
  remainingBudget: number;
  remainingRatio: number; // 0 ~ 1（超支为负数）
  usedRatio: number;      // 0 ~ 100
  savingsRate: number | null;        // 本月真实储蓄率（含当月净出差补助，不含垫付回款本金）
  regularSavingsRate: number | null; // 本月常规储蓄率（仅基于工资等常规收入，平滑波动）
  netBalance: number;     // 本月真实净结余 = totalIncome - dailyExpense
  dailyGroups: DailyBillGroup[];
  dailyCategoryRanking: CategoryStat[];
  tripCategoryRanking: CategoryStat[];
  yearDailyCategoryRanking: CategoryStat[];
  yearTripCategoryRanking: CategoryStat[];
  annualMonthlyTrend: MonthlyTrendPoint[];
  totalBillCount: number;
  allTimeBillCount: number;
  appSettings: AppSettings;
}

export class BillViewModel {
  private static instance: BillViewModel | null = null;
  private rdbHelper: RdbHelper = RdbHelper.getInstance();
  private prefHelper: PreferenceHelper = PreferenceHelper.getInstance();

  private constructor() {
  }

  public static getInstance(): BillViewModel {
    if (BillViewModel.instance === null) {
      BillViewModel.instance = new BillViewModel();
    }
    return BillViewModel.instance;
  }

  public async ensureInitialized(context: common.Context): Promise<void> {
    await Promise.all([
      this.rdbHelper.initRdb(context),
      this.prefHelper.initPreferences(context)
    ]);
  }

  public async loadMonthlyDashboard(year: number, month: number): Promise<MonthlyDashboardData> {
    try {
      let budgetLimit: number = DEFAULT_MONTHLY_DAILY_BUDGET;
      let savingsRateTarget: number = DEFAULT_SAVINGS_RATE_TARGET;
      let summary: MonthlySummary = {
        dailyExpense: 0,
        tripExpense: 0,
        tripReimbursed: 0,
        salaryIncome: 0,
        tripSubsidyIncome: 0,
        otherIncome: 0,
        totalIncome: 0
      };
      let tripAccount: TripReimburseAccountSummary = {
        totalTripExpense: 0,
        totalTripReimbursed: 0,
        pendingReimbursement: 0,
        yearTripExpense: 0,
        yearTripReimbursed: 0,
        yearTripSubsidy: 0
      };
      let annualSavings: AnnualSavingsSummary = {
        year,
        yearDailyExpense: 0,
        yearSalaryIncome: 0,
        yearTripSubsidy: 0,
        yearOtherIncome: 0,
        yearRealIncome: 0,
        yearNetBalance: 0,
        yearSavingsRate: null
      };
      let bills: BillRecord[] = [];
      let dailyCategoryRanking: CategoryStat[] = [];
      let tripCategoryRanking: CategoryStat[] = [];
      let yearDailyCategoryRanking: CategoryStat[] = [];
      let yearTripCategoryRanking: CategoryStat[] = [];
      let annualMonthlyTrend: MonthlyTrendPoint[] = [];
      let allTimeBillCount: number = 0;
      let appSettings: AppSettings = { longPressVoiceEnabled: true };

      const tasks: Promise<void>[] = [
        this.prefHelper.getMonthlyDailyBudget().then((val: number) => {
          budgetLimit = val;
        }),
        this.prefHelper.getSavingsRateTarget().then((val: number) => {
          savingsRateTarget = val;
        }),
        this.rdbHelper.getMonthlySummary(year, month).then((val: MonthlySummary) => {
          summary = val;
        }),
        this.rdbHelper.getTripAccountSummary(year).then((val: TripReimburseAccountSummary) => {
          tripAccount = val;
        }),
        this.rdbHelper.getAnnualSavingsSummary(year).then((val: AnnualSavingsSummary) => {
          annualSavings = val;
        }),
        this.rdbHelper.queryBillsByMonth(year, month).then((val: BillRecord[]) => {
          bills = val;
        }),
        this.rdbHelper.getCategoryRanking(year, month, BillScene.DAILY).then((val: CategoryStat[]) => {
          dailyCategoryRanking = val;
        }),
        this.rdbHelper.getCategoryRanking(year, month, BillScene.BUSINESS_TRIP).then((val: CategoryStat[]) => {
          tripCategoryRanking = val;
        }),
        this.rdbHelper.getAnnualCategoryRanking(year, BillScene.DAILY).then((val: CategoryStat[]) => {
          yearDailyCategoryRanking = val;
        }),
        this.rdbHelper.getAnnualCategoryRanking(year, BillScene.BUSINESS_TRIP).then((val: CategoryStat[]) => {
          yearTripCategoryRanking = val;
        }),
        this.rdbHelper.getAnnualMonthlyTrend(year).then((val: MonthlyTrendPoint[]) => {
          annualMonthlyTrend = val;
        }),
        this.rdbHelper.getTotalBillCount().then((val: number) => {
          allTimeBillCount = val;
        }),
        this.prefHelper.getAppSettings().then((val: AppSettings) => {
          appSettings = val;
        })
      ];
      await Promise.all(tasks);

      const safeBudget: number = budgetLimit > 0 ? budgetLimit : DEFAULT_MONTHLY_DAILY_BUDGET;
      const remainingBudget: number = roundMoney(safeBudget - summary.dailyExpense);
      const remainingRatio: number = remainingBudget / safeBudget;
      const rawUsedPercent: number = (summary.dailyExpense / safeBudget) * 100;
      const usedRatio: number = Math.min(100, Math.max(0, Math.round(rawUsedPercent * 10) / 10));

      const netBalance: number = roundMoney(summary.totalIncome - summary.dailyExpense);
      const savingsRate: number | null = summary.totalIncome > 0
        ? Math.round(((summary.totalIncome - summary.dailyExpense) / summary.totalIncome) * 1000) / 10
        : null;

      const regularIncome: number = roundMoney(summary.salaryIncome + summary.otherIncome);
      const regularSavingsRate: number | null = regularIncome > 0
        ? Math.round(((regularIncome - summary.dailyExpense) / regularIncome) * 1000) / 10
        : null;

      const dailyGroups: DailyBillGroup[] = this.groupBillsByDate(bills);

      return {
        budgetLimit: safeBudget,
        savingsRateTarget: savingsRateTarget > 0 ? savingsRateTarget : DEFAULT_SAVINGS_RATE_TARGET,
        summary,
        tripAccount,
        annualSavings,
        remainingBudget,
        remainingRatio,
        usedRatio,
        savingsRate,
        regularSavingsRate,
        netBalance,
        dailyGroups,
        dailyCategoryRanking,
        tripCategoryRanking,
        yearDailyCategoryRanking,
        yearTripCategoryRanking,
        annualMonthlyTrend,
        totalBillCount: bills.length,
        allTimeBillCount,
        appSettings
      };
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'loadMonthlyDashboard failed: %{public}s', errMsg);
      throw new Error(`加载月度数据失败: ${errMsg}`);
    }
  }

  public async addBill(bill: BillRecord): Promise<number> {
    return this.rdbHelper.insertBill(bill);
  }

  public async updateBill(bill: BillRecord): Promise<number> {
    return this.rdbHelper.updateBill(bill);
  }

  /**
   * 周期性出差报销打款智能拆分入账：
   * 将银行卡一次性到账拆分为「垫付回款(冲抵公司欠款)」与「净出差补助(计入真实收入)」
   */
  public async settleTripReimbursement(input: ReimbursementSettlementInput): Promise<void> {
    const total: number = roundMoney(input.totalReceived);
    const principal: number = Math.min(total, Math.max(0, roundMoney(input.reimbursePrincipal)));
    const subsidy: number = Math.max(0, roundMoney(total - principal));

    if (total <= 0) {
      throw new Error('到账金额必须大于 0');
    }

    const now: number = Date.now();
    const userNote: string = input.remark.trim();
    const batch: BillRecord[] = [];

    if (principal > 0) {
      const baseNote: string = `报销总额¥${formatMoney(total)}，冲抵垫付`;
      batch.push({
        amount: principal,
        type: BillType.INCOME,
        category: CATEGORY_TRIP_REIMBURSE,
        scene: BillScene.TRIP_REIMBURSE,
        remark: userNote.length > 0 ? `${userNote} · ${baseNote}` : baseNote,
        recordDate: input.recordDate,
        createTime: now
      });
    }

    if (subsidy > 0) {
      const baseNote: string = principal > 0
        ? `报销总额¥${formatMoney(total)}，扣垫付后净补助`
        : '纯出差补助入账';
      batch.push({
        amount: subsidy,
        type: BillType.INCOME,
        category: CATEGORY_TRIP_SUBSIDY,
        scene: BillScene.SAVINGS,
        remark: userNote.length > 0 ? `${userNote} · ${baseNote}` : baseNote,
        recordDate: input.recordDate,
        createTime: now + 1
      });
    }

    await this.rdbHelper.insertBillsBatch(batch);
  }

  public async removeBill(id: number): Promise<number> {
    return this.rdbHelper.deleteBill(id);
  }

  public async clearAllBills(): Promise<number> {
    return this.rdbHelper.clearAllBills();
  }

  public async setLongPressVoiceEnabled(enabled: boolean): Promise<void> {
    await this.prefHelper.setLongPressVoiceEnabled(enabled);
  }

  public async updateMonthlyBudget(newBudget: number): Promise<void> {
    await this.prefHelper.setMonthlyDailyBudget(newBudget);
  }

  public async updateSavingsRateTarget(newTarget: number): Promise<void> {
    await this.prefHelper.setSavingsRateTarget(newTarget);
  }

  public async getAllBillsForExport(): Promise<BillRecord[]> {
    return this.rdbHelper.queryAllBills();
  }

  public groupBillsByDate(bills: BillRecord[]): DailyBillGroup[] {
    const groups: DailyBillGroup[] = [];
    const groupIndexMap: Map<string, number> = new Map<string, number>();

    for (let i = 0; i < bills.length; i++) {
      const item: BillRecord = bills[i];
      const dateKey: string = DateUtil.formatDate(item.recordDate);
      const existingIndex: number | undefined = groupIndexMap.get(dateKey);

      const isDailyExp: boolean = item.type === BillType.EXPENSE && item.scene === BillScene.DAILY;
      const isTripExp: boolean = item.type === BillType.EXPENSE && item.scene === BillScene.BUSINESS_TRIP;
      const isReimburse: boolean = item.type === BillType.INCOME && item.scene === BillScene.TRIP_REIMBURSE;
      const isRealIncome: boolean = item.type === BillType.INCOME && item.scene === BillScene.SAVINGS;

      if (existingIndex === undefined) {
        const newGroup: DailyBillGroup = {
          dateKey,
          dateLabel: DateUtil.formatDayGroupHeader(item.recordDate),
          dailyExpenseSum: isDailyExp ? item.amount : 0,
          tripExpenseSum: isTripExp ? item.amount : 0,
          reimburseSum: isReimburse ? item.amount : 0,
          incomeSum: isRealIncome ? item.amount : 0,
          records: [item]
        };
        groupIndexMap.set(dateKey, groups.length);
        groups.push(newGroup);
      } else {
        const targetGroup: DailyBillGroup = groups[existingIndex];
        targetGroup.records.push(item);
        if (isRealIncome) {
          targetGroup.incomeSum = roundMoney(targetGroup.incomeSum + item.amount);
        } else if (isReimburse) {
          targetGroup.reimburseSum = roundMoney(targetGroup.reimburseSum + item.amount);
        } else if (isTripExp) {
          targetGroup.tripExpenseSum = roundMoney(targetGroup.tripExpenseSum + item.amount);
        } else {
          targetGroup.dailyExpenseSum = roundMoney(targetGroup.dailyExpenseSum + item.amount);
        }
      }
    }
    return groups;
  }

  public createEmptyDashboard(): MonthlyDashboardData {
    const currentYear: number = new Date().getFullYear();
    return {
      budgetLimit: DEFAULT_MONTHLY_DAILY_BUDGET,
      savingsRateTarget: DEFAULT_SAVINGS_RATE_TARGET,
      summary: {
        dailyExpense: 0,
        tripExpense: 0,
        tripReimbursed: 0,
        salaryIncome: 0,
        tripSubsidyIncome: 0,
        otherIncome: 0,
        totalIncome: 0
      },
      tripAccount: {
        totalTripExpense: 0,
        totalTripReimbursed: 0,
        pendingReimbursement: 0,
        yearTripExpense: 0,
        yearTripReimbursed: 0,
        yearTripSubsidy: 0
      },
      annualSavings: {
        year: currentYear,
        yearDailyExpense: 0,
        yearSalaryIncome: 0,
        yearTripSubsidy: 0,
        yearOtherIncome: 0,
        yearRealIncome: 0,
        yearNetBalance: 0,
        yearSavingsRate: null
      },
      remainingBudget: DEFAULT_MONTHLY_DAILY_BUDGET,
      remainingRatio: 1,
      usedRatio: 0,
      savingsRate: null,
      regularSavingsRate: null,
      netBalance: 0,
      dailyGroups: [],
      dailyCategoryRanking: [],
      tripCategoryRanking: [],
      yearDailyCategoryRanking: [],
      yearTripCategoryRanking: [],
      annualMonthlyTrend: [],
      totalBillCount: 0,
      allTimeBillCount: 0,
      appSettings: {
        longPressVoiceEnabled: true
      }
    };
  }
}
