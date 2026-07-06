import Foundation

struct OpinionArticle: Decodable, Identifiable, Hashable {
    let title: String
    let date: String
    let url: String
    let content: String
    let paragraphs: [String]

    var id: String { url }
}

enum OpinionArticleStore {
    static func load() -> [OpinionArticle] {
        guard let url = Bundle.main.url(forResource: "people_opinion_436867", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let articles = try? JSONDecoder().decode([OpinionArticle].self, from: data) else {
            return []
        }
        return articles
    }
}
