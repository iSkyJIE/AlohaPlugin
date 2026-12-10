import Foundation
import JavaScriptCore

/// Executes the music resolver bundled by the user's TVBox subscription.
/// The subscription owns the provider logic; this adapter only supplies its documented req() host bridge.
actor AlohaMusicSourceResolver {
    static let shared = AlohaMusicSourceResolver()

    private struct Route {
        let platform: String
        let channel: String
    }

    private struct Channel {
        let platforms: Set<String>
        let budget: Int?
        let requiresKey: Bool
        let credit: String?
    }

    private struct Source {
        let routes: [Route]
        let channels: [String: Channel]
        let script: String
    }

    private var cachedSource: Source?
    private var cachedAt = Date.distantPast
    private var requests: [String: [Date]] = [:]

    private let subscriptionURL = URL(string: "https://bright-harbor.pages.dev/v1/tvbox.json")!

    func resolve(_ track: MusicTrack) async throws -> ResolvedMusicStream {
        // YouTube is the native primary provider: do not require the optional TVBox subscription
        // to be available before attempting the track's own audio stream.
        if let videoID = track.ids[.youtube] {
            do { return try await YouTubeMusicCatalog.resolveAudio(videoID: videoID) }
            catch {
                // A merged track may still have an explicitly available supplementary catalog ID.
                if track.ids.count == 1 { throw error }
            }
        }
        let source = try await loadSource()
        let preferences = UserDefaults.standard
        let keys = preferences.dictionary(forKey: "musicProviderKeys") as? [String: String] ?? [:]
        let quality: String
        switch preferences.string(forKey: "musicQuality") {
        case "high": quality = "high"
        case "standard": quality = "standard"
        default: quality = "lossless"
        }

        let preferred = MusicPlatform(rawValue: String(track.id.prefix(while: { $0 != ":" })))
        let platforms = orderedPlatforms(preferred: preferred, available: Array(track.ids.keys))
        var lastError: Error = AlohaMusicSourceError("没有找到可用的音乐解析频道")

        for platform in platforms {
            guard let songID = track.ids[platform] else { continue }
            for route in source.routes where route.platform == platform.rawValue {
                guard let channel = source.channels[route.channel],
                      channel.platforms.contains(platform.rawValue) else { continue }

                let key = (keys[route.channel] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if channel.requiresKey && key.isEmpty {
                    lastError = AlohaMusicSourceError("\(route.channel.uppercased()) 频道需要先配置密钥")
                    continue
                }
                guard admit(route.channel, budget: channel.budget) else {
                    lastError = AlohaMusicSourceError("\(route.channel) 频道达到配置的请求频率限制")
                    continue
                }

                let flagObject: [String: String] = [
                    "channel": route.channel,
                    "platform": platform.rawValue,
                    "quality": quality,
                    "key": key
                ]
                let flagData = try JSONSerialization.data(withJSONObject: flagObject, options: [.sortedKeys])
                let flag = String(decoding: flagData, as: UTF8.self)
                do {
                    let script = source.script
                    let result = try await Task.detached(priority: .userInitiated) {
                        try AlohaMusicScriptRunner.play(script: script, flag: flag, songID: songID)
                    }.value
                    if let error = result["error"] as? String {
                        let detail = result["detail"] as? String ?? error
                        lastError = AlohaMusicSourceError("\(route.channel): \(detail)")
                        continue
                    }
                    guard let address = result["url"] as? String,
                          let url = URL(string: address),
                          let scheme = url.scheme?.lowercased(),
                          ["http", "https"].contains(scheme),
                          url.host != nil else {
                        lastError = AlohaMusicSourceError("\(route.channel) 返回了无效的播放地址")
                        continue
                    }
                    let headers = result["header"] as? [String: String] ?? [:]
                    let claimed = result["claimed"] as? String
                    let upstream = channel.credit ?? (result["upstream"] as? String) ?? route.channel
                    return ResolvedMusicStream(url: url, headers: headers, claimedQuality: claimed, upstream: upstream)
                } catch {
                    lastError = error
                }
            }
        }
        throw lastError
    }

    private func orderedPlatforms(preferred: MusicPlatform?, available: [MusicPlatform]) -> [MusicPlatform] {
        let sorted = available.sorted {
            (MusicPlatform.allCases.firstIndex(of: $0) ?? .max) <
            (MusicPlatform.allCases.firstIndex(of: $1) ?? .max)
        }
        var result: [MusicPlatform] = []
        if let preferred, available.contains(preferred) { result.append(preferred) }
        for platform in sorted where !result.contains(platform) { result.append(platform) }
        return result
    }

    private func admit(_ channel: String, budget: Int?) -> Bool {
        guard let budget else { return true }
        let now = Date()
        let recent = (requests[channel] ?? []).filter { now.timeIntervalSince($0) < 300 }
        guard recent.count < budget else {
            requests[channel] = recent
            return false
        }
        requests[channel] = recent + [now]
        return true
    }

    private func loadSource() async throws -> Source {
        if let cachedSource, Date().timeIntervalSince(cachedAt) < 300 { return cachedSource }

        if let remoteConfig = await Self.fetch(subscriptionURL),
           let scriptURL = Self.musicScriptURL(in: remoteConfig),
           let remoteScript = await Self.fetch(scriptURL),
           let source = try? Self.makeSource(configData: remoteConfig, scriptData: remoteScript) {
            cachedSource = source
            cachedAt = Date()
            return source
        }

        guard let bundledConfig = Self.bundledData("tvbox-music", extension: "json"),
              let bundledScript = Self.bundledData("music", extension: "js") else {
            throw AlohaMusicSourceError("音乐源暂时无法连接，且插件内没有可用的离线音源副本")
        }
        let source = try Self.makeSource(configData: bundledConfig, scriptData: bundledScript)
        cachedSource = source
        cachedAt = Date()
        return source
    }

    private static func fetch(_ url: URL) async -> Data? {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue(url == URL(string: "https://bright-harbor.pages.dev/v1/tvbox.json") ? "application/json" : "*/*",
                         forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else { return nil }
        return data
    }

    private static func bundledData(_ name: String, extension fileExtension: String) -> Data? {
        guard let url = Bundle(for: AlohaPluginBundleMarker.self).url(forResource: name, withExtension: fileExtension) else {
            return nil
        }
        return try? Data(contentsOf: url)
    }

    private static func musicScriptURL(in configData: Data) -> URL? {
        guard let root = try? JSONSerialization.jsonObject(with: configData) as? [String: Any],
              let music = root["yingxiaMusic"] as? [String: Any],
              let api = music["api"] as? String else { return nil }
        return URL(string: api, relativeTo: URL(string: "https://bright-harbor.pages.dev/v1/tvbox.json"))?.absoluteURL
    }

    private static func makeSource(configData: Data, scriptData: Data) throws -> Source {
        guard let root = try JSONSerialization.jsonObject(with: configData) as? [String: Any],
              let music = root["yingxiaMusic"] as? [String: Any] else {
            throw AlohaMusicSourceError("无法读取音乐源配置 yingxiaMusic")
        }

        let channelsArray = music["channels"] as? [[String: Any]] ?? []
        var channels: [String: Channel] = [:]
        for item in channelsArray {
            guard let id = item["id"] as? String else { continue }
            let platforms = Set(item["platforms"] as? [String] ?? [])
            guard !platforms.isEmpty else { continue }
            let credits = item["credit"] as? [String: String] ?? [:]
            channels[id] = Channel(
                platforms: platforms,
                budget: item["budget"] as? Int,
                requiresKey: item["key"] is [String: Any],
                credit: credits["zh-Hans"] ?? credits["en"]
            )
        }

        let routePairs = music["order"] as? [[String]] ?? []
        let routes = routePairs.compactMap { pair -> Route? in
            guard pair.count == 2, channels[pair[1]] != nil else { return nil }
            return Route(platform: pair[0], channel: pair[1])
        }
        guard !routes.isEmpty else { throw AlohaMusicSourceError("音乐源没有可用的频道路由") }

        guard var script = String(data: scriptData, encoding: .utf8), !script.isEmpty else {
            throw AlohaMusicSourceError("音乐解析脚本为空或编码无效")
        }
        if let exportStart = script.range(of: "\\nexport {") {
            script = String(script[..<exportStart.lowerBound])
        }
        return Source(routes: routes, channels: channels, script: script)
    }
}

private final class AlohaPluginBundleMarker: NSObject {}

private struct AlohaMusicSourceError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Small JavaScriptCore host for the subscription's music.js contract:
/// globalThis.req(url, options) -> { code, content, headers, url, host }.
private enum AlohaMusicScriptRunner {
    static func play(script: String, flag: String, songID: String) throws -> [String: Any] {
        guard let context = JSContext() else { throw AlohaMusicSourceError("JavaScriptCore 无法启动") }
        var exceptionText: String?
        context.exceptionHandler = { _, exception in
            exceptionText = exception?.toString()
        }

        let requestBlock: @convention(block) (String, JSValue?) -> NSDictionary = { address, optionsValue in
            let options = optionsValue?.toDictionary() as? [String: Any] ?? [:]
            return NSDictionary(dictionary: request(address, options: options))
        }
        context.setObject(requestBlock, forKeyedSubscript: "req" as NSString)

        _ = context.evaluateScript(script)
        if let exceptionText { throw AlohaMusicSourceError("音乐脚本初始化失败：\(exceptionText)") }

        let flagLiteral = try jsString(flag)
        let idLiteral = try jsString(songID)
        guard let value = context.evaluateScript("play(\(flagLiteral), \(idLiteral))"),
              let result = value.toObject() as? [String: Any] else {
            throw AlohaMusicSourceError("音乐脚本没有返回解析结果")
        }
        if let exceptionText { throw AlohaMusicSourceError("音乐脚本执行失败：\(exceptionText)") }
        return result
    }

    private static func jsString(_ value: String) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: [value])
        let array = String(decoding: data, as: UTF8.self)
        guard array.count >= 2 else { throw AlohaMusicSourceError("无法编码脚本参数") }
        return String(array.dropFirst().dropLast())
    }

    private static func request(_ address: String, options: [String: Any]) -> [String: Any] {
        guard let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            return ["code": 0, "content": "", "failed": "invalid URL"]
        }

        let timeoutMS = (options["timeout"] as? NSNumber)?.doubleValue ?? 8000
        let timeout = max(0.5, min(30, timeoutMS / 1000))
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        let method = (options["method"] as? String ?? "GET").uppercased()
        request.httpMethod = method == "HEADER" ? "HEAD" : method
        let headers = options["headers"] as? [String: Any] ?? [:]
        for (name, value) in headers {
            if let value = value as? String, !name.contains("\\n"), !value.contains("\\n") {
                request.setValue(value, forHTTPHeaderField: name)
            }
        }
        if let body = options["body"] as? String, !["GET", "HEAD"].contains(request.httpMethod ?? "GET") {
            request.httpBody = Data(body.utf8)
        }
        if let body = options["bodyBase64"] as? String,
           let data = Data(base64Encoded: body),
           !["GET", "HEAD"].contains(request.httpMethod ?? "GET") {
            request.httpBody = data
        }

        let semaphore = DispatchSemaphore(value: 0)
        var receivedData = Data()
        var receivedResponse: URLResponse?
        var receivedError: Error?
        let session = URLSession(configuration: .ephemeral)
        let task = session.dataTask(with: request) { data, response, error in
            receivedData = data ?? Data()
            receivedResponse = response
            receivedError = error
            semaphore.signal()
        }
        task.resume()
        if semaphore.wait(timeout: .now() + timeout + 0.5) == .timedOut {
            task.cancel()
            session.invalidateAndCancel()
            return ["code": 0, "content": "", "failed": "timeout"]
        }
        session.finishTasksAndInvalidate()

        guard receivedError == nil,
              let response = receivedResponse as? HTTPURLResponse else {
            return ["code": 0, "content": "", "failed": "network"]
        }
        let binary = (options["buffer"] as? NSNumber)?.intValue == 2 ||
                     (options["binary"] as? Bool) == true
        let content = binary ? receivedData.base64EncodedString() :
            String(data: receivedData, encoding: .utf8) ?? String(decoding: receivedData, as: UTF8.self)
        var responseHeaders: [String: String] = [:]
        for (name, value) in response.allHeaderFields {
            responseHeaders[String(describing: name).lowercased()] = String(describing: value)
        }
        return [
            "code": response.statusCode,
            "content": content,
            "headers": responseHeaders,
            "url": (response.url ?? url).absoluteString,
            "host": (response.url ?? url).host ?? url.host ?? ""
        ]
    }
}
