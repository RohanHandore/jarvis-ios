import Foundation
import UIKit

/// The iPhone-side twin of the shim Visor runs against on Android: `/v1/ask` and `/v1/look`.
/// Same door, same bearer key, same spoken-length replies. Visor owns the session on Android;
/// here the app owns it, so nothing happens in the Meta AI app beyond the pair request.
enum GlassesClient {
    private static var base: String { Config.base + "/glasses/v1" }

    private static func post(_ path: String, form: [String: String],
                             timeout: TimeInterval) async throws -> String {
        var request = URLRequest(url: URL(string: base + path)!)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("Bearer \(Config.glassesKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded; charset=utf-8",
                         forHTTPHeaderField: "Content-Type")
        let pairs = form.map { key, value in "\(escape(key))=\(escape(value))" }
            .joined(separator: "&")
        request.httpBody = pairs.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw GlassesError.server(text.isEmpty ? "No answer yet, sir." : text)
        }
        return text
    }

    /// Ask, and re-ask while the shim hands back only its acknowledgement. A short reply is
    /// either the whole answer or the "on it" of a background job, and a re-ask is cheap.
    static func ask(_ text: String) async throws -> String {
        var reply = try await post("/v1/ask", form: ["text": text], timeout: 60)
        var rounds = 0
        while reply.count < 120, rounds < 6 {
            rounds += 1
            try await Task.sleep(nanoseconds: 4_000_000_000)
            reply = try await post("/v1/ask", form: ["text": text], timeout: 60)
        }
        return reply
    }

    /// The newest glasses photo with the question. A photo is never answered by the fast lane,
    /// so this is always a real look with tools.
    static func look(_ ask: String, photo: Data?) async throws -> String {
        guard let photo, !photo.isEmpty else {
            return "No photo came through from the glasses, sir."
        }
        return try await post("/v1/look",
                              form: ["ask": ask, "image": photo.base64EncodedString()],
                              timeout: 90)
    }

    private static func escape(_ raw: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return raw.addingPercentEncoding(withAllowedCharacters: allowed) ?? raw
    }
}

enum GlassesError: LocalizedError {
    case server(String)
    var errorDescription: String? {
        switch self {
        case .server(let message): return message
        }
    }
}
