import Foundation

/// Standalone equivalents for optional catalog metadata types used by the upstream model.
public struct MusicSourceEpisode: Hashable, Codable, Sendable {
    public var title: String
    public var url: URL
    public init(title: String, url: URL) { self.title = title; self.url = url }
}

public struct MusicGenre: Hashable, Codable, Sendable {
    public var rawValue: Int
    public init?(qqCode: Int) { self.rawValue = qqCode }
}

public struct MusicLanguage: Hashable, Codable, Sendable {
    public var rawValue: Int
    public init?(qqCode: Int) { self.rawValue = qqCode }
}
