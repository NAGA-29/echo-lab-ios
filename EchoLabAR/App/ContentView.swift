import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            RealityKitParticleView()
                .tabItem {
                    Label("RealityKit", systemImage: "cube.transparent.fill")
                }
                .tag(0)

            SceneKitParticleView()
                .tabItem {
                    Label("SceneKit", systemImage: "sparkles")
                }
                .tag(1)

            MetalParticleView()
                .tabItem {
                    Label("Metal GPU", systemImage: "cpu.fill")
                }
                .tag(2)
        }
        .ignoresSafeArea()
    }
}
