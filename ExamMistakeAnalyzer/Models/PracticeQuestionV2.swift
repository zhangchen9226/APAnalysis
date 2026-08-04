import Foundation

/// 结构化练习题（一题一卡，作答前隐藏答案与解析）。
struct PracticeQuestionV2: Codable, Equatable, Identifiable {
    var id: String
    var stem: String
    var options: [String]
    var correctAnswer: String
    var userResponse: String?
    var explanation: String
    var targetErrorCode: String
}

/// 生成接口的包装结构：{"questions": [...]}。
struct PracticeQuestionSetV2: Codable, Equatable {
    var questions: [PracticeQuestionV2]
}
