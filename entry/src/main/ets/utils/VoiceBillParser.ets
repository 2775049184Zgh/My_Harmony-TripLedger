import { BillScene, BillType, CATEGORY_SALARY, CATEGORY_TRIP_SUBSIDY, roundMoney } from '../model/BillModel';

export interface ParsedVoiceBill {
  rawText: string;
  amount: number | null;
  type: BillType;
  scene: BillScene;
  isReimburseSettlement: boolean;
  category: string;
  recordDate: number;
  remark: string;
}

interface KeywordCategoryRule {
  category: string;
  keywords: string[];
}

const EXPENSE_CATEGORY_RULES: KeywordCategoryRule[] = [
  {
    category: '住宿',
    keywords: ['酒店', '宾馆', '民宿', '住宿', '开房', '如家', '全季', '亚朵', '汉庭', '希尔顿', '万豪', '房费']
  },
  {
    category: '餐饮',
    keywords: ['吃', '饭', '餐', '外卖', '咖啡', '奶茶', '早餐', '早饭', '午饭', '午餐', '晚饭', '晚餐', '宵夜', '夜宵', '烧烤', '火锅', '水果', '零食', '饮料', '买菜', '请客', '聚餐', '瑞幸', '星巴克', '麦当劳', '肯德基']
  },
  {
    category: '交通',
    keywords: ['打车', '滴滴', '出租', '地铁', '公交', '高铁', '动车', '火车', '机票', '飞机', '航班', '加油', '油费', '停车', '过路费', '高速', '网约车', '单车', '打的', '车费', '路费']
  },
  {
    category: '网购',
    keywords: ['淘宝', '京东', '拼多多', '网购', '快递', '买衣服', '鞋子', '数码', '电子', '下单', '天猫', '抖音买']
  },
  {
    category: '日用',
    keywords: ['超市', '日用', '洗发水', '牙膏', '纸巾', '理发', '剪头', '洗衣', '药', '医院', '看病', '便利店', '美宜佳', '全家', '罗森']
  },
  {
    category: '社交人情',
    keywords: ['红包', '份子', '礼金', '礼物', '送礼', '人情', '转账', '发红包', '随礼', '招待']
  },
  {
    category: '居住水电',
    keywords: ['房租', '租金', '物业', '水费', '电费', '燃气', '话费', '宽带', '网费', '充话费', '水电']
  },
  {
    category: '娱乐',
    keywords: ['电影', '游戏', '充值', '会员', '旅游', '门票', 'KTV', '健身', '运动', '羽毛球', '游泳', '演出', '演唱会']
  }
];

const INCOME_CATEGORY_RULES: KeywordCategoryRule[] = [
  {
    category: CATEGORY_SALARY,
    keywords: ['工资', '月薪', '薪水', '发薪', '底薪', '薪酬']
  },
  {
    category: CATEGORY_TRIP_SUBSIDY,
    keywords: ['补助', '补贴', '津贴', '差旅补助', '出差补贴', '出差补助']
  },
  {
    category: '绩效奖金',
    keywords: ['奖金', '绩效', '年终奖', '提成', '分红']
  }
];

export class VoiceBillParser {
  public static parse(rawInput: string): ParsedVoiceBill {
    const text: string = rawInput.trim();
    const recordDate: number = VoiceBillParser.extractDate(text);
    const amount: number | null = VoiceBillParser.extractAmount(text);

    // 1. 判断是否为「周期性报销到账」
    const isReimburse: boolean = VoiceBillParser.containsAny(text, [
      '报销到账', '报销打款', '出差报销', '报销回款', '垫付回款', '报销款', '差旅报销'
    ]);

    if (isReimburse) {
      return {
        rawText: text,
        amount,
        type: BillType.INCOME,
        scene: BillScene.TRIP_REIMBURSE,
        isReimburseSettlement: true,
        category: '垫付回款',
        recordDate,
        remark: VoiceBillParser.buildCleanRemark(text)
      };
    }

    // 2. 判断是否为常规收入（工资/净补助/奖金/其他收入）
    const isIncome: boolean = VoiceBillParser.containsAny(text, [
      '工资', '月薪', '薪水', '发薪', '奖金', '绩效', '年终奖', '补贴', '补助', '津贴', '收入', '入账', '收到', '赚了', '到账'
    ]);

    if (isIncome) {
      const incomeCat: string = VoiceBillParser.matchRule(text, INCOME_CATEGORY_RULES, '其他收入');
      return {
        rawText: text,
        amount,
        type: BillType.INCOME,
        scene: BillScene.SAVINGS,
        isReimburseSettlement: false,
        category: incomeCat,
        recordDate,
        remark: VoiceBillParser.buildCleanRemark(text)
      };
    }

    // 3. 判断是否为「出差垫付」
    const isTrip: boolean = VoiceBillParser.containsAny(text, [
      '出差', '差旅', '垫付', '高铁', '动车', '机票', '航班', '酒店', '宾馆', '住宿', '客户招待'
    ]);

    const scene: BillScene = isTrip ? BillScene.BUSINESS_TRIP : BillScene.DAILY;
    let expenseCat: string = VoiceBillParser.matchRule(text, EXPENSE_CATEGORY_RULES, '其他');
    if (scene === BillScene.DAILY && expenseCat === '住宿') {
      expenseCat = '居住水电';
    }
    if (scene === BillScene.BUSINESS_TRIP && expenseCat === '居住水电') {
      expenseCat = '住宿';
    }

    return {
      rawText: text,
      amount,
      type: BillType.EXPENSE,
      scene,
      isReimburseSettlement: false,
      category: expenseCat,
      recordDate,
      remark: VoiceBillParser.buildCleanRemark(text)
    };
  }

