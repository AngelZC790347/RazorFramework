import NIOConcurrencyHelpers
import NIOCore
import NIOHTTP1

public protocol RequestHandler: Sendable {
    func handle(_ request: Request) async throws -> Response
}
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
        print(
            "[Razor] Connection active: \(context.channel.remoteAddress?.description ?? "unknown")")
        server?.addChannel(context.channel)
        context.fireChannelActive()
    }
    package func channelInactive(context: ChannelHandlerContext) {
        print("[Razor] Connection inactive")
        server?.removeChannel(context.channel)
        context.fireChannelInactive()
    }
    // package func channelActive(context: ChannelHandlerContext) {
    //     server?.addChannel(context.channel)
    //     context.fireChannelActive()
    // }
    // package func channelInactive(context: ChannelHandlerContext) {
    //     server?.removeChannel(context.channel)
    //     context.fireChannelInactive()
    // }
}

public final class HTTPerverHandler: ChannelInboundHandler, @unchecked Sendable {
    public typealias InboundIn = HTTPServerRequestPart
    private let requestHandler: any RequestHandler
    private var requestHead: HTTPRequestHead?
    private var requestBody: ByteBuffer?
    public init(requestHandler: any RequestHandler) {
        self.requestHandler = requestHandler
    }
    public func channelRead(
        context: ChannelHandlerContext,
        data: NIOAny
    ) {
        let part = unwrapInboundIn(data)
        switch part {
        case .head(let head):
            requestHead = head
            requestBody = context.channel.allocator.buffer(capacity: 0)
        case .body(var buffer):
            requestBody?.writeBuffer(&buffer)
        case .end:
            guard let head = requestHead,
                let body = requestBody
            else {
                return
            }
            requestHead = nil
            requestBody = nil
            let request = Request(
                method: HTTPMethod(head.method.rawValue),
                uri: head.uri,
                headers: HTTPHeaders(head.headers),
                body: body,
                params: [:],
                remoteAddress: context.remoteAddress
            )
            let handler = requestHandler
            let writer = HTTPResponseWriter(context: context)
            Task {
                do {
                    let response = try await handler.handle(request)
                    writer.write(response)
                } catch {
                    writer.writeError()
                }
            }
        }
    }
    private static func write(
        _ response: Response,
        context: ChannelHandlerContext
    ) {
        guard context.channel.isActive else { return }
        context.write(
            NIOAny(HTTPServerResponsePart.head(response.head)),
            promise: nil
        )
        context.write(
            NIOAny(HTTPServerResponsePart.body(.byteBuffer(response.body))),
            promise: nil
        )
        context.writeAndFlush(
            NIOAny(HTTPServerResponsePart.end(nil)),
            promise: nil
        )
    }
    private static func writeError(
        context: ChannelHandlerContext
    ) {
        guard context.channel.isActive else { return }
        var body = context.channel.allocator.buffer(capacity: 21)
        body.writeString("Internal Server Error")
        let headers = HTTPHeaders([
            ("content-type", "text/plain; charset=utf-8"),
            ("content-length", "\(body.readableBytes)")
        ])
        let head = HTTPResponseHead(
            version: .http1_1,
            status: .internalServerError,
            headers: headers.nioHeaders
        )
        context.write(
            NIOAny(HTTPServerResponsePart.head(head)),
            promise: nil
        )
        context.write(
            NIOAny(HTTPServerResponsePart.body(.byteBuffer(body))),
            promise: nil
        )
        context.writeAndFlush(
            NIOAny(HTTPServerResponsePart.end(nil)),
            promise: nil
        )
    }

}

private final class HTTPResponseWriter: @unchecked Sendable {
    private let context: ChannelHandlerContext
    init(context: ChannelHandlerContext) {
        self.context = context
    }
    func write(_ response: Response) {
        context.eventLoop.execute { [self] in
            guard context.channel.isActive else { return }
            context.write(
                NIOAny(HTTPServerResponsePart.head(response.head)),
                promise: nil
            )
            context.write(
                NIOAny(HTTPServerResponsePart.body(.byteBuffer(response.body))),
                promise: nil
            )
            context.writeAndFlush(
                NIOAny(HTTPServerResponsePart.end(nil)),
                promise: nil
            )
        }
    }
    func writeError() {
        context.eventLoop.execute { [self] in
            guard context.channel.isActive else { return }
            var body = context.channel.allocator.buffer(capacity: 21)
            body.writeString("Internal Server Error")
            let head = HTTPResponseHead(
                version: .http1_1,
                status: .internalServerError,
                headers: NIOHTTP1.HTTPHeaders([
                    ("content-type", "text/plain; charset=utf-8"),
                    ("content-length", "\(body.readableBytes)")
                ])
            )
            context.write(
                NIOAny(HTTPServerResponsePart.head(head)),
                promise: nil
            )
            context.write(
                NIOAny(HTTPServerResponsePart.body(.byteBuffer(body))),
                promise: nil
            )
            context.writeAndFlush(
                NIOAny(HTTPServerResponsePart.end(nil)),
                promise: nil
            )
        }
    }
}
