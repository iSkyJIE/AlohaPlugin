import Foundation

/// Ordinary YouTube search adapted to the music catalog. This deliberately does not call
/// YouTube Music-specific endpoints or send the FEmusic search payload.
public struct YouTubeMusicCatalog: MusicCatalogSource, MusicCollectionSource {
    public let platform = MusicPlatform.youtube
    private let session: YouTubeMusicSession

    public init(transport: MusicTransport = URLSessionMusicTransport()) {
        session = YouTubeMusicSession(transport: transport)
    }

    public func search(_ query: String, page: Int) async throws -> [MusicTrack] {
        try await session.searchVideos(query, page: page)
    }

    public func searchCollections(_ query: String, kind: MusicCollection.Kind, page: Int) async throws -> [MusicCollection] {
        guard kind == .playlist else { return [] }
        return try await session.searchPlaylists(query, page: page)
    }

    public func tracks(of collection: MusicCollection) async throws -> [MusicTrack] {
        guard collection.platform == .youtube, collection.kind == .playlist else { return [] }
        return try await session.playlistTracks(collection.collectionID, limit: MusicCollections.trackLimit)
    }

    /// Resolves a YouTube video ID directly to an audio-only adaptive stream.
    public static func resolveAudio(videoID: String) async throws -> ResolvedMusicStream {
        try await sharedSession.resolveAudio(videoID: videoID)
    }

    private static let sharedSession = YouTubeMusicSession(transport: URLSessionMusicTransport())
}

