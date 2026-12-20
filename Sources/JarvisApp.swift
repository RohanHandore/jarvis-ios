import SwiftUI

@main
struct JarvisApp: App {
    init() {
        // The glasses SDK has to be configured before any scene builds.
        GlassesDAT.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .ignoresSafeArea(.keyboard, edges: .bottom)
                .onOpenURL { url in
                    // The Meta AI app hands registration and permission callbacks back here.
                    Task { await GlassesDAT.shared.handle(url) }
                }
        }
    }
}