  private static containsAny(text: string, keywords: string[]): boolean {
    for (let i = 0; i < keywords.length; i++) {
      if (text.includes(keywords[i])) {
        return true;
      }
    }
    return false;
  }

  private static matchRule(text: string, rules: KeywordCategoryRule[], fallback: string): string {
    for (let i = 0; i < rules.length; i++) {
      if (VoiceBillParser.containsAny(text, rules[i].keywords)) {
        return rules[i].category;
      }
    }
    return fallback;
  }

  /**
   * 清理日期、时刻、序号及常见非金额量词中的数字干扰
   */
  private static stripNonAmountNumbers(text: string): string {
    let cleaned: string = text;
    // 1. 阿拉伯日期：2026年12月13日 / 12月13号 / 2026年 / 12月份 / 15号
    cleaned = cleaned.replace(/\d{4}\s*年\s*\d{1,2}\s*月\s*\d{1,2}\s*[日号]/g, ' ');
    cleaned = cleaned.replace(/\d{1,2}\s*月\s*\d{1,2}\s*[日号]/g, ' ');
    cleaned = cleaned.replace(/\d{4}\s*年/g, ' ');
    cleaned = cleaned.replace(/\d{1,2}\s*月份?/g, ' ');
    cleaned = cleaned.replace(/\d{1,2}\s*[日号]/g, ' ');
    // 2. 中文日期：十二月十三号 / 十二月
    cleaned = cleaned.replace(/[一二三四五六七八九十]{1,3}\s*月(?:\s*[一二三四五六七八九十]{1,3}\s*[日号])?/g, ' ');
    // 3. 时刻：下午3点半 / 3点15分 / 14:30 / 晚上八点半
    cleaned = cleaned.replace(/\d{1,2}\s*[:：]\s*\d{2}/g, ' ');
    cleaned = cleaned.replace(/\d{1,2}\s*点(?:半|\s*\d{1,2}\s*分?|钟)?/g, ' ');
    cleaned = cleaned.replace(/[零一二两三四五六七八九十]{1,3}\s*点(?:半|[零一二三四五六七八九十]{1,3}\s*分?|钟)?/g, ' ');
    // 4. 序号与常见非金额量词：第1次 / 2杯 / 一杯 / 3晚 / 5公斤
    cleaned = cleaned.replace(/第\s*(?:\d+|[一二三四五六七八九十]+)/g, ' ');
    cleaned = cleaned.replace(
      /(?:\d+(?:\.\d+)?|[一二两三四五六七八九十]+)\s*(?:杯|个|份|件|瓶|盒|袋|斤|克|千克|公斤|公里|米|张|次|趟|晚|天|小时|分钟|秒|人|位|碗|盘|串|支|双|套|箱|包|本|台|辆|把|条|只|根|片|颗|粒|顿|周|年)/g,
      ' '
    );
    return cleaned;
  }

