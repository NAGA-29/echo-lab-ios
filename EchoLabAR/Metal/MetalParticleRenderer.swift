import Metal
import MetalKit
import ARKit
import simd

// MARK: - GPU パーティクルレンダラー
// Metal コンピュートシェーダーで 500 パーティクルを毎フレーム GPU 並列更新し、
// MTKView (透明) にポイントスプライトとして描画する。

final class MetalParticleRenderer: NSObject, MTKViewDelegate {

    // MARK: - Particle データ構造 (Metal シェーダーと一致させること)

    struct Particle {
        var position: SIMD3<Float>
        var _pad0: Float = 0
        var velocity: SIMD3<Float>
        var _pad1: Float = 0
        var color: SIMD4<Float>
        var life: Float
        var age: Float
        var size: Float
        var rotation: Float
        var rotationSpeed: Float
        var _pad2: SIMD3<Float> = .zero
    }

    struct ParticleUniforms {
        var projectionMatrix: simd_float4x4
        var deltaTime: Float
        var time: Float
        var particleCount: UInt32
        var _pad: Float = 0
    }

    // MARK: - プロパティ

    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let session: ARSession

    private var renderPipelineState: MTLRenderPipelineState?
    private var computePipelineState: MTLComputePipelineState?

    private var particleBuffer: MTLBuffer?
    private var uniformsBuffer: MTLBuffer?

    private let particleCount = 500
    private var time: Float = 0
    private var lastDrawableSize: CGSize = .zero

    // MARK: - 初期化

    init(device: MTLDevice, session: ARSession) {
        self.device = device
        self.session = session
        self.commandQueue = device.makeCommandQueue()!
        super.init()
        buildPipelines()
        initParticles()
    }

    // MARK: - Metal パイプライン構築

    private func buildPipelines() {
        guard let library = device.makeDefaultLibrary() else {
            print("[MetalRenderer] ⚠️ Default library not found")
            return
        }

        // --- レンダーパイプライン (頂点 + フラグメント) ---
        let rpDesc = MTLRenderPipelineDescriptor()
        rpDesc.vertexFunction   = library.makeFunction(name: "particleVertex")
        rpDesc.fragmentFunction = library.makeFunction(name: "particleFragment")
        rpDesc.colorAttachments[0].pixelFormat = .bgra8Unorm

        // 加算合成: キラキラのHDR的な輝きを表現
        let att = rpDesc.colorAttachments[0]!
        att.isBlendingEnabled           = true
        att.sourceRGBBlendFactor        = .sourceAlpha
        att.destinationRGBBlendFactor   = .one           // 加算合成
        att.sourceAlphaBlendFactor      = .one
        att.destinationAlphaBlendFactor = .oneMinusSourceAlpha

        renderPipelineState = try? device.makeRenderPipelineState(descriptor: rpDesc)

        // --- コンピュートパイプライン (パーティクル更新) ---
        if let updateFn = library.makeFunction(name: "updateParticles") {
            computePipelineState = try? device.makeComputePipelineState(function: updateFn)
        }
    }

    // MARK: - パーティクル初期化

    private func initParticles() {
        let bufLen = particleCount * MemoryLayout<Particle>.stride
        particleBuffer = device.makeBuffer(length: bufLen, options: .storageModeShared)
        uniformsBuffer = device.makeBuffer(length: MemoryLayout<ParticleUniforms>.stride, options: .storageModeShared)

        guard let buf = particleBuffer else { return }
        let ptr = buf.contents().bindMemory(to: Particle.self, capacity: particleCount)

        for i in 0..<particleCount {
            // 時間をずらして最初からバラバラに見せる
            let ageFrac = Float(i) / Float(particleCount)
            let life    = 2.5 + Float.random(in: 0...2)

            ptr[i] = Particle(
                position:      randomCameraSpacePosition(index: i),
                velocity:      SIMD3<Float>(
                    Float.random(in: -0.006...0.006),
                    Float.random(in: 0.008...0.022),
                    Float.random(in: -0.003...0.003)
                ),
                color:         diamondColor(index: i),
                life:          life,
                age:           ageFrac * life,   // 最初から散らばった状態
                size:          Float.random(in: 8...22),
                rotation:      Float.random(in: 0...(.pi * 2)),
                rotationSpeed: Float.random(in: -2...2)
            )
        }
    }

