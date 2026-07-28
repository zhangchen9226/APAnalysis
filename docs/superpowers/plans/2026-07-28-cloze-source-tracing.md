# Cloze Source Tracing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Automatically trace uploaded cloze questions to the most credible original article while filtering reposts, persisting evidence, and never blocking question capture.

**Architecture:** Extend the existing OCR structuring response with a cloze subtype, then run a focused `SourceTracingService` pipeline: deterministic query generation → Baidu Web Search → local filtering/ranking → DeepSeek assessment → local validation. Keep external services behind injectable async closures so ViewModels and ranking rules remain deterministic and testable.

**Tech Stack:** Swift 5, SwiftUI, SwiftData, Foundation `URLSession`, async/await, Keychain, XCTest; iOS 17 and macOS 14; no third-party dependencies.

## Global Constraints

- Support both iOS 17 and macOS 14 targets.
- Do not add a backend or third-party dependency.
- Store the Baidu API Key only in Keychain; never hardcode, export, persist in UserDefaults, or include it in logs/errors.
- Automatically trace only questions classified as cloze; ordinary questions must make zero Baidu requests.
- Use no more than three Baidu searches and five DeepSeek assessment candidates per question.
- Do not bypass authentication, paywalls, CAPTCHAs, or anti-crawling controls.
- Do not persist full article text; persist only result metadata, evidence, and compact candidate metadata.
- Search, assessment, missing configuration, and network failures must never block OCR, saving, later questions, or normal AI analysis.
- A top-ranked candidate is not automatically an original source; insufficient evidence must produce `unconfirmed`.
- Do not modify or commit the existing user-owned `UserInterfaceState.xcuserstate` change.

## File Structure

- Create `ExamMistakeAnalyzer/Models/SourceTrace.swift`: source-tracing enums and Codable value types.
- Create `ExamMistakeAnalyzer/Utils/SourceTraceEngine.swift`: pure cloze fallback, query generation, URL normalization, filtering, scoring, and final validation.
- Create `ExamMistakeAnalyzer/Services/BaiduWebSearchService.swift`: authenticated Baidu request/response transport.
- Create `ExamMistakeAnalyzer/Services/SourceTracingService.swift`: multi-query orchestration and DeepSeek assessment coordination.
- Modify `ExamMistakeAnalyzer/Services/DeepSeekService.swift`: OCR subtype output and constrained candidate assessment.
- Modify `ExamMistakeAnalyzer/Services/AppSettings.swift`: Baidu Keychain setting and service factory.
- Modify `ExamMistakeAnalyzer/Models/QuestionRecord.swift`: CloudKit-safe source metadata persistence.
- Modify `ExamMistakeAnalyzer/Services/ExportImportService.swift`: preserve source metadata in backups without exporting credentials.
- Modify `ExamMistakeAnalyzer/ViewModels/AddQuestionViewModel.swift`: automatic, non-blocking tracing per recognized draft.
- Modify `ExamMistakeAnalyzer/ViewModels/QuestionDetailViewModel.swift`: manual re-trace action.
- Modify `ExamMistakeAnalyzer/Views/Settings/SettingsView.swift`: Baidu credential UI.
- Modify `ExamMistakeAnalyzer/Views/AddQuestion/AddQuestionView.swift`: compact draft tracing status.
- Modify `ExamMistakeAnalyzer/Views/QuestionDetail/QuestionDetailView.swift`: evidence/result card and retry.
- Create `ExamMistakeAnalyzerTests/SourceTraceEngineTests.swift`: pure classification/ranking/validation tests.
- Create `ExamMistakeAnalyzerTests/URLProtocolStub.swift`: reusable deterministic HTTP fixture transport.
- Create `ExamMistakeAnalyzerTests/BaiduWebSearchServiceTests.swift`: request and decoding tests.
- Create `ExamMistakeAnalyzerTests/SourceTracingServiceTests.swift`: orchestration limit/fallback tests.
- Modify `ExamMistakeAnalyzerTests/AddQuestionViewModelTests.swift`: automatic trigger and failure isolation tests.
- Create `ExamMistakeAnalyzerTests/QuestionDetailViewModelTests.swift`: retry persistence tests.

---

### Task 1: Source-tracing domain model and deterministic engine

**Files:**
- Create: `ExamMistakeAnalyzer/Models/SourceTrace.swift`
- Create: `ExamMistakeAnalyzer/Utils/SourceTraceEngine.swift`
- Create: `ExamMistakeAnalyzerTests/SourceTraceEngineTests.swift`

**Interfaces:**
- Produces: `QuestionSubtype`, `SourceTraceStatus`, `SourceCandidate`, `SourceAssessment`, `SourceTraceResult`.
- Produces: `SourceTraceEngine.isCloze(stem:options:aiSubtype:) -> Bool`.
- Produces: `SourceTraceEngine.queries(for:) -> [String]`.
- Produces: `SourceTraceEngine.rank(_:against:) -> [SourceCandidate]`.
- Produces: `SourceTraceEngine.validatedResult(assessment:candidates:) -> SourceTraceResult`.

- [ ] **Step 1: Write failing tests for cloze detection and query limits**

```swift
func testClozeFallbackRequiresBlankInstructionAndWordOptions() {
    XCTAssertTrue(SourceTraceEngine.isCloze(
        stem: "依次填入画横线部分最恰当的一项是：文化需要不断____，才能保持活力。",
        options: ["传承 创新", "延续 固守", "传播 停滞", "继承 重复"],
        aiSubtype: nil
    ))
    XCTAssertFalse(SourceTraceEngine.isCloze(
        stem: "这段文字意在说明什么？",
        options: ["文化创新", "城市治理", "人才培养", "生态保护"],
        aiSubtype: nil
    ))
}

func testQueriesContainAtMostThreeDistinctQuotedPassages() {
    let queries = SourceTraceEngine.queries(
        for: "依次填入画横线部分最恰当的一项是：数字技术正在深刻改变公共服务的供给方式，也在重塑社会治理的基本逻辑。"
    )
    XCTAssertFalse(queries.isEmpty)
    XCTAssertLessThanOrEqual(queries.count, 3)
    XCTAssertEqual(Set(queries).count, queries.count)
    XCTAssertTrue(queries.allSatisfy { $0.hasPrefix("\"") && $0.hasSuffix("\"") })
}
```

- [ ] **Step 2: Run the focused tests and verify they fail**

Run:

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/SourceTraceEngineTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because `SourceTraceEngine` and source-tracing types do not exist.

- [ ] **Step 3: Add the minimal Codable model types**

```swift
enum QuestionSubtype: String, Codable {
    case cloze
    case other
}

enum SourceTraceStatus: String, Codable {
    case notApplicable, pending, tracing, confirmed, unconfirmed, missingConfiguration, failed
}

struct SourceCandidate: Codable, Equatable, Identifiable {
    var id: String { url }
    let title: String
    let url: String
    let siteName: String
    let snippet: String
    let publishedAtText: String
    var score: Double = 0
    var exclusionReason: String = ""
}

struct SourceAssessment: Codable, Equatable {
    let confirmed: Bool
    let selectedURL: String
    let confidence: Double
    let evidence: String
    let rejectionSummary: String
    let hasSourceChainGap: Bool
}

struct SourceTraceResult: Codable, Equatable {
    var status: SourceTraceStatus
    var sourceTitle = ""
    var sourceURL = ""
    var sourceSiteName = ""
    var sourcePublishedAtText = ""
    var confidence: Double = 0
    var evidence = ""
    var candidates: [SourceCandidate] = []
    var checkedAt: Date?
}
```

