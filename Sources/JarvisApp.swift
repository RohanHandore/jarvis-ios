import SwiftUI

@main
struct JarvisApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .ignoresSafeArea(.keyboard, edges: .bottom)
        }
    }
}
