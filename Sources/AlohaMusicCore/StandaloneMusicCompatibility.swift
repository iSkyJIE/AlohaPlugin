import Foundation

/// Standalone equivalents for optional catalog metadata types used by the upstream model.
public struct MusicSourceEpisode: Hashable, Codable, Sendable {
    public var title: String
    public var url: URL
    public init(title: String, url: URL) { self.title = title; self.url = url }
}