- [ ] **Step 4: Implement deterministic cloze detection and query generation**

```swift
enum SourceTraceEngine {
    static func isCloze(stem: String, options: [String], aiSubtype: QuestionSubtype?) -> Bool {
        if let aiSubtype { return aiSubtype == .cloze }
        let hasInstruction = ["依次填入", "填入画横线", "填入划横线", "最恰当的一项"].contains {
            stem.contains($0)
        }
        let hasBlank = ["____", "______", "横线", "空缺"].contains { stem.contains($0) }
        let compactOptions = options.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return hasInstruction && hasBlank && compactOptions.count >= 3
    }

    static func queries(for stem: String) -> [String] {
        let cleaned = stem
            .replacingOccurrences(
                of: #"^\s*\d+[\.、]\s*|依次填入[^：:。]*[：:]?|填入[^：:。]*[：:]?|_{2,}|-{2,}"#,
                with: " ",
                options: .regularExpression
            )
            .replacingOccurrences(of: #"\s+"#, with: "", options: .regularExpression)
        let sentences = cleaned
            .components(separatedBy: CharacterSet(charactersIn: "。！？；"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 18 }
        var passages = sentences.flatMap { sentence -> [String] in
            guard sentence.count > 35 else { return [sentence] }
            return [String(sentence.prefix(35)), String(sentence.suffix(35))]
        }
        if passages.isEmpty, cleaned.count >= 18 {
            passages = [String(cleaned.prefix(35))]
        }
        var seen = Set<String>()
        return passages
            .filter { seen.insert($0).inserted }
            .prefix(3)
            .map { "\"\($0)\"" }
    }
}
```

- [ ] **Step 5: Add failing tests for repost filtering, ranking, and validation**

```swift
func testRankExcludesQuestionBankAndMarksExplicitRepost() {
    let candidates = [
        SourceCandidate(title: "公务员考试每日一题", url: "https://exam.example.com/1",
                        siteName: "题库", snippet: "答案解析", publishedAtText: "2024-01-01"),
        SourceCandidate(title: "转载：让文化焕发活力", url: "https://news.example.com/repost",
                        siteName: "某网", snippet: "来源：人民日报 文化需要不断创新", publishedAtText: "2024-01-02"),
        SourceCandidate(title: "让文化焕发活力", url: "https://paper.people.com.cn/original",
                        siteName: "人民日报", snippet: "文化需要不断创新才能保持活力", publishedAtText: "2024-01-01")
    ]
    let ranked = SourceTraceEngine.rank(candidates, against: "文化需要不断创新才能保持活力")
    XCTAssertEqual(ranked.first?.url, "https://paper.people.com.cn/original")
    XCTAssertFalse(ranked.contains { $0.url.contains("exam.example.com") })
    XCTAssertEqual(ranked.first { $0.url.contains("repost") }?.exclusionReason, "页面标明转载或其他来源")
}

func testAssessmentCannotSelectURLOutsideCandidates() {
    let candidates = [SourceCandidate(title: "原文", url: "https://a.example/original",
                                      siteName: "A", snippet: "连续匹配原文片段", publishedAtText: "2024-01-01")]
    let assessment = SourceAssessment(confirmed: true, selectedURL: "https://invented.example/x",
                                      confidence: 0.99, evidence: "模型生成链接",
                                      rejectionSummary: "", hasSourceChainGap: false)
    XCTAssertEqual(
        SourceTraceEngine.validatedResult(assessment: assessment, candidates: candidates).status,
        .unconfirmed
    )
}
```

- [ ] **Step 6: Implement URL normalization, filtering, scoring, and final validation**

```swift
static func normalizedURL(_ raw: String) -> String? {
    guard var components = URLComponents(string: raw),
          ["http", "https"].contains(components.scheme?.lowercased() ?? ""),
          components.host != nil else { return nil }
    components.fragment = nil
    components.queryItems = components.queryItems?.filter {
        !["utm_source", "utm_medium", "utm_campaign", "spm", "from"].contains($0.name.lowercased())
    }
    return components.url?.absoluteString
}

static func rank(_ candidates: [SourceCandidate], against stem: String) -> [SourceCandidate] {
    let questionBankSignals = ["题库", "答案", "解析", "培训", "文库", "论坛", "问答"]
    let repostSignals = ["转载", "转自", "来源：", "原载于"]
    let passages = queries(for: stem).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
    var seen = Set<String>()
    return candidates.compactMap { input -> SourceCandidate? in
        guard let url = normalizedURL(input.url), seen.insert(url).inserted else { return nil }
        let searchable = input.title + input.siteName + input.snippet
        guard !questionBankSignals.contains(where: searchable.contains) else { return nil }
        let hits = passages.filter(searchable.contains).count
        let compactStem = stem.replacingOccurrences(of: #"[^\p{Han}A-Za-z0-9]"#,
                                                    with: "", options: .regularExpression)
        let compactSnippet = input.snippet.replacingOccurrences(of: #"[^\p{Han}A-Za-z0-9]"#,
                                                                with: "", options: .regularExpression)
        let prefixHit = String(compactStem.prefix(18))
        let coverage = Double(hits) / Double(max(passages.count, 1))
            + ((!prefixHit.isEmpty && compactSnippet.contains(prefixHit)) ? 0.35 : 0)
        var candidate = SourceCandidate(
            title: input.title, url: url, siteName: input.siteName,
            snippet: input.snippet, publishedAtText: input.publishedAtText,
            score: min(coverage, 1)
        )
        if repostSignals.contains(where: searchable.contains) {
            candidate.exclusionReason = "页面标明转载或其他来源"
            candidate.score = min(candidate.score, 0.4)
        }
        return candidate
    }
    .sorted {
        if $0.exclusionReason.isEmpty != $1.exclusionReason.isEmpty {
            return $0.exclusionReason.isEmpty
        }
        if $0.score != $1.score { return $0.score > $1.score }
        return $0.publishedAtText < $1.publishedAtText
    }
}

static func validatedResult(
    assessment: SourceAssessment,
    candidates: [SourceCandidate]
) -> SourceTraceResult {
    guard assessment.confirmed,
          !assessment.hasSourceChainGap,
          assessment.confidence >= 0.75,
          let selected = candidates.first(where: { $0.url == assessment.selectedURL }),
          selected.exclusionReason.isEmpty,
          selected.score >= 0.6 else {
        return SourceTraceResult(status: .unconfirmed, evidence: assessment.evidence,
                                 candidates: candidates, checkedAt: .now)
    }
    return SourceTraceResult(status: .confirmed, sourceTitle: selected.title,
                             sourceURL: selected.url, sourceSiteName: selected.siteName,
                             sourcePublishedAtText: selected.publishedAtText,
                             confidence: assessment.confidence, evidence: assessment.evidence,
                             candidates: candidates, checkedAt: .now)
}
```

