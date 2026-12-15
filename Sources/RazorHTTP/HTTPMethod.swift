import Foundation
import NIOHTTP1

/// An HTTP request method.
///
/// This is the framework's own method type. It keeps the public API free of
/// `NIOHTTP1.HTTPMethod` while still allowing the NIO bridge used by the
/// server pipeline.
///
/// Standard methods are available as constants (`HTTPMethod.GET`,
/// `HTTPMethod.POST`, ...). Custom methods can be created with
/// `HTTPMethod(rawValue:)` or with a string literal:
///
/// ```swift
/// let method: HTTPMethod = "get"      // normalized to "GET"
/// let custom = HTTPMethod(rawValue: "PURGE")
/// ```
public struct HTTPMethod: RawRepresentable, Hashable, Comparable, Sendable,
    CustomStringConvertible, ExpressibleByStringLiteral
{
    /// Raw method name as it appears on the request line.
    public let rawValue: String

    /// Creates a method preserving the given name exactly.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Creates a method, normalizing it to uppercase.
    public init(_ method: String) {
        self.init(rawValue: method.uppercased())
    }

    /// Creates a method from a string literal, normalizing it to uppercase.
    public init(stringLiteral value: String) {
        self.init(value)
    }

    /// Method name, e.g. `"GET"`.
    public var description: String {
        rawValue
    }

    /// Uppercase form used for semantic checks.
    private var normalized: String {
        rawValue.uppercased()
    }

    /// `true` when the method is defined as safe by RFC 9110, i.e. it does not
    /// modify server state.
    public var isSafe: Bool {
        switch normalized {
        case "GET", "HEAD", "OPTIONS", "TRACE":
            return true
        default:
            return false
        }
    }

    /// `true` when repeating the request has the same effect as sending it once.
    public var isIdempotent: Bool {
        isSafe || normalized == "PUT" || normalized == "DELETE"
    }

    /// `true` when responses to the method can normally be cached.
    public var isCacheable: Bool {
        normalized == "GET" || normalized == "HEAD"
    }

    /// `true` when the method is expected to carry a request body.
    public var allowsRequestBody: Bool {
        switch normalized {
        case "GET", "HEAD", "TRACE", "CONNECT":
            return false
        default:
            return true
        }
    }

    /// `true` when the method is one of the methods defined by RFC 9110.
    public var isStandard: Bool {
        Self.standard.contains(self)
    }

    public static func < (lhs: HTTPMethod, rhs: HTTPMethod) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    // MARK: - Standard methods

    public static let GET = HTTPMethod(rawValue: "GET")
    public static let HEAD = HTTPMethod(rawValue: "HEAD")
    public static let POST = HTTPMethod(rawValue: "POST")
    public static let PUT = HTTPMethod(rawValue: "PUT")
    public static let PATCH = HTTPMethod(rawValue: "PATCH")
    public static let DELETE = HTTPMethod(rawValue: "DELETE")
    public static let OPTIONS = HTTPMethod(rawValue: "OPTIONS")
    public static let CONNECT = HTTPMethod(rawValue: "CONNECT")
    public static let TRACE = HTTPMethod(rawValue: "TRACE")

    // Lowercase aliases for Swift-style call sites.
    public static let get = GET
    public static let head = HEAD
    public static let post = POST
    public static let put = PUT
    public static let patch = PATCH
    public static let delete = DELETE
    public static let options = OPTIONS
    public static let connect = CONNECT
    public static let trace = TRACE

    /// Methods defined by RFC 9110.
    public static let standard: Set<HTTPMethod> = [
        GET, HEAD, POST, PUT, PATCH, DELETE, OPTIONS, CONNECT, TRACE
    ]
}

// MARK: - NIO bridge

extension HTTPMethod {
    /// Creates a framework method from a NIO method.
    package init(_ method: NIOHTTP1.HTTPMethod) {
        self.init(rawValue: method.rawValue)
    }

    /// NIO representation of this method.
    package var nioMethod: NIOHTTP1.HTTPMethod {
        NIOHTTP1.HTTPMethod(rawValue: rawValue)
    }
}
