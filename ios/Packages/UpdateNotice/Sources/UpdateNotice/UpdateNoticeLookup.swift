import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// App Store 上查到的那一版。
public struct StoreListing: Equatable, Sendable {
    public let version: String
    public let url: URL

    public init(version: String, url: URL) {
        self.version = version
        self.url = url
    }
}

/// 向 App Store 查最新版本（iTunes Lookup API）。只送 bundle id 和國家，不帶任何使用者資料。
public enum UpdateNoticeLookup {
    /// https://itunes.apple.com/lookup?bundleId=…&country=…
    public static func url(bundleID: String, country: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "itunes.apple.com"
        components.path = "/lookup"
        components.queryItems = [
            URLQueryItem(name: "bundleId", value: bundleID),
            URLQueryItem(name: "country", value: country),
        ]
        return components.url
    }

    private struct Response: Decodable {
        let resultCount: Int?
        let results: [Item]?
    }

    private struct Item: Decodable {
        let version: String?
        let trackViewUrl: String?
        let trackId: Int?
    }

    /// 讀回應。還沒上架（resultCount 是 0）、格式不對、沒有版本號、組不出網址，都回 nil。
    /// 網址用 trackViewUrl；沒有時用 trackId 組 https://apps.apple.com/<國家>/app/id<trackId>。
    public static func parse(_ data: Data, country: String) -> StoreListing? {
        guard let response = try? JSONDecoder().decode(Response.self, from: data),
              let item = response.results?.first,
              let version = item.version, AppVersion.parts(version) != nil
        else {
            return nil
        }
        if let text = item.trackViewUrl, let url = URL(string: text), url.scheme == "https" {
            return StoreListing(version: version, url: url)
        }
        if let id = item.trackId, let url = URL(string: "https://apps.apple.com/\(country)/app/id\(id)") {
            return StoreListing(version: version, url: url)
        }
        return nil
    }

    /// 真的連出去的那一下。不用快取、不存 cookie，逾時照設定。
    public static func fetch(_ url: URL, timeout: TimeInterval) async throws -> Data {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
