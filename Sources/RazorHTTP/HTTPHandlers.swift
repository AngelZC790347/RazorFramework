import NIOConcurrencyHelpers
import NIOCore

/// A handler registered in the pipeline of every accepted connection.
///
/// The server stores a factory instead of a handler instance because channel
/// handlers are not shareable: every connection needs its own instance.
package struct PipelineHandler: Sendable {
    package let name: String
    package let factory: @Sendable () -> any ChannelHandler

    package init(name: String, factory: @Sendable @escaping () -> any ChannelHandler) {
        self.name = name
        self.factory = factory
    }
}

/// Keeps `Server` in sync with the currently open connections.
package final class ChannelTrackingHandler: ChannelInboundHandler, @unchecked Sendable {
    package typealias InboundIn = NIOAny

    private weak var server: Server?

    package init(server: Server) {
        self.server = server
    }

    package func channelActive(context: ChannelHandlerContext) {
        server?.addChannel(context.channel)
        context.fireChannelActive()
    }

    package func channelInactive(context: ChannelHandlerContext) {
        server?.removeChannel(context.channel)
        context.fireChannelInactive()
    }
}
