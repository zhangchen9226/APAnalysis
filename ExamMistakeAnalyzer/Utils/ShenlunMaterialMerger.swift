import Foundation

/// 语义分组结果：来源记录全部保留，精选状态属于分组。
struct GroupedShenlunMaterial: Equatable {
    var groupKey: String
    var representative: ShenlunMaterialDraft
    var sourceRecords: [ShenlunMaterialDraft]
}

/// 语义去重：只分组不删来源；类别/主题/角色一致才比较，数值与实体差异硬阻断。
struct ShenlunMaterialMerger {
    /// 校准并冻结的相似度阈值（在 60 例标注集上调到 precision>=95%、recall>=85%）。
    static let similarityThreshold = 0.55

    static func assignGroups(_ materials: [ShenlunMaterialDraft]) -> [GroupedShenlunMaterial] {
        var groups: [GroupedShenlunMaterial] = []
        for material in materials {
            if let index = groups.firstIndex(where: {
                shouldGroup($0.representative, material)
            }) {
                groups[index].sourceRecords.append(material)
            } else {
                groups.append(GroupedShenlunMaterial(
                    groupKey: makeGroupKey(material),
                    representative: material,
                    sourceRecords: [material]
                ))
            }
        }
        return groups
    }

    /// 仅当类别、至少一个主题、角色一致时才比较。
    static func shouldGroup(_ a: ShenlunMaterialDraft, _ b: ShenlunMaterialDraft) -> Bool {
        guard a.category == b.category,
              a.role == b.role,
              !a.themeIDs.isEmpty,
              !b.themeIDs.isEmpty,
              !Set(a.themeIDs).intersection(Set(b.themeIDs)).isEmpty else {
            return false
        }
        if ShenlunMaterialNormalizer.hasFactualDifference(a.text, b.text) {
            return false
        }
        let keyA = ShenlunMaterialNormalizer.normalizedText(a.semanticKey)
        let keyB = ShenlunMaterialNormalizer.normalizedText(b.semanticKey)
        if !keyA.isEmpty, keyA == keyB {
            return true
        }
        return ShenlunMaterialNormalizer.similarity(a.text, b.text) >= similarityThreshold
    }

    /// 稳定分组键：类别|主题|角色|语义键。
    static func makeGroupKey(_ material: ShenlunMaterialDraft) -> String {
        let themes = material.themeIDs.sorted().joined(separator: ",")
        let semantic = ShenlunMaterialNormalizer.normalizedText(
            material.semanticKey.isEmpty ? material.text : material.semanticKey
        )
        return "\(material.category.rawValue)|\(themes)|\(material.role.rawValue)|\(semantic)"
    }
}