private actor YouTubeMusicSession {
    private let transport: MusicTransport
    private var apiKey = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8"
    private var clientVersion = "2.20260708.00.00"
    private var visitorData: String?
    private var bootstrapped = false
    private var videoPages: [String: [Int: String]] = [:]
    private var playlistPages: [String: [Int: String]] = [:]

    private static let webUA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    private static let visionUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
    private static let api = "https://youtubei.googleapis.com/youtubei/v1/"

    init(transport: MusicTransport) { self.transport = transport }

    func searchVideos(_ query: String, page: Int) async throws -> [MusicTrack] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        let data: JSONValue
        if page <= 1 {
            data = try await request("search", payload: ["query": term])
        } else {
            guard let token = videoPages[term]?[page] else { return [] }
            data = try await request("search", payload: ["continuation": token])
        }
        let tracks = Self.videoTracks(data)
        if let token = Self.continuation(data) { videoPages[term, default: [:]][page + 1] = token }
        else { videoPages[term]?[page + 1] = nil }
        return tracks
    }

    func searchPlaylists(_ query: String, page: Int) async throws -> [MusicCollection] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        let data: JSONValue
        if page <= 1 {
            data = try await request("search", payload: ["query": term, "params": "EgIQAw=="])
        } else {
            guard let token = playlistPages[term]?[page] else { return [] }
            data = try await request("search", payload: ["continuation": token])
        }
        let collections = Self.playlists(data)
        if let token = Self.continuation(data) { playlistPages[term, default: [:]][page + 1] = token }
        else { playlistPages[term]?[page + 1] = nil }
        return collections
    }

    func playlistTracks(_ playlistID: String, limit: Int) async throws -> [MusicTrack] {
        guard !playlistID.isEmpty else { return [] }
        try await bootstrap()
        let browseID = playlistID.hasPrefix("VL") ? playlistID : "VL" + playlistID
        var data = try await request("browse", payload: ["browseId": browseID])
        var tracks = Self.videoTracks(data)
        var seen = Set(tracks.map(\.id))
        var token = Self.continuation(data)
        var seenTokens = Set<String>()
        var pageCount = 0
        while let next = token, !next.isEmpty, !seenTokens.contains(next), tracks.count < limit, pageCount < 30 {
            seenTokens.insert(next)
            pageCount += 1
            data = try await request("browse", payload: ["continuation": next])
            for track in Self.videoTracks(data) where seen.insert(track.id).inserted {
                tracks.append(track)
                if tracks.count >= limit { break }
            }
            let newToken = Self.continuation(data)
            token = newToken == next ? nil : newToken
        }
        return Array(tracks.prefix(limit))
    }

    private func bootstrap() async throws {
        guard !bootstrapped else { return }
        let url = URL(string: "https://www.youtube.com/")!
        let request = MusicHTTP.request(url, timeout: 15, headers: [
            "Accept-Language": "en-US,en;q=0.9",
            "Referer": "https://www.youtube.com/",
            "User-Agent": Self.webUA
        ])
        let response = try await transport.send(request, limit: 2_000_000)
        guard (200..<300).contains(response.status) else {
            throw MusicProviderError.invalidResponse("YouTube bootstrap HTTP \(response.status)")
        }
        let html = String(decoding: response.body, as: UTF8.self)
        if let value = Self.capture(#""INNERTUBE_API_KEY"\s*:\s*"([^"]+)""#, in: html) { apiKey = value }
        if let value = Self.capture(#""INNERTUBE_CLIENT_VERSION"\s*:\s*"([^"]+)""#, in: html),
           value.range(of: #"^\d+(?:\.\d+)+$"#, options: .regularExpression) != nil { clientVersion = value }
        visitorData = Self.capture(#""visitorData"\s*:\s*"([^"]+)""#, in: html)
        bootstrapped = true
    }

    private func request(_ endpoint: String, payload: [String: Any]) async throws -> JSONValue {
        try await bootstrap()
        var client: [String: Any] = [
            "clientName": "WEB", "clientVersion": clientVersion, "hl": "en", "gl": "US"
        ]
        if let visitorData { client["visitorData"] = visitorData }
        var body: [String: Any] = [
            "context": [
                "request": ["internalExperimentFlags": [], "useSsl": true],
                "client": client,
                "user": ["lockedSafetyMode": false]
            ]
        ]
        payload.forEach { body[$0.key] = $0.value }
        let url = URL(string: Self.api + endpoint + "?key=" + apiKey + "&prettyPrint=false")!
        var request = MusicHTTP.request(url, timeout: 20, headers: [
            "Content-Type": "application/json",
            "Origin": "https://www.youtube.com",
            "Referer": "https://www.youtube.com/",
            "X-YouTube-Client-Name": "1",
            "X-YouTube-Client-Version": clientVersion,
            "Accept-Language": "en-US,en;q=0.9",
            "User-Agent": Self.webUA
        ])
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await MusicHTTP.json(transport, request, timeout: 20)
    }


    func resolveAudio(videoID: String) async throws -> ResolvedMusicStream {
        guard videoID.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil else {
            throw MusicProviderError.invalidResponse("Invalid YouTube video ID")
        }
        try await bootstrap()
        guard let visitorData, !visitorData.isEmpty else {
            throw MusicProviderError.invalidResponse("YouTube bootstrap did not provide visitorData")
        }
        let version = "1.02"
        let client: [String: Any] = [
            "clientName": "VISIONOS", "clientVersion": version,
            "deviceMake": "Apple", "deviceModel": "RealityDevice17,1",
            "userAgent": Self.visionUA, "osName": "visionOS", "osVersion": "26.5.23O471",
            "hl": "en", "timeZone": "UTC", "utcOffsetMinutes": 0, "visitorData": visitorData
        ]
        let body: [String: Any] = [
            "context": ["client": client],
            "videoId": videoID,
            "playbackContext": ["contentPlaybackContext": [
                "vis": 0, "splay": false, "autoCaptionsDefaultOn": false,
                "autonavState": "STATE_NONE", "html5Preference": "HTML5_PREF_WANTS", "lact": 0
            ]],
            "racyCheckOk": false, "contentCheckOk": false
        ]
        let url = URL(string: Self.api + "player?key=" + apiKey + "&prettyPrint=false")!
        var request = MusicHTTP.request(url, timeout: 20, headers: [
            "Content-Type": "application/json",
            "X-YouTube-Client-Name": "101",
            "X-YouTube-Client-Version": version,
            "X-Goog-Visitor-Id": visitorData,
            "Origin": "https://www.youtube.com",
            "Referer": "https://www.youtube.com/",
            "User-Agent": Self.visionUA,
            "Accept-Language": "en-US,en;q=0.9"
        ])
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await MusicHTTP.json(transport, request, timeout: 20)
        let status = data["playabilityStatus"]?["status"]?.string ?? "unknown"
        guard status == "OK" else {
            throw MusicProviderError.invalidResponse("YouTube player unavailable: " + status)
        }
        let formats = data["streamingData"]?["adaptiveFormats"]?.array ?? []
        let audio = formats.compactMap { format -> (JSONValue, URL, Int)? in
            let mime = format["mimeType"]?.string ?? ""
            // AVPlayer on iOS needs an audio container it can decode; do not pick Opus/WebM
            // merely because its advertised bitrate is higher.
            guard mime.lowercased().hasPrefix("audio/mp4"), mime.contains("mp4a"),
                  let address = format["url"]?.string,
                  let streamURL = URL(string: address),
                  ["http", "https"].contains(streamURL.scheme?.lowercased() ?? "") else { return nil }
            return (format, streamURL, format["bitrate"]?.int ?? 0)
        }.sorted { $0.2 > $1.2 }
        guard let selected = audio.first else {
            throw MusicProviderError.noResource
        }
        return ResolvedMusicStream(
            url: selected.1,
            headers: ["User-Agent": Self.visionUA, "Referer": "https://www.youtube.com/"],
            upstream: "YouTube"
        )
    }

    private static func capture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    private static func text(_ value: JSONValue?) -> String {
        guard let value else { return "" }
        switch value {
        case .string(let string): return string
        case .array(let values): return values.map { text($0) }.joined()
        case .object(let object):
            if let simple = object["simpleText"] { return text(simple) }
            if let content = object["content"]?.string { return content }
            if let runs = object["runs"]?.array {
                return runs.map { text($0["text"]) }.joined()
            }
            return ""
        default: return ""
        }
    }

    private static func walk(_ value: JSONValue, visit: ([String: JSONValue]) -> Void) {
        switch value {
        case .object(let object):
            visit(object)
            for child in object.values { walk(child, visit: visit) }
        case .array(let values):
            for child in values { walk(child, visit: visit) }
        default: break
        }
    }

    private static func thumbnails(_ value: JSONValue) -> URL? {
        var candidates: [(Int, String)] = []
        walk(value) { object in
            if let list = object["thumbnails"]?.array {
                for item in list {
                    guard let url = item["url"]?.string else { continue }
                    candidates.append((item["width"]?.int ?? 0, url))
                }
            }
            if let list = object["sources"]?.array {
                for item in list {
                    guard let url = item["url"]?.string else { continue }
                    candidates.append((item["width"]?.int ?? 0, url))
                }
            }
        }
        guard let address = candidates.max(by: { $0.0 < $1.0 })?.1 else { return nil }
        return URL(string: address)
    }

    private static func seconds(_ value: String) -> Double? {
        let parts = value.split(separator: ":").compactMap { Double($0) }
        guard !parts.isEmpty, parts.count <= 3 else { return nil }
        return parts.reversed().enumerated().reduce(0.0) { $0 + $1.element * pow(60, Double($1.offset)) }
    }

    private static func videoTracks(_ data: JSONValue) -> [MusicTrack] {
        var tracks: [MusicTrack] = []
        var seen = Set<String>()
        walk(data) { object in
            var renderer: [String: JSONValue]?
            var videoID = ""
            if let raw = object["videoRenderer"]?.object ?? object["gridVideoRenderer"]?.object ??
                object["compactVideoRenderer"]?.object ?? object["playlistVideoRenderer"]?.object {
                renderer = raw
                videoID = raw["videoId"]?.string ?? ""
            } else if let lockup = object["lockupViewModel"]?.object,
                      lockup["contentType"]?.string == "LOCKUP_CONTENT_TYPE_VIDEO" {
                renderer = lockup
                videoID = lockup["contentId"]?.string ?? ""
            }
            guard let raw = renderer, videoID.range(of: #"^[A-Za-z0-9_-]{11}$"#, options: .regularExpression) != nil,
                  seen.insert(videoID).inserted else { return }
            let metadata = raw["metadata"]?["lockupMetadataViewModel"]
            let title = text(raw["title"]).isEmpty ? text(metadata?["title"]).isEmpty ? text(raw["headline"]) : text(metadata?["title"]) : text(raw["title"])
            guard !title.isEmpty else { return }
            let metadataRows = metadata?["metadata"]?["contentMetadataViewModel"]?["metadataRows"]?.array ?? []
            let metadataOwner = metadataRows.first?["metadataParts"]?.array?.first?["text"]
            let owner = text(raw["ownerText"]).isEmpty ? (text(raw["shortBylineText"]).isEmpty ? (text(raw["longBylineText"]).isEmpty ? text(metadataOwner) : text(raw["longBylineText"])) : text(raw["shortBylineText"])) : text(raw["ownerText"])
            let duration = seconds(text(raw["lengthText"]))
            let image = thumbnails(.object(raw))
            let artwork = image ?? URL(string: "https://i.ytimg.com/vi/\(videoID)/hqdefault.jpg")
            tracks.append(MusicTrack(platform: .youtube, songID: videoID, title: title,
                                     artists: owner.isEmpty ? [] : [owner], duration: duration, artwork: artwork))
        }
        return tracks
    }

    private static func playlists(_ data: JSONValue) -> [MusicCollection] {
        var results: [MusicCollection] = []
        var seen = Set<String>()
        walk(data) { object in
            var id = ""
            var title = ""
            var owner = ""
            var artwork: URL?
            if let raw = object["playlistRenderer"]?.object {
                id = raw["playlistId"]?.string ?? ""
                title = text(raw["title"])
                owner = text(raw["shortBylineText"])
                artwork = thumbnails(.object(raw))
            } else if let lockup = object["lockupViewModel"]?.object,
                      lockup["contentType"]?.string == "LOCKUP_CONTENT_TYPE_PLAYLIST" {
                id = lockup["contentId"]?.string ?? ""
                let metadata = lockup["metadata"]?["lockupMetadataViewModel"]
                title = text(metadata?["title"])
                if title.isEmpty { title = text(lockup["title"]) }
                artwork = thumbnails(.object(lockup))
            }
            guard !id.isEmpty, !title.isEmpty, seen.insert(id).inserted else { return }
            results.append(MusicCollection(kind: .playlist, platform: .youtube, collectionID: id,
                                            title: title, subtitle: owner, artwork: artwork))
        }
        return results
    }

    private static func continuation(_ data: JSONValue) -> String? {
        var tokens: [String] = []
        walk(data) { object in
            if let token = object["continuationCommand"]?["token"]?.string, !token.isEmpty { tokens.append(token) }
            if let token = object["continuationEndpoint"]?["continuationCommand"]?["token"]?.string, !token.isEmpty { tokens.append(token) }
            if let token = object["continuationItemRenderer"]?["continuationEndpoint"]?["continuationCommand"]?["token"]?.string, !token.isEmpty { tokens.append(token) }
        }
        return tokens.last
    }
}
