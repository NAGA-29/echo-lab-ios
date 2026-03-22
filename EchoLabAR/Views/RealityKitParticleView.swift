import SwiftUI
import RealityKit
import ARKit

// MARK: - RealityKit Tab
// iOS 18+ ParticleEmitterComponent を使ったダイヤモンドパーティクル
// ECS (Entity Component System) アーキテクチャによる最新のアプローチ

struct RealityKitParticleView: View {
    let isActive: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            RealityKitARContainer(isActive: isActive)
                .edgesIgnoringSafeArea(.all)

            VStack(spacing: 4) {
                Text("RealityKit — ParticleEmitterComponent")
                    .font(.caption.bold())
                Text("iOS 18+ / ECS アーキテクチャ / 5 エミッター")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding(.bottom, 80)
        }
    }
}

// MARK: - UIViewRepresentable

struct RealityKitARContainer: UIViewRepresentable {
    let isActive: Bool

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        arView.session.run(makeARConfig())
        setupDiamondParticles(in: arView)
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        if isActive {
            uiView.session.run(makeARConfig())
        } else {
            uiView.session.pause()
        }
    }

    private func makeARConfig() -> ARWorldTrackingConfiguration {
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        config.environmentTexturing = .automatic
        return config
    }

    // MARK: - Diamond Particle Setup

    private func setupDiamondParticles(in arView: ARView) {
        // カメラアンカー: 常にカメラ前方に追従
        let cameraAnchor = AnchorEntity(.camera)
        arView.scene.addAnchor(cameraAnchor)

        // ひし形: ARセッション確立後にワールド空間のカメラ前方に配置
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak arView] in
            guard let arView,
                  let frame = arView.session.currentFrame,
                  let diamond = RealityKitARContainer.makeDiamondMesh() else { return }
            let c       = frame.camera.transform
            let forward = -SIMD3<Float>(c.columns.2.x, c.columns.2.y, c.columns.2.z)
            let pos     =  SIMD3<Float>(c.columns.3.x, c.columns.3.y, c.columns.3.z)
            let anchor  = AnchorEntity(world: pos + forward * 0.8)
            anchor.addChild(diamond)
            arView.scene.addAnchor(anchor)
        }

        // 5つのエミッターを弧状に配置 (カメラから約0.7〜1.0m前方)
        let configs: [(pos: SIMD3<Float>, color: DiamondColorScheme)] = [
            ([ 0.00,  0.00, -0.80], .white),
            ([-0.25,  0.10, -0.75], .iceBlue),
            ([ 0.25,  0.10, -0.75], .gold),
            ([-0.15, -0.15, -0.90], .roseGold),
            ([ 0.15, -0.15, -0.90], .rainbow),
        ]

        for config in configs {
            let emitterEntity = makeDiamondEmitter(scheme: config.color)
            emitterEntity.position = config.pos
            cameraAnchor.addChild(emitterEntity)
        }
    }

    private func makeDiamondEmitter(scheme: DiamondColorScheme) -> Entity {
        let entity = Entity()

        var particles = ParticleEmitterComponent()

        // 放出形状: 球体から全方向に放出
        particles.emitterShape = .sphere
        particles.emitterShapeSize = [0.08, 0.08, 0.08]

        // パーティクル生成設定
        particles.mainEmitter.birthRate = 15
        particles.mainEmitter.lifeSpan = 2.5
        particles.mainEmitter.lifeSpanVariation = 1.0

        // サイズ: ダイヤモンドらしい見た目 (1〜2cm)
        particles.mainEmitter.size = 0.012
        particles.mainEmitter.sizeVariation = 0.008

        // 色設定
        particles.mainEmitter.color = scheme.particleColor

        // 速度: ゆったりと浮遊
        particles.speed = 0.025
        particles.speedVariation = 0.015

        // 全方向に広がる
        particles.mainEmitter.spreadingAngle = .pi

        // 重力オフセット (ゆっくり上昇)
        particles.mainEmitter.acceleration = [0, 0.01, 0]

        // 回転でキラキラ感
        particles.particlesInheritTransform = false

        entity.components[ParticleEmitterComponent.self] = particles
        return entity
    }

    // MARK: - Diamond Object

    private static func makeDiamondMesh() -> ModelEntity? {
        let w: Float = 0.12
        let h: Float = 0.18

        var desc = MeshDescriptor(name: "rhombus")
        desc.positions = MeshBuffer([
            SIMD3<Float>( 0,  h, 0),   // 0 top
            SIMD3<Float>( w,  0, 0),   // 1 right
            SIMD3<Float>( 0, -h, 0),   // 2 bottom
            SIMD3<Float>(-w,  0, 0),   // 3 left
        ])
        desc.normals = MeshBuffer(Array(repeating: SIMD3<Float>(0, 0, 1), count: 4))
        // front + back の両面を描画
        desc.primitives = .triangles([0, 1, 2,  0, 2, 3,  0, 2, 1,  0, 3, 2])

        guard let mesh = try? MeshResource.generate(from: [desc]) else { return nil }

        var mat = UnlitMaterial()
        mat.color = .init(tint: UIColor(red: 0.75, green: 0.93, blue: 1.0, alpha: 1.0))
        mat.blending = .transparent(opacity: .init(floatLiteral: 0.55))

        return ModelEntity(mesh: mesh, materials: [mat])
    }
}

// MARK: - Color Schemes

enum DiamondColorScheme {
    case white, iceBlue, gold, roseGold, rainbow

    var particleColor: ParticleEmitterComponent.ParticleEmitter.ParticleColor {
        switch self {
        case .white:
            return .evolving(
                start: .single(UIColor(white: 1.0, alpha: 1.0)),
                end: .single(UIColor(white: 0.9, alpha: 0.0))
            )
        case .iceBlue:
            return .evolving(
                start: .single(UIColor(red: 0.7, green: 0.92, blue: 1.0, alpha: 1.0)),
                end: .single(UIColor(red: 0.5, green: 0.8, blue: 1.0, alpha: 0.0))
            )
        case .gold:
            return .evolving(
                start: .single(UIColor(red: 1.0, green: 0.88, blue: 0.35, alpha: 1.0)),
                end: .single(UIColor(red: 1.0, green: 0.7, blue: 0.1, alpha: 0.0))
            )
        case .roseGold:
            return .evolving(
                start: .single(UIColor(red: 1.0, green: 0.75, blue: 0.78, alpha: 1.0)),
                end: .single(UIColor(red: 1.0, green: 0.6, blue: 0.6, alpha: 0.0))
            )
        case .rainbow:
            // 水色→金色へと変化
            return .evolving(
                start: .single(UIColor(red: 0.9, green: 0.95, blue: 1.0, alpha: 1.0)),
                end: .single(UIColor(red: 1.0, green: 0.88, blue: 0.35, alpha: 1.0))
            )
        }
    }
}
