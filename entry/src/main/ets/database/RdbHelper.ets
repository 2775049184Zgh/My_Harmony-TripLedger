import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  AnnualSavingsSummary,
  BillRecord,
  BillScene,
  BillType,
  CATEGORY_SALARY,
  CATEGORY_TRIP_SUBSIDY,
  CategoryStat,
  MonthlySummary,
  MonthlyTrendPoint,
  TripReimburseAccountSummary,
  roundMoney
} from '../model/BillModel';
import { DateUtil, MonthRange } from '../utils/DateUtil';

const DOMAIN: number = 0x0001;
const TAG: string = 'RdbHelper';

const DB_NAME: string = 'MinimalLedger.db';
const TABLE_BILL_RECORDS: string = 'bill_records';

const SQL_CREATE_TABLE: string = `
CREATE TABLE IF NOT EXISTS bill_records (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  amount REAL NOT NULL,
  type INTEGER NOT NULL,
  category TEXT NOT NULL,
  scene TEXT DEFAULT 'daily',
  remark TEXT,
  record_date INTEGER NOT NULL,
  create_time INTEGER NOT NULL
);`;

const SQL_CREATE_INDEX: string =
  'CREATE INDEX IF NOT EXISTS idx_date_scene ON bill_records(record_date, scene);';

export class RdbHelper {
  private static instance: RdbHelper | null = null;
  private rdbStore: relationalStore.RdbStore | null = null;
  private initPromise: Promise<void> | null = null;

  private constructor() {
  }

  public static getInstance(): RdbHelper {
    if (RdbHelper.instance === null) {
      RdbHelper.instance = new RdbHelper();
    }
    return RdbHelper.instance;
  }

  public async initRdb(context: common.Context): Promise<void> {
    if (this.rdbStore !== null) {
      return;
    }
    if (this.initPromise !== null) {
      return this.initPromise;
    }
    this.initPromise = this.doInit(context);
    try {
      await this.initPromise;
    } finally {
      this.initPromise = null;
    }
  }

