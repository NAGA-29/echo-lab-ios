# EchoLabAR — AR ダイヤモンド パーティクル実験

iOS ARKit を使い、**3つの異なるライブラリ**でキラキラしたダイヤモンドパーティクルを表示する実験的なアプリです。
タブで切り替えて、各ライブラリの描画の違いを比較できます。

---

## スクリーンショット

| RealityKit | SceneKit | Metal GPU |
|:---:|:---:|:---:|
| ECS + ParticleEmitterComponent | ARSCNView + SCNParticleSystem | カスタムコンピュートシェーダー |
| iOS 18 最新API | ノードベース (非推奨予定) | GPU 500パーティクル並列更新 |

---

## 動作要件

| 項目 | 要件 |
|---|---|
| iOS | **18.0 以上** |
| デバイス | ARKit 対応 iPhone/iPad (A12 以上推奨) |
| Xcode | 16.0 以上 |
| Swift | 5.10 以上 |
| 権限 | カメラ (`NSCameraUsageDescription`) |

---

## セットアップ

```bash
git clone <repo-url>
cd echo-lab-ios
open EchoLabAR.xcodeproj
```

1. Xcode でプロジェクトを開く
2. **Signing & Capabilities** で Team を設定する
3. 実機 iPhone/iPad を接続してビルド・実行
4. カメラ権限ダイアログで「許可」をタップ

> **注意:** ARKit はシミュレーターでは動作しません。必ず実機で実行してください。

---

## タブ構成

### Tab 1: RealityKit 🔷
**`ParticleEmitterComponent`** (iOS 18+) を使用したモダンな ECS アプローチ。

- 5 種類の色（ホワイト・アイスブルー・ゴールド・ローズゴールド・レインボー）
- カメラ前方 ~0.8m に配置・常に追従
- `evolving` カラーによるフェードイン/アウト

→ 詳細は [docs/RealityKit.md](docs/RealityKit.md)

### Tab 2: SceneKit ✨
**`SCNParticleSystem`** + **`ARSCNView`** を使ったクラシックなノードベースアプローチ。

- CGPath で動的生成したダイヤモンド形状 UIImage をパーティクル画像に使用
- 加算合成 (`.additive`) でキラキラ感を演出
- ⚠️ WWDC25 でソフト非推奨が発表された SceneKit を実験的に使用

→ 詳細は [docs/SceneKit.md](docs/SceneKit.md)

### Tab 3: Metal GPU ⚡
**カスタム Metal コンピュートシェーダー** + **`ARSCNView`** (背景) + **`MTKView`** (透明オーバーレイ) 構成。

- 500 パーティクルを毎フレーム GPU 並列更新 (`updateParticles` カーネル)
- 菱形 (ダイヤモンド) フラグメントシェーダー + スペキュラ + 十字スパークル
- 加算合成でHDR的な輝き表現

→ 詳細は [docs/Metal.md](docs/Metal.md)

---

## プロジェクト構成

```
EchoLabAR/
├── App/
│   ├── EchoLabARApp.swift       # @main エントリーポイント
│   └── ContentView.swift        # 3タブ TabView
├── Views/
│   ├── RealityKitParticleView.swift  # Tab 1
│   ├── SceneKitParticleView.swift    # Tab 2
│   └── MetalParticleView.swift       # Tab 3
├── Metal/
│   ├── DiamondParticles.metal   # コンピュート & レンダーシェーダー
│   └── MetalParticleRenderer.swift  # Swift 側 Metal ロジック
├── Assets.xcassets/
└── Info.plist
```

---

## 使用フレームワーク

| フレームワーク | バージョン | 用途 |
|---|---|---|
| ARKit | iOS 18+ | ワールドトラッキング・カメラ |
| RealityKit | iOS 18+ | `ParticleEmitterComponent` (Tab 1) |
| SceneKit | iOS 18 (非推奨予定) | `SCNParticleSystem` (Tab 2) |
| Metal | iOS 18+ | GPU コンピュート・レンダー (Tab 3) |
| MetalKit | iOS 18+ | `MTKView` フレームループ (Tab 3) |
| CoreVideo | iOS 18+ | Metal テクスチャキャッシュ |
| SwiftUI | iOS 18+ | UI フレームワーク |

---

## ライセンス

MIT License — 実験プロジェクトにつき自由に改変・利用可能。
