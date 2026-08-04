import Foundation

enum ShenlunRejectionReason: Equatable {
    case inventedExcerpt
    case invalidURL
    case overLimit
    case unknownSchema
    case duplicateWithinArticle
    case overlongText
}

struct ShenlunArticleAnalysisOutcome: Equatable {
    var payload: ShenlunArticleAnalysisPayload?
    var acceptedCount: Int
    var rejectedCounts: [ShenlunRejectionReason: Int]
    var isFullySuccessful: Bool
    var fingerprint: String
}

/// 单篇分析流水线：一次请求只分析一篇文章，本地校验通过才接受。
final class ShenlunAnalysisPipeline {
    typealias Generate = (OpinionArticle, ShenlunArticleContext) async throws -> ShenlunArticleAnalysisPayload

    private let generate: Generate

    init(generate: @escaping Generate) {
        self.generate = generate
    }

    func analyze(_ article: OpinionArticle) async -> ShenlunArticleAnalysisOutcome {
        let context = ShenlunContextSelector.context(for: article)
        do {
            let payload = try await generate(article, context)
            return validate(payload, article: article, context: context)
        } catch {
            return ShenlunArticleAnalysisOutcome(
                payload: nil,
                acceptedCount: 0,
                rejectedCounts: [.unknownSchema: 1],
                isFullySuccessful: false,
                fingerprint: context.fingerprint
            )
        }
    }

    // MARK: - 校验

    private func validate(
        _ payload: ShenlunArticleAnalysisPayload,
        article: OpinionArticle,
        context: ShenlunArticleContext
    ) -> ShenlunArticleAnalysisOutcome {
        var rejectedCounts: [ShenlunRejectionReason: Int] = [:]
        var accepted: [ShenlunMaterialDraft] = []
        var seenExcerpts = Set<String>()
        var categoryCounts: [ShenlunMaterialCategory: Int] = [:]

        let urlMatches = payload.articleURL == article.url
        let cappedItems = Array(payload.items.prefix(9))

        for item in cappedItems {
            if !urlMatches {
                rejectedCounts[.invalidURL, default: 0] += 1
                continue
            }
            let normalizedExcerpt = AnalysisNormalizer.normalized(item.sourceExcerpt)
            if !seenExcerpts.insert(normalizedExcerpt).inserted {
                rejectedCounts[.duplicateWithinArticle, default: 0] += 1
                continue
            }
            let located = ShenlunQuoteLocator.locate(
                excerpt: item.sourceExcerpt,
                hintedParagraphIndex: item.paragraphIndex,
                in: article.paragraphs
            )
            guard located != nil else {
                rejectedCounts[.inventedExcerpt, default: 0] += 1
                continue
            }
            if Array(item.text).count > 100 {
                rejectedCounts[.overlongText, default: 0] += 1
                continue
            }
            let cap = categoryCap(item.category)
            let current = categoryCounts[item.category, default: 0]
            guard current < cap else {
                rejectedCounts[.overLimit, default: 0] += 1
                continue
            }
            categoryCounts[item.category, default: 0] += 1
            accepted.append(item)
        }

        var thesis = payload.thesis
        if Array(thesis).count > 60 {
            thesis = String(thesis.prefix(60))
            rejectedCounts[.overLimit, default: 0] += 1
        }

        let acceptedPayload = ShenlunArticleAnalysisPayload(
            articleURL: payload.articleURL,
            thesis: thesis,
            themes: payload.themes,
            items: accepted
        )
        let isEmptyInput = payload.items.isEmpty
        let isFullySuccessful = !isEmptyInput
            && accepted.count == cappedItems.count
            && rejectedCounts.isEmpty
        return ShenlunArticleAnalysisOutcome(
            payload: acceptedPayload,
            acceptedCount: accepted.count,
            rejectedCounts: rejectedCounts,
            isFullySuccessful: isFullySuccessful,
            fingerprint: context.fingerprint
        )
    }

    private func categoryCap(_ category: ShenlunMaterialCategory) -> Int {
        switch category {
        case .countermeasure: 3
        case .standardSentence: 3
        case .example: 2
        case .framework: 1
        default: 9
        }
    }
}
