# RealityKit — ParticleEmitterComponent 詳細

## 概要

RealityKit は Apple が ARKit の後継として推進する **ECS (Entity Component System)** ベースの 3D レンダリングフレームワークです。
`ParticleEmitterComponent` は iOS 18 / visionOS 1 以降で利用可能で、宣言的にパーティクルエフェクトを定義できます。

---

## ParticleEmitterComponent の基本構造

```swift
import RealityKit

var particles = ParticleEmitterComponent()

// 放出形状
particles.emitterShape     = .sphere
particles.emitterShapeSize = [0.08, 0.08, 0.08]   // 半径 8cm の球体

// 生成レート
particles.mainEmitter.birthRate = 15               // 1秒あたり15個

// ライフスパン
particles.mainEmitter.lifeSpan          = 2.5      // 秒
particles.mainEmitter.lifeSpanVariation = 1.0      // ±1秒のランダム幅

// サイズ
particles.mainEmitter.size          = 0.012        // 1.2cm
particles.mainEmitter.sizeVariation = 0.008

// カラー (ライフに応じてフェード)
particles.mainEmitter.color = .evolving(
    start: .constant(.single(UIColor.white)),
    end:   .constant(.single(UIColor(white: 0.9, alpha: 0.0)))
)

// 速度・方向
particles.mainEmitter.speed         = 0.025
particles.mainEmitter.speedVariation = 0.015
particles.mainEmitter.spreadingAngle = .pi         // 全方向

// 上昇加速度
particles.mainEmitter.acceleration = [0, 0.01, 0]
```

---

## エンティティへのアタッチ

```swift
let entity = Entity()
entity.components[ParticleEmitterComponent.self] = particles

// カメラアンカーの子として配置
let cameraAnchor = AnchorEntity(.camera)
entity.position = [0, 0, -0.8]      // カメラ前方 80cm
cameraAnchor.addChild(entity)
arView.scene.addAnchor(cameraAnchor)
```

---

## ParticleColor の種類

| ケース | 説明 |
|---|---|
| `.constant(.single(UIColor))` | 固定色 |
| `.constant(.range(UIColor, UIColor))` | ランダム範囲色 |
| `.evolving(start:end:)` | ライフに応じて変化 |
| `.random(a:b:)` | 2色からランダム選択 |

---

## アーキテクチャ比較: ECS vs ノードベース

| 観点 | RealityKit (ECS) | SceneKit (ノード) |
|---|---|---|
| 設計パターン | Entity + Component | SCNNode ツリー |
| パーティクル API | `ParticleEmitterComponent` | `SCNParticleSystem` |
| iOS 対応 | iOS 18+ | iOS 9+ (非推奨予定) |
| Reality Composer Pro | 対応 | 非対応 |
| パフォーマンス | 優秀 (Metal 最適化) | 良好 |

---

## 本実装のダイヤモンドパーティクル設定

| エミッター | 色 | 位置 (カメラ相対) |
|---|---|---|
| #1 White | ホワイト→透明 | 中央 (0, 0, -0.8) |
| #2 Ice Blue | アイスブルー→透明 | 左上 (-0.25, 0.10, -0.75) |
| #3 Gold | ゴールド→透明 | 右上 (0.25, 0.10, -0.75) |
| #4 Rose Gold | ローズゴールド→透明 | 左下 (-0.15, -0.15, -0.90) |
| #5 Rainbow | ランダム混合 | 右下 (0.15, -0.15, -0.90) |

---

## カスタマイズポイント

### birthRate を変えて密度調整
```swift
particles.mainEmitter.birthRate = 30  // 2倍の密度
```

### サイズを大きくしてリッチな見た目に
```swift
particles.mainEmitter.size = 0.03     // 3cm (より大きいダイヤ)
```

### 特定カラーに固定
```swift
particles.mainEmitter.color = .constant(
    .single(UIColor(red: 0.7, green: 0.92, blue: 1.0, alpha: 1.0))
)
```

### ワールドアンカーに固定 (カメラ追従しない)
```swift
let worldAnchor = AnchorEntity(world: [0, 0, -1.0])
arView.scene.addAnchor(worldAnchor)
```

---

## 参考リンク

- [ParticleEmitterComponent | Apple Developer Documentation](https://developer.apple.com/documentation/realitykit/particleemittercomponent)
- [Simulating particles in your visionOS app](https://developer.apple.com/documentation/RealityKit/simulating-particles-in-your-visionos-app)
- [What's new in RealityKit - WWDC25](https://developer.apple.com/videos/play/wwdc2025/287/)
