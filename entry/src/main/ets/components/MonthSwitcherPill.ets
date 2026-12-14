import { curves } from '@kit.ArkUI';
import { DateUtil } from '../utils/DateUtil';

@CustomDialog
export struct MonthPickerDialog {
  controller?: CustomDialogController;
  selectedYear: number = new Date().getFullYear();
  selectedMonth: number = new Date().getMonth() + 1;
  onSelect: (year: number, month: number) => void = (_y: number, _m: number) => {};

  @State private browsingYear: number = new Date().getFullYear();
  private readonly months: number[] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];

  aboutToAppear(): void {
    this.browsingYear = this.selectedYear;
  }

  private isCurrentCalendarMonth(month: number): boolean {
    const now = new Date();
    return this.browsingYear === now.getFullYear() && month === (now.getMonth() + 1);
  }

  private isSelectedMonth(month: number): boolean {
    return this.browsingYear === this.selectedYear && month === this.selectedMonth;
  }

  private selectAndClose(year: number, month: number): void {
    this.onSelect(year, month);
    if (this.controller !== undefined) {
      this.controller.close();
    }
  }

  build() {
    Column({ space: 14 }) {
      // 年份切换头（支持点击或滑动年份）
      Row() {
        Stack() {
          Image($r('app.media.ic_chevron_left'))
            .width(18)
            .height(18)
            .fillColor('#334155')
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor('#F1F5F9')
        .onClick(() => {
          if (this.browsingYear > 2020) {
            this.browsingYear -= 1;
          }
        })

        Blank()

        Text(`${this.browsingYear}年`)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#0F172A')

        Blank()

        Stack() {
          Image($r('app.media.ic_chevron_right'))
            .width(18)
            .height(18)
            .fillColor('#334155')
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor('#F1F5F9')
        .onClick(() => {
          if (this.browsingYear < 2035) {
            this.browsingYear += 1;
          }
        })
      }
      .width('100%')

      // 4 x 3 月份矩阵
      Grid() {
        ForEach(this.months, (m: number) => {
          GridItem() {
            Column({ space: 3 }) {
              Text(`${m}月`)
                .fontSize(14)
                .fontWeight(this.isSelectedMonth(m) ? FontWeight.Bold : FontWeight.Medium)
                .fontColor(this.isSelectedMonth(m) ? '#FFFFFF' : '#1E293B')

              if (this.isCurrentCalendarMonth(m)) {
                Circle()
                  .width(4)
                  .height(4)
                  .fill(this.isSelectedMonth(m) ? '#FFFFFF' : '#1677FF')
              }
            }
            .width('100%')
            .height(46)
            .justifyContent(FlexAlign.Center)
            .borderRadius(13)
            .backgroundColor(this.isSelectedMonth(m) ? '#1677FF' : '#F8FAFC')
            .border({
              width: this.isCurrentCalendarMonth(m) && !this.isSelectedMonth(m) ? 1 : 0.6,
              color: this.isCurrentCalendarMonth(m) && !this.isSelectedMonth(m) ? '#93C5FD' : '#E2E8F0'
            })
            .onClick(() => {
              this.selectAndClose(this.browsingYear, m);
            })
          }
        }, (m: number) => `${this.browsingYear}_${m}`)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr')
      .columnsGap(8)
      .rowsGap(8)
      .width('100%')
      .height(156)
    }
    .width('86%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
    .shadow({ radius: 28, color: '#260F172A', offsetX: 0, offsetY: 10 })
  }
}

@Component
export struct MonthSwitcherPill {
  @Prop selectedYear: number = new Date().getFullYear();
  @Prop selectedMonth: number = new Date().getMonth() + 1;
  onShiftMonth: (delta: number) => void = (_delta: number) => {};
  onSelectMonth: (year: number, month: number) => void = (_y: number, _m: number) => {};

  private pickerController: CustomDialogController | null = null;
  @State private dragOffsetX: number = 0;
  @State private isPressed: boolean = false;
  @State private labelOffsetX: number = 0;
  @State private labelOpacity: number = 1;

  aboutToDisappear(): void {
    if (this.pickerController !== null) {
      try {
        this.pickerController.close();
      } catch (_err) {
        // ignore
      }
      this.pickerController = null;
    }
  }

  private openMonthPicker(): void {
    if (this.pickerController !== null) {
      try {
        this.pickerController.close();
      } catch (_err) {
        // ignore
      }
    }
    this.pickerController = new CustomDialogController({
      builder: MonthPickerDialog({
        selectedYear: this.selectedYear,
        selectedMonth: this.selectedMonth,
        onSelect: (year: number, month: number) => {
          this.onSelectMonth(year, month);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.pickerController.open();
  }

  private performAnimatedShift(delta: number): void {
    // 滑出再从反方向弹入的轻量月份切换动效
    this.labelOffsetX = delta > 0 ? 18 : -18;
    this.labelOpacity = 0.25;
    this.onShiftMonth(delta);
    this.getUIContext().animateTo({
      curve: curves.springMotion(0.32, 0.84)
    }, () => {
      this.labelOffsetX = 0;
      this.labelOpacity = 1;
    });
  }

  build() {
    Row({ space: 6 }) {
      Image($r('app.media.ic_calendar'))
        .width(15)
        .height(15)
        .fillColor('#1677FF')

      Text(DateUtil.formatYearMonth(this.selectedYear, this.selectedMonth))
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor('#0F172A')
        .translate({ x: this.labelOffsetX })
        .opacity(this.labelOpacity)

      // 向下展开小三角（提示可点击打开，同时左右滑动切换月份）
      Image($r('app.media.ic_chevron_right'))
        .width(13)
        .height(13)
        .fillColor('#64748B')
        .rotate({ angle: 90 })
    }
    .height(36)
    .padding({ left: 13, right: 11 })
    .borderRadius(18)
    .backgroundColor('#D9FFFFFF')
    .backgroundBlurStyle(BlurStyle.Thin)
    .border({ width: 0.8, color: '#FFFFFFFF' })
    .shadow({ radius: 10, color: '#140F172A', offsetX: 0, offsetY: 3 })
    .translate({ x: this.dragOffsetX })
    .scale({ x: this.isPressed ? 0.95 : 1.0, y: this.isPressed ? 0.95 : 1.0 })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.getUIContext().animateTo({ duration: 120, curve: Curve.EaseOut }, () => {
          this.isPressed = true;
        });
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.getUIContext().animateTo({ duration: 160, curve: Curve.EaseOut }, () => {
          this.isPressed = false;
        });
      }
    })
    .onClick(() => {
      this.openMonthPicker();
    })
    .priorityGesture(
      PanGesture({ direction: PanDirection.Horizontal, distance: 8 })
        .onActionUpdate((event: GestureEvent) => {
          // 阻尼跟手滑动提示
          const damped: number = Math.max(-18, Math.min(18, event.offsetX * 0.35));
          this.dragOffsetX = damped;
        })
        .onActionEnd((event: GestureEvent) => {
          const offsetX: number = event.offsetX;
          this.getUIContext().animateTo({
            curve: curves.springMotion(0.3, 0.8)
          }, () => {
            this.dragOffsetX = 0;
            this.isPressed = false;
          });
          if (offsetX < -22) {
            this.performAnimatedShift(1); // 左滑 -> 下个月
          } else if (offsetX > 22) {
            this.performAnimatedShift(-1); // 右滑 -> 上个月
          }
        })
        .onActionCancel(() => {
          this.getUIContext().animateTo({
            curve: curves.springMotion(0.3, 0.8)
          }, () => {
            this.dragOffsetX = 0;
            this.isPressed = false;
          });
        })
    )
  }
}
