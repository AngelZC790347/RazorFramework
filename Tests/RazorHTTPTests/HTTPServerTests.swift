import Foundation
import NIOCore
import NIOEmbedded
import Testing

@testable import RazorHTTP

@Suite("Server Integration", .serialized)
struct ServerIntegrationTests {
    @Test("Routing handler")
    func routingHandler() async throws {
        let server = Server()
        try server.start()
        #expect(server.pipelineHandlerNames.count == 0)
        try server.addPipelineHandler(named: "routing") {
            RoutingHandler()
        }
        #expect(server.pipelineHandlerNames.count == 1)
        defer { try? server.stop() }
        // Tu prueba con Fetch
        let response = try await Fetch.get(server.domain + "/")
        #expect(!response.isOk)
        #expect(response.status == 404)

        let responseExpected = Data("Not Found\n".utf8)
        #expect(response.data == responseExpected)

        let response2 = try await Fetch.get(server.domain + "/test")
        #expect(response2.isOk)
        #expect(response2.status == 200)

        let expected = Data("TEST\n".utf8)
        #expect(response2.data == expected)
    }

    @Test("Server starts and stops correctly")
    func lifecycle() throws {
        let server = Server()
        try server.start()

        #expect(server.isRunning)

        try server.stop()

        #expect(!server.isRunning)
    }

    @Test("Server can be restarted")
    func restart() throws {
        let server = Server()

        try server.start()
        try server.stop()
        try server.start()

        #expect(server.isRunning)

        try server.stop()
    }

    @Test("Server cannot start twice")
    func cannotStartTwice() throws {
        let server = Server()
        try server.start()

        #expect(throws: ServerOperationError.self) {
            try server.start()
        }

        try server.stop()
    }

    @Test("Server cannot stop when already stopped")
    func cannotStopTwice() {
        let server = Server()

        #expect(throws: ServerOperationError.self) {
            try server.stop()
        }
    }
}
