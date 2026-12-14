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
  private currentSessionId: string = '';
  private latestRecognizedText: string = '';
  private isListening: boolean = false;
  private activeCallbacks: VoiceRecognitionCallbacks | null = null;
  private sessionSeq: number = 0;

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
      return result.authResults.length > 0 && result.authResults[0] === 0;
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

    const hasMic: boolean = await this.requestMicrophonePermission(context);
    if (!hasMic) {
      callbacks.onError('请先授予麦克风权限以使用语音记账');
      return;
    }

    try {
      const engine: speechRecognizer.SpeechRecognitionEngine = await this.ensureAsrEngine();
      this.activeCallbacks = callbacks;
      this.latestRecognizedText = '';
      this.sessionSeq += 1;
      const sessionId: string = `ledger_asr_${Date.now()}_${this.sessionSeq}`;
      this.currentSessionId = sessionId;

      const listener: speechRecognizer.RecognitionListener = {
        onStart: (_sid: string, _msg: string) => {
          this.isListening = true;
          if (this.activeCallbacks !== null) {
            this.activeCallbacks.onStateChange(true);
          }
        },
        onEvent: (_sid: string, _code: number, _msg: string) => {
          // VAD 开始/结束事件
        },
        onResult: (_sid: string, result: speechRecognizer.SpeechRecognitionResult) => {
          if (result.result && result.result.trim().length > 0) {
            this.latestRecognizedText = result.result.trim();
            if (this.activeCallbacks !== null) {
              this.activeCallbacks.onPartialResult(this.latestRecognizedText);
            }
          }
          if (result.isLast) {
            this.isListening = false;
            if (this.activeCallbacks !== null) {
              this.activeCallbacks.onStateChange(false);
              this.activeCallbacks.onFinalResult(this.latestRecognizedText);
            }
          }
        },
        onComplete: (_sid: string, _msg: string) => {
          const wasListening: boolean = this.isListening;
          this.isListening = false;
          if (this.activeCallbacks !== null) {
            this.activeCallbacks.onStateChange(false);
            if (wasListening && this.latestRecognizedText.length > 0) {
              this.activeCallbacks.onFinalResult(this.latestRecognizedText);
            }
          }
        },
        onError: (_sid: string, errorCode: number, errorMessage: string) => {
          this.isListening = false;
          hilog.error(DOMAIN, TAG, 'ASR onError code=%{public}d msg=%{public}s', errorCode, errorMessage);
          if (this.activeCallbacks !== null) {
            this.activeCallbacks.onStateChange(false);
            if (this.latestRecognizedText.length > 0) {
              this.activeCallbacks.onFinalResult(this.latestRecognizedText);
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
      this.isListening = false;
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.error(DOMAIN, TAG, 'startVoiceRecognition failed: %{public}s', errMsg);
      callbacks.onStateChange(false);
      callbacks.onError('当前设备或预览器暂不支持离线语音识别引擎');
    }
  }

  public stopVoiceRecognition(): void {
    if (!this.isListening || this.asrEngine === null || this.currentSessionId.length === 0) {
      this.isListening = false;
      return;
    }
    try {
      this.asrEngine.finish(this.currentSessionId);
    } catch (err) {
      const errMsg: string = err instanceof Error ? err.message : JSON.stringify(err);
      hilog.warn(DOMAIN, TAG, 'finish ASR failed: %{public}s', errMsg);
      this.isListening = false;
      if (this.activeCallbacks !== null) {
        this.activeCallbacks.onStateChange(false);
        if (this.latestRecognizedText.length > 0) {
          this.activeCallbacks.onFinalResult(this.latestRecognizedText);
        }
      }
    }
  }

  public cancelVoiceRecognition(): void {
    if (this.asrEngine !== null && this.currentSessionId.length > 0 && this.isListening) {
      try {
        this.asrEngine.cancel(this.currentSessionId);
      } catch (_err) {
        // ignore
      }
    }
    this.isListening = false;
    this.activeCallbacks = null;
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
