import Foundation

/// 题型枚举。rawValue 直接使用中文，方便存储与展示。
enum QuestionType: String, CaseIterable, Codable, Identifiable {
    case yuyan = "言语理解"
    case panduan = "判断推理"
    case shuliang = "数量关系"
    case ziliao = "资料分析"
    case changshi = "常识判断"
    case zhengzhiLilun = "政治理论"
    case qita = "其他"

    var id: String { rawValue }

    /// 用于 UI 上的图标
    var systemImage: String {
        switch self {
        case .yuyan: return "text.book.closed"
        case .panduan: return "puzzlepiece"
        case .shuliang: return "function"
        case .ziliao: return "chart.bar.doc.horizontal"
        case .changshi: return "globe.asia.australia"
        case .zhengzhiLilun: return "flag.checkered"
        case .qita: return "questionmark.circle"
        }
    }
}

/// 掌握状态
enum MasteryStatus: String, CaseIterable, Codable, Identifiable {
    case notReviewed = "未复盘"
    case needsWork = "待强化"
    case mastered = "已掌握"

    var id: String { rawValue }

    /// 状态对应的语义颜色名（在 View 中映射到 Color）
    var colorName: String {
        switch self {
        case .notReviewed: return "gray"
        case .needsWork: return "orange"
        case .mastered: return "green"
        }
    }
}

/// 错因分类。AI 分析时会尝试归入其中之一（也允许自由文本）。
enum ErrorCategory: String, CaseIterable, Codable, Identifiable {
    case misreadQuestion = "审题不清"
    case conceptConfusion = "概念混淆"
    case calculationError = "计算失误"
    case logicGap = "逻辑跳步"
    case overAssociation = "过度联想"
    case eliminationError = "排除法使用错误"
    case timePressure = "时间压力导致误判"
    case keywordIgnored = "关键词忽略"
    case chartMisread = "图表数据读取错误"
    case other = "其他"

    var id: String { rawValue }

    /// 将任意文本归一化到一个错因分类（用于统计时容错）
    static func normalize(_ text: String) -> ErrorCategory {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let exact = ErrorCategory(rawValue: trimmed) { return exact }
        for category in ErrorCategory.allCases where category != .other {
            if trimmed.contains(category.rawValue) { return category }
        }
        return .other
    }
}
