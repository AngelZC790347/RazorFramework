/// Parameters extracted from a route path.
///
/// Path parameters are always strings at this layer. Controllers and handlers
/// can convert them to the required type.
///
/// ```swift
/// let parameters: PathParameters = ["id": "42"]
/// parameters["id"]  // "42"
/// ```
public struct PathParameters: Sendable, Hashable, Sequence,
    ExpressibleByDictionaryLiteral
{
    public typealias Element = (name: String, value: String)

    private var storage: [String: String] = [:]
    private var order: [String] = []

    /// Creates an empty parameter collection.
    public init() {}

    /// Creates a collection from a dictionary.
    public init(_ values: [String: String]) {
        for (name, value) in values {
            set(name, value)
        }
    }

    /// Creates a collection from a dictionary literal.
    public init(dictionaryLiteral elements: (String, String)...) {
        for (name, value) in elements {
            set(name, value)
        }
    }

    // MARK: - Inspection

    /// `true` when no parameter is stored.
    public var isEmpty: Bool {
        storage.isEmpty
    }

    /// Number of stored parameters.
    public var count: Int {
        storage.count
    }

    /// Parameter names in insertion order.
    public var names: [String] {
        order
    }

    /// Every name/value pair in insertion order.
    public var all: [Element] {
        order.compactMap { name in
            storage[name].map { (name: name, value: $0) }
        }
    }

    /// All parameters as a dictionary.
    public var dictionary: [String: String] {
        storage
    }

    /// Returns the value stored for `name`, or `nil` when absent.
    public subscript(name: String) -> String? {
        get {
            storage[name]
        }
        set {
            if let newValue {
                if storage[name] == nil {
                    order.append(name)
                }
                storage[name] = newValue
            } else if storage.removeValue(forKey: name) != nil {
                order.removeAll { $0 == name }
            }
        }
    }

    // MARK: - Mutation

    /// Sets a parameter value.
    public mutating func set(_ name: String, _ value: String) {
        self[name] = value
    }

    /// Removes a stored parameter.
    public mutating func remove(name: String) {
        self[name] = nil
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
}
