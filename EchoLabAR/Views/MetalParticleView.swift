import SwiftUI
import MetalKit
import ARKit
import SceneKit

// MARK: - Metal GPU Tab
// カスタム Metal コンピュートシェーダーで500個のダイヤをGPU並列更新
// ARSCNView (カメラ背景) + 透明な MTKView オーバーレイ構成

struct MetalParticleView: View {
    let isActive: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            MetalARContainer(isActive: isActive)
                .edgesIgnoringSafeArea(.all)

            VStack(spacing: 4) {
                Text("Metal GPU — カスタム コンピュートシェーダー")
                    .font(.caption.bold())
                Text("500パーティクル / GPU並列計算 / ポイントスプライト")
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

struct MetalARContainer: UIViewRepresentable {
    let isActive: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .black

        // 1️⃣ ARSCNView — カメラ映像を背景として描画 (SceneKit ノードなし)
        let arView = ARSCNView(frame: .zero)
        arView.translatesAutoresizingMaskIntoConstraints = false
        arView.autoenablesDefaultLighting = false
        arView.scene = SCNScene()
        arView.session.run(ARWorldTrackingConfiguration())
        context.coordinator.arView = arView

        container.addSubview(arView)
        NSLayoutConstraint.activate([
            arView.topAnchor.constraint(equalTo: container.topAnchor),
            arView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            arView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            arView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])

        // 2️⃣ MTKView — 透明なオーバーレイとして Metal パーティクルを描画
        guard let device = MTLCreateSystemDefaultDevice() else { return container }

        let metalView = MTKView(frame: .zero, device: device)
        metalView.translatesAutoresizingMaskIntoConstraints = false
        metalView.isOpaque = false
        metalView.backgroundColor = .clear
        metalView.colorPixelFormat = .bgra8Unorm
        metalView.framebufferOnly = false
        metalView.preferredFramesPerSecond = 60

        let renderer = MetalParticleRenderer(device: device, session: arView.session)
        metalView.delegate = renderer
        context.coordinator.renderer = renderer

        container.addSubview(metalView)
        NSLayoutConstraint.activate([
            metalView.topAnchor.constraint(equalTo: container.topAnchor),
            metalView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            metalView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            metalView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])

        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if isActive {
            context.coordinator.arView?.session.run(ARWorldTrackingConfiguration())
        } else {
            context.coordinator.arView?.session.pause()
        }
    }

    class Coordinator: NSObject {
        var renderer: MetalParticleRenderer?
        var arView: ARSCNView?
    }
}
