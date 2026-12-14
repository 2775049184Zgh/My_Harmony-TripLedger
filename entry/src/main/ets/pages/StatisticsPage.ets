import {
  BillScene,
  CategoryMeta,
  CategoryStat,
  MonthlyTrendPoint,
  formatMoney,
  getCategoryMeta
} from '../model/BillModel';
import { BillViewModel, MonthlyDashboardData } from '../viewmodel/BillViewModel';
import { GlassParticleEffect, ParticlePreset } from '../components/GlassParticleEffect';

enum StatsScope {
  MONTH = 0,
  YEAR = 1
}

@CustomDialog
export struct SavingsTargetDialog {
  controller?: CustomDialogController;
  currentTarget: number = 65;
  onConfirm: (newTarget: number) => void = (_target: number) => {};

  @State private inputValue: string = '';
  @State private errorText: string = '';
  private readonly presets: number[] = [50, 60, 65, 75];

  aboutToAppear(): void {
    this.inputValue = `${this.currentTarget}`;
  }

  private handleSave(): void {
    const parsed: number = Number.parseFloat(this.inputValue.trim());
    if (!Number.isFinite(parsed) || parsed < 1 || parsed > 100) {
      this.errorText = '请输入 1 ~ 100 之间的百分比';
      return;
    }
    this.errorText = '';
    this.onConfirm(Math.round(parsed * 10) / 10);
    if (this.controller !== undefined) {
      this.controller.close();
    }
  }

  build() {
    Column({ space: 14 }) {
      Text('设置储蓄率目标')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor('#0F172A')
        .width('100%')

      Text('储蓄率 = (真实净收入 - 日常支出) ÷ 真实净收入，不包含出差垫付回款本金。')
        .fontSize(12)
        .lineHeight(18)
        .fontColor('#64748B')
        .width('100%')

      Row({ space: 6 }) {
        TextInput({ placeholder: '例如 65', text: this.inputValue })
          .layoutWeight(1)
          .height(44)
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .type(InputType.NUMBER_DECIMAL)
          .backgroundColor('#F1F5F9')
          .borderRadius(12)
          .onChange((val: string) => {
            this.inputValue = val;
            if (this.errorText.length > 0) {
              this.errorText = '';
            }
          })
        Text('%')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1677FF')
      }
      .width('100%')

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(12)
          .fontColor('#EF4444')
          .width('100%')
      }

      Row({ space: 8 }) {
        ForEach(this.presets, (preset: number) => {
          Text(`${preset}%`)
            .layoutWeight(1)
            .height(34)
            .textAlign(TextAlign.Center)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#1677FF')
            .backgroundColor('#EDF4FF')
            .borderRadius(10)
            .onClick(() => {
              this.inputValue = `${preset}`;
              this.errorText = '';
            })
        }, (preset: number) => `${preset}`)
      }
      .width('100%')

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(42)
          .fontSize(15)
          .fontColor('#475569')
          .backgroundColor('#F1F5F9')
          .borderRadius(12)
          .onClick(() => {
            if (this.controller !== undefined) {
              this.controller.close();
            }
          })

        Button('保存目标')
          .layoutWeight(1)
          .height(42)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor('#1677FF')
          .borderRadius(12)
          .onClick(() => {
            this.handleSave();
          })
      }
      .width('100%')
      .margin({ top: 4 })
    }
    .width('88%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
  }
}

@Component
export struct StatisticsPage {
  @Prop selectedYear: number = new Date().getFullYear();
  @Prop selectedMonth: number = new Date().getMonth() + 1;
  @Prop dashboard: MonthlyDashboardData = BillViewModel.getInstance().createEmptyDashboard();
  onQuickReimburse: () => void = () => {};
  onUpdateSavingsTarget: (target: number) => void = (_target: number) => {};
  onSelectMonthFromTrend: (month: number) => void = (_m: number) => {};

  private targetDialogController: CustomDialogController | null = null;
  @State private statsScope: StatsScope = StatsScope.MONTH;
  @State private rankingScene: BillScene = BillScene.DAILY;

  private isYearMode(): boolean {
    return this.statsScope === StatsScope.YEAR;
  }

  private getActiveSavingsRate(): number | null {
    return this.isYearMode()
      ? this.dashboard.annualSavings.yearSavingsRate
      : this.dashboard.savingsRate;
  }

