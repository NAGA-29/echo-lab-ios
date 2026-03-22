#include <metal_stdlib>
using namespace metal;

// ============================================================
// データ構造
// ============================================================

struct Particle {
    float3 position;       // カメラ空間座標 (x, y, z)
    float  _pad0;
    float3 velocity;       // 速度 m/frame
    float  _pad1;
    float4 color;          // RGBA
    float  life;           // ライフ秒
    float  age;            // 現在の年齢秒
    float  size;           // スクリーンサイズ係数
    float  rotation;       // 回転 (rad)
    float  rotationSpeed;  // 回転速度 (rad/s)
    float3 _pad2;
};

struct ParticleUniforms {
    float4x4 projectionMatrix;
    float4x4 viewMatrix;       // ワールド空間 → カメラ空間
    float4x4 cameraTransform;  // カメラ空間 → ワールド空間
    float     deltaTime;
    float     time;
    uint      particleCount;
    float     _pad;
};

// ============================================================
// コンピュートシェーダー: パーティクル物理更新 (GPU 並列)
// ============================================================

// 高品質な疑似乱数 (Halton sequence ベース)
float hash(uint n) {
    n = (n << 13u) ^ n;
    n = n * (n * n * 15731u + 789221u) + 1376312589u;
    return float(n & 0x7fffffffu) / float(0x7fffffff);
}

float3 randomDirection(uint seed, float time) {
    float a = hash(seed * 7919u + uint(time * 100)) * 6.28318530718;
    float b = hash(seed * 6271u + uint(time * 137)) * 3.14159265359;
    return float3(sin(b) * cos(a), sin(b) * sin(a), cos(b));
}

float4 diamondColor(uint index) {
    uint t = index % 5u;
    if (t == 0u) return float4(1.00, 1.00, 1.00, 1.0); // ホワイト
    if (t == 1u) return float4(0.70, 0.92, 1.00, 1.0); // アイスブルー
    if (t == 2u) return float4(1.00, 0.88, 0.35, 1.0); // ゴールド
    if (t == 3u) return float4(1.00, 0.75, 0.78, 1.0); // ローズゴールド
               return float4(0.85, 0.70, 1.00, 1.0); // ラベンダー
}

kernel void updateParticles(
    device Particle*            particles  [[ buffer(0) ]],
    constant ParticleUniforms&  uniforms   [[ buffer(1) ]],
    uint                        gid        [[ thread_position_in_grid ]])
{
    if (gid >= uniforms.particleCount) return;

    device Particle& p = particles[gid];

    p.age += uniforms.deltaTime;

    // ライフ終了 → リスポーン
    if (p.age >= p.life) {
        uint  useed = uint(gid * 2654435761u + uint(uniforms.time * 1000));

        // カメラ前方にカメラ相対座標でスポーン位置を決める
        float3 dir = randomDirection(useed, uniforms.time);
        float  r   = 0.05f + hash(useed * 3u) * 0.25f;
        float3 camRelPos = float3(dir.x * r, dir.y * r * 0.6f, -0.4f - hash(useed * 5u) * 0.8f);

        // カメラ空間 → ワールド空間に変換して粒子をワールド座標で保持
        float4 worldPos4 = uniforms.cameraTransform * float4(camRelPos, 1.0f);
        p.position = worldPos4.xyz;

        // ゆっくり上方向へ漂う速度
        p.velocity = float3(
            (hash(useed * 11u) - 0.5f) * 0.008f,
             0.01f + hash(useed * 13u) * 0.015f,
            (hash(useed * 17u) - 0.5f) * 0.004f
        );

        p.color         = diamondColor(gid);
        p.life          = 2.5f + hash(useed * 7u) * 2.0f;
        p.age           = 0.0f;
        p.size          = 8.0f + hash(useed * 19u) * 14.0f;  // px
        p.rotation      = hash(useed * 23u) * 6.2831853f;
        p.rotationSpeed = (hash(useed * 29u) - 0.5f) * 3.0f;
        return;
    }

    // 物理更新
    p.position += p.velocity * uniforms.deltaTime;
    p.rotation += p.rotationSpeed * uniforms.deltaTime;

    // ライフ比率 (0→1)
    float t = p.age / p.life;

    // フェードイン / フェードアウト
    float alpha = t < 0.15f ? t / 0.15f : (t > 0.75f ? (1.0f - t) / 0.25f : 1.0f);

    // キラキラ輝きオシレーション
    float sparkle = 0.65f + 0.35f * sin(uniforms.time * 7.3f + float(gid) * 1.618f);

    p.color.a   = alpha;
    p.color.rgb = p.color.rgb * sparkle;
}

// ============================================================
// 頂点シェーダー: ポイントスプライトとして各パーティクルを投影
// ============================================================

struct VertexOut {
    float4 position  [[ position ]];
    float4 color;
    float  pointSize [[ point_size ]];
    float  rotation;
};

vertex VertexOut particleVertex(
    device const Particle*          particles [[ buffer(0) ]],
    constant     ParticleUniforms&  uniforms  [[ buffer(1) ]],
    uint                            vid       [[ vertex_id ]])
{
    const Particle p = particles[vid];

    // ワールド空間 → カメラ空間 → クリップ空間
    float4 cameraPos = uniforms.viewMatrix * float4(p.position, 1.0f);
    float4 clipPos   = uniforms.projectionMatrix * cameraPos;

    VertexOut out;
    out.position  = clipPos;
    out.color     = p.color;
    out.rotation  = p.rotation;

    // カメラ空間での深度でサイズ調整
    float depth   = max(-cameraPos.z, 0.01f);
    out.pointSize = clamp(p.size / depth, 3.0f, 60.0f);

    return out;
}

