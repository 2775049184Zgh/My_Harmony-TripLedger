import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'PreferenceHelper';
const PREF_NAME: string = 'minimal_ledger_prefs';

const KEY_MONTHLY_DAILY_BUDGET: string = 'monthly_daily_budget';
const KEY_SAVINGS_RATE_TARGET: string = 'savings_rate_target';
const KEY_LONG_PRESS_VOICE_ENABLED: string = 'long_press_voice_enabled';

export const DEFAULT_MONTHLY_DAILY_BUDGET: number = 4500;
export const DEFAULT_SAVINGS_RATE_TARGET: number = 65;

export interface AppSettings {
  longPressVoiceEnabled: boolean;
}

export class PreferenceHelper {
  private static instance: PreferenceHelper | null = null;
  private prefStore: preferences.Preferences | null = null;
  private initPromise: Promise<void> | null = null;

  private constructor() {
  }

  public static getInstance(): PreferenceHelper {
    if (PreferenceHelper.instance === null) {
      PreferenceHelper.instance = new PreferenceHelper();
    }
    return PreferenceHelper.instance;
  }

  public async initPreferences(context: common.Context): Promise<void> {
    if (this.prefStore !== null) {
      return;
    }
    if (this.initPromise !== null) {
      return this.initPromise;
    }
    this.initPromise = this.doInit(context);
    try {
      await this.initPromise;
    } finally {
      this.initPromise = null;
    }
  }

  private async doInit(context: common.Context): Promise<void> {
    try {
      const options: preferences.Options = { name: PREF_NAME };
      this.prefStore = await preferences.getPreferences(context, options);
      hilog.info(DOMAIN, TAG, 'Preferences initialized successfully.');
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'Failed to initialize preferences: %{public}s', errMsg);
      throw new Error(`Preferences init failed: ${errMsg}`);
    }
  }

  private async ensureReady(): Promise<preferences.Preferences> {
    if (this.initPromise !== null) {
      await this.initPromise;
    }
    if (this.prefStore === null) {
      throw new Error('PreferenceHelper is not initialized.');
    }
    return this.prefStore;
  }

  public async getMonthlyDailyBudget(): Promise<number> {
    try {
      const store: preferences.Preferences = await this.ensureReady();
      const raw: preferences.ValueType = await store.get(KEY_MONTHLY_DAILY_BUDGET, DEFAULT_MONTHLY_DAILY_BUDGET);
      if (typeof raw === 'number' && Number.isFinite(raw) && raw > 0) {
        return raw;
      }
      return DEFAULT_MONTHLY_DAILY_BUDGET;
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'getMonthlyDailyBudget failed: %{public}s', errMsg);
      return DEFAULT_MONTHLY_DAILY_BUDGET;
    }
  }

  public async setMonthlyDailyBudget(budget: number): Promise<void> {
    if (!Number.isFinite(budget) || budget <= 0) {
      throw new Error('预算金额必须大于 0');
    }
    try {
      const store: preferences.Preferences = await this.ensureReady();
      const rounded: number = Math.round(budget * 100) / 100;
      await store.put(KEY_MONTHLY_DAILY_BUDGET, rounded);
      await store.flush();
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      throw new Error(`保存预算失败: ${errMsg}`);
    }
  }

  public async getSavingsRateTarget(): Promise<number> {
    try {
      const store: preferences.Preferences = await this.ensureReady();
      const raw: preferences.ValueType = await store.get(KEY_SAVINGS_RATE_TARGET, DEFAULT_SAVINGS_RATE_TARGET);
      if (typeof raw === 'number' && Number.isFinite(raw) && raw > 0 && raw <= 100) {
        return raw;
      }
      return DEFAULT_SAVINGS_RATE_TARGET;
    } catch (_err) {
      return DEFAULT_SAVINGS_RATE_TARGET;
    }
  }

  public async setSavingsRateTarget(targetPercent: number): Promise<void> {
    if (!Number.isFinite(targetPercent) || targetPercent <= 0 || targetPercent > 100) {
      throw new Error('储蓄率目标需在 1% ~ 100% 之间');
    }
    try {
      const store: preferences.Preferences = await this.ensureReady();
      const rounded: number = Math.round(targetPercent * 10) / 10;
      await store.put(KEY_SAVINGS_RATE_TARGET, rounded);
      await store.flush();
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      throw new Error(`保存储蓄率目标失败: ${errMsg}`);
    }
  }

  public async getAppSettings(): Promise<AppSettings> {
    try {
      const store: preferences.Preferences = await this.ensureReady();
      const longPressRaw: preferences.ValueType = await store.get(KEY_LONG_PRESS_VOICE_ENABLED, true);
      return {
        longPressVoiceEnabled: typeof longPressRaw === 'boolean' ? longPressRaw : true
      };
    } catch (_err) {
      return {
        longPressVoiceEnabled: true
      };
    }
  }

  public async setLongPressVoiceEnabled(enabled: boolean): Promise<void> {
    try {
      const store: preferences.Preferences = await this.ensureReady();
      await store.put(KEY_LONG_PRESS_VOICE_ENABLED, enabled);
      await store.flush();
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      throw new Error(`保存语音入口设置失败: ${errMsg}`);
    }
  }
}