  private getActiveNetBalance(): number {
    return this.isYearMode()
      ? this.dashboard.annualSavings.yearNetBalance
      : this.dashboard.netBalance;
  }

  private getActiveIncomeTotal(): number {
    return this.isYearMode()
      ? this.dashboard.annualSavings.yearRealIncome
      : this.dashboard.summary.totalIncome;
  }

  private getActiveSalaryTotal(): number {
    return this.isYearMode()
      ? this.dashboard.annualSavings.yearSalaryIncome
      : this.dashboard.summary.salaryIncome;
  }

  private getActiveSubsidyTotal(): number {
    return this.isYearMode()
      ? this.dashboard.annualSavings.yearTripSubsidy
      : this.dashboard.summary.tripSubsidyIncome;
  }

  private getActiveDailyExpense(): number {
    return this.isYearMode()
      ? this.dashboard.annualSavings.yearDailyExpense
      : this.dashboard.summary.dailyExpense;
  }

  private getActiveOtherIncome(): number {
    return this.isYearMode()
      ? this.dashboard.annualSavings.yearOtherIncome
      : this.dashboard.summary.otherIncome;
  }

  private isSavingsGoalReached(): boolean {
    const rate: number | null = this.getActiveSavingsRate();
    return rate !== null && rate >= this.dashboard.savingsRateTarget;
  }

  private getSavingsRateDisplay(): string {
    const rate: number | null = this.getActiveSavingsRate();
    if (rate === null) {
      return '--';
    }
    return `${rate.toFixed(1)}%`;
  }

  private getSavingsProgressValue(): number {
    const rate: number | null = this.getActiveSavingsRate();
    if (rate === null) {
      return 0;
    }
    return Math.min(100, Math.max(0, rate));
  }

  private getSavingsAccentColor(): string {
    const rate: number | null = this.getActiveSavingsRate();
    if (rate === null) {
      return '#94A3B8';
    }
    if (rate >= this.dashboard.savingsRateTarget) {
      return '#059669';
    }
    if (rate >= 0) {
      return '#D97706';
    }
    return '#EF4444';
  }

  private getSavingsStatusBannerBg(): string {
    const rate: number | null = this.getActiveSavingsRate();
    if (rate === null) {
      return '#F1F5F9';
    }
    if (rate >= this.dashboard.savingsRateTarget) {
      return '#E7F8F1';
    }
    if (rate >= 0) {
      return '#FEF6E4';
    }
    return '#FEECEC';
  }

  private getSavingsStatusMessage(): string {
    const target: number = this.dashboard.savingsRateTarget;
    const rate: number | null = this.getActiveSavingsRate();
    const scopeName: string = this.isYearMode() ? `${this.selectedYear}年全年` : `${this.selectedMonth}月`;

    if (rate === null) {
      return `${scopeName}暂未记录净收入，记入工资或报销净补助后将自动对比 ${target}% 储蓄率目标`;
    }
    if (rate >= target) {
      const exceed: number = Math.round((rate - target) * 10) / 10;
      return `${scopeName}已达成 ${target}% 储蓄目标，超出 ${exceed.toFixed(1)} 个百分点（已剔除垫付回款本金）`;
    }
    if (rate >= 0) {
      const gap: number = Math.round((target - rate) * 10) / 10;
      return `${scopeName}距 ${target}% 目标还差 ${gap.toFixed(1)}%；出差补助按周期发放，可切至按年统计看全年平滑表现`;
    }
    return `${scopeName}日常支出高于真实净收入，建议回顾下方分类排行`;
  }

  private getActiveRanking(): CategoryStat[] {
    if (this.isYearMode()) {
      return this.rankingScene === BillScene.BUSINESS_TRIP
        ? this.dashboard.yearTripCategoryRanking
        : this.dashboard.yearDailyCategoryRanking;
    }
    return this.rankingScene === BillScene.BUSINESS_TRIP
      ? this.dashboard.tripCategoryRanking
      : this.dashboard.dailyCategoryRanking;
  }

  private getActiveRankingTotal(): number {
    if (this.isYearMode()) {
      return this.rankingScene === BillScene.BUSINESS_TRIP
        ? this.dashboard.tripAccount.yearTripExpense
        : this.dashboard.annualSavings.yearDailyExpense;
    }
    return this.rankingScene === BillScene.BUSINESS_TRIP
      ? this.dashboard.summary.tripExpense
      : this.dashboard.summary.dailyExpense;
  }