- [ ] **Step 7: Run the engine tests**

Run the Step 2 command.

Expected: PASS for classification, query count, URL normalization, repost filtering, candidate ordering, and constrained validation.

- [ ] **Step 8: Commit the domain and engine**

```bash
git add ExamMistakeAnalyzer/Models/SourceTrace.swift ExamMistakeAnalyzer/Utils/SourceTraceEngine.swift ExamMistakeAnalyzerTests/SourceTraceEngineTests.swift
git commit -m "feat: add source tracing engine"
```

---

### Task 2: Baidu Web Search transport

**Files:**
- Create: `ExamMistakeAnalyzer/Services/BaiduWebSearchService.swift`
- Create: `ExamMistakeAnalyzerTests/URLProtocolStub.swift`
- Create: `ExamMistakeAnalyzerTests/BaiduWebSearchServiceTests.swift`

**Interfaces:**
- Consumes: `SourceCandidate`.
- Produces for tests: `URLProtocolStub.handler` and `URLSession.stubbed`.
- Produces: `BaiduWebSearchService.init(apiKey:session:)`.
- Produces: `BaiduWebSearchService.search(query:count:) async throws -> [SourceCandidate]`.

- [ ] **Step 1: Add the reusable URLProtocol fixture and failing request/decoding test**

```swift
final class URLProtocolStub: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            let handler = try XCTUnwrap(Self.handler)
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    override func stopLoading() {}
}

extension URLSession {
    static var stubbed: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: configuration)
    }
}

func testSearchSendsBaiduRequestAndDecodesReferences() async throws {
    URLProtocolStub.handler = { request in
        XCTAssertEqual(request.url?.absoluteString,
                       "https://qianfan.baidubce.com/v2/ai_search/web_search")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-key")
        let body = try XCTUnwrap(request.httpBody)
        XCTAssertTrue(String(decoding: body, as: UTF8.self).contains("\"top_k\":20"))
        let json = """
        {"request_id":"r1","references":[{
          "title":"原文标题","url":"https://example.com/a","website":"权威媒体",
          "content":"连续原文片段","date":"2024-01-01 08:00:00","type":"web"
        }]}
        """
        return (HTTPURLResponse(url: request.url!, statusCode: 200,
                                httpVersion: nil, headerFields: nil)!, Data(json.utf8))
    }
    let service = BaiduWebSearchService(apiKey: "test-key", session: .stubbed)
    let results = try await service.search(query: "\"连续原文片段\"", count: 20)
    XCTAssertEqual(results.first?.siteName, "权威媒体")
    XCTAssertEqual(results.first?.publishedAtText, "2024-01-01 08:00:00")
}
```

- [ ] **Step 2: Run the service tests and verify they fail**

Run:

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/BaiduWebSearchServiceTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because the service does not exist.

- [ ] **Step 3: Implement request DTOs, response DTOs, and sanitized errors**

```swift
enum BaiduWebSearchError: LocalizedError {
    case missingAPIKey, invalidResponse, httpStatus(Int), decoding
    var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "尚未配置百度搜索 API Key。"
        case .invalidResponse: return "百度搜索没有返回有效响应。"
        case .httpStatus(let code): return "百度搜索请求失败（HTTP \(code)）。"
        case .decoding: return "百度搜索结果解析失败。"
        }
    }
}

private struct SearchRequest: Encodable {
    struct Message: Encodable { let role: String; let content: String }
    struct ResourceFilter: Encodable { let type: String; let top_k: Int }
    let messages: [Message]
    let search_source = "baidu_search_v2"
    let resource_type_filter: [ResourceFilter]
}

private struct SearchResponse: Decodable {
    struct Reference: Decodable {
        let title: String?
        let url: String?
        let website: String?
        let content: String?
        let snippet: String?
        let date: String?
        let type: String?
    }
    let references: [Reference]?
}
```

The error type must never carry the response body or authorization header.

- [ ] **Step 4: Implement the async search method**

```swift
func search(query: String, count: Int = 20) async throws -> [SourceCandidate] {
    guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw BaiduWebSearchError.missingAPIKey
    }
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.timeoutInterval = 30
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    request.httpBody = try JSONEncoder().encode(
        SearchRequest(messages: [.init(role: "user", content: query)],
                      resource_type_filter: [.init(type: "web", top_k: min(max(count, 1), 50))])
    )
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else {
        throw BaiduWebSearchError.invalidResponse
    }
    guard (200...299).contains(http.statusCode) else {
        throw BaiduWebSearchError.httpStatus(http.statusCode)
    }
    guard let decoded = try? JSONDecoder().decode(SearchResponse.self, from: data) else {
        throw BaiduWebSearchError.decoding
    }
    return (decoded.references ?? []).compactMap { item in
        guard item.type == nil || item.type == "web",
              let title = item.title, let url = item.url else { return nil }
        return SourceCandidate(
            title: title, url: url, siteName: item.website ?? "",
            snippet: item.content ?? item.snippet ?? "",
            publishedAtText: item.date ?? ""
        )
    }
}
```

- [ ] **Step 5: Add and pass tests for 401 redaction, missing fields, and non-web results**

```swift
func testHTTPErrorDoesNotExposeResponseBodyOrKey() async {
    URLProtocolStub.handler = { request in
        let response = HTTPURLResponse(url: request.url!, statusCode: 401,
                                       httpVersion: nil, headerFields: nil)!
        return (response, Data(#"{"message":"server detail test-key"}"#.utf8))
    }
    let service = BaiduWebSearchService(apiKey: "test-key", session: .stubbed)
    do {
        _ = try await service.search(query: "\"原文\"")
        XCTFail("应抛出鉴权错误")
    } catch {
        XCTAssertEqual(error.localizedDescription, "百度搜索请求失败（HTTP 401）。")
        XCTAssertFalse(error.localizedDescription.contains("server detail"))
        XCTAssertFalse(error.localizedDescription.contains("test-key"))
    }
}
```

Run the Step 2 command.

Expected: PASS.

- [ ] **Step 6: Commit the Baidu client**

```bash
git add ExamMistakeAnalyzer/Services/BaiduWebSearchService.swift ExamMistakeAnalyzerTests/URLProtocolStub.swift ExamMistakeAnalyzerTests/BaiduWebSearchServiceTests.swift
git commit -m "feat: add Baidu web search client"
```

---

### Task 3: DeepSeek cloze subtype and constrained source assessment

**Files:**
- Modify: `ExamMistakeAnalyzer/Services/DeepSeekService.swift:222-370`
- Create: `ExamMistakeAnalyzerTests/DeepSeekSourceAssessmentTests.swift`

**Interfaces:**
- Consumes: `QuestionSubtype`, `SourceCandidate`, `SourceAssessment`.
- Extends: `VisionOCRResult.questionSubtype: QuestionSubtype?`.
- Produces: `DeepSeekService.assessSource(stem:candidates:) async throws -> SourceAssessment`.

