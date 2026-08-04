import Foundation
import SwiftData

/// 旧 UserDefaults 缓存的一次性可回滚迁移：只标记 legacyNeedsReanalysis，
/// 不伪造段落/范围；旧键保留到后续版本再删除。
@MainActor
final class ShenlunLegacyMigrationService {
    private enum Keys {
        static let analyzedURLs = "shenlun_analyzed_article_urls"
        static let analysis = "shenlun_material_analysis"
        static let migrated = "shenlun_v2_migration_completed"
    }

    private let defaults: UserDefaults
    private let context: ModelContext

    init(defaults: UserDefaults = .standard, context: ModelContext) {
        self.defaults = defaults
        self.context = context
    }

    @discardableResult
    func migrateIfNeeded() throws -> Bool {
        guard defaults.bool(forKey: Keys.migrated) == false else { return false }
        var urls = Set(defaults.stringArray(forKey: Keys.analyzedURLs) ?? [])
        let legacyAnalysis = defaults.data(forKey: Keys.analysis)
            .flatMap { try? JSONDecoder().decode(ShenlunMaterialAnalysis.self, from: $0) }
            ?? ShenlunMaterialAnalysis()
        let legacyItems: [(ShenlunMaterialItem, ShenlunMaterialCategory)] =
            legacyAnalysis.countermeasures.map { ($0, .countermeasure) }
            + legacyAnalysis.standardSentences.map { ($0, .standardSentence) }
            + legacyAnalysis.examples.map { ($0, .example) }
            + legacyAnalysis.templates.map { ($0, .framework) }
        urls.formUnion(legacyItems.map { $0.0.sourceURL }.filter { !$0.isEmpty })

        do {
            let existingArticles = try context.fetch(FetchDescriptor<ShenlunArticleAnalysisRecord>())
            let existingArticleURLs = Set(existingArticles.map(\.articleURL))
            let existingMaterials = (try? context.fetch(FetchDescriptor<ShenlunMaterialRecord>())) ?? []
            var existingMaterialKeys = Set(existingMaterials.map {
                "\($0.sourceURL)|\($0.semanticKey)"
            })
            for url in urls where !existingArticleURLs.contains(url) {
                let record = ShenlunArticleAnalysisRecord()
                record.articleURL = url
                record.stateRaw = ShenlunArticleState.legacyNeedsReanalysis.rawValue
                record.pipelineVersion = "legacy"
                context.insert(record)
            }
            for (item, category) in legacyItems {
                let normalized = AnalysisNormalizer.normalized(item.text)
                let materialKey = "\(item.sourceURL)|\(normalized)"
                guard !normalized.isEmpty,
                      existingMaterialKeys.insert(materialKey).inserted else {
                    continue
                }
                let key = ShenlunContextSelector.sha256("legacy|\(item.sourceURL)|\(normalized)")
                context.insert(ShenlunMaterialRecord(
                    sourceURL: item.sourceURL,
                    sourceTitle: item.sourceTitle,
                    categoryRaw: category.rawValue,
                    itemText: item.text,
                    usageInstruction: item.usage,
                    sourceExcerpt: "",
                    semanticKey: normalized,
                    groupKey: key,
                    articleFingerprint: "legacy-unverified"
                ))
            }
            try context.save()
            defaults.set(true, forKey: Keys.migrated)
        } catch {
            context.rollback()
            throw error
        }
        return !urls.isEmpty || !legacyItems.isEmpty
    }
}
