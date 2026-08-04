import Foundation

enum AnalysisValidationError: Error, Equatable {
    case invalidSchemaVersion(Int)
    case missingDiagnosis
    case missingContrast
    case missingSolution
    case headlineTooLong
    case tooManyEvidence(Int)
    case evidenceTooLong
    case tooManyActions(Int)
    case tooManySteps(Int)
    case unknownOption(String)
    case confidenceOutOfRange(Double)
    case missingInputNotDeclared(AnalysisInputField)
    case declaredMissingInputHasValue(AnalysisInputField)
    case confidenceTooHighForMissingInput
    case coreTooLong
    case totalTooLong
    case invalidJSON
}

enum AnalysisValidationResult: Equatable {
    case valid(AIAnalysisV2)
    case invalid([AnalysisValidationError])

    var errors: [AnalysisValidationError] {
        switch self {
        case .valid:
            return []
        case .invalid(let errors):
            return errors
        }
    }
}

extension AnalysisValidationError {
    /// 稳定的持久化错误码（不随文案变化）。
    var persistenceCode: String {
        switch self {
        case .invalidSchemaVersion:
            return "invalidSchemaVersion"
        case .missingDiagnosis:
            return "missingDiagnosis"
        case .missingContrast:
            return "missingContrast"
        case .missingSolution:
            return "missingSolution"
        case .headlineTooLong:
            return "headlineTooLong"
        case .tooManyEvidence:
            return "tooManyEvidence"
        case .evidenceTooLong:
            return "evidenceTooLong"
        case .tooManyActions:
            return "tooManyActions"
        case .tooManySteps:
            return "tooManySteps"
        case .unknownOption:
            return "unknownOption"
        case .confidenceOutOfRange:
            return "confidenceOutOfRange"
        case .missingInputNotDeclared:
            return "missingInputNotDeclared"
        case .declaredMissingInputHasValue:
            return "declaredMissingInputHasValue"
        case .confidenceTooHighForMissingInput:
            return "confidenceTooHighForMissingInput"
        case .coreTooLong:
            return "coreTooLong"
        case .totalTooLong:
            return "totalTooLong"
        case .invalidJSON:
            return "invalidJSON"
        }
    }
}

/// 分析结果校验：schema、枚举、选项、字数、条数与忠实性（缺失输入）规则。
enum AnalysisValidator {

    static func validate(_ value: AIAnalysisV2, input: AnalysisInput) -> AnalysisValidationResult {
        var errors: [AnalysisValidationError] = []

        if value.schemaVersion != 2 {
            errors.append(.invalidSchemaVersion(value.schemaVersion))
        }
        if Array(coreText(of: value)).count > 360 {
            errors.append(.coreTooLong)
        }
        if Array(totalText(of: value)).count > 1200 {
            errors.append(.totalTooLong)
        }

        if value.diagnosis.headline.whitespaceTrimmed.isEmpty && value.diagnosis.evidence.isEmpty {
            errors.append(.missingDiagnosis)
        }
        if Array(value.diagnosis.headline).count > 36 {
            errors.append(.headlineTooLong)
        }
        if value.diagnosis.evidence.count > 2 {
            errors.append(.tooManyEvidence(value.diagnosis.evidence.count))
        }
        if value.diagnosis.evidence.contains(where: { Array($0).count > 50 }) {
            errors.append(.evidenceTooLong)
        }
        if value.actions.count > 2 {
            errors.append(.tooManyActions(value.actions.count))
        }

        let maxSteps = (input.questionType == .shuliang || input.questionType == .ziliao) ? 6 : 4
        if value.solution.steps.count > maxSteps {
            errors.append(.tooManySteps(value.solution.steps.count))
        }

        if value.contrast.decisiveDifference.whitespaceTrimmed.isEmpty
            && value.contrast.userChoice.whitespaceTrimmed.isEmpty
            && value.contrast.correctChoice.whitespaceTrimmed.isEmpty {
            errors.append(.missingContrast)
        }
        if value.solution.key.whitespaceTrimmed.isEmpty && value.solution.steps.isEmpty {
            errors.append(.missingSolution)
        }

        let optionLetters = Set(input.options.indices.compactMap(Self.optionLetter(at:)))
        for note in value.optionNotes {
            if !optionLetters.contains(note.option) {
                errors.append(.unknownOption(note.option))
            }
        }

        if !(0...1).contains(value.diagnosis.confidence) {
            errors.append(.confidenceOutOfRange(value.diagnosis.confidence))
        }

        let userAnswerBlank = input.userAnswer.whitespaceTrimmed.isEmpty
        let userReasonBlank = input.userReason.whitespaceTrimmed.isEmpty
        if userAnswerBlank && !value.diagnosis.missingInputs.contains(.userAnswer) {
            errors.append(.missingInputNotDeclared(.userAnswer))
        }
        if userReasonBlank && !value.diagnosis.missingInputs.contains(.userReason) {
            errors.append(.missingInputNotDeclared(.userReason))
        }
        if value.diagnosis.missingInputs.contains(.userAnswer) && !userAnswerBlank {
            errors.append(.declaredMissingInputHasValue(.userAnswer))
        }
        if value.diagnosis.missingInputs.contains(.userReason) && !userReasonBlank {
            errors.append(.declaredMissingInputHasValue(.userReason))
        }
        if !value.diagnosis.missingInputs.isEmpty && value.diagnosis.confidence > 0.65 {
            errors.append(.confidenceTooHighForMissingInput)
        }

        return errors.isEmpty ? .valid(value) : .invalid(errors)
    }

    /// 归一化后再校验；通过时返回归一化后的结果。
    static func validateAndNormalize(_ value: AIAnalysisV2, input: AnalysisInput) -> AnalysisValidationResult {
        let normalized = AnalysisNormalizer.normalize(value)
        switch validate(normalized, input: input) {
        case .valid:
            return .valid(normalized)
        case .invalid(let errors):
            return .invalid(errors)
        }
    }

    /// 核心首屏文本：诊断 + 证据 + 对照差异 + 第一个行动。
    private static func coreText(of value: AIAnalysisV2) -> String {
        var parts: [String] = [
            value.diagnosis.headline,
            value.diagnosis.evidence.joined(),
            value.contrast.decisiveDifference,
        ]
        if let firstAction = value.actions.first {
            parts.append(firstAction.action)
            parts.append(firstAction.trigger)
            parts.append(firstAction.check)
        }
        return parts.joined()
    }

    /// 全部文本字段（用于 1200 字硬上限）。
    private static func totalText(of value: AIAnalysisV2) -> String {
        var parts: [String] = [
            value.diagnosis.headline,
            value.diagnosis.evidence.joined(),
            value.contrast.userChoice,
            value.contrast.correctChoice,
            value.contrast.decisiveDifference,
            value.solution.key,
            value.solution.steps.joined(),
            value.knowledgeTags.joined(),
            value.trap,
        ]
        for action in value.actions {
            parts.append(action.action)
            parts.append(action.trigger)
            parts.append(action.check)
        }
        for note in value.optionNotes {
            parts.append(note.reason)
        }
        return parts.joined()
    }

    private static func optionLetter(at index: Int) -> String? {
        guard index >= 0, index < 26,
              let scalar = UnicodeScalar(65 + index) else { return nil }
        return String(Character(scalar))
    }
}
