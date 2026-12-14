import { common } from '@kit.AbilityKit';
import { BillRecord } from '../model/BillModel';
import { BillViewModel, MonthlyDashboardData } from '../viewmodel/BillViewModel';
import { CsvExportResult, CsvExportStatus, CsvExportUtil } from '../utils/CsvExportUtil';

@Component
export struct SettingsPage {
  @Prop dashboard: MonthlyDashboardData = BillViewModel.getInstance().createEmptyDashboard();
  onToggleLongPressVoice: (enabled: boolean) => void = (_val: boolean) => {};
  onClearAllBills: () => Promise<void> = async () => {};

  @State private isExporting: boolean = false;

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

  private async handleExportCsv(): Promise<void> {
    if (this.isExporting) {
      return;
    }
    this.isExporting = true;
    try {
      const hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
      if (hostContext === undefined) {
        this.showToast('无法获取应用上下文');
        return;
      }
      const allBills: BillRecord[] = await BillViewModel.getInstance().getAllBillsForExport();
      const result: CsvExportResult = await CsvExportUtil.exportBillsToCsv(hostContext, allBills);
      if (result.status !== CsvExportStatus.CANCELLED) {
        this.showToast(result.message);
      } else {
        this.showToast('已取消导出');
      }
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : '导出失败';
      this.showToast(errMsg);
    } finally {
      this.isExporting = false;
    }
  }

  private confirmClearAllData(): void {
    if (this.dashboard.allTimeBillCount === 0) {
      this.showToast('当前账本已经是空的');
      return;
    }
    try {
      this.getUIContext().showAlertDialog({
        title: '清空全部账单数据',
        message: `确定要永久删除全部 ${this.dashboard.allTimeBillCount} 条本地账单吗？建议先导出 CSV 备份，删除后无法恢复。`,
        autoCancel: true,
        alignment: DialogAlignment.Center,
        primaryButton: {
          value: '取消',
          fontColor: '#475569',
          action: () => {}
        },
        secondaryButton: {
          value: '确认清空',
          fontColor: '#EF4444',
          action: () => {
            this.onClearAllBills();
          }
        }
      });
    } catch (_err) {
      this.showToast('弹窗打开失败');
    }
  }

  @Builder
  private buildSectionTitle(title: string) {
    Text(title)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor('#64748B')
      .width('100%')
      .padding({ left: 6, top: 4 })
  }

  @Builder
  private buildActionRow(
    icon: Resource,
    iconColor: string,
    iconBg: string,
    title: string,
    subtitle: string,
    trailingText: string,
    onTap: () => void,
    isDanger: boolean = false
  ) {
    Row({ space: 12 }) {
      Stack() {
        Image(icon)
          .width(18)
          .height(18)
          .fillColor(iconColor)
      }
      .width(36)
      .height(36)
      .borderRadius(11)
      .backgroundColor(iconBg)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(isDanger ? '#EF4444' : '#0F172A')
        Text(subtitle)
          .fontSize(11)
          .fontColor('#94A3B8')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Row({ space: 4 }) {
        if (trailingText.length > 0) {
          Text(trailingText)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(isDanger ? '#EF4444' : '#64748B')
        }
        Image($r('app.media.ic_chevron_right'))
          .width(15)
          .height(15)
          .fillColor('#94A3B8')
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .onClick(() => {
      onTap();
    })
  }

  @Builder
  private buildToggleRow(
    icon: Resource,
    iconColor: string,
    iconBg: string,
    title: string,
    subtitle: string,
    isOn: boolean,
    onChange: (value: boolean) => void
  ) {
    Row({ space: 12 }) {
      Stack() {
        Image(icon)
          .width(18)
          .height(18)
          .fillColor(iconColor)
      }
      .width(36)
      .height(36)
      .borderRadius(11)
      .backgroundColor(iconBg)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#0F172A')
        Text(subtitle)
          .fontSize(11)
          .fontColor('#94A3B8')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn })
        .selectedColor('#1677FF')
        .onChange((checked: boolean) => {
          onChange(checked);
        })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
  }

  build() {
    Scroll() {
      Column({ space: 10 }) {
        // 1. 偏好设置
        this.buildSectionTitle('偏好设置')
        Column() {
          this.buildToggleRow(
            $r('app.media.ic_mic'),
            '#1677FF',
            '#EDF4FF',
            '长按 + 号直接语音记账',
            '按住 + 号直接说话，松开自动弹窗填表',
            this.dashboard.appSettings.longPressVoiceEnabled,
            (checked: boolean) => {
              if (checked !== this.dashboard.appSettings.longPressVoiceEnabled) {
                this.onToggleLongPressVoice(checked);
              }
            }
          )
        }
        .width('100%')
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .border({ width: 0.6, color: '#E8EEF5' })
        .shadow({ radius: 10, color: '#0A0F172A', offsetX: 0, offsetY: 3 })

        // 2. 数据管理（唯一备份与清空入口）
        this.buildSectionTitle('数据管理')
        Column() {
          this.buildActionRow(
            $r('app.media.ic_export'),
            '#1677FF',
            '#EDF4FF',
            '导出账单 (CSV)',
            `共 ${this.dashboard.allTimeBillCount} 笔本地账单 · UTF-8 BOM Excel 可读`,
            this.isExporting ? '导出中' : '导出',
            () => {
              this.handleExportCsv();
            }
          )
          Divider().color('#F1F5F9').margin({ left: 62, right: 14 })
          this.buildActionRow(
            $r('app.media.ic_trash'),
            '#EF4444',
            '#FEECEC',
            '清空全部账单',
            '永久删除本地数据库记录，操作不可撤销',
            `${this.dashboard.allTimeBillCount} 笔`,
            () => {
              this.confirmClearAllData();
            },
            true
          )
        }
        .width('100%')
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .border({ width: 0.6, color: '#E8EEF5' })
        .shadow({ radius: 10, color: '#0A0F172A', offsetX: 0, offsetY: 3 })

        // 3. 关于
        Row({ space: 12 }) {
          Image($r('app.media.startIcon'))
            .width(44)
            .height(44)
            .borderRadius(12)

          Column({ space: 3 }) {
            Text('记账')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor('#0F172A')
            Text('HarmonyOS 7 纯单机版 · 零联网隐私存储')
              .fontSize(11)
              .fontColor('#64748B')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Text('v1.0')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('#1677FF')
            .backgroundColor('#EDF4FF')
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(8)
        }
        .width('100%')
        .padding(14)
        .margin({ top: 4 })
        .backgroundColor('#FFFFFF')
        .borderRadius(18)
        .border({ width: 0.6, color: '#E8EEF5' })
        .shadow({ radius: 10, color: '#0A0F172A', offsetX: 0, offsetY: 3 })

        Column()
          .width('100%')
          .height(96)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 2, bottom: 14 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }
}
