import { formatMoney, roundMoney } from '../model/BillModel';
import { GlassParticleEffect, ParticlePreset } from './GlassParticleEffect';

@CustomDialog
export struct BudgetSettingDialog {
  controller?: CustomDialogController;
  currentBudget: number = 4500;
  onConfirm: (newBudget: number) => void = (_val: number) => {};

  @State private inputValue: string = '';
  @State private errorText: string = '';

  private readonly presets: number[] = [3000, 4500, 6000, 8000];

  aboutToAppear(): void {
    this.inputValue = `${this.currentBudget}`;
  }

  private handleSave(): void {
    const parsed: number = Number.parseFloat(this.inputValue.trim());
    if (!Number.isFinite(parsed) || parsed <= 0) {
      this.errorText = '请输入大于 0 的有效金额';
      return;
    }
    if (parsed > 9999999) {
      this.errorText = '预算金额超出合理范围';
      return;
    }
    this.errorText = '';
    this.onConfirm(roundMoney(parsed));
    if (this.controller !== undefined) {
      this.controller.close();
    }
  }

  build() {
    Column({ space: 14 }) {
      Text('设置月度日常预算')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor('#0F172A')
        .width('100%')

      Text('仅控制“日常消费”支出；出差垫付计入独立待报销池，不会干扰您的日常预算。')
        .fontSize(12)
        .lineHeight(18)
        .fontColor('#64748B')
        .width('100%')

      Row({ space: 6 }) {
        Text('¥')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1677FF')
        TextInput({ placeholder: '例如 4500', text: this.inputValue })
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
          Text(`¥${preset}`)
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

        Button('保存预算')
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
export struct BudgetHeaderCard {
  @Prop selectedYear: number = new Date().getFullYear();
  @Prop selectedMonth: number = new Date().getMonth() + 1;
  @Prop budgetLimit: number = 4500;
  @Prop dailyExpense: number = 0;
  @Prop monthTripExpense: number = 0;
  @Prop pendingReimbursement: number = 0;
  @Prop totalRealIncome: number = 0;
  @Prop salaryIncome: number = 0;
  @Prop tripSubsidyIncome: number = 0;
  @Prop monthReimbursed: number = 0;
  onEditBudget: () => void = () => {};
  onQuickReimburse: () => void = () => {};
  onQuickSalary: () => void = () => {};

  private getRemainingBudget(): number {
    return roundMoney(this.budgetLimit - this.dailyExpense);
  }

  private getRemainingRatio(): number {
    if (this.budgetLimit <= 0) {
      return 0;
    }
    return this.getRemainingBudget() / this.budgetLimit;
  }

  private getRemainingProgressValue(): number {
    const ratio: number = this.getRemainingRatio();
    if (ratio <= 0) {
      return 100;
    }
    return Math.min(100, Math.max(0, Math.round(ratio * 1000) / 10));
  }

  private getHeroGradient(): LinearGradientOptions {
    const ratio: number = this.getRemainingRatio();
    if (ratio < 0) {
      return {
        angle: 135,
        colors: [['#991B1B', 0.0], ['#DC2626', 0.55], ['#F43F5E', 1.0]]
      };
    }
    if (ratio <= 0.3) {
      return {
        angle: 135,
        colors: [['#9A3412', 0.0], ['#D97706', 0.58], ['#F59E0B', 1.0]]
      };
    }
    return {
      angle: 135,
      colors: [['#0B1F47', 0.0], ['#1449B8', 0.58], ['#1782E8', 1.0]]
    };
  }

  private getProgressBarColor(): string {
    const ratio: number = this.getRemainingRatio();
    if (ratio < 0) {
      return '#FCA5A5';
    }
    if (ratio <= 0.3) {
      return '#FDE68A';
    }
    return '#34D399';
  }

  private getStatusBadgeText(): string {
    const ratio: number = this.getRemainingRatio();
    if (ratio < 0) {
      return '预算超支';
    }
    if (ratio <= 0.3) {
      return '余额预警';
    }
    return '控制良好';
  }

  /**
   * 本月剩余天数日均可用建议（增强控费感知）
   */
  private getDailyGuidanceLabel(): string {
    const now = new Date();
    const daysInMonth: number = new Date(this.selectedYear, this.selectedMonth, 0).getDate();
    const isThisMonth: boolean =
      this.selectedYear === now.getFullYear() && this.selectedMonth === (now.getMonth() + 1);
    const remaining: number = this.getRemainingBudget();

    if (isThisMonth) {
      const daysLeft: number = Math.max(1, daysInMonth - now.getDate() + 1);
      if (remaining < 0) {
        return `本月剩余 ${daysLeft} 天 · 已超支 ¥${formatMoney(Math.abs(remaining))}`;
      }
      const perDay: number = roundMoney(remaining / daysLeft);
      return `余 ${daysLeft} 天 · 日均可用 ¥${formatMoney(perDay)}`;
    }

    const avgSpent: number = roundMoney(this.dailyExpense / Math.max(1, daysInMonth));
    return `日均消费 ¥${formatMoney(avgSpent)}`;
  }

  private getIncomeSubLabel(): string {
    if (this.tripSubsidyIncome > 0 && this.salaryIncome > 0) {
      return `工资 + 净补助 ¥${formatMoney(this.tripSubsidyIncome)}`;
    }
    if (this.tripSubsidyIncome > 0) {
      return `含净出差补助 ¥${formatMoney(this.tripSubsidyIncome)}`;
    }
    if (this.monthReimbursed > 0) {
      return `另含回款 ¥${formatMoney(this.monthReimbursed)}`;
    }
    if (this.salaryIncome === 0) {
      return '点击快记本月工资 ›';
    }
    return `固定工资 ¥${formatMoney(this.salaryIncome)}`;
  }

  @Builder
  private buildHeroBackground() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .linearGradient(this.getHeroGradient())

      GlassParticleEffect({
        preset: ParticlePreset.HERO_AURORA,
        primaryColor: '#FFFFFF',
        secondaryColor: this.getRemainingRatio() <= 0.3 ? '#FDE68A' : '#7DD3FC'
      })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }

  build() {
    Column({ space: 8 }) {
      // 主预算卡片：粒子与渐变统一置于 background 背景层，既严格贴合高度又绝不遮挡“预算”按钮点击
      Column({ space: 9 }) {
        Row() {
          Row({ space: 7 }) {
            Text('本月日常剩余可用')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#D6E6FF')

            Text(this.getStatusBadgeText())
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .backgroundColor('#33FFFFFF')
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(9)
          }

          Blank()

          Row({ space: 4 }) {
            Image($r('app.media.ic_sliders'))
              .width(13)
              .height(13)
              .fillColor('#FFFFFF')
            Text('设置预算')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
          }
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor('#2EFFFFFF')
          .borderRadius(14)
          .border({ width: 0.7, color: '#55FFFFFF' })
          .onClick(() => {
            this.onEditBudget();
          })
        }
        .width('100%')

        Row() {
          Row({ space: 3 }) {
            Text(this.getRemainingBudget() < 0 ? '-¥' : '¥')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .margin({ top: 5 })
            Text(formatMoney(Math.abs(this.getRemainingBudget())))
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
          }
          .alignItems(VerticalAlign.Center)

          Blank()

          Text(this.getDailyGuidanceLabel())
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('#E0F2FE')
            .backgroundColor('#22FFFFFF')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(10)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Progress({
          value: this.getRemainingProgressValue(),
          total: 100,
          type: ProgressType.Linear
        })
          .width('100%')
          .height(6)
          .color(this.getProgressBarColor())
          .backgroundColor('#30FFFFFF')
          .style({ strokeWidth: 6, enableSmoothEffect: true })

        Row() {
          Text(`日常已用 ¥${formatMoney(this.dailyExpense)}`)
            .fontSize(11)
            .fontColor('#DBEAFE')

          Blank()

          Text(`预算 ¥${formatMoney(this.budgetLimit)} · 剩 ${Math.max(0, Math.round(this.getRemainingRatio() * 100))}%`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 13 })
      .borderRadius(20)
      .clip(true)
      .background(this.buildHeroBackground())
      .shadow({
        radius: 16,
        color: '#261449B8',
        offsetX: 0,
        offsetY: 6
      })

      // 副双卡：紧凑双列（左：待报销垫付池，右：本月真实净收入）
      Row({ space: 8 }) {
        Column({ space: 4 }) {
          Row() {
            Row({ space: 5 }) {
              Stack() {
                Image($r('app.media.ic_trip'))
                  .width(12)
                  .height(12)
                  .fillColor('#5B5CE6')
              }
              .width(22)
              .height(22)
              .borderRadius(7)
              .backgroundColor('#EEF0FF')

              Text('待报销垫付')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor('#475569')
            }

            Blank()

            Text(this.pendingReimbursement > 0 ? '去核销' : '已清零')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.pendingReimbursement > 0 ? '#0284C7' : '#059669')
              .backgroundColor(this.pendingReimbursement > 0 ? '#E8F6FE' : '#E7F8F1')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(7)
          }
          .width('100%')

          Text(`¥${formatMoney(this.pendingReimbursement)}`)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#4F46E5')
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(`本月新增垫付 ¥${formatMoney(this.monthTripExpense)}`)
            .fontSize(10)
            .fontColor('#94A3B8')
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .backgroundColor('#FFFFFF')
        .borderRadius(16)
        .border({ width: 0.6, color: '#E8EEF5' })
        .shadow({ radius: 8, color: '#0B0F172A', offsetX: 0, offsetY: 2 })
        .onClick(() => {
          this.onQuickReimburse();
        })

        Column({ space: 4 }) {
          Row() {
            Row({ space: 5 }) {
              Stack() {
                Image($r('app.media.ic_income'))
                  .width(12)
                  .height(12)
                  .fillColor('#059669')
              }
              .width(22)
              .height(22)
              .borderRadius(7)
              .backgroundColor('#E7F8F1')

              Text('本月净收入')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor('#475569')
            }

            Blank()

            if (this.salaryIncome === 0) {
              Text('记工资')
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor('#059669')
                .backgroundColor('#E7F8F1')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(7)
            }
          }
          .width('100%')

          Text(`¥${formatMoney(this.totalRealIncome)}`)
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#059669')
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(this.getIncomeSubLabel())
            .fontSize(10)
            .fontColor('#94A3B8')
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .backgroundColor('#FFFFFF')
        .borderRadius(16)
        .border({ width: 0.6, color: '#E8EEF5' })
        .shadow({ radius: 8, color: '#0B0F172A', offsetX: 0, offsetY: 2 })
        .onClick(() => {
          this.onQuickSalary();
        })
      }
      .width('100%')
    }
    .width('100%')
  }
}
