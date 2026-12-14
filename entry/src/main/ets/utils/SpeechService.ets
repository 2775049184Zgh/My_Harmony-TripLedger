import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { speechRecognizer } from '@kit.CoreSpeechKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'SpeechService';

const MIC_PERMISSION: Permissions = 'ohos.permission.MICROPHONE';

const ACCOUNTING_HOTWORDS: string[] = [
  '出差垫付', '报销到账', '出差补助', '出差补贴', '垫付回款',
  '日常支出', '餐饮', '午饭', '晚饭', '打车', '高铁', '机票',
  '酒店', '住宿', '网购', '日用', '工资', '月薪', '绩效奖金'
];

export interface VoiceRecognitionCallbacks {
  onPartialResult: (text: string) => void;
  onFinalResult: (text: string) => void;
  onStateChange: (listening: boolean) => void;
  onError: (message: string) => void;
}

export class SpeechService {
  private static instance: SpeechService | null = null;
  private asrEngine: speechRecognizer.SpeechRecognitionEngine | null = null;
  private engineInitPromise: Promise<speechRecognizer.SpeechRecognitionEngine> | null = null;
  private currentSessionId: string = '';
  private latestRecognizedText: string = '';
  private isListening: boolean = false;
  private isStarting: boolean = false;
  private stopRequestedWhileStarting: boolean = false;
  private hasDeliveredFinal: boolean = false;
  private activeCallbacks: VoiceRecognitionCallbacks | null = null;
  private sessionSeq: number = 0;
  private sessionGeneration: number = 0;
  private finishTimeoutTimer: number = -1;

  private constructor() {
  }

  public static getInstance(): SpeechService {
    if (SpeechService.instance === null) {
      SpeechService.instance = new SpeechService();
    }
    return SpeechService.instance;
  }

  private checkMicrophonePermissionSync(): boolean {
    try {
      const bundleInfo = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const tokenId: number = bundleInfo.appInfo.accessTokenId;
      const atManager = abilityAccessCtrl.createAtManager();
      const status = atManager.checkAccessTokenSync(tokenId, MIC_PERMISSION);
      return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.warn(DOMAIN, TAG, 'checkMicrophonePermissionSync failed: %{public}s', errMsg);
      return false;
    }
  }

