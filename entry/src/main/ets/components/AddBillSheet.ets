import { common } from '@kit.AbilityKit';
import {
  BillRecord,
  BillScene,
  BillType,
  CategoryMeta,
  ReimbursementSettlementInput,
  formatMoney,
  getCategoriesForScene,
  roundMoney
} from '../model/BillModel';
import { DateUtil } from '../utils/DateUtil';
import { SpeechService } from '../utils/SpeechService';
import { ParsedVoiceBill, VoiceBillParser } from '../utils/VoiceBillParser';
import { VoicePulseRings } from './VoicePulseRings';

export enum AddSheetMode {
  DAILY_EXPENSE = 0,
  TRIP_EXPENSE = 1,
  REGULAR_INCOME = 2,
  TRIP_REIMBURSE = 3
}

enum ReimburseSplitStrategy {
  AUTO_OFFSET = 0,  // 自动优先冲抵当前全部待报销垫付，剩余为净补助
  CUSTOM_OFFSET = 1, // 手动填写本次回款中冲抵的垫付本金（部分报销）
  PURE_SUBSIDY = 2   // 本次全额均为纯补助（不冲抵待报销池）
}

export interface SheetTabOption {
  label: string;
  mode: AddSheetMode;
  scene: BillScene;
  type: BillType;
  accentColor: string;
  softBgColor: string;
}

const SHEET_TABS: SheetTabOption[] = [
  {
    label: '日常支出',
    mode: AddSheetMode.DAILY_EXPENSE,
    scene: BillScene.DAILY,
    type: BillType.EXPENSE,
    accentColor: '#1677FF',
    softBgColor: '#EDF4FF'
  },
  {
    label: '出差垫付',
    mode: AddSheetMode.TRIP_EXPENSE,
    scene: BillScene.BUSINESS_TRIP,
    type: BillType.EXPENSE,
    accentColor: '#5B5CE6',
    softBgColor: '#EFF0FF'
  },
  {
    label: '工资收入',
    mode: AddSheetMode.REGULAR_INCOME,
    scene: BillScene.SAVINGS,
    type: BillType.INCOME,
    accentColor: '#059669',
    softBgColor: '#E7F8F1'
  },
  {
    label: '报销到账',
    mode: AddSheetMode.TRIP_REIMBURSE,
    scene: BillScene.TRIP_REIMBURSE,
    type: BillType.INCOME,
    accentColor: '#0284C7',
    softBgColor: '#E8F6FE'
  }
];

export class AmountExpressionEngine {
  public static hasBinaryOperator(expr: string): boolean {
    for (let i = 1; i < expr.length; i++) {
      const ch: string = expr.charAt(i);
      if (ch === '+' || ch === '-') {
        return true;
      }
    }
    return false;
  }

  private static getCurrentToken(expr: string): string {
    let lastOpIndex: number = -1;
    for (let i = 1; i < expr.length; i++) {
      const ch: string = expr.charAt(i);
      if (ch === '+' || ch === '-') {
        lastOpIndex = i;
      }
    }
    return lastOpIndex === -1 ? expr : expr.substring(lastOpIndex + 1);
  }

  public static appendDigit(expr: string, digit: string): string {
    if (expr.length >= 24) {
      return expr;
    }
    const token: string = AmountExpressionEngine.getCurrentToken(expr);
    const dotIdx: number = token.indexOf('.');
    if (dotIdx !== -1) {
      if (token.length - dotIdx - 1 >= 2) {
        return expr;
      }
    } else if (token.length >= 8 && token !== '0') {
      return expr;
    }

    if (expr === '0') {
      return digit;
    }
    if (token === '0') {
      return expr.substring(0, expr.length - 1) + digit;
    }
    return expr + digit;
  }

  public static appendDot(expr: string): string {
    const token: string = AmountExpressionEngine.getCurrentToken(expr);
    if (token.indexOf('.') !== -1) {
      return expr;
    }
    if (token.length === 0) {
      return expr + '0.';
    }
    return expr + '.';
  }

  public static appendOperator(expr: string, op: string): string {
    if (expr.length === 0 || expr === '0') {
      return expr;
    }
    const lastChar: string = expr.charAt(expr.length - 1);
    if (lastChar === '+' || lastChar === '-' || lastChar === '.') {
      return expr.substring(0, expr.length - 1) + op;
    }
    return expr + op;
  }

  public static backspace(expr: string): string {
    if (expr.length <= 1) {
      return '0';
    }
    const next: string = expr.substring(0, expr.length - 1);
    if (next.length === 0 || next === '-') {
      return '0';
    }
    return next;
  }

