/**
 * 轻柔克制的录音光环组件
 * 仅在录音态挂载，组件卸载时自动销毁停止，不拦截触控事件、不撑开父容器布局。
 */
@Component
export struct VoicePulseRings {
  @Prop baseSize: number = 50;
  @Prop ringRadius: number = 25;
  @Prop ringColor: string = '#EF4444';
  @Prop maxScale: number = 1.48;

  @State private ringScale: number = 1.0;
  @State private ringOpacity: number = 0.30;

  private startRingAnimation(): void {
    try {
      this.getUIContext().animateTo({
        duration: 1400,
        iterations: -1,
        curve: Curve.EaseOut
      }, () => {
        this.ringScale = this.maxScale;
        this.ringOpacity = 0.0;
      });
    } catch (_err) {
      // ignore
    }
  }

  build() {
    Column()
      .width(this.baseSize)
      .height(this.baseSize)
      .borderRadius(this.ringRadius)
      .backgroundColor(this.ringColor)
      .scale({ x: this.ringScale, y: this.ringScale })
      .opacity(this.ringOpacity)
      .hitTestBehavior(HitTestMode.None)
      .onAppear(() => {
        this.startRingAnimation();
      })
  }
}
