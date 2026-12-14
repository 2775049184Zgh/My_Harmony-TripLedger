/**
 * 轻量录音脉冲扩散光环组件
 * 仅在录音态挂载，组件卸载时自动停止无限循环动画，不拦截触控事件、不撑开父容器布局。
 */
@Component
export struct VoicePulseRings {
  @Prop baseSize: number = 50;
  @Prop ringRadius: number = 25;
  @Prop ringColor: string = '#EF4444';
  @Prop maxScale: number = 1.75;

  @State private ring1Scale: number = 1.0;
  @State private ring1Opacity: number = 0.48;
  @State private showRing2: boolean = false;
  @State private ring2Scale: number = 1.0;
  @State private ring2Opacity: number = 0.42;

  private secondRingTimer: number = -1;
  private isDisappeared: boolean = false;

  aboutToDisappear(): void {
    this.isDisappeared = true;
    if (this.secondRingTimer !== -1) {
      clearTimeout(this.secondRingTimer);
      this.secondRingTimer = -1;
    }
  }

  private startRing1Animation(): void {
    this.isDisappeared = false;
    try {
      this.getUIContext().animateTo({
        duration: 1100,
        iterations: -1,
        curve: Curve.EaseOut
      }, () => {
        this.ring1Scale = this.maxScale;
        this.ring1Opacity = 0.0;
      });
    } catch (_err) {
      // ignore
    }

    this.secondRingTimer = setTimeout(() => {
      this.secondRingTimer = -1;
      if (!this.isDisappeared) {
        this.showRing2 = true;
      }
    }, 520);
  }

  private startRing2Animation(): void {
    try {
      this.getUIContext().animateTo({
        duration: 1100,
        iterations: -1,
        curve: Curve.EaseOut
      }, () => {
        this.ring2Scale = this.maxScale;
        this.ring2Opacity = 0.0;
      });
    } catch (_err) {
      // ignore
    }
  }

  build() {
    Stack() {
      Column()
        .width(this.baseSize)
        .height(this.baseSize)
        .borderRadius(this.ringRadius)
        .backgroundColor(this.ringColor)
        .scale({ x: this.ring1Scale, y: this.ring1Scale })
        .opacity(this.ring1Opacity)
        .onAppear(() => {
          this.startRing1Animation();
        })

      if (this.showRing2) {
        Column()
          .width(this.baseSize)
          .height(this.baseSize)
          .borderRadius(this.ringRadius)
          .backgroundColor(this.ringColor)
          .scale({ x: this.ring2Scale, y: this.ring2Scale })
          .opacity(this.ring2Opacity)
          .onAppear(() => {
            this.startRing2Animation();
          })
      }
    }
    .width(this.baseSize)
    .height(this.baseSize)
    .hitTestBehavior(HitTestMode.None)
  }
}
