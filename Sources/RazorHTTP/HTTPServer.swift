import NIOConcurrencyHelpers
import NIOCore
import NIOHTTP1
import NIOPosix

package enum ServerOperationError: Error {
    case alreadyRunningError
    case notRunningError
    case failShutdown
    case invalidPipelineHandlerName(String)
    case other(any Error)
}

package enum ServerState: Sendable {
    case initialized
    case starting
    case running
    case stopping
    case stopped
    case shutdown
}

public final class Server: @unchecked Sendable {
    /// Name of the built-in handler that tracks accepted channels.
    package static let connectionTrackerHandlerName = "razor.connection-tracker"

    /// Names starting with this prefix are reserved for the server itself.
    private static let reservedHandlerPrefix = "razor."

    package let port: Int16
    package let host: String
    package var domain: String {
        "http://\(host):\(port)"
    }
    private let http1Enabled: Bool
    private let group = MultiThreadedEventLoopGroup(numberOfThreads: System.coreCount)
    private let lock = NIOLock()
    private var _state: ServerState = .initialized {
        didSet {
            guard oldValue != _state else { return }
            print("[Razor] Server state: \(oldValue) → \(_state)")
        }
    }
    private var _serverChannel: Channel?
    private var _channels: [ObjectIdentifier: Channel] = [:]
    private var _pipelineHandlers: [PipelineHandler] = []
    private var _pipelineConfigurator: (@Sendable (Channel) -> EventLoopFuture<Void>)?
    private lazy var bootstrap: ServerBootstrap = makeBootstrap()

    package var state: ServerState {
        lock.withLock { _state }
    }

    package var isRunning: Bool {
        state == .running
    }

    /// Creates a server.
    ///
    /// - Parameters:
    ///   - port: Port to bind.
    ///   - host: Host to bind.
    ///   - http1: When `true`, every connection gets the standard NIO
    ///     HTTP/1.1 codecs and `HTTPServerPipelineHandler` before the
    ///     handlers registered by the application.
    package init(
        port: Int16 = 3000,
        host: String = {
            #if DEBUG
                "127.0.0.1"
            #else
                "0.0.0.0"
            #endif
        }(),
        http1: Bool = true
    ) {
        self.port = port
        self.host = host
        self.http1Enabled = http1
    }

    deinit {
        try? stop()
        try? shutdown()
    }

    // MARK: - Lifecycle

    package func start() throws(ServerOperationError) {
        let canStart: Bool = lock.withLock {
            guard _state == .initialized || _state == .stopped else {
                return false
            }
            _state = .starting
            return true
        }
        guard canStart else {
            throw .alreadyRunningError
        }

        do {
            let channel = try bootstrap.bind(host: host, port: Int(port)).wait()
            lock.withLock {
                _serverChannel = channel
                _state = .running
            }
        } catch {
            lock.withLock { _state = .stopped }
            throw .other(error)
        }
    }
    package func wait() throws(ServerOperationError) {
        guard let channel = lock.withLock({ _serverChannel }) else {
            throw .notRunningError
        }

        do {
            try channel.closeFuture.wait()
        } catch {
            throw .other(error)
        }
    }
    package func stop() throws(ServerOperationError) {
        let serverChannel: Channel? = lock.withLock { () -> Channel? in
            guard _state == .running else {
                return nil
            }
            _state = .stopping
            let channel = _serverChannel
            _serverChannel = nil
            return channel
        }
        guard let serverChannel else {
            throw .notRunningError
        }

        do {
            try closeAllChannels()
            try serverChannel.close().wait()
            lock.withLock { _state = .stopped }
        } catch {
            lock.withLock { _state = .stopped }
            throw .other(error)
        }
    }

    package func shutdown() throws(ServerOperationError) {
        let canShutdown: Bool = lock.withLock {
            guard _state == .stopped else {
                return false
            }
            _state = .shutdown
            return true
        }
        guard canShutdown else {
            throw .failShutdown
        }

        do {
            try group.syncShutdownGracefully()
        } catch {
            throw .other(error)
        }
    }

    // MARK: - Channel tracking

    /// Registers an accepted channel.
    ///
    /// Returns `false` when the server is no longer accepting connections, in
    /// which case the channel is closed immediately.
    @discardableResult
    package func addChannel(_ channel: Channel) -> Bool {
        let accepted: Bool = lock.withLock {
            switch _state {
            case .initialized, .starting, .running:
                _channels[ObjectIdentifier(channel)] = channel
                return true
            case .stopping, .stopped, .shutdown:
                return false
            }
        }

        if !accepted {
            channel.close(promise: nil)
        }
        return accepted
    }

    package func removeChannel(_ channel: Channel) {
        lock.withLock { () in
            _channels.removeValue(forKey: ObjectIdentifier(channel))
        }
    }

