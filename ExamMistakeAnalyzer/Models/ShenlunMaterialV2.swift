import Foundation

enum ShenlunMaterialCategory: String, Codable, CaseIterable {
    case viewpoint
    case countermeasure
    case standardSentence
    case example
    case framework
    case other

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ShenlunMaterialCategory(rawValue: raw) ?? .other
    }
}

enum ShenlunArgumentRole: String, Codable, CaseIterable {
    case background
    case problem
    case cause
    case impact
    case countermeasure
    case example
    case thesis
    case transition
    case summary
    case other

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ShenlunArgumentRole(rawValue: raw) ?? .other
    }
}

enum ShenlunWritingPosition: String, Codable, CaseIterable {
    case title
    case opening
    case argument
    case countermeasure
    case conclusion
    case general

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ShenlunWritingPosition(rawValue: raw) ?? .general
    }
}

struct ShenlunTheme: Codable, Equatable, Identifiable {
    var id: String
    var name: String
}

/// 单条申论素材草稿：text ≤ 100 字，sourceExcerpt 必须是原文连续摘录。
struct ShenlunMaterialDraft: Codable, Equatable {
    var title: String
    var text: String
    var category: ShenlunMaterialCategory
    var themeIDs: [String]
    var role: ShenlunArgumentRole
    var position: ShenlunWritingPosition
    var usageInstruction: String
    var sourceExcerpt: String
    var paragraphIndex: Int
    var semanticKey: String
    var priority: Int

    init(
        title: String = "",
        text: String = "",
        category: ShenlunMaterialCategory = .other,
        themeIDs: [String] = [],
        role: ShenlunArgumentRole = .other,
        position: ShenlunWritingPosition = .general,
        usageInstruction: String = "",
        sourceExcerpt: String = "",
        paragraphIndex: Int = 0,
        semanticKey: String = "",
        priority: Int = 2
    ) {
        self.title = title
        self.text = text
        self.category = category
        self.themeIDs = themeIDs
        self.role = role
        self.position = position
        self.usageInstruction = usageInstruction
        self.sourceExcerpt = sourceExcerpt
        self.paragraphIndex = paragraphIndex
        self.semanticKey = semanticKey
        self.priority = priority
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        category = (try? c.decodeIfPresent(ShenlunMaterialCategory.self, forKey: .category)) ?? .other
        themeIDs = (try? c.decodeIfPresent([String].self, forKey: .themeIDs)) ?? []
        role = (try? c.decodeIfPresent(ShenlunArgumentRole.self, forKey: .role)) ?? .other
        position = (try? c.decodeIfPresent(ShenlunWritingPosition.self, forKey: .position)) ?? .general
        usageInstruction = (try? c.decodeIfPresent(String.self, forKey: .usageInstruction)) ?? ""
        sourceExcerpt = (try? c.decodeIfPresent(String.self, forKey: .sourceExcerpt)) ?? ""
        paragraphIndex = (try? c.decodeIfPresent(Int.self, forKey: .paragraphIndex)) ?? 0
        semanticKey = (try? c.decodeIfPresent(String.self, forKey: .semanticKey)) ?? ""
        priority = (try? c.decodeIfPresent(Int.self, forKey: .priority)) ?? 2
    }
}

/// 单篇文章分析负载：schemaVersion 必须为 2，未知枚举回退，未知 schema 拒绝。
struct ShenlunArticleAnalysisPayload: Codable, Equatable {
    var schemaVersion: Int = 2
    var articleURL: String
    var thesis: String
    var themes: [ShenlunTheme]
    var items: [ShenlunMaterialDraft]

    init(
        articleURL: String = "",
        thesis: String = "",
        themes: [ShenlunTheme] = [],
        items: [ShenlunMaterialDraft] = []
    ) {
        self.articleURL = articleURL
        self.thesis = thesis
        self.themes = themes
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let version = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 2
        guard version == 2 else {
            throw DecodingError.dataCorruptedError(
                forKey: .schemaVersion,
                in: c,
                debugDescription: "不支持的申论分析 schema 版本：\(version)"
            )
        }
        schemaVersion = version
        articleURL = (try? c.decodeIfPresent(String.self, forKey: .articleURL)) ?? ""
        thesis = (try? c.decodeIfPresent(String.self, forKey: .thesis)) ?? ""
        themes = (try? c.decodeIfPresent([ShenlunTheme].self, forKey: .themes)) ?? []
        items = (try? c.decodeIfPresent([ShenlunMaterialDraft].self, forKey: .items)) ?? []
    }
}
