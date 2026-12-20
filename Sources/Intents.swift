import AppIntents
import SwiftUI

/// "Hey Siri, Jarvis" opens the app straight into the glasses lane.
struct TalkToJarvis: AppIntent {
    static let title: LocalizedStringResource = "Talk to Jarvis"
    static let description = IntentDescription("Open the glasses lane and start listening.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "autoListen")
        return .result()
    }
}

struct JarvisShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: TalkToJarvis(),
            phrases: [
                "Talk to \(.applicationName)",
                "Hey \(.applicationName)",
                "Open \(.applicationName) glasses"
            ],
            shortTitle: "Talk to Jarvis",
            systemImageName: "eyeglasses"
        )
    }
}
