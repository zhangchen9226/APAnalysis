import Foundation

/// 录题步骤：导入后先完成作答信息，题干校对作为按需进入的独立页面。
enum CaptureStep: Equatable {
    case importStep
    case answer(index: Int)
    case verify(index: Int)
    case save

    /// 步骤序号：0 导入 / 1 作答（含可选校对）/ 2 保存。
    var stepIndex: Int {
        switch self {
        case .importStep: 0
        case .answer(_), .verify(_): 1
        case .save: 2
        }
    }
}

/// 单题草稿有效性：题干非空即可保存（识别失败但用户已手动补录也算有效）。
enum DraftValidity: Equatable {
    case valid
    case needsReview(reason: String)
    case invalid(reason: String)
}

/// 单题后台分析任务状态。
enum AnalysisJobState: String, Codable, CaseIterable, Equatable {
    case none
    case queued
    case running
    case succeeded
    case degraded
    case failed
    case cancelled
}

/// 保存准备结果：有效记录与无效/待处理草稿索引。
struct SavePreparation {
    var validRecords: [QuestionRecord] = []
    var invalidDraftIndexes: [Int] = []
    var needsReviewIndexes: [Int] = []
}

/// 保存结果（不阻塞无效题）。
struct CaptureSaveResult: Equatable {
    var savedCount = 0
    var invalidDraftIndexes: [Int] = []
    var needsReviewIndexes: [Int] = []
}
