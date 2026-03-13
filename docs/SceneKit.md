# SceneKit — SCNParticleSystem 詳細

## 概要

SceneKit は Apple の伝統的な 3D ノードベースフレームワークです。
`ARSCNView` と組み合わせることで、ARKit のワールドトラッキングを利用しながら SceneKit ノードを AR 空間に配置できます。

> ⚠️ **重要:** Apple は WWDC25 にて SceneKit のソフト非推奨を発表しました。
> 新規プロジェクトには RealityKit の使用を推奨します。

---

## ARSCNView のセットアップ

```swift
import ARKit
import SceneKit

let sceneView = ARSCNView()
sceneView.autoenablesDefaultLighting = true
sceneView.automaticallyUpdatesLighting = true

let config = ARWorldTrackingConfiguration()
config.planeDetection = [.horizontal]
sceneView.session.run(config)
```

---

## SCNParticleSystem の基本設定

```swift
let ps = SCNParticleSystem()

// パーティクル画像 (UIImage or ファイル名)
ps.particleImage = UIImage(named: "diamond")   // またはコード生成

// 生成設定
ps.birthRate      = 18      // 個/秒
ps.emissionDuration = -1   // 無限放出
ps.loops          = true

// ライフスパン
ps.particleLifeSpan          = 3.0
ps.particleLifeSpanVariation = 1.5

// サイズ
ps.particleSize          = 0.025   // AR 空間単位 (m 相当)
ps.particleSizeVariation = 0.015

// 速度
ps.particleVelocity          = 0.04
ps.particleVelocityVariation = 0.02

// 放出形状 (球体)
ps.emitterShape    = SCNSphere(radius: 0.08)
ps.spreadingAngle  = 180   // 全方向

// 物理
ps.isAffectedByGravity = false
ps.acceleration        = SCNVector3(0, 0.01, 0)

// 加算合成
ps.blendMode = .additive

// 回転
ps.particleAngularVelocity = 45   // 度/秒
```

---

## ダイヤモンド画像のコード生成

本実装ではファイルを用意せず、`UIGraphicsImageRenderer` で動的に菱形画像を生成しています。

```swift
func makeDiamondImage(size: CGFloat, colors: [UIColor]) -> UIImage {
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
    return renderer.image { ctx in
        let context = ctx.cgContext
        let cx = size / 2, cy = size / 2, pad: CGFloat = 3

        // 菱形パス
        context.beginPath()
        context.move(to:    CGPoint(x: cx,        y: pad))
        context.addLine(to: CGPoint(x: size - pad, y: cy))
        context.addLine(to: CGPoint(x: cx,        y: size - pad))
        context.addLine(to: CGPoint(x: pad,        y: cy))
        context.closePath()

        // グラデーション塗り
        context.clip()
        let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: colors.map(\.cgColor) as CFArray,
            locations: [0, 1]
        )!
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: pad, y: pad),
            end:   CGPoint(x: size - pad, y: size - pad),
            options: []
        )
    }
}
```

---

## ノードへのアタッチ

```swift
let particleNode = SCNNode()
particleNode.position = SCNVector3(0, 0, -0.8)  // カメラ前方 80cm
particleNode.addParticleSystem(ps)

// カメラノードの子にすることでカメラに追従
sceneView.pointOfView?.addChildNode(particleNode)
```

---

## SCNParticleBlendMode の比較

| モード | 効果 |
|---|---|
| `.additive` | 加算合成 → 重なるほど明るくなる (推奨: キラキラ) |
| `.alpha` | 通常アルファブレンド |
| `.multiply` | 乗算 (暗くなる) |
| `.replace` | 完全置換 |
| `.screen` | スクリーン合成 |

---

## カスタマイズポイント

### 重力を有効にして「雨のように落ちる」演出
```swift
ps.isAffectedByGravity = true
ps.acceleration = SCNVector3(0, -0.05, 0)
```

### 色変化をアニメーション
```swift
// particleColorVariation で幅を持たせる
ps.particleColorVariation = SCNVector4(0.2, 0.2, 0.2, 0.0)
```

### ファイルからパーティクルシステムを読み込む
```swift
// Xcode エディタで .scnp ファイルを作成して読み込むことも可能
let ps = SCNParticleSystem(named: "diamond.scnp", inDirectory: nil)!
```

---

## 参考リンク

- [SCNParticleSystem | Apple Developer Documentation](https://developer.apple.com/documentation/scenekit/scnparticlesystem)
- [Bring your SceneKit project to RealityKit - WWDC25](https://developer.apple.com/videos/play/wwdc2025/288/)
- [Bringing your SceneKit projects to RealityKit](https://developer.apple.com/documentation/RealityKit/bringing-your-scenekit-projects-to-realitykit)
