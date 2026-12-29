import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  BillRecord,
  formatMoney,
  getBillTypeLabel,
  getSceneLabel
} from '../model/BillModel';
import { DateUtil } from './DateUtil';

const DOMAIN: number = 0x0001;
const TAG: string = 'CsvExportUtil';

const UTF8_BOM: string = '\uFEFF';
const CSV_HEADER: string = '日期,收支类型,场景,分类,金额,备注';

export enum CsvExportStatus {
  SUCCESS = 'success',
  CANCELLED = 'cancelled',
  EMPTY = 'empty',
  ERROR = 'error'
}

export interface CsvExportResult {
  status: CsvExportStatus;
  count: number;
  message: string;
}

export class CsvExportUtil {
  /**
   * 转义单个 CSV 字段：
   * 1. 防范电子表格公式注入（首字符为 =, +, -, @, \t, \r 时前置单引号中和）
   * 2. 包含逗号、双引号或换行时使用双引号包裹并转义内部双引号
   */
  public static escapeCsvField(raw: string): string {
    let safeText: string = raw;
    if (safeText.length > 0) {
      const firstChar: string = safeText.charAt(0);
      if (
        firstChar === '=' ||
        firstChar === '+' ||
        firstChar === '-' ||
        firstChar === '@' ||
        firstChar === '\t' ||
        firstChar === '\r'
      ) {
        safeText = `'${safeText}`;
      }
    }
    if (safeText.includes(',') || safeText.includes('"') || safeText.includes('\n') || safeText.includes('\r')) {
      const escaped: string = safeText.replace(/"/g, '""');
      return `"${escaped}"`;
    }
    return safeText;
  }

  /**
   * 将账单列表序列化为带 UTF-8 BOM 的 CSV 文本
   */
  public static serializeBillsToCsv(bills: BillRecord[]): string {
    const lines: string[] = [CSV_HEADER];
    for (let i = 0; i < bills.length; i++) {
      const bill: BillRecord = bills[i];
      const dateStr: string = DateUtil.formatDateTime(bill.recordDate);
      const typeStr: string = getBillTypeLabel(bill.type);
      const sceneStr: string = getSceneLabel(bill.scene);
      const categoryStr: string = CsvExportUtil.escapeCsvField(bill.category);
      const amountStr: string = formatMoney(bill.amount);
      const remarkStr: string = CsvExportUtil.escapeCsvField(bill.remark);
      lines.push(`${dateStr},${typeStr},${sceneStr},${categoryStr},${amountStr},${remarkStr}`);
    }
    return UTF8_BOM + lines.join('\r\n');
  }

  /**
   * 调用系统 DocumentViewPicker 保存 CSV 备份文件
   */
  public static async exportBillsToCsv(
    context: common.UIAbilityContext,
    bills: BillRecord[]
  ): Promise<CsvExportResult> {
    if (bills.length === 0) {
      return {
        status: CsvExportStatus.EMPTY,
        count: 0,
        message: '暂无账单记录可导出'
      };
    }

    const csvContent: string = CsvExportUtil.serializeBillsToCsv(bills);
    const defaultFileName: string = `记账备份_${DateUtil.formatFileTimestamp(Date.now())}.csv`;

    const saveOptions = new picker.DocumentSaveOptions();
    saveOptions.newFileNames = [defaultFileName];
    saveOptions.fileSuffixChoices = ['CSV表格|.csv'];

    let targetUri: string = '';
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const uris: Array<string> = await documentPicker.save(saveOptions);
      if (!uris || uris.length === 0 || uris[0].length === 0) {
        return {
          status: CsvExportStatus.CANCELLED,
          count: 0,
          message: '已取消导出'
        };
      }
      targetUri = uris[0];
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'DocumentViewPicker.save failed: %{public}s', errMsg);
      return {
        status: CsvExportStatus.ERROR,
        count: 0,
        message: `打开文件保存器失败: ${errMsg}`
      };
    }

    let file: fileIo.File | null = null;
    try {
      file = await fileIo.open(targetUri, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      await fileIo.write(file.fd, csvContent);
      hilog.info(DOMAIN, TAG, 'Exported %{public}d bills to CSV successfully.', bills.length);
      return {
        status: CsvExportStatus.SUCCESS,
        count: bills.length,
        message: `已成功导出 ${bills.length} 条账单记录`
      };
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'Failed to write CSV file: %{public}s', errMsg);
      return {
        status: CsvExportStatus.ERROR,
        count: 0,
        message: `写入 CSV 文件失败: ${errMsg}`
      };
    } finally {
      if (file !== null) {
        try {
          await fileIo.close(file);
        } catch (closeErr) {
          const errMsg: string = closeErr instanceof Error ? closeErr.message : JSON.stringify(closeErr);
          hilog.error(DOMAIN, TAG, 'Failed to close exported file: %{public}s', errMsg);
        }
      }
    }
  }
}
