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
        let urls = Set(defaults.stringArray(forKey: Keys.analyzedURLs) ?? [])

        for url in urls {
            let record = ShenlunArticleAnalysisRecord()
            record.articleURL = url
            record.stateRaw = ShenlunArticleState.legacyNeedsReanalysis.rawValue
            record.pipelineVersion = "legacy"
            context.insert(record)
        }
        try context.save()
        defaults.set(true, forKey: Keys.migrated)
        return !urls.isEmpty
    }
}
