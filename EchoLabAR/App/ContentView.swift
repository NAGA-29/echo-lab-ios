import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            RealityKitParticleView(isActive: selectedTab == 0)
                .tabItem {
                    Label("RealityKit", systemImage: "cube.transparent.fill")
                }
                .tag(0)

            SceneKitParticleView(isActive: selectedTab == 1)
                .tabItem {
                    Label("SceneKit", systemImage: "sparkles")
                }
                .tag(1)

            MetalParticleView(isActive: selectedTab == 2)
                .tabItem {
                    Label("Metal GPU", systemImage: "cpu.fill")
                }
                .tag(2)
        }
        .ignoresSafeArea()
    }
}
