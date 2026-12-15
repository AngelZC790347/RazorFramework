import Foundation

enum Logger {
    enum Level: String {
        case info = "INFO"
        case warning = "WARN"
        case error = "ERROR"
        case debug = "DEBUG"
    }

    private static let clock = ContinuousClock()

    static func log(_ message: String, level: Level = .info) {
        let timestamp = ISO8601DateFormatter().string(from: .now)
        print("[\(timestamp)] [\(level.rawValue)] \(message)")
    }

    static func measure<T>(
        _ message: String,
        operation: () throws -> T
    ) rethrows -> T {
        let start = clock.now

        defer {
            let duration = start.duration(to: clock.now)
            log("\(message) (\(duration))")
        }

        return try operation()
    }
}