  public static evaluate(expr: string): number {
    let clean: string = expr.trim();
    while (clean.length > 0) {
      const tail: string = clean.charAt(clean.length - 1);
      if (tail === '+' || tail === '-' || tail === '.') {
        clean = clean.substring(0, clean.length - 1);
      } else {
        break;
      }
    }
    if (clean.length === 0) {
      return 0;
    }

    let totalCents: number = 0;
    let currentSign: number = 1;
    let tokenStart: number = 0;

    if (clean.charAt(0) === '-') {
      currentSign = -1;
      tokenStart = 1;
    } else if (clean.charAt(0) === '+') {
      tokenStart = 1;
    }

    for (let i = tokenStart; i <= clean.length; i++) {
      const isEnd: boolean = i === clean.length;
      const ch: string = isEnd ? '' : clean.charAt(i);
      if (isEnd || ch === '+' || ch === '-') {
        const numStr: string = clean.substring(tokenStart, i);
        if (numStr.length > 0) {
          const parsed: number = Number.parseFloat(numStr);
          if (Number.isFinite(parsed)) {
            totalCents += currentSign * Math.round(parsed * 100);
          }
        }
        currentSign = ch === '-' ? -1 : 1;
        tokenStart = i + 1;
      }
    }

    return roundMoney(totalCents / 100);
  }

  public static formatEvaluatedResult(value: number): string {
    const rounded: number = roundMoney(value);
    if (rounded === 0) {
      return '0';
    }
    const fixed: string = rounded.toFixed(2);
    if (fixed.endsWith('.00')) {
      return fixed.substring(0, fixed.length - 3);
    }
    if (fixed.endsWith('0')) {
      return fixed.substring(0, fixed.length - 1);
    }
    return fixed;
  }
}

@Component
export struct AddBillSheet {
  @Prop defaultYear: number = new Date().getFullYear();
  @Prop defaultMonth: number = new Date().getMonth() + 1;
  @Prop initialTabIndex: number = 0;
  @Prop pendingReimbursement: number = 0;
  @Prop editingBill: BillRecord | null = null;
  @Prop initialVoiceText: string = '';
  onSave: (bill: BillRecord) => Promise<void> = async (_bill: BillRecord) => {};
  onUpdate: (bill: BillRecord) => Promise<void> = async (_bill: BillRecord) => {};
  onSaveReimbursement: (input: ReimbursementSettlementInput) => Promise<void> =
    async (_input: ReimbursementSettlementInput) => {};
  onClose: () => void = () => {};

  @State private selectedTabIndex: number = 0;
  @State private selectedCategory: string = '餐饮';
  @State private expression: string = '0';
  @State private remark: string = '';
  @State private recordTimestamp: number = Date.now();
  @State private isSaving: boolean = false;
  @State private splitStrategy: ReimburseSplitStrategy = ReimburseSplitStrategy.AUTO_OFFSET;
  @State private customPrincipalInput: string = '';
  @State private isVoiceListening: boolean = false;
  @State private micBreathScale: number = 1.0;

  private isMicLongPressing: boolean = false;
  private suppressNextMicClick: boolean = false;
  private micClickResetTimer: number = -1;
  private isDisappeared: boolean = false;

  aboutToAppear(): void {
    this.isDisappeared = false;
    if (this.editingBill !== null) {
      const target: BillRecord = this.editingBill;
      if (target.scene === BillScene.TRIP_REIMBURSE) {
        this.selectedTabIndex = AddSheetMode.TRIP_REIMBURSE;
      } else if (target.scene === BillScene.BUSINESS_TRIP) {
        this.selectedTabIndex = AddSheetMode.TRIP_EXPENSE;
      } else if (target.scene === BillScene.SAVINGS) {
        this.selectedTabIndex = AddSheetMode.REGULAR_INCOME;
      } else {
        this.selectedTabIndex = AddSheetMode.DAILY_EXPENSE;
      }
      this.selectedCategory = target.category;
      this.expression = AmountExpressionEngine.formatEvaluatedResult(target.amount);
      this.remark = target.remark;
      this.recordTimestamp = target.recordDate;
      return;
    }

    this.selectedTabIndex = Math.min(SHEET_TABS.length - 1, Math.max(0, this.initialTabIndex));
    const now = new Date();
    if (now.getFullYear() === this.defaultYear && (now.getMonth() + 1) === this.defaultMonth) {
      this.recordTimestamp = now.getTime();
    } else {
      const daysInTargetMonth: number = new Date(this.defaultYear, this.defaultMonth, 0).getDate();
      const targetDay: number = Math.min(now.getDate(), daysInTargetMonth);
      this.recordTimestamp = new Date(
        this.defaultYear,
        this.defaultMonth - 1,
        targetDay,
        now.getHours(),
        now.getMinutes(),
        0,
        0
      ).getTime();
    }
    if (this.pendingReimbursement > 0) {
      this.customPrincipalInput = `${this.pendingReimbursement}`;
    } else {
      this.splitStrategy = ReimburseSplitStrategy.PURE_SUBSIDY;
    }
    this.syncDefaultCategoryForCurrentTab();
    if (this.initialVoiceText.trim().length > 0) {
      this.applyParsedVoiceText(this.initialVoiceText);
    }
  }