- [ ] **Step 1: Write failing decode tests for optional subtype compatibility**

```swift
func testVisionResultDecodesClozeSubtype() throws {
    let data = Data("""
    {"stem":"依次填入……","optionA":"传承 创新","optionB":"延续 固守",
     "optionC":"传播 停滞","optionD":"继承 重复","optionE":"",
     "rawText":"原文","questionSubtype":"cloze"}
    """.utf8)
    XCTAssertEqual(try JSONDecoder().decode(VisionOCRResult.self, from: data).questionSubtype, .cloze)
}

func testVisionResultStillDecodesWithoutSubtype() throws {
    let data = Data("""
    {"stem":"普通题","optionA":"A","optionB":"B","optionC":"C","optionD":"D",
     "optionE":"","rawText":"普通题"}
    """.utf8)
    XCTAssertNil(try JSONDecoder().decode(VisionOCRResult.self, from: data).questionSubtype)
}
```

- [ ] **Step 2: Run the DeepSeek focused tests and verify failure**

Run:

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/DeepSeekSourceAssessmentTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because `questionSubtype` and assessment API do not exist.

- [ ] **Step 3: Extend both OCR prompts and `VisionOCRResult`**

Add this JSON field to both recognition prompts:

```text
"questionSubtype": "若题目要求把词语/成语/短语依次填入文段空缺，填 cloze；否则填 other"
```

Add the optional property while preserving the current fallback initializer:

```swift
struct VisionOCRResult: Decodable {
    let stem: String
    let optionA: String
    let optionB: String
    let optionC: String
    let optionD: String
    let optionE: String?
    let rawText: String
    let questionSubtype: QuestionSubtype?

    init(stem: String, rawText: String) {
        self.stem = stem
        self.rawText = rawText
        optionA = ""; optionB = ""; optionC = ""; optionD = ""; optionE = nil
        questionSubtype = nil
    }
}
```

- [ ] **Step 4: Write a failing assessment transport test**

```swift
func testAssessmentReturnsOnlyStructuredCandidateDecision() async throws {
    URLProtocolStub.handler = { request in
        let body = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
        XCTAssertTrue(body.contains("只能从候选 URL 中选择"))
        XCTAssertTrue(body.contains("https:\\/\\/example.com\\/original"))
        let decision = #"{"confirmed":true,"selectedURL":"https://example.com/original","confidence":0.91,"evidence":"正文连续匹配且页面未标注转载","rejectionSummary":"其余页面较晚","hasSourceChainGap":false}"#
        let escaped = try JSONEncoder().encode(decision)
        let content = String(decoding: escaped, as: UTF8.self)
        let response = #"{"choices":[{"message":{"role":"assistant","content":\#(content)}}]}"#
        return (
            HTTPURLResponse(url: request.url!, statusCode: 200,
                            httpVersion: nil, headerFields: nil)!,
            Data(response.utf8)
        )
    }
    let service = DeepSeekService(apiKey: "test-key", session: .stubbed)
    let candidate = SourceCandidate(
        title: "原文", url: "https://example.com/original", siteName: "权威媒体",
        snippet: "正文连续匹配", publishedAtText: "2024-01-01", score: 0.9
    )
    let result = try await service.assessSource(stem: "题目正文", candidates: [candidate])
    XCTAssertEqual(result.selectedURL, candidate.url)
    XCTAssertEqual(result.confidence, 0.91, accuracy: 0.001)
    XCTAssertEqual(result.evidence, "正文连续匹配且页面未标注转载")
    XCTAssertFalse(result.hasSourceChainGap)
}
```

- [ ] **Step 5: Implement `assessSource` through the existing JSON chat helper**

```swift
func assessSource(stem: String, candidates: [SourceCandidate]) async throws -> SourceAssessment {
    let candidateJSON = String(
        data: try JSONEncoder().encode(Array(candidates.prefix(5))),
        encoding: .utf8
    ) ?? "[]"
    let content = try await freeformChat(
        system: """
        你是来源核验员。只能从候选 URL 中选择，不得创造或改写 URL。
        明示转载、转自、来源于其他媒体，或来源链仍未闭合时，confirmed 必须为 false。
        只返回 JSON：{"confirmed":false,"selectedURL":"","confidence":0,
        "evidence":"","rejectionSummary":"","hasSourceChainGap":true}
        """,
        user: "题目文段：\(stem)\n候选：\(candidateJSON)",
        temperature: 0,
        responseFormat: .init(type: "json_object")
    )
    return try Self.decodeSourceAssessment(content)
}
```

- [ ] **Step 6: Run all DeepSeek assessment tests**

Run the Step 2 command.

Expected: PASS, including legacy OCR JSON without the new field.

- [ ] **Step 7: Commit the DeepSeek extensions**

```bash
git add ExamMistakeAnalyzer/Services/DeepSeekService.swift ExamMistakeAnalyzerTests/DeepSeekSourceAssessmentTests.swift
git commit -m "feat: classify cloze questions and assess sources"
```

---

### Task 4: Source-tracing orchestration

**Files:**
- Create: `ExamMistakeAnalyzer/Services/SourceTracingService.swift`
- Create: `ExamMistakeAnalyzerTests/SourceTracingServiceTests.swift`

**Interfaces:**
- Consumes: `SourceTraceEngine.queries`, `SourceTraceEngine.rank`, `BaiduWebSearchService.search`, `DeepSeekService.assessSource`.
- Produces: `SourceTracingService.trace(stem:) async throws -> SourceTraceResult`.
- Constructor accepts injectable `Search` and `Assess` closures for deterministic tests.

- [ ] **Step 1: Write failing tests for multi-query limits and deduplication**

```swift
private enum TestError: Error { case unexpected, search }

func testTraceUsesAtMostThreeQueriesAndDeduplicatesURLs() async throws {
    var queries: [String] = []
    let duplicate = SourceCandidate(
        title: "原文", url: "https://example.com/article?utm_source=x",
        siteName: "权威媒体",
        snippet: "数字技术正在深刻改变公共服务的供给方式，也在重塑社会治理的基本逻辑。",
        publishedAtText: "2024-01-01"
    )
    let stem = "依次填入画横线部分最恰当的一项是：数字技术正在深刻改变公共服务的供给方式，也在重塑社会治理的基本逻辑。"
    let service = SourceTracingService(
        search: { query in
            queries.append(query)
            return [duplicate]
        },
        assess: { _, candidates in
            XCTAssertEqual(candidates.count, 1)
            return SourceAssessment(
                confirmed: true, selectedURL: candidates[0].url, confidence: 0.9,
                evidence: "连续原文匹配", rejectionSummary: "", hasSourceChainGap: false
            )
        }
    )
    _ = try await service.trace(stem: stem)
    XCTAssertLessThanOrEqual(queries.count, 3)
}
```

- [ ] **Step 2: Run the orchestrator tests and verify failure**

Run:

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/SourceTracingServiceTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because `SourceTracingService` does not exist.

- [ ] **Step 3: Implement sequential search, filtering, assessment, and validation**

