import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { uiMaterial } from '@kit.ArkUI';
import {
  BillRecord,
  BillScene,
  BillType,
  DailyBillGroup,
  ReimbursementSettlementInput,
  formatMoney,
  roundMoney
} from '../model/BillModel';
import { BillViewModel, MonthlyDashboardData } from '../viewmodel/BillViewModel';
import { BudgetHeaderCard, BudgetSettingDialog } from '../components/BudgetHeaderCard';
import { BillRecordItem } from '../components/BillRecordItem';
import { AddBillSheet, AddSheetMode } from '../components/AddBillSheet';
import { GlassParticleEffect, ParticlePreset } from '../components/GlassParticleEffect';
import { MonthSwitcherPill } from '../components/MonthSwitcherPill';
import { VoicePulseRings } from '../components/VoicePulseRings';
import { StatisticsPage } from './StatisticsPage';
import { SettingsPage } from './SettingsPage';
import { DateUtil, YearMonth } from '../utils/DateUtil';
import { SpeechService } from '../utils/SpeechService';

const DOMAIN: number = 0x0001;
const TAG: string = 'IndexPage';

enum BillListFilter {
  ALL = 'all',
  DAILY = 'daily',
  TRIP = 'trip',
  INCOME = 'income'
}

interface FilterOption {
  key: BillListFilter;
  label: string;
}

const FILTER_OPTIONS: FilterOption[] = [
  { key: BillListFilter.ALL, label: '全部' },
  { key: BillListFilter.DAILY, label: '日常' },
  { key: BillListFilter.TRIP, label: '出差' },
  { key: BillListFilter.INCOME, label: '收入' }
];

@Entry
@Component
struct Index {
  private viewModel: BillViewModel = BillViewModel.getInstance();
  private tabsController: TabsController = new TabsController();
  private budgetDialogController: CustomDialogController | null = null;
  private saveBurstDelayTimer: number = -1;
  private saveBurstTimer: number = -1;
  private fabClickResetTimer: number = -1;
  private suppressNextFabClick: boolean = false;
  private isDisappeared: boolean = false;
  private dashboardLoadSeq: number = 0;

