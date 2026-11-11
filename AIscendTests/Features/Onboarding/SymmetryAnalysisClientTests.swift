import Foundation
import Testing
@testable import AIscend

@Suite(.serialized)
struct SymmetryAnalysisClientTests {
    @Test func completedScanDoesNotReuseOldSidePhoto() throws {
        let userID = "draft-test-\(UUID().uuidString)"
        try ScanCaptureDraftStore.save(front: Data([1]), side: Data([2]), userID: userID)
        ScanCaptureDraftStore.markCompleted(userID: userID)
        #expect(ScanCaptureDraftStore.load(userID: userID) == nil)
        try ScanCaptureDraftStore.savePhoto(Data([3]), side: false, userID: userID)
        #expect(ScanCaptureDraftStore.load(userID: userID) == nil)
        try ScanCaptureDraftStore.savePhoto(Data([4]), side: true, userID: userID)
        #expect(ScanCaptureDraftStore.load(userID: userID)?.front == Data([3]))
        #expect(ScanCaptureDraftStore.load(userID: userID)?.side == Data([4]))
        ScanCaptureDraftStore.markCompleted(userID: userID)
    }

    @Test func missingEndpointDoesNotSendRequest() async {
        let client = SymmetryAnalysisClient(endpoint: nil)
        do {
            _ = try await client.analyze(frontalImageData: Data([1, 2, 3]))
            Issue.record("Expected NOT_CONFIGURED")
        } catch { #expect(error is SymmetryAnalysisError) }
    }

    @Test func sendsFrontalImageAsUnauthenticatedMultipartFormData() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SymmetryTestURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        SymmetryTestURLProtocol.handler = { request in
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
            #expect(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
            let body = request.httpBody ?? Data()
            #expect(body.range(of: Data("name=\"frontal\"".utf8)) != nil)
            #expect(body.range(of: Data([0x00, 0xFF, 0x01])) != nil)
            return (200, Data("{\"score\":84.5,\"best_point\":{\"name\":\"Eye symmetry\",\"score\":91},\"weakest_point\":{\"name\":\"Jaw symmetry\",\"score\":72}}".utf8))
        }
        let client = SymmetryAnalysisClient(endpoint: URL(string: "https://example.com/symmetry"), session: session)
        let result = try await client.analyze(frontalImageData: Data([0x00, 0xFF, 0x01]))
        #expect(result.score == 84.5)
        #expect(result.best_point?.name == "Eye symmetry")
        #expect(result.weakest_point?.name == "Jaw symmetry")
    }

    @Test func outOfRangeScoreIsRejected() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SymmetryTestURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        SymmetryTestURLProtocol.handler = { _ in
            (200, Data("{\"score\":101,\"best_point\":{\"name\":\"Eyes\",\"score\":91},\"weakest_point\":{\"name\":\"Jaw\",\"score\":72}}".utf8))
        }
        let client = SymmetryAnalysisClient(endpoint: URL(string: "https://example.com/symmetry"), session: session)
        do {
            _ = try await client.analyze(frontalImageData: Data([1]))
            Issue.record("Expected invalidResult")
        } catch { #expect(error is SymmetryAnalysisError) }
    }

    @Test func missingServerSelectedFeatureIsRejected() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SymmetryTestURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        SymmetryTestURLProtocol.handler = { _ in
            (200, Data("{\"score\":84.5,\"best_point\":{\"name\":\"Eyes\",\"score\":91}}".utf8))
        }
        let client = SymmetryAnalysisClient(endpoint: URL(string: "https://example.com/symmetry"), session: session)
        do {
            _ = try await client.analyze(frontalImageData: Data([1]))
            Issue.record("Expected invalidResult")
        } catch { #expect(error is SymmetryAnalysisError) }
    }
}

private final class SymmetryTestURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        // URLSession hands protocols the body as a stream, not httpBody.
        var request = self.request
        if request.httpBody == nil, let stream = request.httpBodyStream {
            var body = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            stream.open()
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                guard count > 0 else { break }
                body.append(buffer, count: count)
            }
            stream.close()
            request.httpBody = body
        }
        let (status, data) = Self.handler!(request)
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