```swift
final class SourceTracingService {
    typealias Search = (String) async throws -> [SourceCandidate]
    typealias Assess = (String, [SourceCandidate]) async throws -> SourceAssessment

    private let search: Search
    private let assess: Assess

    init(search: @escaping Search, assess: @escaping Assess) {
        self.search = search
        self.assess = assess
    }

    func trace(stem: String) async throws -> SourceTraceResult {
        var collected: [SourceCandidate] = []
        for query in SourceTraceEngine.queries(for: stem).prefix(3) {
            collected.append(contentsOf: try await search(query))
        }
        let ranked = Array(SourceTraceEngine.rank(collected, against: stem).prefix(12))
        guard !ranked.isEmpty else {
            return SourceTraceResult(status: .unconfirmed, checkedAt: .now)
        }
        let assessment = try await assess(stem, Array(ranked.prefix(5)))
        return SourceTraceEngine.validatedResult(assessment: assessment, candidates: ranked)
    }
}
```

- [ ] **Step 4: Add failure and no-result tests**

```swift
func testNoSearchResultsReturnsUnconfirmedWithoutAssessment() async throws {
    var assessed = false
    let stem = "依次填入画横线部分最恰当的一项是：数字技术正在深刻改变公共服务的供给方式，也在重塑社会治理的基本逻辑。"
    let service = SourceTracingService(search: { _ in [] }, assess: { _, _ in
        assessed = true
        throw TestError.unexpected
    })
    XCTAssertEqual(try await service.trace(stem: stem).status, .unconfirmed)
    XCTAssertFalse(assessed)
}

func testSearchErrorPropagatesForViewModelToRecordFailureState() async {
    let service = SourceTracingService(
        search: { _ in throw TestError.search },
        assess: { _, _ in throw TestError.unexpected }
    )
    do {
        _ = try await service.trace(stem: "长度足够用于生成检索片段的选词填空正文内容需要超过十八个字符")
        XCTFail("应透传搜索错误")
    } catch {
        XCTAssertNotNil(error)
    }
}

func testInventedAssessmentURLIsUnconfirmed() async throws {
    let candidate = SourceCandidate(
        title: "原文", url: "https://example.com/original", siteName: "权威媒体",
        snippet: "长度足够用于生成检索片段的选词填空正文内容需要超过十八个字符",
        publishedAtText: "2024-01-01"
    )
    let service = SourceTracingService(
        search: { _ in [candidate] },
        assess: { _, _ in
            SourceAssessment(confirmed: true, selectedURL: "https://invented.example/a",
                             confidence: 0.99, evidence: "无",
                             rejectionSummary: "", hasSourceChainGap: false)
        }
    )
    XCTAssertEqual(
        try await service.trace(stem: candidate.snippet).status,
        .unconfirmed
    )
}
```

- [ ] **Step 5: Run and pass the orchestrator tests**

Run the Step 2 command.

Expected: PASS.

- [ ] **Step 6: Commit the orchestrator**

```bash
git add ExamMistakeAnalyzer/Services/SourceTracingService.swift ExamMistakeAnalyzerTests/SourceTracingServiceTests.swift
git commit -m "feat: orchestrate source tracing"
```

---

### Task 5: Secure settings, persistence, and backup compatibility

**Files:**
- Modify: `ExamMistakeAnalyzer/Services/AppSettings.swift:6-48`
- Modify: `ExamMistakeAnalyzer/Views/Settings/SettingsView.swift`
- Modify: `ExamMistakeAnalyzer/Models/QuestionRecord.swift:15-145`
- Modify: `ExamMistakeAnalyzer/Services/ExportImportService.swift:1-110`
- Create: `ExamMistakeAnalyzerTests/SourceTracePersistenceTests.swift`

**Interfaces:**
- Consumes: `SourceTraceResult`, `BaiduWebSearchService`, `SourceTracingService`.
- Produces: `AppSettings.baiduSearchAPIKey`, `AppSettings.hasBaiduSearchAPIKey`, `AppSettings.makeSourceTracingService()`.
- Produces: `QuestionRecord.sourceTraceResult` and `QuestionRecord.applySourceTrace(_:)`.

- [ ] **Step 1: Write failing record round-trip tests**

```swift
func testRecordAppliesAndRebuildsSourceTrace() {
    let candidate = SourceCandidate(title: "原文", url: "https://example.com/a",
                                    siteName: "权威媒体", snippet: "片段",
                                    publishedAtText: "2024-01-01", score: 0.92)
    let result = SourceTraceResult(status: .confirmed, sourceTitle: "原文",
                                   sourceURL: candidate.url, sourceSiteName: "权威媒体",
                                   sourcePublishedAtText: "2024-01-01", confidence: 0.91,
                                   evidence: "正文连续匹配且时间最早",
                                   candidates: [candidate], checkedAt: .now)
    let record = QuestionRecord(questionStem: "题干")
    record.applySourceTrace(result)
    XCTAssertEqual(record.sourceTraceResult.status, .confirmed)
    XCTAssertEqual(record.sourceTraceResult.candidates, [candidate])
}
```

- [ ] **Step 2: Run persistence tests and verify failure**

Run:

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/SourceTracePersistenceTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because the record fields and bridge methods do not exist.

- [ ] **Step 3: Add CloudKit-safe scalar fields and JSON candidate storage**

```swift
var sourceTraceStatus: String = SourceTraceStatus.notApplicable.rawValue
var sourceTitle: String = ""
var sourceURL: String = ""
var sourceSiteName: String = ""
var sourcePublishedAtText: String = ""
var sourceConfidence: Double = 0
var sourceEvidence: String = ""
var sourceCheckedAt: Date?
private var sourceCandidatesJSON: String = "[]"
```

Add defaulted source arguments to `QuestionRecord.init`, then bridge the scalar and JSON fields:

```swift
var sourceTraceResult: SourceTraceResult {
    get {
        let candidates = sourceCandidatesJSON.data(using: .utf8)
            .flatMap { try? JSONDecoder().decode([SourceCandidate].self, from: $0) } ?? []
        return SourceTraceResult(
            status: SourceTraceStatus(rawValue: sourceTraceStatus) ?? .notApplicable,
            sourceTitle: sourceTitle, sourceURL: sourceURL,
            sourceSiteName: sourceSiteName,
            sourcePublishedAtText: sourcePublishedAtText,
            confidence: sourceConfidence, evidence: sourceEvidence,
            candidates: candidates, checkedAt: sourceCheckedAt
        )
    }
}

func applySourceTrace(_ result: SourceTraceResult) {
    sourceTraceStatus = result.status.rawValue
    sourceTitle = result.sourceTitle
    sourceURL = result.sourceURL
    sourceSiteName = result.sourceSiteName
    sourcePublishedAtText = result.sourcePublishedAtText
    sourceConfidence = result.confidence
    sourceEvidence = result.evidence
    sourceCheckedAt = result.checkedAt
    sourceCandidatesJSON = (try? JSONEncoder().encode(result.candidates))
        .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    updatedAt = .now
}
```

- [ ] **Step 4: Extend export/import DTO fields, excluding credentials**

