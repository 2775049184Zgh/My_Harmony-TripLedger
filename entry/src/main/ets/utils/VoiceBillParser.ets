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
   * 提取金额：同时支持阿拉伯数字（如 68.5 / 32块5 / 8500元）与中文口语数字（如 三十二块五 / 一百五 / 一万五）
   */
  public static extractAmount(text: string): number | null {
    // 剔除日期数字干扰（如 12月13日 / 12月13号）
    const noDateText: string = text.replace(/\d{1,2}\s*月\s*\d{1,2}\s*[日号]/g, ' ');

    // 情况 1：阿拉伯数字 + 块/元 + 角（如 32块5 / 32元5角）
    const colloquialArabic = noDateText.match(/(\d+)\s*[块元]\s*(\d)(?:\s*[角毛])?/);
    if (colloquialArabic !== null && colloquialArabic.length >= 3) {
      const yuan: number = Number.parseInt(colloquialArabic[1], 10);
      const jiao: number = Number.parseInt(colloquialArabic[2], 10);
      if (Number.isFinite(yuan) && Number.isFinite(jiao)) {
        return roundMoney(yuan + jiao * 0.1);
      }
    }

    // 情况 2：阿拉伯数字 + 万 / 千 / 百（如 1.5万）
    const arabicUnit = noDateText.match(/(\d+(?:\.\d{1,2})?)\s*([万千百])/);
    if (arabicUnit !== null && arabicUnit.length >= 3) {
      const base: number = Number.parseFloat(arabicUnit[1]);
      const unitChar: string = arabicUnit[2];
      const multiplier: number = unitChar === '万' ? 10000 : (unitChar === '千' ? 1000 : 100);
      if (Number.isFinite(base) && base > 0) {
        return roundMoney(base * multiplier);
      }
    }

    // 情况 3：标准阿拉伯数字（如 68.5 / 8500）
    const arabicPlain = noDateText.match(/\d+(?:\.\d{1,2})?/);
    if (arabicPlain !== null && arabicPlain.length > 0) {
      const parsed: number = Number.parseFloat(arabicPlain[0]);
      if (Number.isFinite(parsed) && parsed > 0) {
        return roundMoney(parsed);
      }
    }

    // 情况 4：中文口语数字（如 三十二块五 / 一百五 / 两千三 / 九块九）
    return VoiceBillParser.parseChineseAmount(noDateText);
  }

  private static parseChineseAmount(text: string): number | null {
    const cnYuanJiao = text.match(/([零一二两三四五六七八九十百千万点]+)\s*[块元]\s*([零一二三四五六七八九])?/);
    if (cnYuanJiao !== null && cnYuanJiao.length >= 2) {
      const mainVal: number | null = VoiceBillParser.chineseNumberToFloat(cnYuanJiao[1]);
      if (mainVal !== null && mainVal > 0) {
        let jiaoVal: number = 0;
        if (cnYuanJiao[2] !== undefined && cnYuanJiao[2].length > 0) {
          jiaoVal = VoiceBillParser.cnDigit(cnYuanJiao[2]) * 0.1;
        }
        return roundMoney(mainVal + jiaoVal);
      }
    }

    const cnPlain = text.match(/[一二两三四五六七八九十百千万][零一二两三四五六七八九十百千万点]*/);
    if (cnPlain !== null && cnPlain.length > 0) {
      const parsed: number | null = VoiceBillParser.chineseNumberToFloat(cnPlain[0]);
      if (parsed !== null && parsed > 0) {
        return roundMoney(parsed);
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
    const mdMatch = text.match(/(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]/);
    if (mdMatch !== null && mdMatch.length >= 3) {
      const m: number = Number.parseInt(mdMatch[1], 10);
      const d: number = Number.parseInt(mdMatch[2], 10);
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        return new Date(now.getFullYear(), m - 1, d, now.getHours(), now.getMinutes()).getTime();
      }
    }
    return now.getTime();
  }

  private static buildCleanRemark(text: string): string {
    const trimmed: string = text.replace(/[，。！？、]/g, ' ').replace(/\s+/g, ' ').trim();
    return trimmed.length > 36 ? trimmed.substring(0, 36) : trimmed;
  }
}