  private async doInit(context: common.Context): Promise<void> {
    try {
      const storeConfig: relationalStore.StoreConfig = {
        name: DB_NAME,
        securityLevel: relationalStore.SecurityLevel.S1
      };
      const store: relationalStore.RdbStore = await relationalStore.getRdbStore(context, storeConfig);
      await store.executeSql(SQL_CREATE_TABLE);
      await store.executeSql(SQL_CREATE_INDEX);
      this.rdbStore = store;
      hilog.info(DOMAIN, TAG, 'MinimalLedger.db initialized successfully.');
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'Failed to initialize RdbStore: %{public}s', errMsg);
      throw new Error(`RdbStore init failed: ${errMsg}`);
    }
  }

  private async ensureStore(): Promise<relationalStore.RdbStore> {
    if (this.initPromise !== null) {
      await this.initPromise;
    }
    if (this.rdbStore === null) {
      throw new Error('RdbStore is not initialized.');
    }
    return this.rdbStore;
  }

  public async insertBill(bill: BillRecord): Promise<number> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    try {
      const valueBucket: relationalStore.ValuesBucket = {
        'amount': roundMoney(bill.amount),
        'type': bill.type,
        'category': bill.category,
        'scene': bill.scene,
        'remark': bill.remark,
        'record_date': bill.recordDate,
        'create_time': bill.createTime
      };
      const rowId: number = await store.insert(TABLE_BILL_RECORDS, valueBucket);
      hilog.info(DOMAIN, TAG, 'Inserted bill record with rowId=%{public}d', rowId);
      return rowId;
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'insertBill failed: %{public}s', errMsg);
      throw new Error(`写入账单失败: ${errMsg}`);
    }
  }

  public async insertBillsBatch(bills: BillRecord[]): Promise<void> {
    if (bills.length === 0) {
      return;
    }
    const store: relationalStore.RdbStore = await this.ensureStore();
    store.beginTransaction();
    try {
      for (let i = 0; i < bills.length; i++) {
        const bill: BillRecord = bills[i];
        const valueBucket: relationalStore.ValuesBucket = {
          'amount': roundMoney(bill.amount),
          'type': bill.type,
          'category': bill.category,
          'scene': bill.scene,
          'remark': bill.remark,
          'record_date': bill.recordDate,
          'create_time': bill.createTime
        };
        await store.insert(TABLE_BILL_RECORDS, valueBucket);
      }
      store.commit();
      hilog.info(DOMAIN, TAG, 'Inserted %{public}d bills in transaction.', bills.length);
    } catch (err) {
      try {
        store.rollBack();
      } catch (rbErr) {
        const rbMsg: string = rbErr instanceof Error ? rbErr.message : JSON.stringify(rbErr);
        hilog.error(DOMAIN, TAG, 'insertBillsBatch rollBack failed: %{public}s', rbMsg);
      }
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'insertBillsBatch failed: %{public}s', errMsg);
      throw new Error(`批量写入账单失败: ${errMsg}`);
    }
  }

  public async updateBill(bill: BillRecord): Promise<number> {
    if (bill.id === undefined) {
      throw new Error('更新账单缺少有效的 ID');
    }
    const store: relationalStore.RdbStore = await this.ensureStore();
    try {
      const valueBucket: relationalStore.ValuesBucket = {
        'amount': roundMoney(bill.amount),
        'type': bill.type,
        'category': bill.category,
        'scene': bill.scene,
        'remark': bill.remark,
        'record_date': bill.recordDate
      };
      const predicates = new relationalStore.RdbPredicates(TABLE_BILL_RECORDS);
      predicates.equalTo('id', bill.id);
      const affectedRows: number = await store.update(valueBucket, predicates);
      hilog.info(DOMAIN, TAG, 'Updated bill id=%{public}d, affected=%{public}d', bill.id, affectedRows);
      return affectedRows;
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'updateBill failed: %{public}s', errMsg);
      throw new Error(`更新账单失败: ${errMsg}`);
    }
  }

  public async deleteBill(id: number): Promise<number> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    try {
      const predicates = new relationalStore.RdbPredicates(TABLE_BILL_RECORDS);
      predicates.equalTo('id', id);
      const affectedRows: number = await store.delete(predicates);
      hilog.info(DOMAIN, TAG, 'Deleted bill id=%{public}d, affected=%{public}d', id, affectedRows);
      return affectedRows;
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'deleteBill failed: %{public}s', errMsg);
      throw new Error(`删除账单失败: ${errMsg}`);
    }
  }

  public async clearAllBills(): Promise<number> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    try {
      const predicates = new relationalStore.RdbPredicates(TABLE_BILL_RECORDS);
      const affectedRows: number = await store.delete(predicates);
      hilog.info(DOMAIN, TAG, 'Cleared all bills, affected=%{public}d', affectedRows);
      return affectedRows;
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'clearAllBills failed: %{public}s', errMsg);
      throw new Error(`清空账单失败: ${errMsg}`);
    }
  }

  public async getTotalBillCount(): Promise<number> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await store.querySql('SELECT COUNT(*) AS cnt FROM bill_records', []);
      if (resultSet.goToFirstRow()) {
        const idx: number = resultSet.getColumnIndex('cnt');
        return resultSet.isColumnNull(idx) ? 0 : resultSet.getLong(idx);
      }
      return 0;
    } catch (_err) {
      return 0;
    } finally {
      this.safeCloseResultSet(resultSet);
    }
  }

  public async queryBillsByMonth(year: number, month: number): Promise<BillRecord[]> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    const range: MonthRange = DateUtil.getMonthRange(year, month);
    const sql: string =
      'SELECT id, amount, type, category, scene, remark, record_date, create_time ' +
      'FROM bill_records ' +
      'WHERE record_date >= ? AND record_date <= ? ' +
      'ORDER BY record_date DESC, id DESC';
    const args: relationalStore.ValueType[] = [range.startTime, range.endTime];

    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await store.querySql(sql, args);
      return this.parseBillRecords(resultSet);
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'queryBillsByMonth failed: %{public}s', errMsg);
      throw new Error(`查询月度账单失败: ${errMsg}`);
    } finally {
      this.safeCloseResultSet(resultSet);
    }
  }

  /**
   * 月度汇总：严格区分「真实净收入（工资+净补助+奖金）」与「出差垫付回款本金」
   */
  public async getMonthlySummary(year: number, month: number): Promise<MonthlySummary> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    const range: MonthRange = DateUtil.getMonthRange(year, month);
    const sql: string =
      'SELECT ' +
      'COALESCE(SUM(CASE WHEN type = 0 AND scene = ? THEN amount ELSE 0 END), 0) AS daily_expense, ' +
      'COALESCE(SUM(CASE WHEN type = 0 AND scene = ? THEN amount ELSE 0 END), 0) AS trip_expense, ' +
      'COALESCE(SUM(CASE WHEN type = 1 AND scene = ? THEN amount ELSE 0 END), 0) AS trip_reimbursed, ' +
      'COALESCE(SUM(CASE WHEN type = 1 AND scene = ? AND category = ? THEN amount ELSE 0 END), 0) AS salary_income, ' +
      'COALESCE(SUM(CASE WHEN type = 1 AND scene = ? AND (category = ? OR category = ?) THEN amount ELSE 0 END), 0) AS subsidy_income, ' +
      'COALESCE(SUM(CASE WHEN type = 1 AND scene = ? THEN amount ELSE 0 END), 0) AS total_real_income ' +
      'FROM bill_records ' +
      'WHERE record_date >= ? AND record_date <= ?';
    const args: relationalStore.ValueType[] = [
      BillScene.DAILY,
      BillScene.BUSINESS_TRIP,
      BillScene.TRIP_REIMBURSE,
      BillScene.SAVINGS,
      CATEGORY_SALARY,
      BillScene.SAVINGS,
      CATEGORY_TRIP_SUBSIDY,
      '出差补贴',
      BillScene.SAVINGS,
      range.startTime,
      range.endTime
    ];

    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await store.querySql(sql, args);
      if (resultSet.goToFirstRow()) {
        const dailyExpense: number = this.readDouble(resultSet, 'daily_expense');
        const tripExpense: number = this.readDouble(resultSet, 'trip_expense');
        const tripReimbursed: number = this.readDouble(resultSet, 'trip_reimbursed');
        const salaryIncome: number = this.readDouble(resultSet, 'salary_income');
        const tripSubsidyIncome: number = this.readDouble(resultSet, 'subsidy_income');
        const totalIncome: number = this.readDouble(resultSet, 'total_real_income');
        const otherIncome: number = Math.max(0, roundMoney(totalIncome - salaryIncome - tripSubsidyIncome));
        return {
          dailyExpense,
          tripExpense,
          tripReimbursed,
          salaryIncome,
          tripSubsidyIncome,
          otherIncome,
          totalIncome
        };
      }
      return {
        dailyExpense: 0,
        tripExpense: 0,
        tripReimbursed: 0,
        salaryIncome: 0,
        tripSubsidyIncome: 0,
        otherIncome: 0,
        totalIncome: 0
      };
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'getMonthlySummary failed: %{public}s', errMsg);
      throw new Error(`统计月度汇总失败: ${errMsg}`);
    } finally {
      this.safeCloseResultSet(resultSet);
    }
  }

  /**
   * 跨月全局出差报销账本：计算历史累计待报销余额 + 本年出差垫付/回款/净补助
   */
  public async getTripAccountSummary(year: number): Promise<TripReimburseAccountSummary> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    const yearRange: MonthRange = DateUtil.getYearRange(year);
    const sql: string =
      'SELECT ' +
      'COALESCE(SUM(CASE WHEN type = 0 AND scene = ? THEN amount ELSE 0 END), 0) AS all_trip_expense, ' +
      'COALESCE(SUM(CASE WHEN type = 1 AND scene = ? THEN amount ELSE 0 END), 0) AS all_trip_reimbursed, ' +
      'COALESCE(SUM(CASE WHEN type = 0 AND scene = ? AND record_date >= ? AND record_date <= ? THEN amount ELSE 0 END), 0) AS year_trip_expense, ' +
      'COALESCE(SUM(CASE WHEN type = 1 AND scene = ? AND record_date >= ? AND record_date <= ? THEN amount ELSE 0 END), 0) AS year_trip_reimbursed, ' +
      'COALESCE(SUM(CASE WHEN type = 1 AND scene = ? AND (category = ? OR category = ?) AND record_date >= ? AND record_date <= ? THEN amount ELSE 0 END), 0) AS year_trip_subsidy ' +
      'FROM bill_records';
    const args: relationalStore.ValueType[] = [
      BillScene.BUSINESS_TRIP,
      BillScene.TRIP_REIMBURSE,
      BillScene.BUSINESS_TRIP,
      yearRange.startTime,
      yearRange.endTime,
      BillScene.TRIP_REIMBURSE,
      yearRange.startTime,
      yearRange.endTime,
      BillScene.SAVINGS,
      CATEGORY_TRIP_SUBSIDY,
      '出差补贴',
      yearRange.startTime,
      yearRange.endTime
    ];

    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await store.querySql(sql, args);
      if (resultSet.goToFirstRow()) {
        const totalTripExpense: number = this.readDouble(resultSet, 'all_trip_expense');
        const totalTripReimbursed: number = this.readDouble(resultSet, 'all_trip_reimbursed');
        const pendingReimbursement: number = Math.max(0, roundMoney(totalTripExpense - totalTripReimbursed));
        const yearTripExpense: number = this.readDouble(resultSet, 'year_trip_expense');
        const yearTripReimbursed: number = this.readDouble(resultSet, 'year_trip_reimbursed');
        const yearTripSubsidy: number = this.readDouble(resultSet, 'year_trip_subsidy');
        return {
          totalTripExpense,
          totalTripReimbursed,
          pendingReimbursement,
          yearTripExpense,
          yearTripReimbursed,
          yearTripSubsidy
        };
      }
      return {
        totalTripExpense: 0,
        totalTripReimbursed: 0,
        pendingReimbursement: 0,
        yearTripExpense: 0,
        yearTripReimbursed: 0,
        yearTripSubsidy: 0
      };
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'getTripAccountSummary failed: %{public}s', errMsg);
      throw new Error(`统计出差报销账本失败: ${errMsg}`);
    } finally {
      this.safeCloseResultSet(resultSet);
    }
  }

  /**
   * 年度平滑储蓄率汇总：把几个月发一次的净出差补助平滑计入年度真实收入
   */
  public async getAnnualSavingsSummary(year: number): Promise<AnnualSavingsSummary> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    const yearRange: MonthRange = DateUtil.getYearRange(year);
    const sql: string =
      'SELECT ' +
      'COALESCE(SUM(CASE WHEN type = 0 AND scene = ? THEN amount ELSE 0 END), 0) AS year_daily_expense, ' +
      'COALESCE(SUM(CASE WHEN type = 1 AND scene = ? AND category = ? THEN amount ELSE 0 END), 0) AS year_salary, ' +
      'COALESCE(SUM(CASE WHEN type = 1 AND scene = ? AND (category = ? OR category = ?) THEN amount ELSE 0 END), 0) AS year_subsidy, ' +
      'COALESCE(SUM(CASE WHEN type = 1 AND scene = ? THEN amount ELSE 0 END), 0) AS year_real_income ' +
      'FROM bill_records ' +
      'WHERE record_date >= ? AND record_date <= ?';
    const args: relationalStore.ValueType[] = [
      BillScene.DAILY,
      BillScene.SAVINGS,
      CATEGORY_SALARY,
      BillScene.SAVINGS,
      CATEGORY_TRIP_SUBSIDY,
      '出差补贴',
      BillScene.SAVINGS,
      yearRange.startTime,
      yearRange.endTime
    ];

    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await store.querySql(sql, args);
      if (resultSet.goToFirstRow()) {
        const yearDailyExpense: number = this.readDouble(resultSet, 'year_daily_expense');
        const yearSalaryIncome: number = this.readDouble(resultSet, 'year_salary');
        const yearTripSubsidy: number = this.readDouble(resultSet, 'year_subsidy');
        const yearRealIncome: number = this.readDouble(resultSet, 'year_real_income');
        const yearOtherIncome: number = Math.max(0, roundMoney(yearRealIncome - yearSalaryIncome - yearTripSubsidy));
        const yearNetBalance: number = roundMoney(yearRealIncome - yearDailyExpense);
        const yearSavingsRate: number | null = yearRealIncome > 0
          ? Math.round(((yearRealIncome - yearDailyExpense) / yearRealIncome) * 1000) / 10
          : null;
        return {
          year,
          yearDailyExpense,
          yearSalaryIncome,
          yearTripSubsidy,
          yearOtherIncome,
          yearRealIncome,
          yearNetBalance,
          yearSavingsRate
        };
      }
      return {
        year,
        yearDailyExpense: 0,
        yearSalaryIncome: 0,
        yearTripSubsidy: 0,
        yearOtherIncome: 0,
        yearRealIncome: 0,
        yearNetBalance: 0,
        yearSavingsRate: null
      };
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'getAnnualSavingsSummary failed: %{public}s', errMsg);
      throw new Error(`统计年度储蓄汇总失败: ${errMsg}`);
    } finally {
      this.safeCloseResultSet(resultSet);
    }
  }

  public async getCategoryRanking(year: number, month: number, scene: BillScene): Promise<CategoryStat[]> {
    const range: MonthRange = DateUtil.getMonthRange(year, month);
    return this.getCategoryRankingInRange(range.startTime, range.endTime, scene);
  }

  public async getAnnualCategoryRanking(year: number, scene: BillScene): Promise<CategoryStat[]> {
    const range: MonthRange = DateUtil.getYearRange(year);
    return this.getCategoryRankingInRange(range.startTime, range.endTime, scene);
  }

  private async getCategoryRankingInRange(
    startTime: number,
    endTime: number,
    scene: BillScene
  ): Promise<CategoryStat[]> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    const sql: string =
      'SELECT category, COALESCE(SUM(amount), 0) AS total_amount ' +
      'FROM bill_records ' +
      'WHERE type = ? AND scene = ? AND record_date >= ? AND record_date <= ? ' +
      'GROUP BY category ' +
      'ORDER BY total_amount DESC';
    const args: relationalStore.ValueType[] = [BillType.EXPENSE, scene, startTime, endTime];

    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await store.querySql(sql, args);
      const rawStats: CategoryStat[] = [];
      let grandTotal: number = 0;

      while (resultSet.goToNextRow()) {
        const categoryIdx: number = resultSet.getColumnIndex('category');
        const amountIdx: number = resultSet.getColumnIndex('total_amount');
        const category: string = resultSet.getString(categoryIdx);
        const totalAmount: number = resultSet.isColumnNull(amountIdx) ? 0 : roundMoney(resultSet.getDouble(amountIdx));
        grandTotal = roundMoney(grandTotal + totalAmount);
        rawStats.push({
          category,
          totalAmount,
          percentage: 0
        });
      }

      if (grandTotal > 0) {
        for (let i = 0; i < rawStats.length; i++) {
          const pct: number = Math.round((rawStats[i].totalAmount / grandTotal) * 1000) / 10;
          rawStats[i] = {
            category: rawStats[i].category,
            totalAmount: rawStats[i].totalAmount,
            percentage: pct
          };
        }
      }
      return rawStats;
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'getCategoryRankingInRange failed: %{public}s', errMsg);
      throw new Error(`查询分类排行失败: ${errMsg}`);
    } finally {
      this.safeCloseResultSet(resultSet);
    }
  }

  /**
   * 获取指定年份 1~12 月的逐月收支趋势
   */
  public async getAnnualMonthlyTrend(year: number): Promise<MonthlyTrendPoint[]> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    const range: MonthRange = DateUtil.getYearRange(year);
    const sql: string =
      'SELECT amount, type, scene, record_date ' +
      'FROM bill_records ' +
      'WHERE record_date >= ? AND record_date <= ?';
    const args: relationalStore.ValueType[] = [range.startTime, range.endTime];

    const points: MonthlyTrendPoint[] = [];
    for (let m = 1; m <= 12; m++) {
      points.push({
        month: m,
        dailyExpense: 0,
        realIncome: 0,
        tripExpense: 0
      });
    }

    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await store.querySql(sql, args);
      const amountIdx: number = resultSet.getColumnIndex('amount');
      const typeIdx: number = resultSet.getColumnIndex('type');
      const sceneIdx: number = resultSet.getColumnIndex('scene');
      const dateIdx: number = resultSet.getColumnIndex('record_date');

      while (resultSet.goToNextRow()) {
        const amount: number = resultSet.isColumnNull(amountIdx) ? 0 : roundMoney(resultSet.getDouble(amountIdx));
        const typeNum: number = resultSet.getLong(typeIdx);
        const sceneStr: string = resultSet.isColumnNull(sceneIdx) ? BillScene.DAILY : resultSet.getString(sceneIdx);
        const ts: number = resultSet.getLong(dateIdx);
        const monthIdx: number = new Date(ts).getMonth();
        if (monthIdx < 0 || monthIdx > 11) {
          continue;
        }
        const pt: MonthlyTrendPoint = points[monthIdx];
        if (typeNum === BillType.EXPENSE && sceneStr === BillScene.DAILY) {
          pt.dailyExpense = roundMoney(pt.dailyExpense + amount);
        } else if (typeNum === BillType.EXPENSE && sceneStr === BillScene.BUSINESS_TRIP) {
          pt.tripExpense = roundMoney(pt.tripExpense + amount);
        } else if (typeNum === BillType.INCOME && sceneStr === BillScene.SAVINGS) {
          pt.realIncome = roundMoney(pt.realIncome + amount);
        }
      }
      return points;
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'getAnnualMonthlyTrend failed: %{public}s', errMsg);
      return points;
    } finally {
      this.safeCloseResultSet(resultSet);
    }
  }

  public async queryAllBills(): Promise<BillRecord[]> {
    const store: relationalStore.RdbStore = await this.ensureStore();
    const sql: string =
      'SELECT id, amount, type, category, scene, remark, record_date, create_time ' +
      'FROM bill_records ' +
      'ORDER BY record_date DESC, id DESC';

    let resultSet: relationalStore.ResultSet | null = null;
    try {
      resultSet = await store.querySql(sql, []);
      return this.parseBillRecords(resultSet);
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'queryAllBills failed: %{public}s', errMsg);
      throw new Error(`查询全量账单失败: ${errMsg}`);
    } finally {
      this.safeCloseResultSet(resultSet);
    }
  }

  private readDouble(resultSet: relationalStore.ResultSet, colName: string): number {
    try {
      const idx: number = resultSet.getColumnIndex(colName);
      if (idx < 0 || resultSet.isColumnNull(idx)) {
        return 0;
      }
      return roundMoney(resultSet.getDouble(idx));
    } catch (_err) {
      return 0;
    }
  }

  private safeCloseResultSet(resultSet: relationalStore.ResultSet | null): void {
    if (resultSet === null) {
      return;
    }
    try {
      resultSet.close();
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'close ResultSet failed: %{public}s', errMsg);
    }
  }

  private parseBillRecords(resultSet: relationalStore.ResultSet): BillRecord[] {
    const records: BillRecord[] = [];
    try {
      const idIdx: number = resultSet.getColumnIndex('id');
      const amountIdx: number = resultSet.getColumnIndex('amount');
      const typeIdx: number = resultSet.getColumnIndex('type');
      const categoryIdx: number = resultSet.getColumnIndex('category');
      const sceneIdx: number = resultSet.getColumnIndex('scene');
      const remarkIdx: number = resultSet.getColumnIndex('remark');
      const recordDateIdx: number = resultSet.getColumnIndex('record_date');
      const createTimeIdx: number = resultSet.getColumnIndex('create_time');

      while (resultSet.goToNextRow()) {
        const typeNum: number = resultSet.getLong(typeIdx);
        const sceneStr: string = resultSet.isColumnNull(sceneIdx) ? BillScene.DAILY : resultSet.getString(sceneIdx);
        const record: BillRecord = {
          id: resultSet.getLong(idIdx),
          amount: roundMoney(resultSet.getDouble(amountIdx)),
          type: typeNum === BillType.INCOME ? BillType.INCOME : BillType.EXPENSE,
          category: resultSet.getString(categoryIdx),
          scene: this.parseScene(sceneStr),
          remark: resultSet.isColumnNull(remarkIdx) ? '' : resultSet.getString(remarkIdx),
          recordDate: resultSet.getLong(recordDateIdx),
          createTime: resultSet.getLong(createTimeIdx)
        };
        records.push(record);
      }
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'parseBillRecords failed: %{public}s', errMsg);
      throw new Error(`解析账单结果失败: ${errMsg}`);
    }
    return records;
  }

  private parseScene(raw: string): BillScene {
    if (raw === BillScene.BUSINESS_TRIP) {
      return BillScene.BUSINESS_TRIP;
    }
    if (raw === BillScene.TRIP_REIMBURSE) {
      return BillScene.TRIP_REIMBURSE;
    }
    if (raw === BillScene.SAVINGS) {
      return BillScene.SAVINGS;
    }
    return BillScene.DAILY;
  }
}