    private func randomCameraSpacePosition(index: Int) -> SIMD3<Float> {
        let angle  = Float(index) * 2.399963229  // 黄金角 (rad)
        let radius = Float(index % 100) / 100.0 * 0.3 + 0.02
        return SIMD3<Float>(
            cos(angle) * radius,
            sin(angle) * radius * 0.5,
            -Float.random(in: 0.4...1.2)
        )
    }

    private func diamondColor(index: Int) -> SIMD4<Float> {
        switch index % 5 {
        case 0:  return SIMD4<Float>(1.00, 1.00, 1.00, 1.0) // ホワイト
        case 1:  return SIMD4<Float>(0.70, 0.92, 1.00, 1.0) // アイスブルー
        case 2:  return SIMD4<Float>(1.00, 0.88, 0.35, 1.0) // ゴールド
        case 3:  return SIMD4<Float>(1.00, 0.75, 0.78, 1.0) // ローズゴールド
        default: return SIMD4<Float>(0.85, 0.70, 1.00, 1.0) // ラベンダー
        }
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        lastDrawableSize = size
    }

    func draw(in view: MTKView) {
        let dt: Float = 1.0 / Float(view.preferredFramesPerSecond > 0 ? view.preferredFramesPerSecond : 60)
        time += dt

        updateUniforms(dt: dt, viewportSize: view.drawableSize)

        guard
            let cb  = commandQueue.makeCommandBuffer(),
            let rpd = view.currentRenderPassDescriptor,
            let drawable = view.currentDrawable
        else { return }

        // MTKView は透明なので背景をクリアしない (透過)
        rpd.colorAttachments[0].loadAction  = .clear
        rpd.colorAttachments[0].clearColor  = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        rpd.colorAttachments[0].storeAction = .store

        // 1. GPU でパーティクル物理更新
        updateParticlesOnGPU(commandBuffer: cb)

        // 2. パーティクルをレンダリング
        renderParticles(commandBuffer: cb, renderPassDescriptor: rpd)

        cb.present(drawable)
        cb.commit()
    }

    // MARK: - GPU 更新 (コンピュートシェーダー)

    private func updateParticlesOnGPU(commandBuffer: MTLCommandBuffer) {
        guard
            let pipeline = computePipelineState,
            let pBuf = particleBuffer,
            let uBuf = uniformsBuffer,
            let enc  = commandBuffer.makeComputeCommandEncoder()
        else { return }

        enc.setComputePipelineState(pipeline)
        enc.setBuffer(pBuf, offset: 0, index: 0)
        enc.setBuffer(uBuf, offset: 0, index: 1)

        let tgSize    = MTLSize(width: min(pipeline.maxTotalThreadsPerThreadgroup, 128), height: 1, depth: 1)
        let tgCount   = MTLSize(width: (particleCount + tgSize.width - 1) / tgSize.width, height: 1, depth: 1)
        enc.dispatchThreadgroups(tgCount, threadsPerThreadgroup: tgSize)
        enc.endEncoding()
    }

    // MARK: - レンダリング (ポイントスプライト)

    private func renderParticles(commandBuffer: MTLCommandBuffer, renderPassDescriptor: MTLRenderPassDescriptor) {
        guard
            let pipeline = renderPipelineState,
            let pBuf = particleBuffer,
            let uBuf = uniformsBuffer,
            let enc  = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)
        else { return }

        enc.setRenderPipelineState(pipeline)
        enc.setVertexBuffer(pBuf, offset: 0, index: 0)
        enc.setVertexBuffer(uBuf, offset: 0, index: 1)
        enc.drawPrimitives(type: .point, vertexStart: 0, vertexCount: particleCount)
        enc.endEncoding()
    }

    // MARK: - ユニフォーム更新

    private func updateUniforms(dt: Float, viewportSize: CGSize) {
        guard let uBuf = uniformsBuffer else { return }

        // ARKit カメラから投影行列を取得
        var projMatrix = simd_float4x4(1)
        if let frame = session.currentFrame {
            projMatrix = frame.camera.projectionMatrix(
                for: .portrait,
                viewportSize: viewportSize,
                zNear: 0.001,
                zFar: 100
            )
        }

        var uniforms = ParticleUniforms(
            projectionMatrix: projMatrix,
            deltaTime: dt,
            time: time,
            particleCount: UInt32(particleCount)
        )

        withUnsafeBytes(of: &uniforms) { src in
            uBuf.contents().copyMemory(from: src.baseAddress!, byteCount: src.count)
        }
    }
}