    package func isChannelTracked(_ channel: Channel) -> Bool {
        lock.withLock {
            _channels[ObjectIdentifier(channel)] != nil
        }
    }

    package var activeChannels: [Channel] {
        lock.withLock { Array(_channels.values) }
    }

    package var activeChannelCount: Int {
        lock.withLock { _channels.count }
    }

    /// Closes every tracked connection and clears the registry.
    package func closeAllChannels() throws(ServerOperationError) {
        let channels: [Channel] = lock.withLock {
            let snapshot = Array(_channels.values)
            _channels.removeAll()
            return snapshot
        }

        for channel in channels {
            do {
                try channel.close().wait()
            } catch {
                throw .other(error)
            }
        }
    }

    // MARK: - Pipeline composition

    /// Adds (or replaces) a handler applied to every new connection.
    ///
    /// Handlers are appended in insertion order after the built-in HTTP/1.1
    /// handlers, so they receive decoded `HTTPServerRequestPart` values.
    package func addPipelineHandler(
        named name: String,
        factory: @Sendable @escaping () -> any ChannelHandler
    ) throws(ServerOperationError) {
        try validatePipelineHandlerName(name)

        let handler = PipelineHandler(name: name, factory: factory)
        lock.withLock {
            if let index = _pipelineHandlers.firstIndex(where: { $0.name == name }) {
                _pipelineHandlers[index] = handler
            } else {
                _pipelineHandlers.append(handler)
            }
        }
    }

    @discardableResult
    package func removePipelineHandler(named name: String) -> Bool {
        lock.withLock {
            guard let index = _pipelineHandlers.firstIndex(where: { $0.name == name }) else {
                return false
            }
            _pipelineHandlers.remove(at: index)
            return true
        }
    }

    package func removeAllPipelineHandlers() {
        lock.withLock { _pipelineHandlers.removeAll() }
    }

    package func hasPipelineHandler(named name: String) -> Bool {
        lock.withLock {
            _pipelineHandlers.contains { $0.name == name }
        }
    }

    package var pipelineHandlerNames: [String] {
        lock.withLock { _pipelineHandlers.map(\.name) }
    }

    /// Sets an optional last step used to finish a connection pipeline, for
    /// example to install TLS or idle-timeout handlers.
    package func setPipelineConfigurator(
        _ configurator: (@Sendable (Channel) -> EventLoopFuture<Void>)?
    ) {
        lock.withLock { _pipelineConfigurator = configurator }
    }

    /// Builds the pipeline for a newly accepted channel.
    ///
    /// Order: connection tracker, HTTP/1.1 handlers (when enabled), registered
    /// handlers, then the optional configurator.
    package func makePipeline(for channel: Channel) -> EventLoopFuture<Void> {
        let configurator = lock.withLock { _pipelineConfigurator }
        let installed: EventLoopFuture<Void>

        if channel.eventLoop.inEventLoop {
            installed = channel.eventLoop.makeCompletedFuture(
                Result { try installHandlers(on: channel) }
            )
        } else {
            installed = channel.eventLoop.submit {
                try self.installHandlers(on: channel)
            }
        }

        guard let configurator else {
            return installed
        }
        return installed.flatMap { configurator(channel) }
    }

    // MARK: - Private

    private func installHandlers(on channel: Channel) throws {
        let handlers = lock.withLock { _pipelineHandlers }
        let pipeline = channel.pipeline.syncOperations
        let tracker = ChannelTrackingHandler(server: self)

        try pipeline.addHandler(tracker, name: Self.connectionTrackerHandlerName)

        if http1Enabled {
            let httpHandlers: [any ChannelHandler] = [
                HTTPResponseEncoder(),
                ByteToMessageHandler(HTTPRequestDecoder()),
                HTTPServerPipelineHandler()
            ]
            try pipeline.addHandlers(httpHandlers, position: .after(tracker))
        }

        for handler in handlers {
            try pipeline.addHandler(handler.factory(), name: handler.name)
        }
    }

    private func makeBootstrap() -> ServerBootstrap {
        ServerBootstrap(group: group)
            .serverChannelOption(.backlog, value: 256)
            .serverChannelOption(.socketOption(.so_reuseaddr), value: 1)
            // TCP_NODELAY is a TCP-level option. `socketOption` would send it at
            // SOL_SOCKET, which on Linux maps to SO_DEBUG and requires
            // CAP_NET_ADMIN, making every accepted connection fail.
            .childChannelOption(.tcpOption(.tcp_nodelay), value: 1)
            .childChannelInitializer { [weak self] channel in
                guard let self else {
                    return channel.close()
                }
                return self.makePipeline(for: channel)
            }
    }

    private func validatePipelineHandlerName(_ name: String) throws(ServerOperationError) {
        guard !name.isEmpty, !name.hasPrefix(Self.reservedHandlerPrefix) else {
            throw .invalidPipelineHandlerName(name)
        }
    }
}
