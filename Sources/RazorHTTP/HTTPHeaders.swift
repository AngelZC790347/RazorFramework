import Foundation
import NIOHTTP1

/// A case-insensitive, multi-value HTTP header collection.
///
/// This is the framework's own header type. It keeps the public API free of
/// `NIOHTTP1.HTTPHeaders` while still allowing the NIO bridge used by the
/// server pipeline.
///
/// Header names are matched case-insensitively and the original spelling of
/// the first occurrence is preserved. Values keep insertion order.
///
/// ```swift
/// var headers = HTTPHeaders()
/// headers.add(name: "Content-Type", value: "application/json")
/// headers.replaceOrAdd(name: "content-type", value: "text/plain")
///
/// headers.first(name: "CONTENT-TYPE")   // "text/plain"
/// headers["content-type"]               // ["text/plain"]
/// ```
public struct HTTPHeaders: Hashable, Sendable, CustomStringConvertible,
    ExpressibleByDictionaryLiteral
{
    private var storage: [String: [String]]
    private var displayNames: [String: String]
    private var order: [String]

    /// Creates an empty header collection.
    public init() {
        self.storage = [:]
        self.displayNames = [:]
        self.order = []
    }

    /// Creates a collection from name/value pairs.
    public init(_ headers: [(String, String)]) {
        self.init()
        for (name, value) in headers {
            self.add(name: name, value: value)
        }
    }

    /// Creates a collection from a dictionary literal.
    public init(dictionaryLiteral elements: (String, String)...) {
        self.init()
        for (name, value) in elements {
            self.add(name: name, value: value)
        }
    }

    // MARK: - Inspection

    /// `true` when no header is stored.
    public var isEmpty: Bool {
        storage.isEmpty
    }

    /// Total number of stored name/value pairs.
    public var count: Int {
        storage.values.reduce(0) { $0 + $1.count }
    }

    /// Header names in insertion order, using the original spelling.
    public var headerNames: [String] {
        order.compactMap { displayNames[$0] }
    }

    /// All stored name/value pairs in insertion order.
    public var all: [(name: String, value: String)] {
        order.flatMap { key -> [(name: String, value: String)] in
            guard let name = displayNames[key], let values = storage[key] else {
                return []
            }
            return values.map { (name: name, value: $0) }
        }
    }

    /// First value of every header, keyed by its original spelling.
    public var dictionary: [String: String] {
        var result: [String: String] = [:]
        for key in order {
            guard let name = displayNames[key], let value = storage[key]?.first else {
                continue
            }
            result[name] = value
        }
        return result
    }

    /// All values stored for `name`, in insertion order.
    public func values(for name: String) -> [String] {
        storage[Self.key(name)] ?? []
    }

    /// First value stored for `name`, or `nil` when absent.
    public func first(name: String) -> String? {
        values(for: name).first
    }

    /// `true` when at least one value is stored for `name`.
    public func contains(name: String) -> Bool {
        storage[Self.key(name)] != nil
    }

    /// All values for `name`, in insertion order.
    public subscript(name: String) -> [String] {
        values(for: name)
    }

    /// Header values split on commas in canonical form.
    ///
    /// `Set-Cookie` is returned as-is because it must not be split on commas.
    public subscript(canonicalForm name: String) -> [Substring] {
        let result = self[name]
        guard !result.isEmpty else { return [] }
        guard name.lowercased() != "set-cookie" else {
            return result.map { $0[...] }
        }
        return result.flatMap { value in
            value.split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespaces)[...]
            }
        }
    }

    // MARK: - Mutation

    /// Adds a name/value pair without removing existing values for `name`.
    public mutating func add(name: String, value: String) {
        let key = Self.key(name)
        if storage[key] == nil {
            order.append(key)
            displayNames[key] = name
        }
        storage[key, default: []].append(value)
    }

    /// Adds every pair from another collection.
    public mutating func add(contentsOf other: HTTPHeaders) {
        for (name, value) in other.all {
            add(name: name, value: value)
        }
    }

    /// Adds every name/value pair from a sequence.
    public mutating func add<S: Sequence>(contentsOf other: S)
    where S.Element == (String, String) {
        for (name, value) in other {
            add(name: name, value: value)
        }
    }

    /// Replaces every value for `name`, or adds it when absent.
    public mutating func replaceOrAdd(name: String, value: String) {
        let key = Self.key(name)
        if storage[key] == nil {
            order.append(key)
            displayNames[key] = name
        }
        storage[key] = [value]
    }

    /// Removes every value stored for `name`.
    public mutating func remove(name: String) {
        let key = Self.key(name)
        guard storage.removeValue(forKey: key) != nil else { return }
        displayNames.removeValue(forKey: key)
        order.removeAll { $0 == key }
    }

    /// Removes every stored header.
    public mutating func removeAll(keepingCapacity: Bool = false) {
        storage.removeAll(keepingCapacity: keepingCapacity)
        displayNames.removeAll(keepingCapacity: keepingCapacity)
        order.removeAll(keepingCapacity: keepingCapacity)
    }

    // MARK: - Description

    public var description: String {
        all.map { "\($0.name): \($0.value)" }.joined(separator: "; ")
    }

    // MARK: - Equality

    public static func == (lhs: HTTPHeaders, rhs: HTTPHeaders) -> Bool {
        lhs.storage == rhs.storage
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(storage)
    }

    // MARK: - Private

    private static func key(_ name: String) -> String {
        name.lowercased()
    }
}

// MARK: - Sequence

extension HTTPHeaders: Sequence {
    public typealias Element = (name: String, value: String)

    public func makeIterator() -> IndexingIterator<[Element]> {
        all.makeIterator()
    }
}

// MARK: - NIO bridge

extension HTTPHeaders {
    /// Creates a framework header collection from NIO headers.
    package init(_ headers: NIOHTTP1.HTTPHeaders) {
        self.init()
        for header in headers {
            add(name: header.name, value: header.value)
        }
    }

    /// NIO representation of this header collection.
    package var nioHeaders: NIOHTTP1.HTTPHeaders {
        var headers = NIOHTTP1.HTTPHeaders()
        for key in order {
            guard let name = displayNames[key], let values = storage[key] else {
                continue
            }
            for value in values {
                headers.add(name: name, value: value)
            }
        }
        return headers
    }
}
