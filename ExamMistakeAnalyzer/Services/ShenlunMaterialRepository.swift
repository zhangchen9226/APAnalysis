import Foundation
import SwiftData

/// 申论素材 repository：事务式、幂等 upsert 与分组读取。
@MainActor
final class ShenlunMaterialRepository {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    /// 应用一次分析结果：指纹未变则跳过；失败结果不会删除旧记录。
    func apply(
        outcome: ShenlunArticleAnalysisOutcome,
        article: OpinionArticle
    ) throws {
        let existing = try articleRecord(for: article.url)
        guard let payload = outcome.payload, outcome.acceptedCount > 0 else {
            let record = existing ?? ShenlunArticleAnalysisRecord(articleURL: article.url)
            if record.stateRaw != ShenlunArticleState.succeeded.rawValue {
                record.stateRaw = ShenlunArticleState.failed.rawValue
            }
            record.analyzedAt = .now
            record.errorCode = "noAcceptedMaterial"
            record.rejectedCount = outcome.rejectedCounts.values.reduce(0, +)
            if existing == nil { context.insert(record) }
            do {
                try context.save()
            } catch {
                context.rollback()
                throw error
            }
            return
        }
        if let existing, existing.bodyFingerprint == outcome.fingerprint,
           existing.stateRaw == ShenlunArticleState.succeeded.rawValue {
            return
        }
        if let existing,
           existing.stateRaw == ShenlunArticleState.succeeded.rawValue,
           !outcome.isFullySuccessful {
            existing.analyzedAt = .now
            existing.errorCode = "partialOutputPreserved"
            existing.rejectedCount = outcome.rejectedCounts.values.reduce(0, +)
            do {
                try context.save()
            } catch {
                context.rollback()
                throw error
            }
            return
        }

        // 快照旧分组精选状态（重分析后继承）
        let featuredGroups = try featuredGroupKeys()

        let articleRecord = existing ?? ShenlunArticleAnalysisRecord()
        articleRecord.articleURL = article.url
        articleRecord.bodyFingerprint = outcome.fingerprint
        articleRecord.stateRaw = outcome.isFullySuccessful
            ? ShenlunArticleState.succeeded.rawValue
            : ShenlunArticleState.partial.rawValue
        articleRecord.analyzedAt = .now
        articleRecord.acceptedCount = outcome.acceptedCount
        articleRecord.rejectedCount = outcome.rejectedCounts.values.reduce(0, +)
        articleRecord.errorCode = ""
        if existing == nil {
            context.insert(articleRecord)
        }

        // 事务式替换：先删旧素材，再写新素材
        try deleteMaterialRecords(for: article.url)
        let groups = ShenlunMaterialMerger.assignGroups(payload.items)
        for group in groups {
            for source in group.sourceRecords {
                let material = makeMaterial(
                    from: source,
                    article: article,
                    groupKey: group.groupKey,
                    fingerprint: outcome.fingerprint,
                    isFeatured: featuredGroups.contains(group.groupKey)
                )
                context.insert(material)
            }
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    func articleRecord(for url: String) throws -> ShenlunArticleAnalysisRecord? {
        let descriptor = FetchDescriptor<ShenlunArticleAnalysisRecord>(
            predicate: #Predicate { $0.articleURL == url }
        )
        return try context.fetch(descriptor).first
    }

    func articleRecords() throws -> [ShenlunArticleAnalysisRecord] {
        try context.fetch(FetchDescriptor<ShenlunArticleAnalysisRecord>(
            sortBy: [SortDescriptor(\.analyzedAt, order: .reverse)]
        ))
    }

    func materialRecords() throws -> [ShenlunMaterialRecord] {
        try context.fetch(FetchDescriptor<ShenlunMaterialRecord>())
    }

    func materialRecords(in groupKey: String) throws -> [ShenlunMaterialRecord] {
        let descriptor = FetchDescriptor<ShenlunMaterialRecord>(
            predicate: #Predicate { $0.groupKey == groupKey }
        )
        return try context.fetch(descriptor)
    }

    func setFeatured(groupKey: String, featured: Bool) throws {
        let records = try materialRecords(in: groupKey)
        for record in records {
            record.isFeatured = featured
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func deleteMaterialRecords(for articleURL: String) throws {
        let descriptor = FetchDescriptor<ShenlunMaterialRecord>(
            predicate: #Predicate { $0.sourceURL == articleURL }
        )
        for record in try context.fetch(descriptor) {
            context.delete(record)
        }
    }

    private func featuredGroupKeys() throws -> Set<String> {
        let records = try materialRecords()
        return Set(records.filter(\.isFeatured).map(\.groupKey))
    }

    private func makeMaterial(
        from draft: ShenlunMaterialDraft,
        article: OpinionArticle,
        groupKey: String,
        fingerprint: String,
        isFeatured: Bool
    ) -> ShenlunMaterialRecord {
        let location = ShenlunQuoteLocator.locate(
            excerpt: draft.sourceExcerpt,
            hintedParagraphIndex: draft.paragraphIndex,
            in: article.paragraphs
        )
        return ShenlunMaterialRecord(
            sourceURL: article.url,
            sourceTitle: article.title,
            sourceDate: article.date,
            categoryRaw: draft.category.rawValue,
            themeIDs: draft.themeIDs,
            roleRaw: draft.role.rawValue,
            positionRaw: draft.position.rawValue,
            itemText: draft.text,
            usageInstruction: draft.usageInstruction,
            sourceExcerpt: draft.sourceExcerpt,
            paragraphIndex: location?.paragraphIndex ?? draft.paragraphIndex,
            utf16Location: location?.range.location ?? 0,
            utf16Length: location?.range.length ?? 0,
            semanticKey: draft.semanticKey,
            groupKey: groupKey,
            priority: draft.priority,
            isFeatured: isFeatured,
            articleFingerprint: fingerprint
        )
    }
}
