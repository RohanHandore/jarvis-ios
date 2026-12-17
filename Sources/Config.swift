import Foundation

enum Config {
    /// The voice bridge on the front door. The token is the same one the /talk lane uses;
    /// it only reaches his own agent.
    static let voiceBase = "https://jarvis.rohanhandore.com"
    static let voiceToken = "eIivCx-KwdgppAK7JWu1nwXEhwf5I0xnyIOa5bKcpgk"

    static var endpoint: URL {
        URL(string: "\(voiceBase)/voice/\(voiceToken)?wait=1")!
    }
}
