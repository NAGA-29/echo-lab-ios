# Metal GPU — カスタムコンピュートシェーダー詳細

## 概要

Metal は Apple のローレベル GPU API です。本実装では以下の構成で 500 個のダイヤモンドパーティクルを実現しています。

```
ARSCNView (カメラ背景)
    ↕ 同じ画面に重ねる
MTKView (透明オーバーレイ)
    ├── Compute Pass: updateParticles カーネル (GPU 並列)
    └── Render Pass:  particleVertex / particleFragment
```

---

## アーキテクチャ

### 描画レイヤー構成

```swift
// UIView コンテナ
let container = UIView()

// 背景: ARSCNView でカメラ映像を描画
let arSCNView = ARSCNView()
container.addSubview(arSCNView)

// 前面: MTKView (透明) でパーティクルを描画
let metalView = MTKView()
metalView.isOpaque = false
metalView.backgroundColor = .clear
container.addSubview(metalView)
```

### データフロー

```
[ARSession] ─ projectionMatrix ──→ [ParticleUniforms buffer]
                                          │
[Particle buffer] ←── GPU更新 ←── [updateParticles kernel]
       │
       └──→ [particleVertex] ──→ [particleFragment] ──→ [MTKView]
```

---

## Particle 構造体

Swift 側と Metal 側で **完全に同じメモリレイアウト** を保つ必要があります。

### Swift (`MetalParticleRenderer.swift`)

```swift
struct Particle {
    var position:      SIMD3<Float>   // 12 bytes
    var _pad0:         Float = 0      //  4 bytes
    var velocity:      SIMD3<Float>   // 12 bytes
    var _pad1:         Float = 0      //  4 bytes
    var color:         SIMD4<Float>   // 16 bytes
    var life:          Float          //  4 bytes
    var age:           Float          //  4 bytes
    var size:          Float          //  4 bytes
    var rotation:      Float          //  4 bytes
    var rotationSpeed: Float          //  4 bytes
    var _pad2:         SIMD3<Float>   // 12 bytes (alignment)
}
// 合計: 80 bytes
```

### Metal (`DiamondParticles.metal`)

```metal
struct Particle {
    float3 position;       // 12 bytes
    float  _pad0;          //  4 bytes
    float3 velocity;       // 12 bytes
    float  _pad1;          //  4 bytes
    float4 color;          // 16 bytes
    float  life;           //  4 bytes
    float  age;            //  4 bytes
    float  size;           //  4 bytes
    float  rotation;       //  4 bytes
    float  rotationSpeed;  //  4 bytes
    float3 _pad2;          // 12 bytes
};
// 合計: 80 bytes ✓
```

---

## コンピュートシェーダー: `updateParticles`

各スレッドが 1 パーティクルを担当し、GPU 上で並列に物理更新します。

```metal
kernel void updateParticles(
    device Particle*           particles [[ buffer(0) ]],
    constant ParticleUniforms& uniforms  [[ buffer(1) ]],
    uint                       gid       [[ thread_position_in_grid ]])
{
    if (gid >= uniforms.particleCount) return;
    device Particle& p = particles[gid];

    p.age += uniforms.deltaTime;

    if (p.age >= p.life) {
        // リスポーン (乱数生成で再配置)
        respawn(p, gid, uniforms.time);
        return;
    }

    // 物理更新
    p.position += p.velocity * uniforms.deltaTime;
    p.rotation += p.rotationSpeed * uniforms.deltaTime;

    // フェードイン/アウト
    float t = p.age / p.life;
    p.color.a = t < 0.15 ? t / 0.15 : (t > 0.75 ? (1.0 - t) / 0.25 : 1.0);

    // キラキラ輝きオシレーション
    float sparkle = 0.65 + 0.35 * sin(uniforms.time * 7.3 + float(gid) * 1.618);
    p.color.rgb = p.color.rgb * sparkle;
}
```

### スレッドグループサイズの決定

```swift
let tgSize  = MTLSize(
    width: min(pipeline.maxTotalThreadsPerThreadgroup, 128),
    height: 1, depth: 1
)
let tgCount = MTLSize(
    width: (particleCount + tgSize.width - 1) / tgSize.width,
    height: 1, depth: 1
)
encoder.dispatchThreadgroups(tgCount, threadsPerThreadgroup: tgSize)
```

---

## 頂点シェーダー: `particleVertex`

各パーティクルをポイントスプライトとして投影します。

