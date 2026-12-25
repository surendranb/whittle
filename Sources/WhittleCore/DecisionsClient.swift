import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum DecisionsClient {
    static let endpoint = URL(string: "https://generativelanguage.googleapis.com/v1beta/decisions")!

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 90
        configuration.timeoutIntervalForResource = 120
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.waitsForConnectivity = false
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        return URLSession(configuration: configuration)
    }()

    public static func judge(
        jpegs: [Data], apiKey: String, session: URLSession? = nil
    ) async throws -> DecisionVerdict {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw DecisionError.missingKey }
        try Task.checkCancellation()
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try DecisionRubric.request(jpegs: jpegs)
        let (data, response) = try await (session ?? Self.session).data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw DecisionError.invalidResponse }
        guard http.statusCode == 200 else {
            // Provider messages can echo request data; never display or log the raw body.
            if let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let error = body["error"] as? [String: Any],
               let code = error["code"] as? String,
               ["safety", "prohibited_content", "blocklist", "image_safety", "content_blocked"].contains(code) {
                throw DecisionError.blocked
            }
            throw DecisionError.http(http.statusCode)
        }
        return try DecisionRubric.verdict(from: data, photoCount: jpegs.count)
    }
}
