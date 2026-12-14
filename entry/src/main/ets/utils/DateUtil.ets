export interface MonthRange {
  startTime: number;
  endTime: number;
}

export interface YearMonth {
  year: number;
  month: number; // 1 - 12
}

const WEEKDAY_NAMES: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];

export class DateUtil {
  public static padZero(num: number): string {
    return num < 10 ? `0${num}` : `${num}`;
  }

  /**
   * 获取指定月份的起止时间戳（毫秒）：[月初 00:00:00.000, 下月初 00:00:00.000 - 1]
   */
  public static getMonthRange(year: number, month: number): MonthRange {
    const startDate = new Date(year, month - 1, 1, 0, 0, 0, 0);
    const nextMonthStart = new Date(year, month, 1, 0, 0, 0, 0);
    return {
      startTime: startDate.getTime(),
      endTime: nextMonthStart.getTime() - 1
    };
  }

  /**
   * 获取指定年份的起止时间戳（毫秒）
   */
  public static getYearRange(year: number): MonthRange {
    const startDate = new Date(year, 0, 1, 0, 0, 0, 0);
    const nextYearStart = new Date(year + 1, 0, 1, 0, 0, 0, 0);
    return {
      startTime: startDate.getTime(),
      endTime: nextYearStart.getTime() - 1
    };
  }

  /**
   * 格式化为 YYYY-MM-DD
   */
  public static formatDate(timestamp: number): string {
    const d = new Date(timestamp);
    return `${d.getFullYear()}-${DateUtil.padZero(d.getMonth() + 1)}-${DateUtil.padZero(d.getDate())}`;
  }

  /**
   * 格式化为 YYYY-MM-DD HH:mm
   */
  public static formatDateTime(timestamp: number): string {
    const d = new Date(timestamp);
    return `${DateUtil.formatDate(timestamp)} ${DateUtil.padZero(d.getHours())}:${DateUtil.padZero(d.getMinutes())}`;
  }

  /**
   * 格式化为 HH:mm
   */
  public static formatTime(timestamp: number): string {
    const d = new Date(timestamp);
    return `${DateUtil.padZero(d.getHours())}:${DateUtil.padZero(d.getMinutes())}`;
  }

  /**
   * 格式化分组日期头，例如：12月13日 周日
   */
  public static formatDayGroupHeader(timestamp: number): string {
    const d = new Date(timestamp);
    const month: number = d.getMonth() + 1;
    const day: number = d.getDate();
    const weekDay: string = WEEKDAY_NAMES[d.getDay()];
    return `${month}月${day}日 ${weekDay}`;
  }

  /**
   * 格式化日期按钮文字：今天 / 昨天 / MM月DD日 / YYYY年MM月DD日
   */
  public static formatPickerDateLabel(timestamp: number): string {
    const target = new Date(timestamp);
    const now = new Date();
    if (DateUtil.isSameDay(target, now)) {
      return '今天';
    }
    const yesterday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
    if (DateUtil.isSameDay(target, yesterday)) {
      return '昨天';
    }
    if (target.getFullYear() === now.getFullYear()) {
      return `${target.getMonth() + 1}月${target.getDate()}日`;
    }
    return `${target.getFullYear()}年${target.getMonth() + 1}月${target.getDate()}日`;
  }

  /**
   * 格式化日期与时分按钮文字：今天 00:42 / 昨天 18:30 / 12月10日 09:15
   */
  public static formatPickerDateTimeLabel(timestamp: number): string {
    return `${DateUtil.formatPickerDateLabel(timestamp)} ${DateUtil.formatTime(timestamp)}`;
  }

  public static isSameDay(a: Date, b: Date): boolean {
    return a.getFullYear() === b.getFullYear() &&
      a.getMonth() === b.getMonth() &&
      a.getDate() === b.getDate();
  }

  /**
   * 格式化月份标题，例如：2026年12月
   */
  public static formatYearMonth(year: number, month: number): string {
    return `${year}年${month}月`;
  }

  /**
   * 偏移月份（delta 可为 +1 或 -1）
   */
  public static shiftMonth(year: number, month: number, delta: number): YearMonth {
    const d = new Date(year, month - 1 + delta, 1);
    return {
      year: d.getFullYear(),
      month: d.getMonth() + 1
    };
  }

  /**
   * 生成导出文件名时间戳，例如：20261213_2315
   */
  public static formatFileTimestamp(timestamp: number): string {
    const d = new Date(timestamp);
    return `${d.getFullYear()}${DateUtil.padZero(d.getMonth() + 1)}${DateUtil.padZero(d.getDate())}_${DateUtil.padZero(d.getHours())}${DateUtil.padZero(d.getMinutes())}`;
  }
}
