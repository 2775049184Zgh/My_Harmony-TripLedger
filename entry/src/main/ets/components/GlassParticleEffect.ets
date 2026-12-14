export enum ParticlePreset {
  HERO_AURORA = 'hero_aurora',             // 顶部预算卡片极光微尘粒子（ArkUI 原生 Particle）
  SAVE_CELEBRATION = 'save_celebration',   // 记账/报销入账成功时的欢庆粒子绽放（ArkUI 原生 Particle）
  GOAL_ACHIEVED = 'goal_achieved'          // 储蓄率达成目标时的柔和星光粒子（ArkUI 原生 Particle）
}

@Component
export struct GlassParticleEffect {
  @Prop preset: ParticlePreset = ParticlePreset.HERO_AURORA;
  @Prop emitterX: Dimension = '50%';
  @Prop emitterY: Dimension = '50%';
  @Prop primaryColor: ResourceColor = '#FFFFFF';
  @Prop secondaryColor: ResourceColor = '#7DD3FC';

  build() {
    Stack() {
      if (this.preset === ParticlePreset.HERO_AURORA) {
        // 预算主卡片漂浮柔光粒子
        Particle({
          particles: [
            {
              emitter: {
                particle: {
                  type: ParticleType.POINT,
                  config: { radius: 2.2 },
                  count: -1,
                  lifetime: 3400,
                  lifetimeRange: 800
                },
                emitRate: 4,
                position: ['6%', '72%'],
                size: ['88%', '24%'],
                shape: ParticleEmitterShape.RECTANGLE
              },
              color: {
                range: [this.primaryColor, this.secondaryColor]
              },
              opacity: {
                range: [0.0, 0.0],
                updater: {
                  type: ParticleUpdater.CURVE,
                  config: [
                    {
                      from: 0.0,
                      to: 0.42,
                      startMillis: 0,
                      endMillis: 1100,
                      curve: Curve.EaseOut
                    },
                    {
                      from: 0.42,
                      to: 0.0,
                      startMillis: 1100,
                      endMillis: 3400,
                      curve: Curve.EaseIn
                    }
                  ]
                }
              },
              scale: {
                range: [0.5, 1.25]
              },
              velocity: {
                speed: [8, 18],
                angle: [245, 295]
              }
            }
          ]
        })
          .width('100%')
          .height('100%')
      } else if (this.preset === ParticlePreset.SAVE_CELEBRATION) {
        // 记账/报销入账成功时的双色粒子绽放
        Particle({
          particles: [
            {
              emitter: {
                particle: {
                  type: ParticleType.POINT,
                  config: { radius: 3.2 },
                  count: 22,
                  lifetime: 880,
                  lifetimeRange: 180
                },
                emitRate: 140,
                position: [this.emitterX, this.emitterY],
                size: [18, 18],
                shape: ParticleEmitterShape.CIRCLE
              },
              color: {
                range: ['#38BDF8', '#1677FF']
              },
              opacity: {
                range: [0.95, 1.0],
                updater: {
                  type: ParticleUpdater.CURVE,
                  config: [
                    {
                      from: 1.0,
                      to: 0.0,
                      startMillis: 260,
                      endMillis: 880,
                      curve: Curve.EaseOut
                    }
                  ]
                }
              },
              scale: {
                range: [0.7, 1.3],
                updater: {
                  type: ParticleUpdater.CURVE,
                  config: [
                    {
                      from: 1.2,
                      to: 0.25,
                      startMillis: 0,
                      endMillis: 880,
                      curve: Curve.EaseOut
                    }
                  ]
                }
              },
              velocity: {
                speed: [70, 165],
                angle: [200, 340]
              },
              acceleration: {
                speed: { range: [140, 210] },
                angle: { range: [90, 90] }
              }
            },
            {
              emitter: {
                particle: {
                  type: ParticleType.POINT,
                  config: { radius: 2.6 },
                  count: 16,
                  lifetime: 840,
                  lifetimeRange: 160
                },
                emitRate: 120,
                position: [this.emitterX, this.emitterY],
                size: [14, 14],
                shape: ParticleEmitterShape.CIRCLE
              },
              color: {
                range: ['#34D399', '#FBBF24']
              },
              opacity: {
                range: [0.9, 1.0],
                updater: {
                  type: ParticleUpdater.CURVE,
                  config: [
                    {
                      from: 0.95,
                      to: 0.0,
                      startMillis: 220,
                      endMillis: 840,
                      curve: Curve.EaseOut
                    }
                  ]
                }
              },
              scale: {
                range: [0.6, 1.2]
              },
              velocity: {
                speed: [55, 140],
                angle: [210, 330]
              },
              acceleration: {
                speed: { range: [120, 180] },
                angle: { range: [90, 90] }
              }
            }
          ]
        })
          .width('100%')
          .height('100%')
      } else {
        // 储蓄率达标时的柔和星光粒子
        Particle({
          particles: [
            {
              emitter: {
                particle: {
                  type: ParticleType.POINT,
                  config: { radius: 1.9 },
                  count: -1,
                  lifetime: 2800,
                  lifetimeRange: 600
                },
                emitRate: 4,
                position: ['8%', '75%'],
                size: ['84%', '20%'],
                shape: ParticleEmitterShape.RECTANGLE
              },
              color: {
                range: ['#34D399', '#38BDF8']
              },
              opacity: {
                range: [0.0, 0.0],
                updater: {
                  type: ParticleUpdater.CURVE,
                  config: [
                    {
                      from: 0.0,
                      to: 0.5,
                      startMillis: 0,
                      endMillis: 900,
                      curve: Curve.EaseOut
                    },
                    {
                      from: 0.5,
                      to: 0.0,
                      startMillis: 900,
                      endMillis: 2800,
                      curve: Curve.EaseIn
                    }
                  ]
                }
              },
              scale: {
                range: [0.6, 1.15]
              },
              velocity: {
                speed: [8, 18],
                angle: [250, 290]
              }
            }
          ]
        })
          .width('100%')
          .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }
}