```swift
var sourceTraceStatus: String?
var sourceTitle: String?
var sourceURL: String?
var sourceSiteName: String?
var sourcePublishedAtText: String?
var sourceConfidence: Double?
var sourceEvidence: String?
var sourceCheckedAt: Date?
var sourceCandidates: [SourceCandidate]?
```

Keep these DTO fields optional so synthesized `Decodable` accepts old backups. In `toRecord()`, map with `??` defaults:

```swift
let trace = SourceTraceResult(
    status: SourceTraceStatus(rawValue: sourceTraceStatus ?? "") ?? .notApplicable,
    sourceTitle: sourceTitle ?? "", sourceURL: sourceURL ?? "",
    sourceSiteName: sourceSiteName ?? "",
    sourcePublishedAtText: sourcePublishedAtText ?? "",
    confidence: sourceConfidence ?? 0, evidence: sourceEvidence ?? "",
    candidates: sourceCandidates ?? [], checkedAt: sourceCheckedAt
)
record.applySourceTrace(trace)
```

Do not add `baiduSearchAPIKey` to any export type.

- [ ] **Step 5: Add the Baidu Keychain setting and production factory**

```swift
private enum Keys {
    static let baiduSearchAPIKey = "baidu_search_api_key"
}

@Published var baiduSearchAPIKey: String {
    didSet { KeychainHelper.save(baiduSearchAPIKey, for: Keys.baiduSearchAPIKey) }
}

var hasBaiduSearchAPIKey: Bool {
    !baiduSearchAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
}

func makeSourceTracingService() -> SourceTracingService {
    let search = BaiduWebSearchService(apiKey: baiduSearchAPIKey)
    let deepSeek = makeDeepSeekService()
    return SourceTracingService(
        search: { try await search.search(query: $0) },
        assess: { try await deepSeek.assessSource(stem: $0, candidates: $1) }
    )
}
```

- [ ] **Step 6: Add the secure settings UI**

```swift
Section("百度搜索配置") {
    SecureField("百度千帆 API Key", text: $settings.baiduSearchAPIKey)
    Label(settings.hasBaiduSearchAPIKey ? "已配置" : "未配置",
          systemImage: settings.hasBaiduSearchAPIKey ? "checkmark.shield" : "exclamationmark.triangle")
    Text("仅在识别为选词填空时用于原文溯源；密钥只保存在本机 Keychain。")
        .font(.caption)
        .foregroundStyle(.secondary)
}
```

- [ ] **Step 7: Run persistence tests and the existing export/import build coverage**

Run:

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

Expected: PASS; old `QuestionRecord` initializers and existing tests still compile.

- [ ] **Step 8: Commit settings and persistence**

```bash
git add ExamMistakeAnalyzer/Services/AppSettings.swift ExamMistakeAnalyzer/Views/Settings/SettingsView.swift ExamMistakeAnalyzer/Models/QuestionRecord.swift ExamMistakeAnalyzer/Services/ExportImportService.swift ExamMistakeAnalyzerTests/SourceTracePersistenceTests.swift
git commit -m "feat: persist source tracing securely"
```

---

### Task 6: Automatic tracing in batch recognition

**Files:**
- Modify: `ExamMistakeAnalyzer/ViewModels/AddQuestionViewModel.swift:20-210`
- Modify: `ExamMistakeAnalyzer/Views/AddQuestion/AddQuestionView.swift:130-449`
- Modify: `ExamMistakeAnalyzerTests/AddQuestionViewModelTests.swift`

**Interfaces:**
- Consumes: `VisionOCRResult.questionSubtype`, `SourceTraceEngine.isCloze`, `AppSettings.hasBaiduSearchAPIKey`, `SourceTracingService.trace`.
- Extends: `QuestionDraft.questionSubtype` and `QuestionDraft.sourceTraceResult`.
- Extends: `AddQuestionViewModel.init(..., hasSearchConfiguration:traceSource:)`.

- [ ] **Step 1: Write failing automatic-trigger and ordinary-question tests**

```swift
private func structuredResult(stem: String, subtype: QuestionSubtype) -> VisionOCRResult {
    let json = """
    {"stem":"\(stem)","optionA":"传承 创新","optionB":"延续 固守",
     "optionC":"传播 停滞","optionD":"继承 重复","optionE":"",
     "rawText":"\(stem)","questionSubtype":"\(subtype.rawValue)"}
    """
    return try! JSONDecoder().decode(VisionOCRResult.self, from: Data(json.utf8))
}

func testRecognitionAutomaticallyTracesClozeOnly() async {
    var traced: [String] = []
    let stem = "依次填入画横线部分最恰当的一项是：文化需要不断____，才能保持活力。"
    let vm = AddQuestionViewModel(
        recognizeText: { _ in "OCR" },
        structureQuestion: { [self] _, _ in structuredResult(stem: stem, subtype: .cloze) },
        hasSearchConfiguration: { _ in true },
        traceSource: { stem, _ in
            traced.append(stem)
            return SourceTraceResult(status: .confirmed, sourceTitle: "原文")
        }
    )
    vm.addImages([PlatformImage()])
    await vm.recognizeAll(settings: AppSettings())
    XCTAssertEqual(traced, [stem])
    XCTAssertEqual(vm.drafts[0].sourceTraceResult.status, .confirmed)
}

func testRecognitionDoesNotTraceOrdinaryQuestion() async {
    var traceCalls = 0
    let vm = AddQuestionViewModel(
        recognizeText: { _ in "OCR" },
        structureQuestion: { [self] _, _ in
            structuredResult(stem: "这段文字意在说明什么？", subtype: .other)
        },
        hasSearchConfiguration: { _ in true },
        traceSource: { _, _ in
            traceCalls += 1
            return SourceTraceResult(status: .confirmed)
        }
    )
    vm.addImages([PlatformImage()])
    await vm.recognizeAll(settings: AppSettings())
    XCTAssertEqual(traceCalls, 0)
    XCTAssertEqual(vm.drafts[0].sourceTraceResult.status, .notApplicable)
}
```

- [ ] **Step 2: Run the focused AddQuestion tests and verify failure**

Run:

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/AddQuestionViewModelTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because the injected trace closure and draft source state do not exist.

- [ ] **Step 3: Add draft state and persist it when building records**

```swift
@Published var questionSubtype: QuestionSubtype? = nil
@Published var sourceTraceResult = SourceTraceResult(status: .notApplicable)

func buildRecord() -> QuestionRecord {
    var fileName: String?
    if let data = PlatformImageBridge.jpegData(image, compressionQuality: 0.7) {
        fileName = ImageFileStorage.shared.save(data: data)
    }
    let record = QuestionRecord(
        imageFileName: fileName, ocrRawText: ocrRawText,
        questionStem: questionStem.trimmingCharacters(in: .whitespacesAndNewlines),
        optionA: optionA, optionB: optionB, optionC: optionC, optionD: optionD,
        optionE: optionE.isEmpty ? nil : optionE,
        correctAnswer: correctAnswer.uppercased(), userAnswer: userAnswer.uppercased(),
        userReason: userReason, questionType: questionType.rawValue,
        difficulty: difficulty, tags: tags
    )
    record.applySourceTrace(sourceTraceResult)
    return record
}
```