  private getTrendMaxValue(): number {
    let maxVal: number = 1;
    for (let i = 0; i < this.dashboard.annualMonthlyTrend.length; i++) {
      const pt: MonthlyTrendPoint = this.dashboard.annualMonthlyTrend[i];
      if (pt.dailyExpense > maxVal) {
        maxVal = pt.dailyExpense;
      }
      if (pt.realIncome > maxVal) {
        maxVal = pt.realIncome;
      }
    }
    return maxVal;
  }

  private getBarHeight(val: number, maxVal: number): number {
    if (val <= 0 || maxVal <= 0) {
      return 3;
    }
    return Math.max(6, Math.round((val / maxVal) * 76));
  }

  aboutToDisappear(): void {
    if (this.targetDialogController !== null) {
      try {
        this.targetDialogController.close();
      } catch (_err) {
        // ignore
      }
      this.targetDialogController = null;
    }
  }

  private openSavingsTargetDialog(): void {
    if (this.targetDialogController !== null) {
      try {
        this.targetDialogController.close();
      } catch (_err) {
        // ignore
      }
    }
    this.targetDialogController = new CustomDialogController({
      builder: SavingsTargetDialog({
        currentTarget: this.dashboard.savingsRateTarget,
        onConfirm: (newTarget: number) => {
          this.onUpdateSavingsTarget(newTarget);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.targetDialogController.open();
  }

  @Builder
  private buildGoalBackground() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#FFFFFF')

      if (this.isSavingsGoalReached()) {
        GlassParticleEffect({
          preset: ParticlePreset.GOAL_ACHIEVED
        })
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        // 顶部全局「按月统计 / 按年统计」分段切换栏（统一控制下方全部统计卡片与排行）
        Row({ space: 4 }) {
          Text(`按月统计（${this.selectedMonth}月）`)
            .layoutWeight(1)
            .height(34)
            .textAlign(TextAlign.Center)
            .fontSize(13)
            .fontWeight(!this.isYearMode() ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(!this.isYearMode() ? '#FFFFFF' : '#475569')
            .backgroundColor(!this.isYearMode() ? '#1677FF' : Color.Transparent)
            .borderRadius(11)
            .onClick(() => {
              this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
                this.statsScope = StatsScope.MONTH;
              });
            })

          Text(`按年统计（${this.selectedYear}年）`)
            .layoutWeight(1)
            .height(34)
            .textAlign(TextAlign.Center)
            .fontSize(13)
            .fontWeight(this.isYearMode() ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.isYearMode() ? '#FFFFFF' : '#475569')
            .backgroundColor(this.isYearMode() ? '#1677FF' : Color.Transparent)
            .borderRadius(11)
            .onClick(() => {
              this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseOut }, () => {
                this.statsScope = StatsScope.YEAR;
              });
            })
        }
        .width('100%')
        .padding(3)
        .backgroundColor('#E2EBF6')
        .borderRadius(14)

        // 1. 真实储蓄率看板（粒子置于 background 背景层，绝不遮挡“目标”按钮）
        Column({ space: 11 }) {
          Row() {
            Column({ space: 3 }) {
              Text(this.isYearMode() ? `${this.selectedYear}年度储蓄率看板` : `${this.selectedMonth}月储蓄率看板`)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor('#0F172A')

              Text('已自动剔除出差垫付回款本金')
                .fontSize(11)
                .fontColor('#94A3B8')
            }
            .alignItems(HorizontalAlign.Start)

            Blank()

            Text(`目标 ${this.dashboard.savingsRateTarget}% ✎`)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor('#1677FF')
              .backgroundColor('#EDF4FF')
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(10)
              .onClick(() => {
                this.openSavingsTargetDialog();
              })
          }
          .width('100%')

          Row() {
            Column({ space: 3 }) {
              Text(this.isYearMode() ? '年度平滑储蓄率' : '本月真实储蓄率')
                .fontSize(12)
                .fontColor('#64748B')
              Text(this.getSavingsRateDisplay())
                .fontSize(30)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.getSavingsAccentColor())
            }
            .alignItems(HorizontalAlign.Start)

            Blank()

            Column({ space: 3 }) {
              Text('净结余（真实收入 - 日常）')
                .fontSize(12)
                .fontColor('#64748B')
              Text(
                `${this.getActiveNetBalance() < 0 ? '-¥' : '¥'}${formatMoney(Math.abs(this.getActiveNetBalance()))}`
              )
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.getActiveNetBalance() >= 0 ? '#0F172A' : '#EF4444')
            }
            .alignItems(HorizontalAlign.End)
          }
          .width('100%')

          Progress({
            value: this.getSavingsProgressValue(),
            total: 100,
            type: ProgressType.Linear
          })
            .width('100%')
            .height(7)
            .color(this.getSavingsAccentColor())
            .backgroundColor('#E2E8F0')
            .style({ strokeWidth: 7, enableSmoothEffect: true })

          Text(this.getSavingsStatusMessage())
            .width('100%')
            .fontSize(12)
            .lineHeight(18)
            .fontColor(this.getActiveSavingsRate() === null ? '#475569' : this.getSavingsAccentColor())
            .padding({ left: 11, right: 11, top: 8, bottom: 8 })
            .backgroundColor(this.getSavingsStatusBannerBg())
            .borderRadius(11)

          Row({ space: 8 }) {
            Column({ space: 3 }) {
              Text('固定工资')
                .fontSize(11)
                .fontColor('#64748B')
              Text(`¥${formatMoney(this.getActiveSalaryTotal())}`)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor('#059669')
            }
            .layoutWeight(1)
            .padding(9)
            .backgroundColor('#F8FAFC')
            .borderRadius(11)

            Column({ space: 3 }) {
              Text('净出差补助')
                .fontSize(11)
                .fontColor('#64748B')
              Text(`¥${formatMoney(this.getActiveSubsidyTotal())}`)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor('#0284C7')
            }
            .layoutWeight(1)
            .padding(9)
            .backgroundColor('#F8FAFC')
            .borderRadius(11)

            Column({ space: 3 }) {
              Text('日常支出')
                .fontSize(11)
                .fontColor('#64748B')
              Text(`¥${formatMoney(this.getActiveDailyExpense())}`)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor('#0F172A')
            }
            .layoutWeight(1)
            .padding(9)
            .backgroundColor('#F8FAFC')
            .borderRadius(11)
          }
          .width('100%')

          if (this.getActiveOtherIncome() > 0) {
            Text(`含其他奖金/收入 ¥${formatMoney(this.getActiveOtherIncome())}`)
              .fontSize(11)
              .fontColor('#94A3B8')
              .width('100%')
          }
        }
        .width('100%')
        .padding(15)
        .borderRadius(20)
        .clip(true)
        .background(this.buildGoalBackground())
        .border({ width: 0.6, color: '#E8EEF5' })
        .shadow({ radius: 10, color: '#0A0F172A', offsetX: 0, offsetY: 3 })

        // 2. 按年统计专属：1~12 月收支趋势柱状图（点击月份可切到该月查看）
        if (this.isYearMode() && this.dashboard.annualMonthlyTrend.length === 12) {
          Column({ space: 10 }) {
            Row() {
              Text(`${this.selectedYear}年 1~12 月收支趋势`)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor('#0F172A')

              Blank()

              Row({ space: 10 }) {
                Row({ space: 4 }) {
                  Circle().width(7).height(7).fill('#059669')
                  Text('净收入').fontSize(10).fontColor('#64748B')
                }
                Row({ space: 4 }) {
                  Circle().width(7).height(7).fill('#1677FF')
                  Text('日常支出').fontSize(10).fontColor('#64748B')
                }
              }
            }
            .width('100%')

            Row({ space: 3 }) {
              ForEach(this.dashboard.annualMonthlyTrend, (pt: MonthlyTrendPoint) => {
                Column({ space: 4 }) {
                  Row({ space: 2 }) {
                    Column()
                      .width(6)
                      .height(this.getBarHeight(pt.realIncome, this.getTrendMaxValue()))
                      .borderRadius(3)
                      .backgroundColor(pt.realIncome > 0 ? '#10B981' : '#E2E8F0')

                    Column()
                      .width(6)
                      .height(this.getBarHeight(pt.dailyExpense, this.getTrendMaxValue()))
                      .borderRadius(3)
                      .backgroundColor(pt.dailyExpense > 0 ? '#1677FF' : '#E2E8F0')
                  }
                  .height(80)
                  .alignItems(VerticalAlign.Bottom)

                  Text(`${pt.month}`)
                    .fontSize(10)
                    .fontWeight(pt.month === this.selectedMonth ? FontWeight.Bold : FontWeight.Regular)
                    .fontColor(pt.month === this.selectedMonth ? '#1677FF' : '#64748B')
                }
                .layoutWeight(1)
                .padding({ top: 4, bottom: 4 })
                .backgroundColor(pt.month === this.selectedMonth ? '#EDF4FF' : Color.Transparent)
                .borderRadius(8)
                .onClick(() => {
                  this.onSelectMonthFromTrend(pt.month);
                })
              }, (pt: MonthlyTrendPoint) => `${this.selectedYear}_${pt.month}_${pt.dailyExpense}_${pt.realIncome}`)
            }
            .width('100%')

            Text('点击任意月份柱条可快速切换查看该月账单')
              .fontSize(10)
              .fontColor('#94A3B8')
              .width('100%')
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding(15)
          .backgroundColor('#FFFFFF')
          .borderRadius(20)
          .border({ width: 0.6, color: '#E8EEF5' })
          .shadow({ radius: 10, color: '#0A0F172A', offsetX: 0, offsetY: 3 })
        }

        // 3. 跨月出差报销独立账本
        Column({ space: 11 }) {
          Row() {
            Row({ space: 8 }) {
              Stack() {
                Image($r('app.media.ic_reimburse'))
                  .width(16)
                  .height(16)
                  .fillColor('#4F46E5')
              }
              .width(30)
              .height(30)
              .borderRadius(10)
              .backgroundColor('#EEF0FF')

              Column({ space: 2 }) {
                Text('出差报销独立账本')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#0F172A')
                Text('垫付回款仅冲抵本金，超出部分计净补助')
                  .fontSize(11)
                  .fontColor('#64748B')
              }
              .alignItems(HorizontalAlign.Start)
            }

            Blank()

            Text('报销入账')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .backgroundColor('#0284C7')
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .borderRadius(12)
              .onClick(() => {
                this.onQuickReimburse();
              })
          }
          .width('100%')

          Row() {
            Column({ space: 2 }) {
              Text('当前累计待报销（公司欠款）')
                .fontSize(11)
                .fontColor('#64748B')
              Text(`¥${formatMoney(this.dashboard.tripAccount.pendingReimbursement)}`)
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor('#4F46E5')
            }
            .alignItems(HorizontalAlign.Start)

            Blank()

            Column({ space: 2 }) {
              Text(this.isYearMode() ? `${this.selectedYear}年净赚补助` : `${this.selectedMonth}月净赚补助`)
                .fontSize(11)
                .fontColor('#64748B')
              Text(
                `+¥${formatMoney(this.isYearMode() ? this.dashboard.tripAccount.yearTripSubsidy : this.dashboard.summary.tripSubsidyIncome)}`
              )
                .fontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor('#059669')
            }
            .alignItems(HorizontalAlign.End)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .backgroundColor('#F8FAFF')
          .borderRadius(13)

          Row({ space: 8 }) {
            Column({ space: 3 }) {
              Text(this.isYearMode() ? `${this.selectedYear}年累计垫付` : `${this.selectedMonth}月新增垫付`)
                .fontSize(11)
                .fontColor('#64748B')
              Text(
                `¥${formatMoney(this.isYearMode() ? this.dashboard.tripAccount.yearTripExpense : this.dashboard.summary.tripExpense)}`
              )
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor('#334155')
            }
            .layoutWeight(1)
            .padding(9)
            .backgroundColor('#F8FAFC')
            .borderRadius(11)

            Column({ space: 3 }) {
              Text(this.isYearMode() ? `${this.selectedYear}年已回款本金` : `${this.selectedMonth}月已回款本金`)
                .fontSize(11)
                .fontColor('#64748B')
              Text(
                `¥${formatMoney(this.isYearMode() ? this.dashboard.tripAccount.yearTripReimbursed : this.dashboard.summary.tripReimbursed)}`
              )
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor('#0284C7')
            }
            .layoutWeight(1)
            .padding(9)
            .backgroundColor('#F8FAFC')
            .borderRadius(11)
          }
          .width('100%')
        }
        .width('100%')
        .padding(15)
        .backgroundColor('#FFFFFF')
        .borderRadius(20)
        .border({ width: 0.6, color: '#E8EEF5' })
        .shadow({ radius: 10, color: '#0A0F172A', offsetX: 0, offsetY: 3 })

        // 4. 分类支出排行（自动随 按月/按年 联动！）
        Column({ space: 11 }) {
          Row() {
            Column({ space: 2 }) {
              Text(
                `${this.isYearMode() ? `${this.selectedYear}年` : `${this.selectedMonth}月`}${this.rankingScene === BillScene.DAILY ? '日常消费排行' : '出差垫付排行'}`
              )
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor('#0F172A')
              Text(`合计 ¥${formatMoney(this.getActiveRankingTotal())}`)
                .fontSize(12)
                .fontColor('#64748B')
            }
            .alignItems(HorizontalAlign.Start)

            Blank()

            Row({ space: 2 }) {
              Text('日常')
                .fontSize(12)
                .fontWeight(this.rankingScene === BillScene.DAILY ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.rankingScene === BillScene.DAILY ? '#FFFFFF' : '#475569')
                .backgroundColor(this.rankingScene === BillScene.DAILY ? '#1677FF' : Color.Transparent)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .borderRadius(9)
                .onClick(() => {
                  this.rankingScene = BillScene.DAILY;
                })

              Text('出差')
                .fontSize(12)
                .fontWeight(this.rankingScene === BillScene.BUSINESS_TRIP ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.rankingScene === BillScene.BUSINESS_TRIP ? '#FFFFFF' : '#475569')
                .backgroundColor(this.rankingScene === BillScene.BUSINESS_TRIP ? '#5B5CE6' : Color.Transparent)
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .borderRadius(9)
                .onClick(() => {
                  this.rankingScene = BillScene.BUSINESS_TRIP;
                })
            }
            .padding(3)
            .backgroundColor('#F1F5F9')
            .borderRadius(11)
          }
          .width('100%')

          if (this.getActiveRanking().length === 0) {
            Column({ space: 8 }) {
              Stack() {
                Image($r('app.media.ic_tab_stats'))
                  .width(24)
                  .height(24)
                  .fillColor('#94A3B8')
              }
              .width(44)
              .height(44)
              .borderRadius(14)
              .backgroundColor('#F1F5F9')

              Text(
                `${this.isYearMode() ? `${this.selectedYear}年` : '本月'}暂无${this.rankingScene === BillScene.DAILY ? '日常消费' : '出差垫付'}记录`
              )
                .fontSize(13)
                .fontColor('#94A3B8')
            }
            .width('100%')
            .padding({ top: 18, bottom: 18 })
            .justifyContent(FlexAlign.Center)
          } else {
            Column({ space: 13 }) {
              ForEach(this.getActiveRanking(), (stat: CategoryStat, index: number) => {
                this.buildCategoryRankRow(stat, index)
              }, (stat: CategoryStat) => `${this.statsScope}_${this.rankingScene}_${stat.category}_${stat.totalAmount}`)
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding(15)
        .backgroundColor('#FFFFFF')
        .borderRadius(20)
        .border({ width: 0.6, color: '#E8EEF5' })
        .shadow({ radius: 10, color: '#0A0F172A', offsetX: 0, offsetY: 3 })

        Column()
          .width('100%')
          .height(92)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 2, bottom: 14 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  private buildCategoryRankRow(stat: CategoryStat, index: number) {
    Column({ space: 6 }) {
      Row({ space: 10 }) {
        Stack() {
          Image(getCategoryMeta(stat.category).icon)
            .width(17)
            .height(17)
            .fillColor(getCategoryMeta(stat.category).color)
        }
        .width(32)
        .height(32)
        .borderRadius(10)
        .backgroundColor(getCategoryMeta(stat.category).bgColor)

        Row({ space: 6 }) {
          Text(`${index + 1}. ${stat.category}`)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0F172A')
          Text(`${stat.percentage.toFixed(1)}%`)
            .fontSize(12)
            .fontColor('#64748B')
        }

        Blank()

        Text(`¥${formatMoney(stat.totalAmount)}`)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor('#0F172A')
      }
      .width('100%')

      Progress({
        value: stat.percentage,
        total: 100,
        type: ProgressType.Linear
      })
        .width('100%')
        .height(6)
        .color(this.getBarColor(stat.category))
        .backgroundColor('#F1F5F9')
        .style({ strokeWidth: 6, enableSmoothEffect: true })
    }
    .width('100%')
  }

  private getBarColor(category: string): string {
    if (this.rankingScene === BillScene.BUSINESS_TRIP) {
      return '#5B5CE6';
    }
    const meta: CategoryMeta = getCategoryMeta(category);
    return meta.color;
  }
}