  private async requestMicrophonePermission(context: common.UIAbilityContext): Promise<boolean> {
    if (this.checkMicrophonePermissionSync()) {
      return true;
    }
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(context, [MIC_PERMISSION]);
      if (result.authResults.length > 0 && result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        return true;
      }
      const dialogNotShown: boolean =
        result.dialogShownResults !== undefined &&
        result.dialogShownResults.length > 0 &&
        !result.dialogShownResults[0];
      if (dialogNotShown) {
        try {
          const settingResults: Array<abilityAccessCtrl.GrantStatus> =
            await atManager.requestPermissionOnSetting(context, [MIC_PERMISSION]);
          return settingResults.length > 0 &&
            settingResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
        } catch (settingErr) {
          const errMsg: string = settingErr instanceof Error ? settingErr.message : JSON.stringify(settingErr);
          hilog.warn(DOMAIN, TAG, 'requestPermissionOnSetting failed: %{public}s', errMsg);
        }
      }
      return false;
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'requestMicrophonePermission failed: %{public}s', errMsg);
      return false;
    }
  }

  private async ensureAsrEngine(): Promise<speechRecognizer.SpeechRecognitionEngine> {
    if (this.asrEngine !== null) {
      return this.asrEngine;
    }
    if (this.engineInitPromise !== null) {
      return this.engineInitPromise;
    }
    this.engineInitPromise = this.createAsrEngineInternal();
    try {
      return await this.engineInitPromise;
    } finally {
      this.engineInitPromise = null;
    }
  }

  private async createAsrEngineInternal(): Promise<speechRecognizer.SpeechRecognitionEngine> {
    const extraParams: Record<string, Object> = {
      'locate': 'CN',
      'recognizerMode': 'short',
      'sysGeneralLexicon': ACCOUNTING_HOTWORDS
    };
    const initParams: speechRecognizer.CreateEngineParams = {
      language: 'zh-CN',
      online: 1, // 1 = 纯端侧离线模式
      extraParams
    };
    try {
      const engine: speechRecognizer.SpeechRecognitionEngine = await speechRecognizer.createEngine(initParams);
      this.asrEngine = engine;
      hilog.info(DOMAIN, TAG, 'CoreSpeechKit offline ASR engine created.');
      return engine;
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      throw new Error(`创建离线语音识别引擎失败: ${errMsg}`);
    }
  }

  private isSessionActive(expectedSessionId: string, callbackSid: string): boolean {
    if (this.currentSessionId !== expectedSessionId) {
      return false;
    }
    if (callbackSid.length > 0 && callbackSid !== expectedSessionId) {
      return false;
    }
    return true;
  }

  private clearFinishTimeout(): void {
    if (this.finishTimeoutTimer !== -1) {
      clearTimeout(this.finishTimeoutTimer);
      this.finishTimeoutTimer = -1;
    }
  }

  private deliverFinalOnce(callbacks: VoiceRecognitionCallbacks, text: string): void {
    this.clearFinishTimeout();
    if (this.hasDeliveredFinal) {
      return;
    }
    this.hasDeliveredFinal = true;
    callbacks.onFinalResult(text);
  }

  /**
   * 开始离线语音识别（直接采集系统麦克风音频流）
   */
  public async startVoiceRecognition(
    context: common.UIAbilityContext,
    callbacks: VoiceRecognitionCallbacks
  ): Promise<void> {
    if (this.isListening) {
      this.stopVoiceRecognition();
      return;
    }
    if (this.isStarting) {
      return;
    }

    this.clearFinishTimeout();
    this.isStarting = true;
    this.stopRequestedWhileStarting = false;
    this.sessionGeneration += 1;
    const myGeneration: number = this.sessionGeneration;

    try {
      const hadMicBefore: boolean = this.checkMicrophonePermissionSync();
      const hasMic: boolean = hadMicBefore ? true : await this.requestMicrophonePermission(context);
      if (this.sessionGeneration !== myGeneration) {
        return;
      }
      if (!hasMic) {
        callbacks.onStateChange(false);
        callbacks.onError('请先授予麦克风权限以使用语音记账');
        return;
      }
      if (this.stopRequestedWhileStarting) {
        callbacks.onStateChange(false);
        if (!hadMicBefore) {
          callbacks.onError('麦克风权限已开启，请重新按住说话');
        }
        return;
      }

      const engine: speechRecognizer.SpeechRecognitionEngine = await this.ensureAsrEngine();
      if (this.sessionGeneration !== myGeneration) {
        return;
      }
      if (this.stopRequestedWhileStarting) {
        callbacks.onStateChange(false);
        return;
      }

      this.activeCallbacks = callbacks;
      this.latestRecognizedText = '';
      this.hasDeliveredFinal = false;
      this.sessionSeq += 1;
      const sessionId: string = `ledger_asr_${Date.now()}_${this.sessionSeq}`;
      this.currentSessionId = sessionId;

      const listener: speechRecognizer.RecognitionListener = {
        onStart: (sid: string, _msg: string) => {
          if (!this.isSessionActive(sessionId, sid)) {
            return;
          }
          this.isListening = true;
          if (this.activeCallbacks !== null) {
            this.activeCallbacks.onStateChange(true);
          }
        },
        onEvent: (_sid: string, _code: number, _msg: string) => {
          // VAD 开始/结束事件
        },
        onResult: (sid: string, result: speechRecognizer.SpeechRecognitionResult) => {
          if (!this.isSessionActive(sessionId, sid)) {
            return;
          }
          if (result.result && result.result.trim().length > 0) {
            this.latestRecognizedText = result.result.trim();
            if (this.activeCallbacks !== null) {
              this.activeCallbacks.onPartialResult(this.latestRecognizedText);
            }
          }
          if (result.isLast) {
            this.isListening = false;
            this.clearFinishTimeout();
            if (this.activeCallbacks !== null) {
              this.activeCallbacks.onStateChange(false);
              this.deliverFinalOnce(this.activeCallbacks, this.latestRecognizedText);
            }
          }
        },
        onComplete: (sid: string, _msg: string) => {
          if (!this.isSessionActive(sessionId, sid)) {
            return;
          }
          this.isListening = false;
          this.clearFinishTimeout();
          if (this.activeCallbacks !== null) {
            this.activeCallbacks.onStateChange(false);
            if (!this.hasDeliveredFinal) {
              this.deliverFinalOnce(this.activeCallbacks, this.latestRecognizedText);
            }
          }
        },
        onError: (sid: string, errorCode: number, errorMessage: string) => {
          if (!this.isSessionActive(sessionId, sid)) {
            return;
          }
          this.isListening = false;
          this.clearFinishTimeout();
          hilog.error(DOMAIN, TAG, 'ASR onError code=%{public}d msg=%{public}s', errorCode, errorMessage);
          if (this.activeCallbacks !== null) {
            this.activeCallbacks.onStateChange(false);
            if (this.hasDeliveredFinal) {
              return;
            }
            if (this.latestRecognizedText.length > 0) {
              this.deliverFinalOnce(this.activeCallbacks, this.latestRecognizedText);
            } else {
              this.activeCallbacks.onError('未清晰识别到语音，请靠近麦克风重试');
            }
          }
        }
      };

      engine.setListener(listener);

      const audioInfo: speechRecognizer.AudioInfo = {
        audioType: 'pcm',
        sampleRate: 16000,
        soundChannel: 1,
        sampleBit: 16
      };
      const startExtra: Record<string, Object> = {
        'recognitionMode': 0,
        'vadBegin': 3000,
        'vadEnd': 2000,
        'maxAudioDuration': 20000
      };
      const startParams: speechRecognizer.StartParams = {
        sessionId,
        audioInfo,
        extraParams: startExtra
      };

      engine.startListening(startParams);
      this.isListening = true;
      callbacks.onStateChange(true);
    } catch (err) {
      if (this.sessionGeneration === myGeneration) {
        this.isListening = false;
        this.clearFinishTimeout();
        const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
        hilog.error(DOMAIN, TAG, 'startVoiceRecognition failed: %{public}s', errMsg);
        callbacks.onStateChange(false);
        callbacks.onError('当前设备或预览器暂不支持离线语音识别引擎');
      }
    } finally {
      if (this.sessionGeneration === myGeneration) {
        this.isStarting = false;
      }
    }
  }

  public stopVoiceRecognition(): void {
    if (this.isStarting && !this.isListening) {
      this.stopRequestedWhileStarting = true;
      return;
    }
    if (!this.isListening || this.asrEngine === null || this.currentSessionId.length === 0) {
      this.isListening = false;
      return;
    }
    const targetSessionId: string = this.currentSessionId;
    this.clearFinishTimeout();
    this.finishTimeoutTimer = setTimeout(() => {
      this.finishTimeoutTimer = -1;
      if (this.currentSessionId !== targetSessionId || !this.isListening) {
        return;
      }
      if (this.asrEngine !== null) {
        try {
          this.asrEngine.cancel(targetSessionId);
        } catch (_err) {
          // ignore
        }
      }
      this.isListening = false;
      if (this.activeCallbacks !== null) {
        this.activeCallbacks.onStateChange(false);
        if (!this.hasDeliveredFinal) {
          if (this.latestRecognizedText.length > 0) {
            this.deliverFinalOnce(this.activeCallbacks, this.latestRecognizedText);
          } else {
            this.activeCallbacks.onError('未清晰识别到语音，请重试');
          }
        }
      }
    }, 1800);

    try {
      this.asrEngine.finish(targetSessionId);
    } catch (err) {
      this.clearFinishTimeout();
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.warn(DOMAIN, TAG, 'finish ASR failed: %{public}s', errMsg);
      this.isListening = false;
      if (this.activeCallbacks !== null) {
        this.activeCallbacks.onStateChange(false);
        if (this.latestRecognizedText.length > 0) {
          this.deliverFinalOnce(this.activeCallbacks, this.latestRecognizedText);
        } else {
          this.activeCallbacks.onError('未清晰识别到语音，请重试');
        }
      }
    }
  }

  public cancelVoiceRecognition(): void {
    this.clearFinishTimeout();
    this.sessionGeneration += 1;
    this.isStarting = false;
    this.stopRequestedWhileStarting = false;
    const prevCallbacks: VoiceRecognitionCallbacks | null = this.activeCallbacks;
    const wasListening: boolean = this.isListening;
    if (this.asrEngine !== null && this.currentSessionId.length > 0 && this.isListening) {
      try {
        this.asrEngine.cancel(this.currentSessionId);
      } catch (_err) {
        // ignore
      }
    }
    this.isListening = false;
    this.currentSessionId = '';
    this.hasDeliveredFinal = false;
    this.activeCallbacks = null;
    if (wasListening && prevCallbacks !== null) {
      prevCallbacks.onStateChange(false);
    }
  }

  public release(): void {
    this.cancelVoiceRecognition();
    if (this.asrEngine !== null) {
      try {
        this.asrEngine.shutdown();
      } catch (_err) {
        // ignore
      }
      this.asrEngine = null;
    }
  }
}
