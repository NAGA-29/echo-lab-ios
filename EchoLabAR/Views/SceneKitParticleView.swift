import SwiftUI
import SceneKit
import ARKit

// MARK: - SceneKit Tab
// ARSCNView + SCNParticleSystem を使ったダイヤモンドパーティクル
// ノードベースの従来型アプローチ (WWDC25 でソフト非推奨が発表済み)

struct SceneKitParticleView: View {
    let isActive: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            SceneKitARContainer(isActive: isActive)
                .edgesIgnoringSafeArea(.all)

            VStack(spacing: 4) {
                Text("SceneKit — SCNParticleSystem")
                    .font(.caption.bold())
                Text("ARSCNView / ノードベース / カスタムダイヤ画像")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("⚠️ WWDC25 にてソフト非推奨が発表")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
            .padding(10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding(.bottom, 80)
        }
    }
}

// MARK: - UIViewRepresentable

struct SceneKitARContainer: UIViewRepresentable {
    let isActive: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ARSCNView {
        let sceneView = ARSCNView(frame: .zero)
        sceneView.delegate = context.coordinator
        sceneView.autoenablesDefaultLighting = true
        sceneView.automaticallyUpdatesLighting = true
        sceneView.session.run(makeARConfig())
        setupDiamondParticles(in: sceneView)
        return sceneView
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        if isActive {
            uiView.session.run(makeARConfig())
        } else {
            uiView.session.pause()
        }
    }

    private func makeARConfig() -> ARWorldTrackingConfiguration {
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal]
        config.environmentTexturing = .automatic
        return config
    }

    // MARK: - Particle Setup

    private func setupDiamondParticles(in sceneView: ARSCNView) {
        // カメラノードを取得してパーティクルシステムを子に追加
        guard let cameraNode = sceneView.pointOfView else {
            // セッション開始前なので少し遅延して再試行
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                setupDiamondParticles(in: sceneView)
            }
            return
        }

        // カメラ前方に親ノードを配置 (0.8m)
        let pivotNode = SCNNode()
        pivotNode.position = SCNVector3(0, 0, -0.8)
        cameraNode.addChildNode(pivotNode)

        // 複数のエミッター配置
        let positions: [(SCNVector3, [UIColor])] = [
            (SCNVector3( 0.00,  0.00,  0.00), [.white, UIColor(red: 0.9, green: 0.95, blue: 1, alpha: 1)]),
            (SCNVector3(-0.20,  0.08, -0.05), [UIColor(red: 0.7, green: 0.92, blue: 1, alpha: 1), .white]),
            (SCNVector3( 0.20,  0.08, -0.05), [UIColor(red: 1, green: 0.88, blue: 0.35, alpha: 1), UIColor(red: 1, green: 0.95, blue: 0.6, alpha: 1)]),
            (SCNVector3(-0.10, -0.12, -0.10), [UIColor(red: 1, green: 0.75, blue: 0.78, alpha: 1), .white]),
            (SCNVector3( 0.10, -0.12, -0.10), [UIColor(red: 0.85, green: 0.7, blue: 1, alpha: 1), UIColor(red: 0.95, green: 0.9, blue: 1, alpha: 1)]),
        ]

        for (pos, colors) in positions {
            let node = SCNNode()
            node.position = pos
            node.addParticleSystem(makeDiamondParticleSystem(colors: colors))
            pivotNode.addChildNode(node)
        }

        // ゆっくり回転させて動きを演出
        let rotate = SCNAction.repeatForever(
            SCNAction.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 20)
        )
        pivotNode.runAction(rotate)
    }

    private func makeDiamondParticleSystem(colors: [UIColor]) -> SCNParticleSystem {
        let ps = SCNParticleSystem()

        // ダイヤモンド形状の画像を動的生成
        ps.particleImage = makeDiamondImage(size: 64, colors: colors)

        // 生成レート
        ps.birthRate = 1
        ps.emissionDuration = -1   // 無限に放出
        ps.loops = true

        // ライフスパン
        ps.particleLifeSpan = 3.0
        ps.particleLifeSpanVariation = 1.0

        // サイズ (AR空間単位 = メートル相当)
        ps.particleSize = 0.012
        ps.particleSizeVariation = 0.008

        // カラー
        ps.particleColor = colors.first ?? .white
        ps.particleColorVariation = SCNVector4(0.1, 0.1, 0.1, 0.0)

        // 速度: ゆっくり浮遊
        ps.particleVelocity = 0.025
        ps.particleVelocityVariation = 0.015

        // 全方向に放出
        ps.spreadingAngle = 180
        ps.emitterShape = SCNSphere(radius: 0.08)

        // 重力なし・わずかに上昇
        ps.isAffectedByGravity = false
        ps.acceleration = SCNVector3(0, 0.01, 0)

        // アルファ (フェードイン・フェードアウト)
        ps.particleAngularVelocity = 45   // 度/秒でゆっくり回転

        // 加算合成でキラキラ感
        ps.blendMode = .additive

        // 輝き感: 白い発光
        ps.particleIntensity = 1.0
        ps.fresnelExponent = 1.5

        return ps
    }

    // MARK: - Diamond Image Generator

    /// コード上でダイヤモンド形状の UIImage を生成
    private func makeDiamondImage(size: CGFloat, colors: [UIColor]) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            let context = ctx.cgContext
            let s = size
            let cx = s / 2
            let cy = s / 2
            let pad: CGFloat = 3

            // ダイヤモンド (菱形) パス
            context.beginPath()
            context.move(to: CGPoint(x: cx, y: pad))               // top
            context.addLine(to: CGPoint(x: s - pad, y: cy))        // right
            context.addLine(to: CGPoint(x: cx, y: s - pad))        // bottom
            context.addLine(to: CGPoint(x: pad, y: cy))            // left
            context.closePath()

            // グラデーション塗り
            context.clip()

            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let gradientColors = colors.map(\.cgColor) as CFArray
            let locations: [CGFloat] = colors.count == 2 ? [0, 1] : [0, 0.5, 1]
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradientColors, locations: locations) {
                context.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: pad, y: pad),
                    end: CGPoint(x: s - pad, y: s - pad),
                    options: []
                )
            }

            // スペキュラハイライト (左上の白い点)
            context.resetClip()
            context.beginPath()
            context.move(to: CGPoint(x: cx, y: pad))
            context.addLine(to: CGPoint(x: s - pad, y: cy))
            context.addLine(to: CGPoint(x: cx, y: s - pad))
            context.addLine(to: CGPoint(x: pad, y: cy))
            context.closePath()
            context.clip()

            let highlightCenter = CGPoint(x: cx * 0.6, y: cy * 0.5)
            let highlight = CGGradient(
                colorsSpace: colorSpace,
                colors: [UIColor.white.withAlphaComponent(0.8).cgColor,
                         UIColor.white.withAlphaComponent(0.0).cgColor] as CFArray,
                locations: [0, 1]
            )!
            context.drawRadialGradient(
                highlight,
                startCenter: highlightCenter, startRadius: 0,
                endCenter: highlightCenter, endRadius: s * 0.3,
                options: []
            )
        }
    }

    // MARK: - Coordinator

    class Coordinator: NSObject, ARSCNViewDelegate {
        func renderer(_ renderer: SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) {}
    }
}