  /**
   * 提取金额：同时支持阿拉伯数字（如 68.5 / 32块5 / 1万5 / 8500元）与中文口语数字（如 三十二块五 / 一百五 / 一万五）
   */
  public static extractAmount(text: string): number | null {
    const cleanedText: string = VoiceBillParser.stripNonAmountNumbers(text);

    // 情况 1：阿拉伯数字 + 块/元 + 角（如 32块5 / 32元5角）
    const colloquialArabic = cleanedText.match(/(\d+)\s*[块元]\s*(\d)(?:\s*[角毛])?/);
    if (colloquialArabic !== null && colloquialArabic.length >= 3) {
      const yuan: number = Number.parseInt(colloquialArabic[1], 10);
      const jiao: number = Number.parseInt(colloquialArabic[2], 10);
      if (Number.isFinite(yuan) && Number.isFinite(jiao)) {
        return roundMoney(yuan + jiao * 0.1);
      }
    }

    // 情况 2：阿拉伯数字 + 万 / 千 / 百（如 1.5万 / 1万5 / 2千3）
    const arabicUnit = cleanedText.match(/(\d+(?:\.\d{1,2})?)\s*([万千百])(?:\s*(\d))?/);
    if (arabicUnit !== null && arabicUnit.length >= 3) {
      const baseStr: string = arabicUnit[1];
      const base: number = Number.parseFloat(baseStr);
      const unitChar: string = arabicUnit[2];
      const multiplier: number = unitChar === '万' ? 10000 : (unitChar === '千' ? 1000 : 100);
      if (Number.isFinite(base) && base > 0) {
        let total: number = base * multiplier;
        const tailDigitStr: string | undefined = arabicUnit[3];
        if (!baseStr.includes('.') && tailDigitStr !== undefined && tailDigitStr.length > 0) {
          const tailDigit: number = Number.parseInt(tailDigitStr, 10);
          if (Number.isFinite(tailDigit) && tailDigit > 0) {
            total += tailDigit * (multiplier / 10);
          }
        }
        return roundMoney(total);
      }
    }

    // 情况 3：阿拉伯数字 + 块/元（如 68.5元 / 8500块）
    const arabicWithCurrency = cleanedText.match(/(\d+(?:\.\d{1,2})?)\s*[块元]/);
    if (arabicWithCurrency !== null && arabicWithCurrency.length >= 2) {
      const parsed: number = Number.parseFloat(arabicWithCurrency[1]);
      if (Number.isFinite(parsed) && parsed > 0) {
        return roundMoney(parsed);
      }
    }

    // 情况 4：中文口语带货币单位（如 三十二块五 / 九块九）
    const cnCurrencyVal: number | null = VoiceBillParser.parseChineseCurrencyAmount(cleanedText);
    if (cnCurrencyVal !== null) {
      return cnCurrencyVal;
    }

    // 情况 5：标准阿拉伯数字（优先取句末最后出现的金额数字，如 68.5 / 8500）
    const arabicPlainAll: RegExpMatchArray | null = cleanedText.match(/\d+(?:\.\d{1,2})?/g);
    if (arabicPlainAll !== null && arabicPlainAll.length > 0) {
      for (let i = arabicPlainAll.length - 1; i >= 0; i--) {
        const parsed: number = Number.parseFloat(arabicPlainAll[i]);
        if (Number.isFinite(parsed) && parsed > 0) {
          return roundMoney(parsed);
        }
      }
    }

    // 情况 6：纯中文口语数字（如 一百五 / 两千三 / 三十五）
    return VoiceBillParser.parseChinesePlainAmount(cleanedText);
  }

  private static parseChineseCurrencyAmount(text: string): number | null {
    const cnYuanJiao = text.match(/([零一二两三四五六七八九十百千万点]+)\s*[块元]\s*([零一二三四五六七八九])?/);
    if (cnYuanJiao !== null && cnYuanJiao.length >= 2) {
      const mainVal: number | null = VoiceBillParser.chineseNumberToFloat(cnYuanJiao[1]);
      if (mainVal !== null && mainVal > 0) {
        let jiaoVal: number = 0;
        if (cnYuanJiao[2] !== undefined && cnYuanJiao[2].length > 0) {
          const digit: number = VoiceBillParser.cnDigit(cnYuanJiao[2]);
          if (digit >= 0) {
            jiaoVal = digit * 0.1;
          }
        }
        return roundMoney(mainVal + jiaoVal);
      }
    }
    return null;
  }

  private static parseChinesePlainAmount(text: string): number | null {
    const cnPlainAll: RegExpMatchArray | null =
      text.match(/[一二两三四五六七八九十百千万][零一二两三四五六七八九十百千万点]*/g);
    if (cnPlainAll !== null && cnPlainAll.length > 0) {
      for (let i = cnPlainAll.length - 1; i >= 0; i--) {
        const parsed: number | null = VoiceBillParser.chineseNumberToFloat(cnPlainAll[i]);
        if (parsed !== null && parsed > 0) {
          return roundMoney(parsed);
        }
      }
    }
    return null;
  }