  // HarmonyOS 7 原生系统级沉浸式光学玻璃材质（触控微形变 + 动态光感反馈）
  private readonly nativeTabGlassMaterial: uiMaterial.ImmersiveMaterial = new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    applyShadow: true,
    interactive: true,
    lightEffect: { color: '#FFFFFF' }
  });

  // 悬浮记账球同样套用 HarmonyOS 7 原生光学交互材质
  private readonly nativeFabGlassMaterial: uiMaterial.ImmersiveMaterial = new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: '#D91677FF',
    applyShadow: true,
    interactive: true,
    lightEffect: { color: '#FFFFFF' }
  });

  // 长按语音录音态红色光学交互材质
  private readonly nativeFabRecordingMaterial: uiMaterial.ImmersiveMaterial = new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: '#E6EF4444',
    applyShadow: true,
    interactive: true,
    lightEffect: { color: '#FFFFFF' }
  });

  @State private currentTabIndex: number = 0;
  @State private selectedYear: number = new Date().getFullYear();
  @State private selectedMonth: number = new Date().getMonth() + 1;
  @State private dashboard: MonthlyDashboardData = BillViewModel.getInstance().createEmptyDashboard();
  @State private activeFilter: BillListFilter = BillListFilter.ALL;
  @State private isLoading: boolean = true;
  @State private isAddSheetOpen: boolean = false;
  @State private sheetInitialTab: number = AddSheetMode.DAILY_EXPENSE;
  @State private sheetInitialVoiceText: string = '';
  @State private editingBill: BillRecord | null = null;
  @State private isFabVoiceListening: boolean = false;
  @State private fabMicBreathScale: number = 1.0;

  // 记账/报销成功时的原生 ArkUI Particle 欢庆动效状态
  @State private saveBurstId: number = 0;
  @State private showSaveBurst: boolean = false;

  aboutToAppear(): void {
    this.isDisappeared = false;
    this.bootstrapAndLoad();
  }

  aboutToDisappear(): void {
    this.isDisappeared = true;
    if (this.saveBurstDelayTimer !== -1) {
      clearTimeout(this.saveBurstDelayTimer);
      this.saveBurstDelayTimer = -1;
    }
    if (this.saveBurstTimer !== -1) {
      clearTimeout(this.saveBurstTimer);
      this.saveBurstTimer = -1;
    }
    if (this.fabClickResetTimer !== -1) {
      clearTimeout(this.fabClickResetTimer);
      this.fabClickResetTimer = -1;
    }
    if (this.isFabVoiceListening) {
      SpeechService.getInstance().cancelVoiceRecognition();
      this.isFabVoiceListening = false;
    }
    if (this.budgetDialogController !== null) {
      try {
        this.budgetDialogController.close();
      } catch (_err) {
        // ignore
      }
      this.budgetDialogController = null;
    }
  }

  private async bootstrapAndLoad(): Promise<void> {
    this.isLoading = true;
    try {
      const hostContext = this.getUIContext().getHostContext() as common.Context | undefined;
      if (hostContext !== undefined) {
        await this.viewModel.ensureInitialized(hostContext);
      }
      await this.refreshDashboard();
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'bootstrapAndLoad failed: %{public}s', errMsg);
      this.showToast('初始化账本数据失败');
    } finally {
      this.isLoading = false;
    }
  }

  private async refreshDashboard(): Promise<void> {
    const reqSeq: number = ++this.dashboardLoadSeq;
    const targetYear: number = this.selectedYear;
    const targetMonth: number = this.selectedMonth;
    try {
      const data: MonthlyDashboardData =
        await this.viewModel.loadMonthlyDashboard(targetYear, targetMonth);
      if (reqSeq !== this.dashboardLoadSeq) {
        return;
      }
      this.dashboard = data;
    } catch (err) {
      if (reqSeq !== this.dashboardLoadSeq) {
        return;
      }
      const errMsg: string = err instanceof Error ? err.message : '加载账单失败';
      hilog.error(DOMAIN, TAG, 'refreshDashboard failed: %{public}s', errMsg);
      this.showToast(errMsg);
    }
  }

  private isCurrentMonth(): boolean {
    const now = new Date();
    return this.selectedYear === now.getFullYear() && this.selectedMonth === (now.getMonth() + 1);
  }

  private shiftMonth(delta: number): void {
    const next: YearMonth = DateUtil.shiftMonth(this.selectedYear, this.selectedMonth, delta);
    this.selectedYear = next.year;
    this.selectedMonth = next.month;
    this.refreshDashboard();
  }

  private selectYearMonth(year: number, month: number): void {
    if (this.selectedYear === year && this.selectedMonth === month) {
      return;
    }
    this.selectedYear = year;
    this.selectedMonth = month;
    this.refreshDashboard();
  }

  private backToCurrentMonth(): void {
    const now = new Date();
    this.selectYearMonth(now.getFullYear(), now.getMonth() + 1);
  }

  private triggerSaveCelebrationParticles(): void {
    if (this.saveBurstDelayTimer !== -1) {
      clearTimeout(this.saveBurstDelayTimer);
      this.saveBurstDelayTimer = -1;
    }
    if (this.saveBurstTimer !== -1) {
      clearTimeout(this.saveBurstTimer);
      this.saveBurstTimer = -1;
    }
    this.showSaveBurst = false;
    this.saveBurstId += 1;
    this.saveBurstDelayTimer = setTimeout(() => {
      this.saveBurstDelayTimer = -1;
      this.showSaveBurst = true;
      this.saveBurstTimer = setTimeout(() => {
        this.showSaveBurst = false;
        this.saveBurstTimer = -1;
      }, 1000);
    }, 30);
  }

  private openAddSheet(initialMode: AddSheetMode): void {
    this.editingBill = null;
    this.sheetInitialTab = initialMode;
    this.sheetInitialVoiceText = '';
    this.isAddSheetOpen = true;
  }

  private openAddSheetWithVoiceText(voiceText: string): void {
    this.editingBill = null;
    this.sheetInitialTab = AddSheetMode.DAILY_EXPENSE;
    this.sheetInitialVoiceText = voiceText;
    this.isAddSheetOpen = true;
  }

  private openEditBillSheet(record: BillRecord): void {
    this.editingBill = record;
    this.sheetInitialVoiceText = '';
    this.isAddSheetOpen = true;
  }

  private stopFabVoiceVisualState(): void {
    if (!this.isFabVoiceListening && this.fabMicBreathScale === 1.0) {
      return;
    }
    try {
      this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
        this.isFabVoiceListening = false;
        this.fabMicBreathScale = 1.0;
      });
    } catch (_err) {
      this.isFabVoiceListening = false;
      this.fabMicBreathScale = 1.0;
    }
  }

  private startFabMicBreathAnimation(): void {
    try {
      this.getUIContext().animateTo({
        duration: 520,
        iterations: -1,
        playMode: PlayMode.Alternate,
        curve: Curve.EaseInOut
      }, () => {
        this.fabMicBreathScale = 1.16;
      });
    } catch (_err) {
      // ignore
    }
  }

  private startFabVoiceRecognition(): void {
    if (this.isFabVoiceListening) {
      return;
    }
    const hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (hostContext === undefined) {
      this.showToast('无法获取应用上下文，暂不可用语音输入');
      return;
    }

    try {
      this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
        this.isFabVoiceListening = true;
      });
    } catch (_err) {
      this.isFabVoiceListening = true;
    }
    this.startFabMicBreathAnimation();

    SpeechService.getInstance().startVoiceRecognition(hostContext, {
      onPartialResult: (_text: string) => {
        // 长按期间保持界面简洁，松手后统一弹出记账表并回填
      },
      onFinalResult: (text: string) => {
        if (this.isDisappeared) {
          return;
        }
        this.stopFabVoiceVisualState();
        if (text.trim().length > 0) {
          this.openAddSheetWithVoiceText(text.trim());
        } else {
          this.showToast('未识别到有效语音内容');
        }
      },
      onStateChange: (listening: boolean) => {
        if (this.isDisappeared) {
          return;
        }
        if (!listening) {
          this.stopFabVoiceVisualState();
        }
      },
      onError: (message: string) => {
        if (this.isDisappeared) {
          return;
        }
        this.stopFabVoiceVisualState();
        this.showToast(message);
      }
    });
  }

  private finishFabVoiceRecognition(): void {
    if (!this.isFabVoiceListening) {
      return;
    }
    SpeechService.getInstance().stopVoiceRecognition();
  }

  private scheduleFabClickGuardReset(): void {
    if (this.fabClickResetTimer !== -1) {
      clearTimeout(this.fabClickResetTimer);
    }
    this.fabClickResetTimer = setTimeout(() => {
      this.fabClickResetTimer = -1;
      this.suppressNextFabClick = false;
    }, 180);
  }

  private openBudgetSettingDialog(): void {
    if (this.budgetDialogController !== null) {
      try {
        this.budgetDialogController.close();
      } catch (_err) {
        // ignore
      }
    }
    this.budgetDialogController = new CustomDialogController({
      builder: BudgetSettingDialog({
        currentBudget: this.dashboard.budgetLimit,
        onConfirm: (newBudget: number) => {
          this.handleUpdateBudget(newBudget);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.budgetDialogController.open();
  }

  private async handleUpdateBudget(newBudget: number): Promise<void> {
    try {
      await this.viewModel.updateMonthlyBudget(newBudget);
      await this.refreshDashboard();
      this.showToast(`月度日常预算已设为 ¥${formatMoney(newBudget)}`);
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : '预算保存失败';
      this.showToast(errMsg);
    }
  }

  private async handleUpdateSavingsTarget(newTarget: number): Promise<void> {
    try {
      await this.viewModel.updateSavingsRateTarget(newTarget);
      await this.refreshDashboard();
      this.showToast(`储蓄率目标已更新为 ${newTarget}%`);
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : '保存目标失败';
      this.showToast(errMsg);
    }
  }

  private async handleToggleLongPressVoice(enabled: boolean): Promise<void> {
    try {
      await this.viewModel.setLongPressVoiceEnabled(enabled);
      await this.refreshDashboard();
    } catch (_err) {
      this.showToast('保存语音入口设置失败');
    }
  }

  private async handleClearAllBills(): Promise<void> {
    try {
      await this.viewModel.clearAllBills();
      this.activeFilter = BillListFilter.ALL;
      await this.refreshDashboard();
      this.showToast('已清空全部本地账单');
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : '清空失败';
      this.showToast(errMsg);
    }
  }

  private async handleAddBill(record: BillRecord): Promise<void> {
    await this.viewModel.addBill(record);
    const recordDate = new Date(record.recordDate);
    this.selectedYear = recordDate.getFullYear();
    this.selectedMonth = recordDate.getMonth() + 1;
    this.isAddSheetOpen = false;
    this.editingBill = null;
    this.sheetInitialVoiceText = '';
    await this.refreshDashboard();
    this.triggerSaveCelebrationParticles();
    this.showToast('已记一笔');
  }

  private async handleUpdateBill(record: BillRecord): Promise<void> {
    await this.viewModel.updateBill(record);
    const recordDate = new Date(record.recordDate);
    this.selectedYear = recordDate.getFullYear();
    this.selectedMonth = recordDate.getMonth() + 1;
    this.isAddSheetOpen = false;
    this.editingBill = null;
    this.sheetInitialVoiceText = '';
    await this.refreshDashboard();
    this.showToast('账单修改已保存');
  }

  private async handleSaveReimbursement(input: ReimbursementSettlementInput): Promise<void> {
    await this.viewModel.settleTripReimbursement(input);
    const recordDate = new Date(input.recordDate);
    this.selectedYear = recordDate.getFullYear();
    this.selectedMonth = recordDate.getMonth() + 1;
    this.isAddSheetOpen = false;
    this.editingBill = null;
    this.sheetInitialVoiceText = '';
    await this.refreshDashboard();
    this.triggerSaveCelebrationParticles();
    if (input.reimbursePrincipal > 0 && input.netSubsidy > 0) {
      this.showToast(
        `已入账：回款 ¥${formatMoney(input.reimbursePrincipal)} + 净补助 ¥${formatMoney(input.netSubsidy)}`
      );
    } else if (input.reimbursePrincipal > 0) {
      this.showToast(`已核销待报销垫付 ¥${formatMoney(input.reimbursePrincipal)}`);
    } else {
      this.showToast(`已入账净出差补助 ¥${formatMoney(input.netSubsidy)}`);
    }
  }

  private async handleDeleteBill(record: BillRecord): Promise<void> {
    if (record.id === undefined) {
      return;
    }
    try {
      await this.viewModel.removeBill(record.id);
      await this.refreshDashboard();
      this.showToast('已删除该笔账单');
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : '删除失败';
      this.showToast(errMsg);
    }
  }

  private getFilteredGroups(): DailyBillGroup[] {
    if (this.activeFilter === BillListFilter.ALL) {
      return this.dashboard.dailyGroups;
    }
    const filtered: DailyBillGroup[] = [];
    for (let i = 0; i < this.dashboard.dailyGroups.length; i++) {
      const group: DailyBillGroup = this.dashboard.dailyGroups[i];
      const matched: BillRecord[] = [];
      for (let j = 0; j < group.records.length; j++) {
        const rec: BillRecord = group.records[j];
        if (this.matchesFilter(rec)) {
          matched.push(rec);
        }
      }
      if (matched.length > 0) {
        let dailyExpenseSum: number = 0;
        let tripExpenseSum: number = 0;
        let reimburseSum: number = 0;
        let incomeSum: number = 0;
        for (let k = 0; k < matched.length; k++) {
          const item: BillRecord = matched[k];
          if (item.type === BillType.INCOME && item.scene === BillScene.SAVINGS) {
            incomeSum = roundMoney(incomeSum + item.amount);
          } else if (item.type === BillType.INCOME && item.scene === BillScene.TRIP_REIMBURSE) {
            reimburseSum = roundMoney(reimburseSum + item.amount);
          } else if (item.type === BillType.EXPENSE && item.scene === BillScene.BUSINESS_TRIP) {
            tripExpenseSum = roundMoney(tripExpenseSum + item.amount);
          } else {
            dailyExpenseSum = roundMoney(dailyExpenseSum + item.amount);
          }
        }
        filtered.push({
          dateKey: group.dateKey,
          dateLabel: group.dateLabel,
          dailyExpenseSum,
          tripExpenseSum,
          reimburseSum,
          incomeSum,
          records: matched
        });
      }
    }
    return filtered;
  }

  private matchesFilter(rec: BillRecord): boolean {
    if (this.activeFilter === BillListFilter.DAILY) {
      return rec.type === BillType.EXPENSE && rec.scene === BillScene.DAILY;
    }
    if (this.activeFilter === BillListFilter.TRIP) {
      return rec.scene === BillScene.BUSINESS_TRIP || rec.scene === BillScene.TRIP_REIMBURSE;
    }
    if (this.activeFilter === BillListFilter.INCOME) {
      return rec.type === BillType.INCOME && rec.scene === BillScene.SAVINGS;
    }
    return true;
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({
        message,
        duration: 2000
      });
    } catch (_err) {
      // 忽略非致命异常
    }
  }

  @Builder
  private buildAddBillSheet() {
    AddBillSheet({
      defaultYear: this.selectedYear,
      defaultMonth: this.selectedMonth,
      initialTabIndex: this.sheetInitialTab,
      pendingReimbursement: this.dashboard.tripAccount.pendingReimbursement,
      editingBill: this.editingBill,
      initialVoiceText: this.sheetInitialVoiceText,
      onSave: async (record: BillRecord) => {
        await this.handleAddBill(record);
      },
      onUpdate: async (record: BillRecord) => {
        await this.handleUpdateBill(record);
      },
      onSaveReimbursement: async (input: ReimbursementSettlementInput) => {
        await this.handleSaveReimbursement(input);
      },
      onClose: () => {
        this.isAddSheetOpen = false;
        this.editingBill = null;
        this.sheetInitialVoiceText = '';
      }
    })
  }

  @Builder
  private buildDayGroupHeader(group: DailyBillGroup) {
    Row() {
      Text(group.dateLabel)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor('#64748B')

      Blank()

      Row({ space: 8 }) {
        if (group.dailyExpenseSum > 0) {
          Text(`日常 ¥${formatMoney(group.dailyExpenseSum)}`)
            .fontSize(11)
            .fontColor('#475569')
        }
        if (group.tripExpenseSum > 0) {
          Text(`垫付 ¥${formatMoney(group.tripExpenseSum)}`)
            .fontSize(11)
            .fontColor('#4F46E5')
        }
        if (group.reimburseSum > 0) {
          Text(`回款 ¥${formatMoney(group.reimburseSum)}`)
            .fontSize(11)
            .fontColor('#0284C7')
        }
        if (group.incomeSum > 0) {
          Text(`收入 ¥${formatMoney(group.incomeSum)}`)
            .fontSize(11)
            .fontColor('#059669')
        }
      }
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 10, bottom: 5 })
    .backgroundColor('#F2F6FC')
  }

  @Builder
  private buildSwipeDeleteButton(record: BillRecord) {
    Row() {
      Button('删除')
        .type(ButtonType.Normal)
        .width(74)
        .height('100%')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor('#EF4444')
        .onClick(() => {
          this.handleDeleteBill(record);
        })
    }
    .height('100%')
  }

  @Builder
  private buildDetailsContent() {
    List() {
      ListItem() {
        Column() {
          BudgetHeaderCard({
            selectedYear: this.selectedYear,
            selectedMonth: this.selectedMonth,
            budgetLimit: this.dashboard.budgetLimit,
            dailyExpense: this.dashboard.summary.dailyExpense,
            monthTripExpense: this.dashboard.summary.tripExpense,
            pendingReimbursement: this.dashboard.tripAccount.pendingReimbursement,
            totalRealIncome: this.dashboard.summary.totalIncome,
            salaryIncome: this.dashboard.summary.salaryIncome,
            tripSubsidyIncome: this.dashboard.summary.tripSubsidyIncome,
            monthReimbursed: this.dashboard.summary.tripReimbursed,
            onEditBudget: () => {
              this.openBudgetSettingDialog();
            },
            onQuickReimburse: () => {
              this.openAddSheet(AddSheetMode.TRIP_REIMBURSE);
            },
            onQuickSalary: () => {
              this.openAddSheet(AddSheetMode.REGULAR_INCOME);
            }
          })
        }
        .padding({ left: 16, right: 16, top: 2, bottom: 8 })
      }

      if (this.dashboard.totalBillCount > 0) {
        ListItem() {
          Row({ space: 6 }) {
            ForEach(FILTER_OPTIONS, (opt: FilterOption) => {
              Text(opt.label)
                .fontSize(12)
                .fontWeight(this.activeFilter === opt.key ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.activeFilter === opt.key ? '#FFFFFF' : '#475569')
                .backgroundColor(this.activeFilter === opt.key ? '#1677FF' : '#CCFFFFFF')
                .padding({ left: 12, right: 12, top: 5, bottom: 5 })
                .borderRadius(13)
                .border({
                  width: 0.6,
                  color: this.activeFilter === opt.key ? '#1677FF' : '#E2E8F0'
                })
                .onClick(() => {
                  this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, () => {
                    this.activeFilter = opt.key;
                  });
                })
            }, (opt: FilterOption) => opt.key)

            Blank()

            Text('点条目可编辑')
              .fontSize(10)
              .fontColor('#94A3B8')
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 2, bottom: 4 })
        }
      }

      if (this.isLoading) {
        ListItem() {
          Column({ space: 10 }) {
            LoadingProgress()
              .width(30)
              .height(30)
              .color('#1677FF')
            Text('正在读取账单...')
              .fontSize(13)
              .fontColor('#94A3B8')
          }
          .width('100%')
          .padding({ top: 36, bottom: 36 })
          .justifyContent(FlexAlign.Center)
        }
      } else if (this.getFilteredGroups().length === 0) {
        ListItem() {
          Column({ space: 10 }) {
            Stack() {
              Image($r('app.media.ic_tab_ledger'))
                .width(24)
                .height(24)
                .fillColor('#1677FF')
            }
            .width(48)
            .height(48)
            .borderRadius(16)
            .backgroundColor('#EDF4FF')

            Text(this.activeFilter === BillListFilter.ALL ? '本月还没有账单记录' : '该筛选下暂无记录')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor('#334155')

            Text(
              this.activeFilter === BillListFilter.ALL
                ? '点右下角 + 号记账，或按住 + 号直接说话记账'
                : '切换其他筛选标签，或点击右下角 + 号补记一笔'
            )
              .fontSize(12)
              .lineHeight(18)
              .fontColor('#94A3B8')
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ left: 32, right: 32, top: 32, bottom: 32 })
          .justifyContent(FlexAlign.Center)
        }
      } else {
        ForEach(this.getFilteredGroups(), (group: DailyBillGroup) => {
          ListItemGroup({ header: this.buildDayGroupHeader(group) }) {
            ForEach(group.records, (item: BillRecord) => {
              ListItem() {
                BillRecordItem({ record: item })
                  .onClick(() => {
                    this.openEditBillSheet(item);
                  })
              }
              .swipeAction({
                end: {
                  builder: () => {
                    this.buildSwipeDeleteButton(item);
                  }
                }
              })
            }, (item: BillRecord) =>
              `${item.id ?? item.createTime}_${item.type}_${item.amount}_${item.category}_${item.scene}_${item.recordDate}_${item.remark}`
            )
          }
          .divider({
            strokeWidth: 0.5,
            color: '#F1F5F9',
            startMargin: 70,
            endMargin: 16
          })
        }, (group: DailyBillGroup) =>
          `${this.activeFilter}_${group.dateKey}_${group.records.length}_${group.dailyExpenseSum}_${group.tripExpenseSum}_${group.reimburseSum}_${group.incomeSum}`
        )
      }

      ListItem() {
        Column()
          .width('100%')
          .height(98)
      }
    }
    .width('100%')
    .height('100%')
    .sticky(StickyStyle.Header)
    .scrollBar(BarState.Off)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      // 上下物理分区布局：顶部标题/月份区在 Tabs 外部，与下方滑屏切换完全隔离
      Column() {
        Row() {
          if (this.currentTabIndex === 2) {
            Text('设置')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#0F172A')
              .height(36)
          } else {
            MonthSwitcherPill({
              selectedYear: this.selectedYear,
              selectedMonth: this.selectedMonth,
              onShiftMonth: (delta: number) => {
                this.shiftMonth(delta);
              },
              onSelectMonth: (year: number, month: number) => {
                this.selectYearMonth(year, month);
              }
            })
          }

          Blank()

          if (this.currentTabIndex === 2) {
            Text('纯单机 · 离线优先')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor('#059669')
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor('#E7F8F1')
              .borderRadius(12)
          } else if (!this.isCurrentMonth()) {
            Text('回到本月')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#1677FF')
              .backgroundColor('#EDF4FF')
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(14)
              .onClick(() => {
                this.backToCurrentMonth();
              })
          } else {
            Text(this.currentTabIndex === 0 ? `${this.dashboard.totalBillCount} 笔流水` : '月度统计')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor('#64748B')
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .backgroundColor('#B3FFFFFF')
              .borderRadius(12)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 8 })

        // HarmonyOS 7 原生系统级悬浮玻璃 Tabs（明细 / 统计 / 设置）
        Tabs({
          barPosition: BarPosition.End,
          controller: this.tabsController
        }) {
          TabContent() {
            this.buildDetailsContent()
          }
          .tabBar(
            BottomTabBarStyle.of($r('app.media.ic_tab_ledger'), '明细')
              .iconStyle({
                selectedColor: '#1677FF',
                unselectedColor: '#64748B'
              })
              .labelStyle({
                selectedColor: '#1677FF',
                unselectedColor: '#64748B'
              })
          )

          TabContent() {
            StatisticsPage({
              selectedYear: this.selectedYear,
              selectedMonth: this.selectedMonth,
              dashboard: this.dashboard,
              onQuickReimburse: () => {
                this.openAddSheet(AddSheetMode.TRIP_REIMBURSE);
              },
              onUpdateSavingsTarget: (target: number) => {
                this.handleUpdateSavingsTarget(target);
              },
              onSelectMonthFromTrend: (month: number) => {
                this.selectYearMonth(this.selectedYear, month);
              }
            })
          }
          .tabBar(
            BottomTabBarStyle.of($r('app.media.ic_tab_stats'), '统计')
              .iconStyle({
                selectedColor: '#1677FF',
                unselectedColor: '#64748B'
              })
              .labelStyle({
                selectedColor: '#1677FF',
                unselectedColor: '#64748B'
              })
          )

          TabContent() {
            SettingsPage({
              dashboard: this.dashboard,
              onToggleLongPressVoice: (enabled: boolean) => {
                this.handleToggleLongPressVoice(enabled);
              },
              onClearAllBills: async () => {
                await this.handleClearAllBills();
              }
            })
          }
          .tabBar(
            BottomTabBarStyle.of($r('app.media.ic_tab_settings'), '设置')
              .iconStyle({
                selectedColor: '#1677FF',
                unselectedColor: '#64748B'
              })
              .labelStyle({
                selectedColor: '#1677FF',
                unselectedColor: '#64748B'
              })
          )
        }
        .layoutWeight(1)
        .width('100%')
        .vertical(false)
        .barOverlap(true)
        .scrollable(true)
        .animationDuration(300)
        .animationMode(AnimationMode.CONTENT_FIRST)
        .barFloatingStyle({
          barWidth: {
            smallBarWidth: 212,
            mediumBarWidth: 244,
            largeBarWidth: 268
          },
          barBottomMargin: 16,
          maskColor: '#CCF2F6FC',
          systemMaterial: this.nativeTabGlassMaterial
        })
        .onChange((index: number) => {
          this.currentTabIndex = index;
          if (index === 2 && this.isFabVoiceListening) {
            SpeechService.getInstance().cancelVoiceRecognition();
            this.stopFabVoiceVisualState();
          }
        })
      }
      .width('100%')
      .height('100%')

      // 记账/报销成功时的原生 ArkUI Particle 欢庆绽放层
      if (this.showSaveBurst) {
        GlassParticleEffect({
          preset: ParticlePreset.SAVE_CELEBRATION,
          emitterX: '86%',
          emitterY: '90%'
        })
          .id(`save_burst_${this.saveBurstId}`)
          .width('100%')
          .height('100%')
          .hitTestBehavior(HitTestMode.None)
      }

      // 右下角悬浮圆形「+」记账按钮（轻点弹窗记账；长按原地变麦克风+脉冲动效，松手后弹窗回填）
      Stack({ alignContent: Alignment.Center }) {
        if (this.isFabVoiceListening) {
          VoicePulseRings({
            baseSize: 50,
            ringRadius: 25,
            ringColor: '#EF4444',
            maxScale: 1.85
          })
        }

        Button() {
          Image(this.isFabVoiceListening ? $r('app.media.ic_mic') : $r('app.media.ic_plus'))
            .width(22)
            .height(22)
            .fillColor('#FFFFFF')
            .scale({
              x: this.isFabVoiceListening ? this.fabMicBreathScale : 1.0,
              y: this.isFabVoiceListening ? this.fabMicBreathScale : 1.0
            })
        }
        .type(ButtonType.Circle)
        .width(50)
        .height(50)
        .backgroundColor(this.isFabVoiceListening ? '#EF4444' : '#1677FF')
        .scale({
          x: this.isFabVoiceListening ? 1.12 : 1.0,
          y: this.isFabVoiceListening ? 1.12 : 1.0
        })
        .shadow({
          radius: this.isFabVoiceListening ? 22 : 18,
          color: this.isFabVoiceListening ? '#59EF4444' : '#4D1677FF',
          offsetX: 0,
          offsetY: 7
        })
        .systemMaterial(this.isFabVoiceListening ? this.nativeFabRecordingMaterial : this.nativeFabGlassMaterial)
        .onClick(() => {
          if (this.suppressNextFabClick) {
            this.suppressNextFabClick = false;
            return;
          }
          if (this.isFabVoiceListening) {
            this.finishFabVoiceRecognition();
            return;
          }
          this.openAddSheet(AddSheetMode.DAILY_EXPENSE);
        })
        .gesture(
          LongPressGesture({ duration: 350 })
            .onAction(() => {
              this.suppressNextFabClick = true;
              if (this.dashboard.appSettings.longPressVoiceEnabled) {
                this.startFabVoiceRecognition();
              } else {
                this.openAddSheet(AddSheetMode.DAILY_EXPENSE);
              }
            })
            .onActionEnd(() => {
              this.finishFabVoiceRecognition();
              this.scheduleFabClickGuardReset();
            })
            .onActionCancel(() => {
              this.finishFabVoiceRecognition();
              this.scheduleFabClickGuardReset();
            })
        )
        .bindSheet($$this.isAddSheetOpen, this.buildAddBillSheet(), {
          height: '82%',
          dragBar: true,
          showClose: false,
          backgroundColor: '#FFFFFF',
          onDisappear: () => {
            this.isAddSheetOpen = false;
            this.editingBill = null;
            this.sheetInitialVoiceText = '';
          }
        })
      }
      .width(50)
      .height(50)
      .margin({ right: 12, bottom: 18 })
      .visibility(this.currentTabIndex === 2 ? Visibility.Hidden : Visibility.Visible)
    }
    .width('100%')
    .height('100%')
    .linearGradient({
      angle: 180,
      colors: [['#E8F1FE', 0.0], ['#F2F6FC', 0.28], ['#F4F6FA', 1.0]]
    })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
