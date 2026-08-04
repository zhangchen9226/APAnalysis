import Foundation
import SwiftData

/// 单条申论素材记录（扁平、CloudKit 安全；主题以 JSON 字符串保存）。
@Model
final class ShenlunMaterialRecord {
    var id: UUID = UUID()
    var sourceURL: String = ""
    var sourceTitle: String = ""
    var sourceDate: String = ""
    var categoryRaw: String = ShenlunMaterialCategory.other.rawValue
    private var themeIDsJSON: String = "[]"
    var roleRaw: String = ShenlunArgumentRole.other.rawValue
    var positionRaw: String = ShenlunWritingPosition.general.rawValue
    var itemText: String = ""
    var usageInstruction: String = ""
    var sourceExcerpt: String = ""
    var paragraphIndex: Int = 0
    var utf16Location: Int = 0
    var utf16Length: Int = 0
    var semanticKey: String = ""
    var groupKey: String = ""
    var priority: Int = 2
    var isFeatured: Bool = false
    var articleFingerprint: String = ""
    var createdAt: Date = Date()

    init(
        id: UUID = UUID(),
        sourceURL: String = "",
        sourceTitle: String = "",
        sourceDate: String = "",
        categoryRaw: String = ShenlunMaterialCategory.other.rawValue,
        themeIDs: [String] = [],
        roleRaw: String = ShenlunArgumentRole.other.rawValue,
        positionRaw: String = ShenlunWritingPosition.general.rawValue,
        itemText: String = "",
        usageInstruction: String = "",
        sourceExcerpt: String = "",
        paragraphIndex: Int = 0,
        utf16Location: Int = 0,
        utf16Length: Int = 0,
        semanticKey: String = "",
        groupKey: String = "",
        priority: Int = 2,
        isFeatured: Bool = false,
        articleFingerprint: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.sourceTitle = sourceTitle
        self.sourceDate = sourceDate
        self.categoryRaw = categoryRaw
        self.themeIDs = themeIDs
        self.roleRaw = roleRaw
        self.positionRaw = positionRaw
        self.itemText = itemText
        self.usageInstruction = usageInstruction
        self.sourceExcerpt = sourceExcerpt
        self.paragraphIndex = paragraphIndex
        self.utf16Location = utf16Location
        self.utf16Length = utf16Length
        self.semanticKey = semanticKey
        self.groupKey = groupKey
        self.priority = priority
        self.isFeatured = isFeatured
        self.articleFingerprint = articleFingerprint
        self.createdAt = createdAt
    }

    var themeIDs: [String] {
        get {
            guard let data = themeIDsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([String].self, from: data) else {
                return []
            }
            return decoded
        }
        set {
            themeIDsJSON = (try? JSONEncoder().encode(newValue))
                .map { String(decoding: $0, as: UTF8.self) } ?? "[]"
        }
    }

    var category: ShenlunMaterialCategory {
        get { ShenlunMaterialCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var role: ShenlunArgumentRole {
        get { ShenlunArgumentRole(rawValue: roleRaw) ?? .other }
        set { roleRaw = newValue.rawValue }
    }

    var position: ShenlunWritingPosition {
        get { ShenlunWritingPosition(rawValue: positionRaw) ?? .general }
        set { positionRaw = newValue.rawValue }
    }
}
