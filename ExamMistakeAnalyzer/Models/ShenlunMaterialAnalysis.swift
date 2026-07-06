import Foundation

struct ShenlunMaterialAnalysis: Codable, Equatable {
    var countermeasures: [ShenlunMaterialItem] = []
    var standardSentences: [ShenlunMaterialItem] = []
    var examples: [ShenlunMaterialItem] = []
    var templates: [ShenlunMaterialItem] = []

    var isEmpty: Bool {
        countermeasures.isEmpty && standardSentences.isEmpty && examples.isEmpty && templates.isEmpty
    }

    func merged(with other: ShenlunMaterialAnalysis) -> ShenlunMaterialAnalysis {
        ShenlunMaterialAnalysis(
            countermeasures: countermeasures + other.countermeasures,
            standardSentences: standardSentences + other.standardSentences,
            examples: examples + other.examples,
            templates: templates + other.templates
        ).deduplicated()
    }

    func deduplicated() -> ShenlunMaterialAnalysis {
        func unique(_ items: [ShenlunMaterialItem]) -> [ShenlunMaterialItem] {
            var seen = Set<String>()
            return items.filter { item in
                let key = item.text.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
                return seen.insert(key).inserted
            }
        }
        return ShenlunMaterialAnalysis(
            countermeasures: unique(countermeasures),
            standardSentences: unique(standardSentences),
            examples: unique(examples),
            templates: unique(templates)
        )
    }
}

struct ShenlunMaterialItem: Codable, Identifiable, Hashable {
    var text: String = ""
    var usage: String = ""
    var sourceTitle: String = ""
    var sourceURL: String = ""

    var id: String { "\(text)|\(sourceTitle)" }
}

enum ShenlunMaterialCache {
    private static let analyzedKey = "shenlun_analyzed_article_urls"
    private static let analysisKey = "shenlun_material_analysis"

    static func loadAnalyzedURLs() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: analyzedKey) ?? [])
    }

    static func saveAnalyzedURLs(_ urls: Set<String>) {
        UserDefaults.standard.set(Array(urls), forKey: analyzedKey)
    }

    static func loadAnalysis() -> ShenlunMaterialAnalysis {
        guard let data = UserDefaults.standard.data(forKey: analysisKey),
              let analysis = try? JSONDecoder().decode(ShenlunMaterialAnalysis.self, from: data) else {
            return ShenlunMaterialAnalysis()
        }
        return analysis
    }

    static func saveAnalysis(_ analysis: ShenlunMaterialAnalysis) {
        guard let data = try? JSONEncoder().encode(analysis.deduplicated()) else { return }
        UserDefaults.standard.set(data, forKey: analysisKey)
    }
}