  aboutToDisappear(): void {
    this.isDisappeared = true;
    if (this.micClickResetTimer !== -1) {
      clearTimeout(this.micClickResetTimer);
      this.micClickResetTimer = -1;
    }
    SpeechService.getInstance().cancelVoiceRecognition();
  }

  private setVoiceVisualState(listening: boolean): void {
    try {
      this.getUIContext().animateTo({ duration: 160, curve: Curve.EaseOut }, () => {
        this.isVoiceListening = listening;
        if (!listening) {
          this.micBreathScale = 1.0;
        }
      });
    } catch (_err) {
      this.isVoiceListening = listening;
      if (!listening) {
        this.micBreathScale = 1.0;
      }
    }

    if (listening) {
      try {
        this.getUIContext().animateTo({
          duration: 520,
          iterations: -1,
          playMode: PlayMode.Alternate,
          curve: Curve.EaseInOut
        }, () => {
          this.micBreathScale = 1.16;
        });
      } catch (_err) {
        // ignore
      }
    }
  }

  private scheduleMicClickGuardReset(): void {
    if (this.micClickResetTimer !== -1) {
      clearTimeout(this.micClickResetTimer);
    }
    this.micClickResetTimer = setTimeout(() => {
      this.micClickResetTimer = -1;
      this.suppressNextMicClick = false;
    }, 180);
  }

  private startVoiceInput(): void {
    if (this.isVoiceListening) {
      return;
    }
    const hostContext = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (hostContext === undefined) {
      this.showToast('无法获取应用上下文，暂不可用语音输入');
      return;
    }

    this.setVoiceVisualState(true);
    SpeechService.getInstance().startVoiceRecognition(hostContext, {
      onPartialResult: (_text: string) => {
        // 保持界面稳定无多余说明行，识别完成后自动解析回填
      },
      onFinalResult: (text: string) => {
        if (this.isDisappeared) {
          return;
        }
        this.isMicLongPressing = false;
        this.setVoiceVisualState(false);
        this.applyParsedVoiceText(text);
      },
      onStateChange: (listening: boolean) => {
        if (this.isDisappeared) {
          return;
        }
        if (!listening) {
          this.isMicLongPressing = false;
          this.setVoiceVisualState(false);
        }
      },
      onError: (message: string) => {
        if (this.isDisappeared) {
          return;
        }
        this.isMicLongPressing = false;
        this.setVoiceVisualState(false);
        this.showToast(message);
      }
    });
  }

  private toggleVoiceRecognition(): void {
    if (this.isVoiceListening) {
      SpeechService.getInstance().stopVoiceRecognition();
      return;
    }
    this.startVoiceInput();
  }

  private applyParsedVoiceText(rawText: string): void {
    if (rawText.trim().length === 0) {
      this.showToast('未识别到有效语音内容');
      return;
    }
    const parsed: ParsedVoiceBill = VoiceBillParser.parse(rawText);
    if (!this.isEditingReimburseBill()) {
      if (parsed.isReimburseSettlement && !this.isEditingMode()) {
        this.switchTab(AddSheetMode.TRIP_REIMBURSE);
      } else if (parsed.scene === BillScene.SAVINGS) {
        this.switchTab(AddSheetMode.REGULAR_INCOME);
        this.selectedCategory = parsed.category;
      } else if (parsed.scene === BillScene.BUSINESS_TRIP) {
        this.switchTab(AddSheetMode.TRIP_EXPENSE);
        this.selectedCategory = parsed.category;
      } else if (!parsed.isReimburseSettlement) {
        this.switchTab(AddSheetMode.DAILY_EXPENSE);
        this.selectedCategory = parsed.category;
      }
    }

    if (parsed.amount !== null && parsed.amount > 0) {
      this.expression = AmountExpressionEngine.formatEvaluatedResult(parsed.amount);
    }
    this.recordTimestamp = parsed.recordDate;
    this.remark = parsed.remark;

    const amountHint: string = parsed.amount !== null ? ` ¥${formatMoney(parsed.amount)}` : '（请补充金额）';
    const labelHint: string = this.isEditingReimburseBill()
      ? '垫付回款'
      : (parsed.isReimburseSettlement && !this.isEditingMode() ? '报销到账' : this.selectedCategory);
    this.showToast(`语音已填：${labelHint}${amountHint}`);
  }

