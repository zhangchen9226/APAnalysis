import XCTest
@testable import ExamMistakeAnalyzer

final class SourceTraceGatewayTests: XCTestCase {

    override func tearDown() {
        URLProtocolStub.handler = nil
        super.tearDown()
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: configuration)
    }

    private func makeGateway(token: String = "test-token") -> SourceTraceGateway {
        SourceTraceGateway(
            baseURL: URL(string: "https://trace.example.com")!,
            token: token,
            session: makeSession()
        )
    }

    func testTracePostsContractAndMinimalFields() async throws {
        let request = SourceTraceGatewayRequest(
            stemHash: "abc123",
            queryFragments: ["公共服务 基层治理"],
            options: ["精准", "精细"]
        )
        URLProtocolStub.handler = { urlRequest in
            XCTAssertEqual(urlRequest.httpMethod, "POST")
            XCTAssertEqual(urlRequest.url?.path, "/v2/source-traces")
            XCTAssertNotNil(urlRequest.value(forHTTPHeaderField: "Idempotency-Key"))
            XCTAssertEqual(urlRequest.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
            XCTAssertEqual(urlRequest.timeoutInterval, 25)
            let body = try XCTUnwrap(urlRequest.bodyData)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            XCTAssertEqual(json["stemHash"] as? String, "abc123")
            XCTAssertEqual(json["queryFragments"] as? [String], ["公共服务 基层治理"])
            XCTAssertFalse(json.keys.contains("userAnswer"))
            XCTAssertFalse(json.keys.contains("userReason"))
            XCTAssertFalse(json.keys.contains("tags"))
            XCTAssertFalse(json.keys.contains("image"))
            XCTAssertFalse(json.keys.contains("id"))

            let data = try JSONEncoder().encode(
                SourceTraceArtifactV2.fixture(resolution: .verifiedSource)
            )
            return (HTTPURLResponse(
                url: urlRequest.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!, data)
        }

        let artifact = try await makeGateway().trace(request)
        XCTAssertEqual(artifact.schemaVersion, 2)
        XCTAssertEqual(artifact.decision.resolution, .verifiedSource)
    }

    func testAllFiveResolutionsDecode() async throws {
        for resolution in SourceTraceResolution.allCases {
            let data = try JSONEncoder().encode(
                SourceTraceArtifactV2.fixture(resolution: resolution)
            )
            URLProtocolStub.handler = { request in
                (HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: nil
                )!, data)
            }
            let decoded = try await makeGateway().trace(.fixtureRequest)
            XCTAssertEqual(decoded.decision.resolution, resolution)
        }
    }

    func testOversizedResponseRejected() async {
        URLProtocolStub.handler = { request in
            (HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!, Data(repeating: 0x41, count: 96 * 1024 + 1))
        }
        do {
            _ = try await makeGateway().trace(.fixtureRequest)
            XCTFail("期望超大响应被拒绝")
        } catch let error as SourceTraceGatewayError {
            XCTAssertEqual(error, .oversizedResponse)
        } catch {
            XCTFail("意外错误 \(error)")
        }
    }

    func testHTTPStatusMapping() async {
        let cases: [(Int, SourceTraceGatewayError)] = [
            (401, .unauthorized),
            (422, .unprocessable),
            (429, .rateLimited),
            (503, .providerUnavailable),
            (504, .timeout),
            (418, .httpStatus(418)),
        ]
        for (code, expected) in cases {
            URLProtocolStub.handler = { request in
                (HTTPURLResponse(
                    url: request.url!,
                    statusCode: code,
                    httpVersion: nil,
                    headerFields: nil
                )!, Data())
            }
            do {
                _ = try await makeGateway().trace(.fixtureRequest)
                XCTFail("期望 HTTP \(code) 抛错")
            } catch let error as SourceTraceGatewayError {
                XCTAssertEqual(error, expected)
            } catch {
                XCTFail("意外错误 \(error)")
            }
        }
    }

    func testUnknownSchemaRejected() async throws {
        var artifact = SourceTraceArtifactV2.fixture(resolution: .notFound)
        artifact.schemaVersion = 3
        let data = try JSONEncoder().encode(artifact)
        URLProtocolStub.handler = { request in
            (HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!, data)
        }
        do {
            _ = try await makeGateway().trace(.fixtureRequest)
            XCTFail("期望未知 schema 被拒绝")
        } catch let error as SourceTraceGatewayError {
            XCTAssertEqual(error, .unknownSchema(3))
        } catch {
            XCTFail("意外错误 \(error)")
        }
    }

    func testParentTaskCancellationPropagates() async {
        URLProtocolStub.handler = { request in
            Thread.sleep(forTimeInterval: 0.3)
            return (HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!, Data())
        }
        let gateway = makeGateway()
        let task = Task {
            try await gateway.trace(.fixtureRequest)
        }
        try? await Task.sleep(nanoseconds: 50_000_000)
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("期望取消")
        } catch is CancellationError {
            // 取消正确传播
        } catch {
            XCTFail("意外错误 \(error)")
        }
    }

    func testGatewayErrorsNeverExposeToken() {
        let descriptions = [
            SourceTraceGatewayError.unauthorized.errorDescription,
            SourceTraceGatewayError.serviceUnavailable.errorDescription,
            SourceTraceGatewayError.timeout.errorDescription,
            SourceTraceGatewayError.httpStatus(500).errorDescription,
        ]
        for description in descriptions {
            XCTAssertFalse(description?.contains("secret-token") ?? false)
        }
    }

    func testAppSettingsReadsTokenFromKeychain() {
        let keychain = KeychainStub()
        keychain.save("tok-abc", for: "source_trace_service_token")
        let settings = AppSettings(defaults: .empty, keychain: keychain)
        XCTAssertEqual(settings.sourceTraceServiceToken, "tok-abc")
        XCTAssertTrue(settings.hasSourceTraceServiceToken)
    }

    func testMakeSourceTraceGatewayValidatesHTTPSAndToken() {
        let settings = AppSettings(defaults: .empty, keychain: KeychainStub())
        XCTAssertNil(settings.makeSourceTraceGateway())

        settings.sourceTraceServiceToken = "tok"
        XCTAssertNotNil(settings.makeSourceTraceGateway())

        settings.sourceTraceServiceBaseURL = "http://evil.example.com"
        XCTAssertNil(settings.makeSourceTraceGateway())
    }
}

// MARK: - 测试夹具

extension SourceTraceGatewayRequest {
    static var fixtureRequest: SourceTraceGatewayRequest {
        SourceTraceGatewayRequest(
            stemHash: "abc123",
            queryFragments: ["公共服务 基层治理"],
            options: nil
        )
    }
}
