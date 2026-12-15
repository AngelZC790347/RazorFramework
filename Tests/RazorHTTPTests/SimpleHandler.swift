import NIOCore
import NIOHTTP1
import RazorHTTP

struct TRequest {
    let body: ByteBuffer
    let cookies: [String: String]
    let headers: NIOHTTP1.HTTPHeaders
    let method: NIOHTTP1.HTTPMethod
    let uri: String
}

func callback(request: TRequest, allocator: ByteBufferAllocator) -> (
    ByteBuffer, status: HTTPResponseStatus
) {
    var buffer = allocator.buffer(capacity: 10)
    var status: HTTPResponseStatus = .accepted
    if request.method == .GET && request.uri == "/test" {
        buffer.writeString("TEST\n")
        status = .ok
    } else {
        buffer.writeString("Not Found\n")
        status = .notFound
    }
    return (buffer, status)
}

class RoutingHandler: ChannelInboundHandler {
    public typealias InboundIn = HTTPServerRequestPart
    public typealias OutboundOut = HTTPServerResponsePart
    private var head: HTTPRequestHead?
    private var body: ByteBuffer?
    private let maxBodySize = 1024 * 1024
    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let part = self.unwrapInboundIn(data)
        switch part {
        case .head(let head):
            self.head = head
            self.body = context.channel.allocator.buffer(capacity: 0)
        case .body(var chunk):
            guard var body else { return }
            guard body.readableBytes + chunk.readableBytes <= maxBodySize else {
                context.close(promise: nil)
                return
            }
            body.writeBuffer(&chunk)
            self.body = body
        case .end:
            guard let head, let body else { return }
            let request = TRequest(
                body: body,
                cookies: [:],
                headers: head.headers,
                method: head.method,
                uri: head.uri
            )

            let (responseBody, status) = callback(
                request: request,
                allocator: context.channel.allocator
            )
            // let status: HTTPResponseStatus =
            //     head.method == .GET ? .ok : .notFound
            var headers = NIOHTTP1.HTTPHeaders()
            headers.add(name: "content-type", value: "text/plain; charset=utf-8")
            headers.add(
                name: "content-length",
                value: String(responseBody.readableBytes)
            )
            let responseHead = HTTPResponseHead(
                version: head.version,
                status: status,
                headers: headers
            )
            context.write(wrapOutboundOut(.head(responseHead)), promise: nil)
            context.write(
                wrapOutboundOut(.body(.byteBuffer(responseBody))),
                promise: nil
            )
            context.writeAndFlush(wrapOutboundOut(.end(nil)), promise: nil)
            self.head = nil
            self.body = nil
        }
    }
}
