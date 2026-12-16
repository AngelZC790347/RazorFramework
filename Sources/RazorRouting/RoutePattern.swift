import Foundation
import RazorHTTP

/// Compiled representation of a route path.
///
/// Literal segments must match exactly. A segment starting with `:` captures
/// the corresponding request segment as a path parameter.
public struct RoutePattern: Sendable, Hashable {
    public enum Segment: Sendable, Hashable {
        case literal(String)
        case parameter(String)
    }

    /// Original path with a leading slash.
    public let path: String

    private let segments: [Segment]

    public init(_ path: String) {
        let normalized = Self.normalize(path)
        self.path = normalized
        self.segments = normalized.split(
            separator: "/",
            omittingEmptySubsequences: true
        ).map { raw in
            let segment = String(raw)
            if segment.hasPrefix(":"), segment.count > 1 {
                return .parameter(String(segment.dropFirst()))
            }
            return .literal(segment)
        }
    }

    /// Names captured by this pattern, in path order.
    public var parameterNames: [String] {
        segments.compactMap { segment in
            guard case .parameter(let name) = segment else {
                return nil
            }
            return name
        }
    }

    /// `true` when at least one segment is a parameter.
    public var isDynamic: Bool {
        parameterNames.isEmpty == false
    }

    /// Number of literal segments. Used to prefer exact paths over dynamic ones.
    var literalCount: Int {
        segments.reduce(0) { count, segment in
            if case .literal = segment {
                return count + 1
            }
            return count
        }
    }

    /// Matches a request path and extracts its parameters.
    ///
    /// Returns `nil` when the path does not match. A successful match with no
    /// parameters returns an empty `PathParameters` value.
    public func match(_ path: String) -> PathParameters? {
        let parts = path.split(
            separator: "/",
            omittingEmptySubsequences: true
        ).map(String.init)

        guard parts.count == segments.count else {
            return nil
        }

        var parameters = PathParameters()

        for (segment, part) in zip(segments, parts) {
            switch segment {
            case .literal(let expected):
                guard expected == part else {
                    return nil
                }
            case .parameter(let name):
                parameters.set(name, Self.decode(part))
            }
        }

        return parameters
    }

    private static func normalize(_ path: String) -> String {
        guard !path.isEmpty else {
            return "/"
        }
        return path.hasPrefix("/") ? path : "/" + path
    }

    private static func decode(_ value: String) -> String {
        value.removingPercentEncoding ?? value
    }
}