- [ ] **Step 4: Inject tracing and call it after OCR structuring**

```swift
typealias TraceSource = (String, AppSettings) async throws -> SourceTraceResult
typealias HasSearchConfiguration = (AppSettings) -> Bool

init(
    recognizeText: @escaping RecognizeText = { try await OCRService().recognizeText(from: $0) },
    structureQuestion: @escaping StructureQuestion = { text, settings in
        try await settings.makeDeepSeekService().structureQuestion(
            ocrText: text, model: settings.modelName
        )
    },
    analyzeQuestion: @escaping AnalyzeQuestion = { record, settings in
        try await settings.makeDeepSeekService().analyzeQuestion(record: record)
    },
    hasSearchConfiguration: @escaping HasSearchConfiguration = { $0.hasBaiduSearchAPIKey },
    traceSource: @escaping TraceSource = { stem, settings in
        try await settings.makeSourceTracingService().trace(stem: stem)
    }
) {
    self.recognizeText = recognizeText
    self.structureQuestion = structureQuestion
    self.analyzeQuestion = analyzeQuestion
    self.hasSearchConfiguration = hasSearchConfiguration
    self.traceSource = traceSource
}

private func traceIfNeeded(draft: QuestionDraft, settings: AppSettings) async {
    let options = [draft.optionA, draft.optionB, draft.optionC, draft.optionD, draft.optionE]
    guard SourceTraceEngine.isCloze(stem: draft.questionStem, options: options,
                                    aiSubtype: draft.questionSubtype) else {
        draft.sourceTraceResult = SourceTraceResult(status: .notApplicable)
        return
    }
    guard hasSearchConfiguration(settings) else {
        draft.sourceTraceResult = SourceTraceResult(status: .missingConfiguration)
        return
    }
    draft.sourceTraceResult = SourceTraceResult(status: .tracing)
    do {
        draft.sourceTraceResult = try await traceSource(draft.questionStem, settings)
    } catch {
        draft.sourceTraceResult = SourceTraceResult(status: .failed,
                                                    evidence: error.localizedDescription,
                                                    checkedAt: .now)
    }
}
```

Call `await traceIfNeeded` after `draft.recognitionState = .recognized`; never convert a tracing error into `.failed` recognition.

- [ ] **Step 5: Add failure-isolation and missing-key tests**

```swift
func testTraceFailureDoesNotFailRecognitionOrBlockRecordCreation() async {
    let vm = AddQuestionViewModel(
        recognizeText: { _ in "OCR" },
        structureQuestion: { [self] _, _ in
            structuredResult(
                stem: "依次填入画横线部分最恰当的一项是：文化需要不断____，才能保持活力。",
                subtype: .cloze
            )
        },
        hasSearchConfiguration: { _ in true },
        traceSource: { _, _ in throw TestError.recognition }
    )
    vm.addImages([PlatformImage()])
    await vm.recognizeAll(settings: AppSettings())
    XCTAssertEqual(vm.drafts[0].recognitionState, .recognized)
    XCTAssertEqual(vm.drafts[0].sourceTraceResult.status, .failed)
    XCTAssertTrue(vm.canBatchAnalyze)
    XCTAssertNotNil(vm.makeRecordsForSaving())
}

func testMissingSearchConfigurationDoesNotCallTrace() async {
    var traceCalls = 0
    let vm = AddQuestionViewModel(
        recognizeText: { _ in "OCR" },
        structureQuestion: { [self] _, _ in
            structuredResult(
                stem: "依次填入画横线部分最恰当的一项是：文化需要不断____，才能保持活力。",
                subtype: .cloze
            )
        },
        hasSearchConfiguration: { _ in false },
        traceSource: { _, _ in
            traceCalls += 1
            return SourceTraceResult(status: .confirmed)
        }
    )
    vm.addImages([PlatformImage()])
    await vm.recognizeAll(settings: AppSettings())
    XCTAssertEqual(traceCalls, 0)
    XCTAssertEqual(vm.drafts[0].sourceTraceResult.status, .missingConfiguration)
    XCTAssertTrue(vm.canBatchAnalyze)
}
```

- [ ] **Step 6: Add compact source status to `QuestionDraftEditor`**

```swift
Section("原文溯源") {
    switch draft.sourceTraceResult.status {
    case .tracing:
        HStack { ProgressView(); Text("正在查找原始发表处…") }
    case .confirmed:
        Label(draft.sourceTraceResult.sourceTitle, systemImage: "checkmark.seal.fill")
            .foregroundStyle(.green)
        Text(draft.sourceTraceResult.sourceSiteName).font(.caption)
    case .unconfirmed:
        Label("未确认原始来源", systemImage: "questionmark.circle")
    case .missingConfiguration:
        Label("未配置百度搜索，保存不受影响", systemImage: "key")
    case .failed:
        Label("溯源失败，保存不受影响", systemImage: "exclamationmark.triangle")
    case .notApplicable, .pending:
        EmptyView()
    }
}
```

Render the section only for statuses other than `.notApplicable` and `.pending`.

- [ ] **Step 7: Run AddQuestion tests**

Run the Step 2 command.

Expected: PASS for existing batch behavior, automatic cloze tracing, no ordinary tracing, missing configuration, and failure isolation.

- [ ] **Step 8: Commit batch-flow integration**

```bash
git add ExamMistakeAnalyzer/ViewModels/AddQuestionViewModel.swift ExamMistakeAnalyzer/Views/AddQuestion/AddQuestionView.swift ExamMistakeAnalyzerTests/AddQuestionViewModelTests.swift
git commit -m "feat: trace cloze sources after recognition"
```

---

### Task 7: Detail evidence card and manual re-trace

**Files:**
- Modify: `ExamMistakeAnalyzer/ViewModels/QuestionDetailViewModel.swift:1-70`
- Modify: `ExamMistakeAnalyzer/Views/QuestionDetail/QuestionDetailView.swift:1-260`
- Create: `ExamMistakeAnalyzerTests/QuestionDetailViewModelTests.swift`

**Interfaces:**
- Consumes: `AppSettings.makeSourceTracingService`, `QuestionRecord.applySourceTrace`, `StorageService.save`.
- Produces: `QuestionDetailViewModel.retrace(record:settings:storage:) async`.

- [ ] **Step 1: Write a failing retry persistence test**

```swift
func testRetraceAppliesResultAndSaves() async throws {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try ModelContainer(for: QuestionRecord.self, configurations: configuration)
    let storage = StorageService(context: container.mainContext)
    let stem = "依次填入画横线部分最恰当的一项是：文化需要不断____，才能保持活力。"
    let record = QuestionRecord(questionStem: stem, questionType: QuestionType.yuyan.rawValue)
    let vm = QuestionDetailViewModel(
        hasSearchConfiguration: { _ in true },
        traceSource: { _, _ in
            SourceTraceResult(status: .confirmed, sourceTitle: "原文",
                              sourceURL: "https://example.com/original")
        }
    )
    await vm.retrace(record: record, settings: AppSettings(), storage: storage)
    XCTAssertEqual(record.sourceTraceResult.status, .confirmed)
    XCTAssertEqual(record.sourceTitle, "原文")
    XCTAssertNil(vm.sourceTraceError)
}
```

