import Foundation

/// Standalone equivalents for optional catalog metadata types used by the upstream model.
public struct MusicSourceEpisode: Hashable, Codable, Sendable {
    public var title: String
    public var url: URL
    public init(title: String, url: URL) { self.title = title; self.url = url }
}

/// Chinese script selection used by the upstream lyric renderer.
public enum NovelScript: String, CaseIterable, Codable, Sendable {
    case original = "", traditional, simplified

    public func convert(_ text: String) -> String {
        let transform: StringTransform
        switch self {
        case .original: return text
        case .traditional: transform = StringTransform("Hans-Hant")
        case .simplified: transform = StringTransform("Hant-Hans")
        }
        return text.applyingTransform(transform, reverse: false) ?? text
    }

    public func convert(_ texts: [String]) -> [String] {
        guard self != .original, !texts.isEmpty else { return texts }
        let separator = "\u{1E}"
        guard !texts.contains(where: { $0.contains(separator) }) else { return texts.map(convert) }
        let parts = convert(texts.joined(separator: separator)).components(separatedBy: separator)
        return parts.count == texts.count ? parts : texts.map(convert)
    }
}