  private isEditingMode(): boolean {
    return this.editingBill !== null;
  }

  private isEditingReimburseBill(): boolean {
    return this.editingBill !== null && this.editingBill.scene === BillScene.TRIP_REIMBURSE;
  }

  private isTabDisabled(index: number): boolean {
    if (!this.isEditingMode()) {
      return false;
    }
    if (this.isEditingReimburseBill()) {
      return index !== AddSheetMode.TRIP_REIMBURSE;
    }
    return index === AddSheetMode.TRIP_REIMBURSE;
  }

  private getCurrentTab(): SheetTabOption {
    return SHEET_TABS[this.selectedTabIndex];
  }

  private isReimburseMode(): boolean {
    return this.getCurrentTab().mode === AddSheetMode.TRIP_REIMBURSE;
  }

  private getCurrentCategories(): CategoryMeta[] {
    return getCategoriesForScene(this.getCurrentTab().scene);
  }

  private syncDefaultCategoryForCurrentTab(): void {
    if (this.isReimburseMode()) {
      return;
    }
    const categories: CategoryMeta[] = this.getCurrentCategories();
    let hasMatch: boolean = false;
    for (let i = 0; i < categories.length; i++) {
      if (categories[i].name === this.selectedCategory) {
        hasMatch = true;
        break;
      }
    }
    if (!hasMatch && categories.length > 0) {
      this.selectedCategory = categories[0].name;
    }
  }

  private switchTab(index: number): void {
    if (this.isTabDisabled(index)) {
      this.showToast(this.isEditingReimburseBill() ? '回款记录仅支持修改金额、日期和备注' : '编辑账单时不支持切换到报销拆分');
      return;
    }
    if (this.selectedTabIndex === index) {
      return;
    }
    this.selectedTabIndex = index;
    if (this.isReimburseMode()) {
      if (this.pendingReimbursement > 0) {
        this.splitStrategy = ReimburseSplitStrategy.AUTO_OFFSET;
        if (this.customPrincipalInput.length === 0) {
          this.customPrincipalInput = `${this.pendingReimbursement}`;
        }
      } else {
        this.splitStrategy = ReimburseSplitStrategy.PURE_SUBSIDY;
      }
    } else {
      this.syncDefaultCategoryForCurrentTab();
    }
  }

  private getComputedPrincipal(): number {
    const total: number = Math.max(0, AmountExpressionEngine.evaluate(this.expression));
    if (total <= 0) {
      return 0;
    }
    if (this.splitStrategy === ReimburseSplitStrategy.PURE_SUBSIDY) {
      return 0;
    }
    if (this.splitStrategy === ReimburseSplitStrategy.CUSTOM_OFFSET) {
      const parsed: number = Number.parseFloat(this.customPrincipalInput.trim());
      if (!Number.isFinite(parsed) || parsed <= 0) {
        return 0;
      }
      return Math.min(total, roundMoney(parsed));
    }
    return Math.min(total, Math.max(0, roundMoney(this.pendingReimbursement)));
  }

