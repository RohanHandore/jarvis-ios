import Foundation

enum Config {
    static let base = "https://jarvis.rohanhandore.com"
    /// The voice bridge has no DNS name of its own and sits path-routed on this host instead,
    /// with the same token in the path.
    static let bridgeBase = "https://ssh.rohanassistant.cloud"
    /// The voice bridge, reachable in the app's ear only: it transcribes, the shim answers.
    static let voiceToken = "eIivCx-KwdgppAK7JWu1nwXEhwf5I0xnyIOa5bKcpgk"
    /// The public shim behind the front door (`/glasses/v1/ask`, `/look`) — the same door
    /// Visor answers on, so the feature set on the phone matches the Android pair.
    static let glassesKey = "6363f0ccfe658ce4775627f7ca6abe095cab0dc3bdb137da681a95df541e0189"

    static var endpoint: URL {
        URL(string: "\(bridgeBase)/voice/\(voiceToken)?wait=1&transcriptOnly=1")!
    }
}
