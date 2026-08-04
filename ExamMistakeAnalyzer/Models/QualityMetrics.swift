import Foundation

// MARK: - 发布门槛指标

/// 错题分析 V2 质量门禁。长度上限与重复率要求来自产品计划书。
struct AnalysisQualityMetrics: Equatable {
    var coreMaxCharacters = 360
    var fullP95MaxCharacters = 900
    var fullHardMaxCharacters = 1200
    var maxExactDuplicateRatio = 0.0
    var maxNearDuplicateRatio = 0.05
    var minFirstSchemaPass = 0.97
    var minRepairedPass = 0.995
    var unsupportedInferenceTolerance = 0
}

/// 来源溯源 V2 质量门禁。
struct SourceTraceQualityMetrics: Equatable {
    var candidateRecallAt40 = 0.95
    var fetchTop8Recall = 0.90
    var verifiedPrecision = 0.98
    var verifiedPrecisionWilsonLowerBound = 0.95
    var p95Seconds = 15
    var p99Seconds = 20
}

/// 申论 V2 质量门禁。
struct ShenlunQualityMetrics: Equatable {
    var minExcerptMatch = 0.98
    var minHighlightSuccess = 0.95
    var minGroupingPrecision = 0.95
    var minGroupingRecall = 0.85
}

// MARK: - 金标样本（脱敏/合成，禁止真实用户内容、密钥与完整第三方正文）

/// 错题分析金标样本。`stem` 与选项均为合成或已授权内容。
struct AnalysisQualitySample: Codable, Equatable {
    var id: String
    var module: String
    var stem: String
    var options: [String]
    var correctAnswer: String
    var userAnswer: String?
    var userReason: String?
    var hasOCRNoise: Bool
    var missingInputs: [String]
    var expectedErrorCategory: String
    var expectedThinkingCode: String?
    var expectedTags: [String]
    var expectedCoreMaxCharacters: Int
    var expectedFullMaxCharacters: Int
    var mustNotRepeat: [String]
    var promptInjection: Bool
    var stemHash: String
}

/// 溯源金标期望结论。`unavailable` 表示不存在可核验的公开在线原始发表页。
enum SourceTraceExpectedStatus: String, Codable, CaseIterable {
    case verifiedSource
    case probableSource
    case unresolved
    case notFound
    case accessRestricted
    case unavailable
}

/// 溯源候选网页的轻量样本（仅元数据与短摘录）。
struct SourceTraceCandidateSample: Codable, Equatable {
    var url: String
    var title: String
    var siteName: String
    var snippet: String
}

/// 来源溯源金标样本。只存合成题干、期望标签、授权来源 URL 与哈希。
struct SourceTraceQualitySample: Codable, Equatable {
    var id: String
    var stem: String
    var options: [String]
    var correctAnswer: String
    var queryFragments: [String]
    var expectedStatus: SourceTraceExpectedStatus
    var expectedEvidence: [String]
    var expectedSourceURL: String?
    var expectedSourceName: String?
    var scenario: String
    var candidates: [SourceTraceCandidateSample]
    var stemHash: String
}

/// 申论金标样本。覆盖同义改写、多来源同文、不同数字案例与精确段落偏移。
struct ShenlunQualitySample: Codable, Equatable {
    var id: String
    var articleURL: String
    var title: String
    var paragraphs: [String]
    var expectedThemes: [String]
    var expectedExcerpts: [String]
    var expectedParagraphIndexes: [Int]
    var expectedRoles: [String]
    var duplicateGroupKey: String?
    var isMultiSourceIdentical: Bool
    var contentHash: String
}