  private getComputedNetSubsidy(): number {
    const total: number = Math.max(0, AmountExpressionEngine.evaluate(this.expression));
    return Math.max(0, roundMoney(total - this.getComputedPrincipal()));
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({
        message,
        duration: 1800
      });
    } catch (_err) {
      // 忽略非致命异常
    }
  }

  private openDatePicker(): void {
    const currentSelected = new Date(this.recordTimestamp);
    try {
      this.getUIContext().showDatePickerDialog({
        start: new Date('2020-01-01'),
        end: new Date('2035-12-31'),
        selected: currentSelected,
        showTime: true,
        useMilitaryTime: true,
        onDateAccept: (value: Date) => {
          const updated = new Date(
            value.getFullYear(),
            value.getMonth(),
            value.getDate(),
            value.getHours(),
            value.getMinutes(),
            0,
            0
          );
          this.recordTimestamp = updated.getTime();
        }
      });
    } catch (_err) {
      this.showToast('日期时间选择器打开失败');
    }
  }

  private async handleConfirmOrEvaluate(): Promise<void> {
    if (this.isSaving) {
      return;
    }

    if (AmountExpressionEngine.hasBinaryOperator(this.expression)) {
      const calculated: number = AmountExpressionEngine.evaluate(this.expression);
      if (calculated < 0) {
        this.expression = '0';
        this.showToast('计算结果小于 0，已重置');
        return;
      }
      this.expression = AmountExpressionEngine.formatEvaluatedResult(calculated);
      return;
    }

    const finalAmount: number = AmountExpressionEngine.evaluate(this.expression);
    if (finalAmount <= 0) {
      this.showToast('请输入大于 0 的金额');
      return;
    }

    this.isSaving = true;
    try {
      if (this.isEditingMode() && this.editingBill !== null) {
        const isEditingReimburse: boolean = this.editingBill.scene === BillScene.TRIP_REIMBURSE;
        const tab: SheetTabOption = this.getCurrentTab();
        const safeTab: SheetTabOption = (!isEditingReimburse && tab.mode === AddSheetMode.TRIP_REIMBURSE)
          ? SHEET_TABS[AddSheetMode.DAILY_EXPENSE]
          : tab;
        const updatedRecord: BillRecord = {
          id: this.editingBill.id,
          amount: finalAmount,
          type: isEditingReimburse ? BillType.INCOME : safeTab.type,
          category: isEditingReimburse ? this.editingBill.category : this.selectedCategory,
          scene: isEditingReimburse ? BillScene.TRIP_REIMBURSE : safeTab.scene,
          remark: this.remark.trim(),
          recordDate: this.recordTimestamp,
          createTime: this.editingBill.createTime
        };
        await this.onUpdate(updatedRecord);
      } else if (this.isReimburseMode()) {
        const principal: number = this.getComputedPrincipal();
        const netSubsidy: number = Math.max(0, roundMoney(finalAmount - principal));
        const input: ReimbursementSettlementInput = {
          totalReceived: finalAmount,
          reimbursePrincipal: principal,
          netSubsidy,
          recordDate: this.recordTimestamp,
          remark: this.remark.trim()
        };
        await this.onSaveReimbursement(input);
      } else {
        const tab: SheetTabOption = this.getCurrentTab();
        const record: BillRecord = {
          amount: finalAmount,
          type: tab.type,
          category: this.selectedCategory,
          scene: tab.scene,
          remark: this.remark.trim(),
          recordDate: this.recordTimestamp,
          createTime: Date.now()
        };
        await this.onSave(record);
      }
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : '保存失败';
      this.showToast(errMsg);
    } finally {
      this.isSaving = false;
    }
  }

  @Builder
  private buildKeyButton(label: string, onTap: () => void, isSubtle: boolean = false) {
    Button(label)
      .type(ButtonType.Normal)
      .height(46)
      .layoutWeight(1)
      .borderRadius(12)
      .fontSize(20)
      .fontWeight(FontWeight.Medium)
      .fontColor(isSubtle ? '#334155' : '#0F172A')
      .backgroundColor(isSubtle ? '#E2E8F0' : '#FFFFFF')
      .onClick(() => {
        onTap();
      })
  }

  @Builder
  private buildReimburseSplitPanel() {
    Column({ space: 8 }) {
      Row() {
        Row({ space: 6 }) {
          Image($r('app.media.ic_reimburse'))
            .width(15)
            .height(15)
            .fillColor('#0284C7')
          Text(`当前累计待报销垫付 ¥${formatMoney(this.pendingReimbursement)}`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#0369A1')
        }
        Blank()
        Text('智能拆分')
          .fontSize(11)
          .fontColor('#0284C7')
      }
      .width('100%')

      // 实时拆分结果双格
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text('冲抵垫付回款（本金）')
            .fontSize(11)
            .fontColor('#64748B')
          Text(`¥${formatMoney(this.getComputedPrincipal())}`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#0284C7')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .backgroundColor('#FFFFFF')
        .borderRadius(10)

        Column({ space: 2 }) {
          Text('净得出差补助（真收入）')
            .fontSize(11)
            .fontColor('#64748B')
          Text(`+¥${formatMoney(this.getComputedNetSubsidy())}`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#059669')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .backgroundColor('#FFFFFF')
        .borderRadius(10)
      }
      .width('100%')

      // 拆分策略切换芯片
      Row({ space: 6 }) {
        Text('自动核销垫付')
          .fontSize(11)
          .fontWeight(this.splitStrategy === ReimburseSplitStrategy.AUTO_OFFSET ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.splitStrategy === ReimburseSplitStrategy.AUTO_OFFSET ? '#FFFFFF' : '#475569')
          .backgroundColor(this.splitStrategy === ReimburseSplitStrategy.AUTO_OFFSET ? '#0284C7' : '#FFFFFF')
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(14)
          .onClick(() => {
            this.splitStrategy = ReimburseSplitStrategy.AUTO_OFFSET;
          })

        Text('部分冲抵')
          .fontSize(11)
          .fontWeight(this.splitStrategy === ReimburseSplitStrategy.CUSTOM_OFFSET ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.splitStrategy === ReimburseSplitStrategy.CUSTOM_OFFSET ? '#FFFFFF' : '#475569')
          .backgroundColor(this.splitStrategy === ReimburseSplitStrategy.CUSTOM_OFFSET ? '#0284C7' : '#FFFFFF')
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(14)
          .onClick(() => {
            this.splitStrategy = ReimburseSplitStrategy.CUSTOM_OFFSET;
          })

        Text('全额纯补助')
          .fontSize(11)
          .fontWeight(this.splitStrategy === ReimburseSplitStrategy.PURE_SUBSIDY ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.splitStrategy === ReimburseSplitStrategy.PURE_SUBSIDY ? '#FFFFFF' : '#475569')
          .backgroundColor(this.splitStrategy === ReimburseSplitStrategy.PURE_SUBSIDY ? '#059669' : '#FFFFFF')
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(14)
          .onClick(() => {
            this.splitStrategy = ReimburseSplitStrategy.PURE_SUBSIDY;
          })
      }
      .width('100%')

      if (this.splitStrategy === ReimburseSplitStrategy.CUSTOM_OFFSET) {
        Row({ space: 8 }) {
          Text('本次冲抵垫付：¥')
            .fontSize(12)
            .fontColor('#334155')
          TextInput({ placeholder: '输入本次报销中的垫付本金', text: this.customPrincipalInput })
            .layoutWeight(1)
            .height(34)
            .fontSize(13)
            .type(InputType.NUMBER_DECIMAL)
            .backgroundColor('#FFFFFF')
            .borderRadius(8)
            .onChange((val: string) => {
              this.customPrincipalInput = val;
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#F0F9FF')
    .borderRadius(14)
    .border({ width: 1, color: '#BAE6FD' })
  }

  @Builder
  private buildEditReimburseInfoPanel() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Image($r('app.media.ic_reimburse'))
          .width(15)
          .height(15)
          .fillColor('#0284C7')
        Text('编辑出差垫付回款记录')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#0369A1')
      }
      .width('100%')

      Text('修改金额后会自动重新核算待报销垫付余额；如需调整同期拆分的净出差补助，请单独编辑对应补助记录。')
        .fontSize(11)
        .lineHeight(17)
        .fontColor('#475569')
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#F0F9FF')
    .borderRadius(14)
    .border({ width: 1, color: '#BAE6FD' })
  }

  build() {
    Column({ space: 10 }) {
      // 1. 顶部四场景分段控制器 + 关闭按钮
      Row({ space: 8 }) {
        Row({ space: 2 }) {
          ForEach(SHEET_TABS, (item: SheetTabOption, index: number) => {
            Text(item.label)
              .layoutWeight(1)
              .height(34)
              .textAlign(TextAlign.Center)
              .fontSize(12)
              .fontWeight(this.selectedTabIndex === index ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(
                this.selectedTabIndex === index
                  ? '#FFFFFF'
                  : (this.isTabDisabled(index) ? '#CBD5E1' : '#475569')
              )
              .backgroundColor(this.selectedTabIndex === index ? item.accentColor : Color.Transparent)
              .borderRadius(10)
              .onClick(() => {
                this.switchTab(index);
              })
          }, (item: SheetTabOption) => `${item.mode}`)
        }
        .layoutWeight(1)
        .padding(3)
        .backgroundColor('#F1F5F9')
        .borderRadius(12)

        Stack() {
          Image($r('app.media.ic_close'))
            .width(16)
            .height(16)
            .fillColor('#64748B')
        }
        .width(34)
        .height(34)
        .backgroundColor('#F1F5F9')
        .borderRadius(17)
        .onClick(() => {
          this.onClose();
        })
      }
      .width('100%')

      // 2. 金额展示卡片
      Row() {
        Column({ space: 2 }) {
          Text(
            this.isEditingReimburseBill()
              ? this.selectedCategory
              : (this.isReimburseMode() ? '银行卡一次性到账' : this.selectedCategory)
          )
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.getCurrentTab().accentColor)
          Text(
            this.isEditingReimburseBill()
              ? '编辑垫付回款金额与日期'
              : (this.isReimburseMode() ? '自动拆分垫付本金与净补助' : this.getCurrentTab().label)
          )
            .fontSize(11)
            .fontColor('#64748B')
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        Column({ space: 2 }) {
          Row({ space: 4 }) {
            Text('¥')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.getCurrentTab().accentColor)
              .margin({ top: 4 })
            Text(this.expression)
              .fontSize(this.expression.length > 12 ? 22 : 28)
              .fontWeight(FontWeight.Bold)
              .fontColor('#0F172A')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(VerticalAlign.Center)

          if (AmountExpressionEngine.hasBinaryOperator(this.expression)) {
            Text(`= ¥${formatMoney(AmountExpressionEngine.evaluate(this.expression))}`)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getCurrentTab().accentColor)
          }
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .backgroundColor(this.getCurrentTab().softBgColor)
      .borderRadius(14)

      // 3. 分类网格 或 报销智能拆分面板
      if (this.isEditingReimburseBill()) {
        this.buildEditReimburseInfoPanel()
      } else if (this.isReimburseMode()) {
        this.buildReimburseSplitPanel()
      } else {
        Grid() {
          ForEach(this.getCurrentCategories(), (cat: CategoryMeta) => {
            GridItem() {
              Column({ space: 5 }) {
                Stack() {
                  Image(cat.icon)
                    .width(20)
                    .height(20)
                    .fillColor(this.selectedCategory === cat.name ? this.getCurrentTab().accentColor : cat.color)
                }
                .width(34)
                .height(34)
                .borderRadius(11)
                .backgroundColor(this.selectedCategory === cat.name ? '#FFFFFF' : cat.bgColor)

                Text(cat.name)
                  .fontSize(11)
                  .fontWeight(this.selectedCategory === cat.name ? FontWeight.Bold : FontWeight.Medium)
                  .fontColor(this.selectedCategory === cat.name ? this.getCurrentTab().accentColor : '#334155')
                  .maxLines(1)
              }
              .width('100%')
              .height(62)
              .justifyContent(FlexAlign.Center)
              .backgroundColor(this.selectedCategory === cat.name ? this.getCurrentTab().softBgColor : '#F8FAFC')
              .borderRadius(13)
              .border({
                width: this.selectedCategory === cat.name ? 1.5 : 0.6,
                color: this.selectedCategory === cat.name ? this.getCurrentTab().accentColor : '#E2E8F0'
              })
              .onClick(() => {
                this.selectedCategory = cat.name;
              })
            }
          }, (cat: CategoryMeta) => `${this.selectedTabIndex}_${cat.name}`)
        }
        .columnsTemplate('1fr 1fr 1fr 1fr')
        .columnsGap(8)
        .rowsGap(8)
        .width('100%')
        .height(this.getCurrentCategories().length > 4 ? 134 : 66)
      }

      // 4. 日期、备注与离线语音输入栏（无多余说明行，语音按钮采用脉冲呼吸动效）
      Row({ space: 8 }) {
        Row({ space: 5 }) {
          Image($r('app.media.ic_calendar'))
            .width(15)
            .height(15)
            .fillColor('#475569')
          Text(DateUtil.formatPickerDateTimeLabel(this.recordTimestamp))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#1E293B')
        }
        .height(38)
        .padding({ left: 11, right: 11 })
        .backgroundColor('#F1F5F9')
        .borderRadius(11)
        .onClick(() => {
          this.openDatePicker();
        })

        TextInput({
          placeholder: this.isVoiceListening
            ? '正在聆听...'
            : (this.isReimburseMode() ? '备注，如：Q3差旅报销' : '添加备注或右侧语音输入'),
          text: this.remark
        })
          .layoutWeight(1)
          .height(38)
          .fontSize(13)
          .placeholderFont({ size: 12 })
          .placeholderColor(this.isVoiceListening ? '#EF4444' : '#94A3B8')
          .backgroundColor('#F1F5F9')
          .borderRadius(11)
          .maxLength(40)
          .onChange((val: string) => {
            this.remark = val;
          })

        // 系统离线语音记账话筒按钮（支持轻点切换与长按松手，同款脉冲呼吸动效）
        Stack({ alignContent: Alignment.Center }) {
          if (this.isVoiceListening) {
            VoicePulseRings({
              baseSize: 38,
              ringRadius: 11,
              ringColor: '#EF4444',
              maxScale: 1.55
            })
          }

          Stack() {
            Image($r('app.media.ic_mic'))
              .width(18)
              .height(18)
              .fillColor(this.isVoiceListening ? '#FFFFFF' : '#1677FF')
              .scale({
                x: this.isVoiceListening ? this.micBreathScale : 1.0,
                y: this.isVoiceListening ? this.micBreathScale : 1.0
              })
          }
          .width(38)
          .height(38)
          .borderRadius(11)
          .backgroundColor(this.isVoiceListening ? '#EF4444' : '#EDF4FF')
          .scale({
            x: this.isVoiceListening ? 1.08 : 1.0,
            y: this.isVoiceListening ? 1.08 : 1.0
          })
          .border({ width: 0.8, color: this.isVoiceListening ? '#EF4444' : '#BFDBFE' })
          .shadow({
            radius: this.isVoiceListening ? 12 : 0,
            color: this.isVoiceListening ? '#4DEF4444' : '#00000000',
            offsetX: 0,
            offsetY: 2
          })
          .onClick(() => {
            if (this.suppressNextMicClick) {
              this.suppressNextMicClick = false;
              return;
            }
            this.toggleVoiceRecognition();
          })
          .gesture(
            LongPressGesture({ duration: 300 })
              .onAction(() => {
                if (!this.isVoiceListening) {
                  this.isMicLongPressing = true;
                  this.suppressNextMicClick = true;
                  this.startVoiceInput();
                }
              })
              .onActionEnd(() => {
                if (this.isMicLongPressing) {
                  this.isMicLongPressing = false;
                  SpeechService.getInstance().stopVoiceRecognition();
                }
                this.scheduleMicClickGuardReset();
              })
              .onActionCancel(() => {
                if (this.isMicLongPressing) {
                  this.isMicLongPressing = false;
                  SpeechService.getInstance().stopVoiceRecognition();
                }
                this.scheduleMicClickGuardReset();
              })
          )
        }
        .width(38)
        .height(38)
      }
      .width('100%')

      // 5. 自定义计算器数字键盘
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          this.buildKeyButton('7', () => {
            this.expression = AmountExpressionEngine.appendDigit(this.expression, '7');
          })
          this.buildKeyButton('8', () => {
            this.expression = AmountExpressionEngine.appendDigit(this.expression, '8');
          })
          this.buildKeyButton('9', () => {
            this.expression = AmountExpressionEngine.appendDigit(this.expression, '9');
          })
          Button() {
            Image($r('app.media.ic_backspace'))
              .width(22)
              .height(22)
              .fillColor('#334155')
          }
          .type(ButtonType.Normal)
          .height(46)
          .layoutWeight(1)
          .borderRadius(12)
          .backgroundColor('#E2E8F0')
          .onClick(() => {
            this.expression = AmountExpressionEngine.backspace(this.expression);
          })
        }
        .width('100%')

        Row({ space: 8 }) {
          this.buildKeyButton('4', () => {
            this.expression = AmountExpressionEngine.appendDigit(this.expression, '4');
          })
          this.buildKeyButton('5', () => {
            this.expression = AmountExpressionEngine.appendDigit(this.expression, '5');
          })
          this.buildKeyButton('6', () => {
            this.expression = AmountExpressionEngine.appendDigit(this.expression, '6');
          })
          this.buildKeyButton('+', () => {
            this.expression = AmountExpressionEngine.appendOperator(this.expression, '+');
          }, true)
        }
        .width('100%')

        Row({ space: 8 }) {
          this.buildKeyButton('1', () => {
            this.expression = AmountExpressionEngine.appendDigit(this.expression, '1');
          })
          this.buildKeyButton('2', () => {
            this.expression = AmountExpressionEngine.appendDigit(this.expression, '2');
          })
          this.buildKeyButton('3', () => {
            this.expression = AmountExpressionEngine.appendDigit(this.expression, '3');
          })
          this.buildKeyButton('-', () => {
            this.expression = AmountExpressionEngine.appendOperator(this.expression, '-');
          }, true)
        }
        .width('100%')

        Row({ space: 8 }) {
          this.buildKeyButton('.', () => {
            this.expression = AmountExpressionEngine.appendDot(this.expression);
          })
          this.buildKeyButton('0', () => {
            this.expression = AmountExpressionEngine.appendDigit(this.expression, '0');
          })
          this.buildKeyButton('C', () => {
            this.expression = '0';
          }, true)

          Button(
            AmountExpressionEngine.hasBinaryOperator(this.expression)
              ? '='
              : (this.isSaving ? '保存中' : (this.isEditingMode() ? '保存修改' : (this.isReimburseMode() ? '拆分入账' : '保存')))
          )
            .type(ButtonType.Normal)
            .height(46)
            .layoutWeight(1)
            .borderRadius(12)
            .fontSize(AmountExpressionEngine.hasBinaryOperator(this.expression) ? 24 : 14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .backgroundColor(this.getCurrentTab().accentColor)
            .enabled(!this.isSaving)
            .onClick(() => {
              this.handleConfirmOrEvaluate();
            })
        }
        .width('100%')
      }
      .width('100%')
      .padding(10)
      .backgroundColor('#F1F5F9')
      .borderRadius(16)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 18 })
    .backgroundColor('#FFFFFF')
  }
}