// ============================================================
// フラグメントシェーダー: ダイヤモンド (菱形) 形状 + スペキュラ
// ============================================================

fragment float4 particleFragment(
    VertexOut    in         [[ stage_in ]],
    float2       pointCoord [[ point_coord ]])
{
    // ポイント座標を -1..1 に変換
    float2 uv = pointCoord * 2.0f - 1.0f;

    // 回転適用
    float  c  = cos(in.rotation);
    float  s  = sin(in.rotation);
    float2 ruv = float2(c * uv.x - s * uv.y, s * uv.x + c * uv.y);

    // ダイヤモンド (菱形) 判定: |x| + |y| <= 1
    float diamond = abs(ruv.x) + abs(ruv.y);
    if (diamond > 1.0f) {
        discard_fragment();
    }

    // 内側グロー
    float glow      = 1.0f - diamond;
    float innerGlow = pow(glow, 1.8f);

    // スペキュラハイライト (左上から光が当たるイメージ)
    float2 lightDir = normalize(float2(0.4f, -0.6f));
    float  spec     = max(0.0f, dot(normalize(ruv + 0.001f), lightDir));
    spec = pow(spec, 5.0f) * 0.9f;

    // 十字スパークル (カットフェイスのエッジ表現)
    float crossH = 1.0f - smoothstep(0.0f, 0.08f, abs(ruv.y));
    float crossV = 1.0f - smoothstep(0.0f, 0.08f, abs(ruv.x));
    float cross  = max(crossH, crossV) * glow * 0.5f;

    float4 col;
    col.rgb = in.color.rgb * innerGlow + float3(spec) + float3(cross);
    col.a   = in.color.a * clamp(innerGlow * 1.4f, 0.0f, 1.0f);

    // 加算合成向けに alpha を強調
    col.rgb = min(col.rgb, float3(1.5f));  // HDR 的な輝き

    return col;
}

// ============================================================
// ひし形オブジェクト (静的・カメラ前方固定)
// ============================================================

struct DiamondObjectUniforms {
    float4x4 projectionMatrix;  // 64 bytes
    float4x4 viewMatrix;        // 64 bytes
    float4   color;             // 16 bytes
    float4   worldCenter;       // 16 bytes (xyz使用, w=pad)
    float    halfWidth;         //  4 bytes
    float    halfHeight;        //  4 bytes
    float2   _pad;              //  8 bytes
};

struct DiamondObjOut {
    float4 position [[ position ]];
    float2 uv;
    float4 color;
};

// 頂点シェーダー: 6頂点 (2三角形) をユニフォームだけで生成
vertex DiamondObjOut diamondObjVertex(
    uint                            vid      [[ vertex_id ]],
    constant DiamondObjectUniforms& uniforms [[ buffer(0) ]])
{
    // ひし形 UV: top, right, bottom, left
    float2 uvs[4]  = { float2(0, 1), float2(1, 0), float2(0, -1), float2(-1, 0) };
    uint   tris[6] = { 0, 1, 2,  0, 2, 3 };

    float2 uv = uvs[tris[vid]];

    // ワールド空間での頂点位置 (ひし形はXY平面に展開)
    float3 worldPos = uniforms.worldCenter.xyz
                    + float3(uv.x * uniforms.halfWidth,
                             uv.y * uniforms.halfHeight,
                             0.0f);

    // ワールド → カメラ → クリップ
    float4 camPos  = uniforms.viewMatrix * float4(worldPos, 1.0f);
    float4 clipPos = uniforms.projectionMatrix * camPos;

    DiamondObjOut out;
    out.position = clipPos;
    out.uv       = uv;
    out.color    = uniforms.color;
    return out;
}

// フラグメントシェーダー: 内側グロー + スペキュラ + 十字スパークル
fragment float4 diamondObjFragment(DiamondObjOut in [[ stage_in ]])
{
    float2 uv   = in.uv;
    float  dist = abs(uv.x) + abs(uv.y);

    // 境界をソフトにフェード
    float alpha     = smoothstep(1.0f, 0.88f, dist);
    float glow      = max(1.0f - dist, 0.0f);
    float innerGlow = pow(glow, 1.5f);

    // スペキュラハイライト
    float2 lightDir = normalize(float2(0.4f, -0.6f));
    float  spec     = pow(max(0.0f, dot(normalize(uv + 0.001f), lightDir)), 5.0f) * 0.9f;

    // 十字スパークル
    float crossH = 1.0f - smoothstep(0.0f, 0.06f, abs(uv.y));
    float crossV = 1.0f - smoothstep(0.0f, 0.06f, abs(uv.x));
    float cross  = max(crossH, crossV) * glow * 0.5f;

    float4 col;
    col.rgb = in.color.rgb * innerGlow + float3(spec) + float3(cross);
    col.a   = in.color.a * alpha * clamp(innerGlow * 1.4f, 0.0f, 1.0f);
    col.rgb = min(col.rgb, float3(1.5f));
    return col;
}