```metal
vertex VertexOut particleVertex(
    device const Particle*         particles [[ buffer(0) ]],
    constant     ParticleUniforms& uniforms  [[ buffer(1) ]],
    uint                           vid       [[ vertex_id ]])
{
    const Particle p = particles[vid];

    // カメラ空間 → クリップ空間 (ビュー行列は不要: 既にカメラ相対)
    float4 clipPos = uniforms.projectionMatrix * float4(p.position, 1.0);

    VertexOut out;
    out.position  = clipPos;
    out.color     = p.color;
    out.rotation  = p.rotation;

    // 距離補正サイズ
    float depth   = max(-p.position.z, 0.01);
    out.pointSize = clamp(p.size / depth, 3.0, 60.0);
    return out;
}
```

**なぜビュー行列が不要か:**
パーティクルの `position` は既に「カメラ相対座標」(カメラ空間) で管理しているため、
ARKit の `viewMatrix` による変換をスキップできます。
これにより座標変換のオーバーヘッドを削減しています。

---

## フラグメントシェーダー: `particleFragment`

ポイントスプライト座標をもとにダイヤモンド形状を描画します。

```metal
fragment float4 particleFragment(
    VertexOut in         [[ stage_in ]],
    float2    pointCoord [[ point_coord ]])  // 0..1 のポイント内座標
{
    float2 uv = pointCoord * 2.0 - 1.0;  // -1..1 に変換

    // 回転適用
    float c = cos(in.rotation), s = sin(in.rotation);
    float2 ruv = float2(c*uv.x - s*uv.y, s*uv.x + c*uv.y);

    // ダイヤモンド判定: |x| + |y| <= 1 (L1 ノルム)
    float diamond = abs(ruv.x) + abs(ruv.y);
    if (diamond > 1.0) discard_fragment();

    float glow = 1.0 - diamond;

    // スペキュラハイライト
    float spec = pow(max(0.0, dot(normalize(ruv), float2(0.4, -0.6))), 5.0) * 0.9;

    // 十字スパークル (カットフェイスのエッジ)
    float cross = max(
        1.0 - smoothstep(0.0, 0.08, abs(ruv.y)),
        1.0 - smoothstep(0.0, 0.08, abs(ruv.x))
    ) * glow * 0.5;

    float4 col;
    col.rgb = in.color.rgb * pow(glow, 1.8) + spec + cross;
    col.a   = in.color.a * clamp(glow * 1.4, 0.0, 1.0);
    return col;
}
```

---

## レンダーパイプライン: 加算合成設定

```swift
let att = rpDesc.colorAttachments[0]!
att.isBlendingEnabled           = true
att.sourceRGBBlendFactor        = .sourceAlpha
att.destinationRGBBlendFactor   = .one            // 加算合成
att.sourceAlphaBlendFactor      = .one
att.destinationAlphaBlendFactor = .oneMinusSourceAlpha
```

`destinationRGBBlendFactor = .one` が加算合成のキモです。
パーティクルが重なるほど明るくなり、キラキラした輝きを表現できます。

---

## パフォーマンス特性

| 項目 | 値 |
|---|---|
| パーティクル数 | 500 |
| GPU 更新スレッド | 128/スレッドグループ |
| バッファ方式 | `.storageModeShared` (CPU/GPU 共有メモリ) |
| フレームレート目標 | 60 fps |
| 描画プリミティブ | `MTLPrimitiveType.point` (ポイントスプライト) |

パーティクル数を増やす場合は `particleCount` を変更するだけです (推奨上限: デバイスによるが 2000 程度まで)。

---

## 乱数生成 (GPU 上)

シミュレーターや CPU 上の乱数は使えないため、GPU 上で疑似乱数を生成します。

```metal
float hash(uint n) {
    n = (n << 13u) ^ n;
    n = n * (n * n * 15731u + 789221u) + 1376312589u;
    return float(n & 0x7fffffffu) / float(0x7fffffff);
}
```

このハッシュ関数は `n` が異なれば見た目にランダムな 0..1 の値を返します。
`gid` (スレッドID) と `time` を組み合わせることでリスポーン時に毎回異なる位置・速度を生成しています。

---

## 参考リンク

- [Metal Overview - Apple Developer](https://developer.apple.com/metal/)
- [Metal Shading Language Specification](https://developer.apple.com/metal/Metal-Shading-Language-Specification.pdf)
- [MTKView | Apple Developer Documentation](https://developer.apple.com/documentation/metalkit/mtkview)
- [Metal Performance Shaders](https://developer.apple.com/documentation/metalperformanceshaders)
