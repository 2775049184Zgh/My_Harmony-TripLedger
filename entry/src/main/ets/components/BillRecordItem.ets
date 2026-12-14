import {
  BillRecord,
  BillScene,
  BillType,
  CategoryMeta,
  formatMoney,
  getCategoryMeta
} from '../model/BillModel';
import { DateUtil } from '../utils/DateUtil';

@Component
export struct BillRecordItem {
  @Prop record: BillRecord = {
    amount: 0,
    type: BillType.EXPENSE,
    category: '餐饮',
    scene: BillScene.DAILY,
    remark: '',
    recordDate: 0,
    createTime: 0
  };

  private getMeta(): CategoryMeta {
    return getCategoryMeta(this.record.category);
  }

  private getAmountText(): string {
    if (this.record.scene === BillScene.TRIP_REIMBURSE) {
      return `+¥${formatMoney(this.record.amount)}`;
    }
    const prefix: string = this.record.type === BillType.INCOME ? '+' : '-';
    return `${prefix}¥${formatMoney(this.record.amount)}`;
  }

  private getAmountColor(): string {
    if (this.record.scene === BillScene.TRIP_REIMBURSE) {
      return '#0284C7';
    }
    if (this.record.type === BillType.INCOME) {
      return '#059669';
    }
    if (this.record.scene === BillScene.BUSINESS_TRIP) {
      return '#5B5CE6';
    }
    return '#0F172A';
  }

  private getSubText(): string {
    const timeLabel: string = DateUtil.formatTime(this.record.recordDate);
    if (this.record.remark.trim().length > 0) {
      return `${timeLabel} · ${this.record.remark.trim()}`;
    }
    return timeLabel;
  }

  build() {
    Row({ space: 12 }) {
      // 精致自定义矢量分类图标
      Stack() {
        Image(this.getMeta().icon)
          .width(21)
          .height(21)
          .fillColor(this.getMeta().color)
      }
      .width(42)
      .height(42)
      .borderRadius(13)
      .backgroundColor(this.getMeta().bgColor)

      // 分类名称 + 场景徽章 + 备注时间
      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(this.record.category)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0F172A')
            .maxLines(1)

          if (this.record.scene === BillScene.BUSINESS_TRIP) {
            Text('出差垫付')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor('#4F46E5')
              .backgroundColor('#EEF0FF')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
          } else if (this.record.scene === BillScene.TRIP_REIMBURSE) {
            Text('冲抵本金')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor('#0284C7')
              .backgroundColor('#E8F6FE')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
          } else if (this.record.type === BillType.INCOME) {
            Text('净收入')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor('#059669')
              .backgroundColor('#E7F8F1')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(6)
          }
        }

        Text(this.getSubText())
          .fontSize(12)
          .fontColor('#94A3B8')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      // 金额
      Text(this.getAmountText())
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.getAmountColor())
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor('#FFFFFF')
  }
}
