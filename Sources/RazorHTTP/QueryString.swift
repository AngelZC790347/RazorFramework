import Foundation

/// Parsed query string parameters.
///
/// The parser keeps every value for repeated names, preserves the order of
/// names and of each name's values, and decodes percent escapes plus `+` as
/// spaces.
///
/// ```swift
/// let query = QueryString("tag=swift&tag=server&name=John+Doe")
/// query.first(name: "name")  // "John Doe"
/// query["tag"]               // ["swift", "server"]
/// query.dictionary["name"]   // "John Doe"
/// ```
public struct QueryString: Sendable, Hashable, Sequence {
    public typealias Element = (name: String, value: String)

    private var storage: [String: [String]] = [:]
    private var order: [String] = []

    /// Creates an empty query string.
    public init() {}

    /// Parses a raw query string such as `page=2&name=John+Doe`.
    public init(_ raw: String) {
        self.init()
        parse(raw)
    }

    /// Creates a query string from name/value pairs.
    public init(pairs: [(String, String)]) {
        self.init()
        for (name, value) in pairs {
            add(name: name, value: value)
        }
    }

    // MARK: - Inspection

    /// `true` when no parameter is stored.
    public var isEmpty: Bool {
        storage.isEmpty
    }

    /// Total number of stored values, including duplicates.
    public var count: Int {
        storage.values.reduce(0) { $0 + $1.count }
    }

    /// Parameter names in insertion order.
    public var names: [String] {
        order
    }

    /// Every name/value pair in insertion order.
    public var all: [Element] {
        order.flatMap { name in
            (storage[name] ?? []).map { (name: name, value: $0) }
        }
    }

    /// First value of every parameter, keyed by name.
    public var dictionary: [String: String] {
        var result: [String: String] = [:]
        for name in order {
            result[name] = storage[name]?.first
        }
        return result
    }

    /// All values stored for `name`, in insertion order.
    public func values(for name: String) -> [String] {
        storage[name] ?? []
    }

    /// First value stored for `name`, or `nil` when absent.
    public func first(name: String) -> String? {
        storage[name]?.first
    }

    /// `true` when at least one value is stored for `name`.
    public func contains(name: String) -> Bool {
        storage[name] != nil
    }

    /// All values stored for `name`.
    public subscript(name: String) -> [String] {
        values(for: name)
    }

    // MARK: - Mutation

    /// Adds a value without replacing existing values for `name`.
    public mutating func add(name: String, value: String) {
        if storage[name] == nil {
            order.append(name)
        }
        storage[name, default: []].append(value)
    }

    /// Replaces every value for `name`, or adds it when absent.
    public mutating func set(name: String, value: String) {
        if storage[name] == nil {
            order.append(name)
        }
        storage[name] = [value]
    }

    /// Removes every value stored for `name`.
    public mutating func remove(name: String) {
        guard storage.removeValue(forKey: name) != nil else {
            return
        }
        order.removeAll { $0 == name }
    }

    /// Removes every stored parameter.
    public mutating func removeAll() {
        storage.removeAll()
        order.removeAll()
    }

    // MARK: - Sequence

    public func makeIterator() -> IndexingIterator<[Element]> {
        all.makeIterator()
    }

    // MARK: - Private

    private mutating func parse(_ raw: String) {
        let raw = raw.hasPrefix("?") ? String(raw.dropFirst()) : raw

        for pair in raw.split(separator: "&", omittingEmptySubsequences: true) {
            let parts = pair.split(
                separator: "=",
                maxSplits: 1,
                omittingEmptySubsequences: false
            )
            let name = Self.decode(String(parts[0]))
            guard !name.isEmpty else {
                continue
            }
            let value = parts.count > 1 ? Self.decode(String(parts[1])) : ""
            add(name: name, value: value)
        }
    }

    private static func decode(_ value: String) -> String {
        let spaced = value.replacingOccurrences(of: "+", with: " ")
        return spaced.removingPercentEncoding ?? spaced
    }
}