  private static cnDigit(ch: string): number {
    switch (ch) {
      case '零': return 0;
      case '一': return 1;
      case '二':
      case '两': return 2;
      case '三': return 3;
      case '四': return 4;
      case '五': return 5;
      case '六': return 6;
      case '七': return 7;
      case '八': return 8;
      case '九': return 9;
      default: return -1;
    }
  }

  private static chineseNumberToFloat(cn: string): number | null {
    const parts: string[] = cn.split('点');
    const intPart: number = VoiceBillParser.chineseIntToNumber(parts[0]);
    if (intPart < 0) {
      return null;
    }
    if (parts.length === 1 || parts[1].length === 0) {
      return intPart;
    }
    let frac: number = 0;
    let scale: number = 0.1;
    for (let i = 0; i < Math.min(2, parts[1].length); i++) {
      const d: number = VoiceBillParser.cnDigit(parts[1].charAt(i));
      if (d < 0) {
        break;
      }
      frac += d * scale;
      scale *= 0.1;
    }
    return roundMoney(intPart + frac);
  }

  private static chineseIntToNumber(cn: string): number {
    if (cn.length === 0) {
      return -1;
    }
    let total: number = 0;
    let section: number = 0;
    let currentNum: number = 0;
    let lastUnit: number = 1;
    let hasValid: boolean = false;

    for (let i = 0; i < cn.length; i++) {
      const ch: string = cn.charAt(i);
      const digit: number = VoiceBillParser.cnDigit(ch);
      if (digit >= 0) {
        currentNum = digit;
        hasValid = true;
      } else if (ch === '十') {
        section += (currentNum === 0 ? 1 : currentNum) * 10;
        currentNum = 0;
        lastUnit = 10;
        hasValid = true;
      } else if (ch === '百') {
        section += (currentNum === 0 ? 1 : currentNum) * 100;
        currentNum = 0;
        lastUnit = 100;
        hasValid = true;
      } else if (ch === '千') {
        section += (currentNum === 0 ? 1 : currentNum) * 1000;
        currentNum = 0;
        lastUnit = 1000;
        hasValid = true;
      } else if (ch === '万') {
        section += currentNum;
        total += (section === 0 ? 1 : section) * 10000;
        section = 0;
        currentNum = 0;
        lastUnit = 10000;
        hasValid = true;
      }
    }

    if (!hasValid) {
      return -1;
    }
    // 处理口语省略：例如 “一百五” = 150，“两千三” = 2300，“一万五” = 15000
    if (currentNum > 0 && lastUnit >= 100 && cn.charAt(cn.length - 2) !== '零') {
      section += currentNum * (lastUnit / 10);
    } else {
      section += currentNum;
    }
    return total + section;
  }

  private static extractDate(text: string): number {
    const now = new Date();
    if (text.includes('前天')) {
      return new Date(now.getFullYear(), now.getMonth(), now.getDate() - 2, now.getHours(), now.getMinutes()).getTime();
    }
    if (text.includes('昨天')) {
      return new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1, now.getHours(), now.getMinutes()).getTime();
    }
    const ymdMatch = text.match(/(?:(\d{4})\s*年\s*)?(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]/);
    if (ymdMatch !== null && ymdMatch.length >= 4) {
      const explicitYearStr: string | undefined = ymdMatch[1];
      const m: number = Number.parseInt(ymdMatch[2], 10);
      const d: number = Number.parseInt(ymdMatch[3], 10);
      if (m >= 1 && m <= 12 && d >= 1) {
        let targetYear: number = explicitYearStr !== undefined && explicitYearStr.length === 4
          ? Number.parseInt(explicitYearStr, 10)
          : now.getFullYear();

        if (explicitYearStr === undefined) {
          const tentativeDays: number = new Date(targetYear, m, 0).getDate();
          if (d <= tentativeDays) {
            const tentativeTs: number = new Date(targetYear, m - 1, d, now.getHours(), now.getMinutes()).getTime();
            const sixtyDaysMs: number = 60 * 24 * 60 * 60 * 1000;
            if (tentativeTs - now.getTime() > sixtyDaysMs) {
              targetYear -= 1;
            }
          }
        }

        const daysInMonth: number = new Date(targetYear, m, 0).getDate();
        if (d <= daysInMonth && targetYear >= 2000 && targetYear <= 2099) {
          return new Date(targetYear, m - 1, d, now.getHours(), now.getMinutes()).getTime();
        }
      }
    }
    return now.getTime();
  }

  private static buildCleanRemark(text: string): string {
    const trimmed: string = text.replace(/[，。！？、]/g, ' ').replace(/\s+/g, ' ').trim();
    return trimmed.length > 36 ? trimmed.substring(0, 36) : trimmed;
  }
}