- [ ] **Step 2: Run the focused detail tests and verify failure**

Run:

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/QuestionDetailViewModelTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because re-tracing state and action do not exist.

- [ ] **Step 3: Add injectable retry orchestration**

```swift
@Published var isTracingSource = false
@Published var sourceTraceError: String?
typealias TraceSource = (String, AppSettings) async throws -> SourceTraceResult
typealias HasSearchConfiguration = (AppSettings) -> Bool

init(
    hasSearchConfiguration: @escaping HasSearchConfiguration = { $0.hasBaiduSearchAPIKey },
    traceSource: @escaping TraceSource = { stem, settings in
        try await settings.makeSourceTracingService().trace(stem: stem)
    }
) {
    self.hasSearchConfiguration = hasSearchConfiguration
    self.traceSource = traceSource
}

func retrace(record: QuestionRecord, settings: AppSettings, storage: StorageService) async {
    guard hasSearchConfiguration(settings) else {
        sourceTraceError = "请先在设置页配置百度搜索 API Key。"
        return
    }
    isTracingSource = true
    defer { isTracingSource = false }
    do {
        record.applySourceTrace(try await traceSource(record.stemSummary, settings))
        storage.save()
        sourceTraceError = nil
    } catch {
        sourceTraceError = error.localizedDescription
    }
}
```

- [ ] **Step 4: Add the detail source card**

```swift
private var sourceTraceCard: some View {
    CardContainer {
        VStack(alignment: .leading, spacing: 12) {
            Label("原文溯源", systemImage: "text.magnifyingglass").font(.headline)
            sourceStatus
            if record.sourceTraceStatus == SourceTraceStatus.confirmed.rawValue,
               let url = URL(string: record.sourceURL) {
                Link(destination: url) {
                    Label(record.sourceTitle, systemImage: "arrow.up.right.square")
                }
                Text([record.sourceSiteName, record.sourcePublishedAtText]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !record.sourceEvidence.isEmpty {
                Text(record.sourceEvidence).font(.callout)
            }
            DisclosureGroup("查看候选与排除依据") {
                ForEach(record.sourceTraceResult.candidates) { candidate in
                    VStack(alignment: .leading) {
                        Text(candidate.title)
                        Text(candidate.exclusionReason.isEmpty ? "候选来源" : candidate.exclusionReason)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Button("重新溯源") {
                Task { await vm.retrace(record: record, settings: settings, storage: storage) }
            }.disabled(vm.isTracingSource)
        }
    }
}
```

Show the card for cloze records or any record with non-`notApplicable` source status. Keep unconfirmed wording explicit.

- [ ] **Step 5: Add retry failure tests and run the suite**

```swift
func testFailedRetracePreservesExistingConfirmedResult() async throws {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try ModelContainer(for: QuestionRecord.self, configurations: configuration)
    let storage = StorageService(context: container.mainContext)
    let record = QuestionRecord(questionStem: "足够长的选词填空正文用于重新溯源并验证错误时保留旧结果")
    record.applySourceTrace(SourceTraceResult(
        status: .confirmed, sourceTitle: "旧原文",
        sourceURL: "https://example.com/old"
    ))
    let vm = QuestionDetailViewModel(
        hasSearchConfiguration: { _ in true },
        traceSource: { _, _ in throw URLError(.timedOut) }
    )
    await vm.retrace(record: record, settings: AppSettings(), storage: storage)
    XCTAssertEqual(record.sourceTitle, "旧原文")
    XCTAssertEqual(record.sourceTraceResult.status, .confirmed)
    XCTAssertEqual(vm.sourceTraceError, URLError(.timedOut).localizedDescription)
}

func testRetraceWithoutConfigurationDoesNotInvokeService() async throws {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try ModelContainer(for: QuestionRecord.self, configurations: configuration)
    let storage = StorageService(context: container.mainContext)
    var calls = 0
    let vm = QuestionDetailViewModel(
        hasSearchConfiguration: { _ in false },
        traceSource: { _, _ in
            calls += 1
            return SourceTraceResult(status: .confirmed)
        }
    )
    await vm.retrace(record: QuestionRecord(questionStem: "题干"),
                     settings: AppSettings(), storage: storage)
    XCTAssertEqual(calls, 0)
    XCTAssertEqual(vm.sourceTraceError, "请先在设置页配置百度搜索 API Key。")
}
```

Run the Step 2 command.

Expected: PASS.

- [ ] **Step 6: Commit the detail experience**

```bash
git add ExamMistakeAnalyzer/ViewModels/QuestionDetailViewModel.swift ExamMistakeAnalyzer/Views/QuestionDetail/QuestionDetailView.swift ExamMistakeAnalyzerTests/QuestionDetailViewModelTests.swift
git commit -m "feat: show and retry source tracing"
```

---

### Task 8: Documentation, security scan, and cross-platform verification

**Files:**
- Modify: `README.md`
- Verify: all files changed by Tasks 1–7

**Interfaces:**
- No new interfaces; validates the complete feature.

- [ ] **Step 1: Update configuration and feature documentation**

Add to `README.md`:

```markdown
- **选词填空溯源**：识别后自动使用百度搜索查找原文，经转载过滤与 AI 证据核验后展示来源；证据不足时标记为“未确认”。

### 配置百度搜索

进入“设置 → 百度搜索配置”，填写百度千帆 API Key。密钥仅保存在本机 Keychain，不会进入错题导出文件。
```

- [ ] **Step 2: Run the complete macOS test suite**

Run:

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

Expected: `** TEST SUCCEEDED **`.

- [ ] **Step 3: Build the iOS simulator target**

Run:

```bash
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Run formatting, secret, and diff checks**

Run:

```bash
git diff --check
git grep -n -E 'bce-v3/[A-Za-z0-9_-]+/[0-9a-f]{32,}|ALTAK-[A-Za-z0-9]{12,}' \
  -- ExamMistakeAnalyzer ExamMistakeAnalyzerTests README.md || true
git status --short
```

Expected:

- `git diff --check` has no output.
- The secret scan has no output.
- `git status --short` lists only intentional feature files plus the pre-existing user-owned `UserInterfaceState.xcuserstate`.

- [ ] **Step 5: Review the final diff against acceptance criteria**

Run:

```bash
git diff --stat HEAD~7..HEAD
git diff HEAD~7..HEAD -- ExamMistakeAnalyzer ExamMistakeAnalyzerTests README.md
```

Confirm all of the following from the diff and test output:

- ordinary OCR results never call the tracing closure;
- cloze results trace automatically;
- explicit repost/question-bank pages cannot be confirmed;
- out-of-set model URLs cannot be accepted;
- missing configuration and failures do not block record construction;
- detail retry persists only successful new results;
- no credential appears in source, tests, docs, exports, or error bodies.

- [ ] **Step 6: Commit documentation**

```bash
git add README.md
git commit -m "docs: document cloze source tracing"
```
