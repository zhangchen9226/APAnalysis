import XCTest
@testable import ExamMistakeAnalyzer

final class BaiduWebSearchServiceTests: XCTestCase {
    private var session: URLSession!

    override func setUp() {
        super.setUp()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        session = URLSession(configuration: configuration)
    }

    override func tearDown() {
        URLProtocolStub.handler = nil
        session.invalidateAndCancel()
        super.tearDown()
    }

    func testSearchBuildsOfficialRequestAndDecodesOnlyWebReferences() async throws {
        URLProtocolStub.handler = { request in
            XCTAssertEqual(request.url?.absoluteString, "https://qianfan.baidubce.com/v2/ai_search/web_search")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-key")
            let body = try XCTUnwrap(request.bodyData)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
            XCTAssertEqual((json["messages"] as? [[String: String]])?.first?["content"], "\"精确原文片段\"")
            XCTAssertEqual(json["search_source"] as? String, "baidu_search_v2")
            XCTAssertEqual((json["resource_type_filter"] as? [[String: Any]])?.first?["top_k"] as? Int, 20)

            let data = Data("""
            {"references":[
              {"title":"原始报道","url":"https://example.com/a","website":"示例网","snippet":"正文摘要","date":"2024-01-02","type":"web"},
              {"title":"视频","url":"https://video.example/v","website":"视频站","content":"视频内容","type":"video"},
              {"title":"备用字段","url":"https://example.com/b","web_anchor":"备用站名","content":"正文片段","type":"web"}
            ]}
            """.utf8)
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, data)
        }

        let results = try await BaiduWebSearchService(apiKey: "test-key", session: session).search(query: "\"精确原文片段\"")

        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results[0], SourceCandidate(
            title: "原始报道",
            url: "https://example.com/a",
            siteName: "示例网",
            snippet: "正文摘要",
            publishedAtText: "2024-01-02"
        ))
        XCTAssertEqual(results[1].siteName, "备用站名")
        XCTAssertEqual(results[1].snippet, "正文片段")
    }

    func testHTTPErrorDoesNotExposeKeyOrResponseBody() async {
        URLProtocolStub.handler = { request in
            let data = Data("{\"message\":\"secret server details\"}".utf8)
            return (HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!, data)
        }

        do {
            _ = try await BaiduWebSearchService(apiKey: "private-key", session: session).search(query: "query")
            XCTFail("Expected an error")
        } catch {
            let message = error.localizedDescription
            XCTAssertTrue(message.contains("401"))
            XCTAssertFalse(message.contains("private-key"))
            XCTAssertFalse(message.contains("secret server details"))
        }
    }

    func testMissingKeyAndMalformedResponseHaveSanitizedErrors() async {
        do {
            _ = try await BaiduWebSearchService(apiKey: " ").search(query: "query")
            XCTFail("Expected missing key")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("百度搜索 API Key"))
        }

        URLProtocolStub.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("not-json".utf8))
        }
        do {
            _ = try await BaiduWebSearchService(apiKey: "key", session: session).search(query: "query")
            XCTFail("Expected decoding error")
        } catch {
            XCTAssertEqual(error.localizedDescription, "百度搜索返回格式无法解析。")
        }
    }
}

private extension URLRequest {
    var bodyData: Data? {
        if let httpBody { return httpBody }
        guard let stream = httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
