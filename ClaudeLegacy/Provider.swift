import SwiftUI

// Everything that differs between this app and its sibling lives in this one file.

struct ModelInfo: Identifiable {
    let id: String
    let name: String
    let blurb: String
}

struct ChatConfig {
    var key: String
    var model: String
    var system: String
    var temperature: Double
    var maxTokens: Int
}

enum Chunk {
    case text(String)
    case error(String)
    case done
    case skip
}

enum Provider {
    static let name = "Claude"
    static let host = "claude.ai"
    static let webURL = URL(string: "https://claude.ai")!
    static let keyPlaceholder = "sk-ant-..."
    static let keySite = "console.anthropic.com"
    static let apiHost = "api.anthropic.com"
    static let accent = Color(red: 0.851, green: 0.467, blue: 0.341)
    // The current Claude models refuse a temperature setting (Opus 5.5 and Fable always, Sonnet and
    // Haiku 5.5 when it is not the default), which made chats fail depending on the model and the slider.
    static let supportsTemperature = false
    static let defaultModel = "claude-sonnet-5-5"

    static let models: [ModelInfo] = [
        ModelInfo(id: "claude-fable-5-2", name: "Fable 5.2", blurb: "Most capable"),
        ModelInfo(id: "claude-opus-5-5", name: "Opus 5.5", blurb: "Deep reasoning"),
        ModelInfo(id: "claude-sonnet-5-5", name: "Sonnet 5.5", blurb: "Balanced and fast"),
        ModelInfo(id: "claude-haiku-5-5", name: "Haiku 5.5", blurb: "Quickest, lightest")
    ]

    /// CSS that turns the site's dark greys into true black.
    static let darkCSS = """
    :root, :root[data-mode], .darkmode, [data-theme] {
      --bg-000: 0 0% 0% !important; --bg-100: 0 0% 0% !important; --bg-200: 0 0% 0% !important;
      --bg-300: 0 0% 4% !important; --bg-400: 0 0% 6% !important; --bg-500: 0 0% 8% !important;
    }
    html, body { background: #000 !important; }
    """

    static func request(_ c: ChatConfig, history: [[String: String]]) throws -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        // Opus and Fable can think for a few minutes before the first word.
        request.timeoutInterval = 600
        request.setValue(c.key.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        var body: [String: Any] = [
            "model": c.model,
            "max_tokens": c.maxTokens,
            "stream": true,
            "messages": history
        ]
        if supportsTemperature { body["temperature"] = c.temperature }
        if !c.system.isEmpty { body["system"] = c.system }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    static func chunk(from payload: String) -> Chunk {
        guard let data = payload.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else { return .skip }
        switch type {
        case "content_block_delta":
            if let delta = obj["delta"] as? [String: Any], let piece = delta["text"] as? String { return .text(piece) }
            return .skip
        case "message_stop":
            return .done
        case "error":
            if let err = obj["error"] as? [String: Any], let m = err["message"] as? String { return .error(m) }
            return .error(payload)
        default:
            return .skip
        }
    }

    /// Models that were renamed: an old saved choice moves to the current one.
    static func currentModel(_ id: String) -> String {
        id == "claude-fable-5-1" ? "claude-fable-5-2" : id
    }

    /// Errors worth trying again by themselves (busy or overloaded servers).
    static func shouldRetry(_ status: Int) -> Bool { [429, 500, 502, 503, 504, 529].contains(status) }

    /// A plain explanation of an error answer.
    static func friendly(_ status: Int, _ raw: String) -> String {
        let detail = apiMessage(raw)
        switch status {
        case 401: return "The API key was refused (401). Check it in Settings > API key: paste the whole sk-ant-... key again. \(detail)"
        case 403: return "This key isn't allowed to use this model (403). Try another model in Settings. \(detail)"
        case 400 where detail.lowercased().contains("credit"):
            return "Your Anthropic account is out of credit. Add credit at \(keySite). (\(detail))"
        case 404: return "This model isn't available to your key (404). Pick another model in Settings. \(detail)"
        case 429: return "Too many requests right now (429). Wait a minute and try again. \(detail)"
        case 529, 503: return "Claude is overloaded right now (\(status)). Try again in a moment."
        default: return "Error \(status): \(detail)"
        }
    }

    static func apiMessage(_ raw: String) -> String {
        if let data = raw.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let err = obj["error"] as? [String: Any],
           let message = err["message"] as? String { return message }
        return raw
    }
}
