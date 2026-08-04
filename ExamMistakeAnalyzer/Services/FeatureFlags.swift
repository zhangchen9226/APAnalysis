import Foundation

/// 版本化功能开关。生产默认保持破坏性迁移关闭，并把来源溯源置于影子运行模式，
/// 直到对应质量门禁通过。开发者可用命名空间化的 UserDefaults 键逐项覆盖。
struct FeatureFlags: Equatable {
    var analysisV2: Bool
    var captureFlowV2: Bool
    var softTheme: Bool
    var sourceTraceV2: Bool
    var sourceTraceShadowMode: Bool
    var shenlunV2: Bool
    var learningLoopV2: Bool
    var politicalTheory: Bool
    var positionMatching: Bool
    var examCalendar: Bool
    var interviewPractice: Bool

    init(
        analysisV2: Bool = false,
        captureFlowV2: Bool = false,
        softTheme: Bool = true,
        sourceTraceV2: Bool = false,
        sourceTraceShadowMode: Bool = true,
        shenlunV2: Bool = false,
        learningLoopV2: Bool = false,
        politicalTheory: Bool = false,
        positionMatching: Bool = false,
        examCalendar: Bool = false,
        interviewPractice: Bool = false
    ) {
        self.analysisV2 = analysisV2
        self.captureFlowV2 = captureFlowV2
        self.softTheme = softTheme
        self.sourceTraceV2 = sourceTraceV2
        self.sourceTraceShadowMode = sourceTraceShadowMode
        self.shenlunV2 = shenlunV2
        self.learningLoopV2 = learningLoopV2
        self.politicalTheory = politicalTheory
        self.positionMatching = positionMatching
        self.examCalendar = examCalendar
        self.interviewPractice = interviewPractice
    }

    private enum Key {
        static let namespace = "featureFlags"
        static let analysisV2 = namespace + ".analysisV2"
        static let captureFlowV2 = namespace + ".captureFlowV2"
        static let softTheme = namespace + ".softTheme"
        static let sourceTraceV2 = namespace + ".sourceTraceV2"
        static let sourceTraceShadowMode = namespace + ".sourceTraceShadowMode"
        static let shenlunV2 = namespace + ".shenlunV2"
        static let learningLoopV2 = namespace + ".learningLoopV2"
        static let politicalTheory = namespace + ".politicalTheory"
        static let positionMatching = namespace + ".positionMatching"
        static let examCalendar = namespace + ".examCalendar"
        static let interviewPractice = namespace + ".interviewPractice"
    }

    /// 读取开发者覆盖；未显式写入的键保留生产默认值。
    static func load(from defaults: UserDefaults = .standard) -> FeatureFlags {
        var flags = FeatureFlags()
        if let value = defaults.object(forKey: Key.analysisV2) as? Bool {
            flags.analysisV2 = value
        }
        if let value = defaults.object(forKey: Key.captureFlowV2) as? Bool {
            flags.captureFlowV2 = value
        }
        if let value = defaults.object(forKey: Key.softTheme) as? Bool {
            flags.softTheme = value
        }
        if let value = defaults.object(forKey: Key.sourceTraceV2) as? Bool {
            flags.sourceTraceV2 = value
        }
        if let value = defaults.object(forKey: Key.sourceTraceShadowMode) as? Bool {
            flags.sourceTraceShadowMode = value
        }
        if let value = defaults.object(forKey: Key.shenlunV2) as? Bool {
            flags.shenlunV2 = value
        }
        if let value = defaults.object(forKey: Key.learningLoopV2) as? Bool {
            flags.learningLoopV2 = value
        }
        if let value = defaults.object(forKey: Key.politicalTheory) as? Bool {
            flags.politicalTheory = value
        }
        if let value = defaults.object(forKey: Key.positionMatching) as? Bool {
            flags.positionMatching = value
        }
        if let value = defaults.object(forKey: Key.examCalendar) as? Bool {
            flags.examCalendar = value
        }
        if let value = defaults.object(forKey: Key.interviewPractice) as? Bool {
            flags.interviewPractice = value
        }
        return flags
    }

    /// 显式持久化全部开关（仅用于开发者工具/测试）。
    func save(to defaults: UserDefaults = .standard) {
        defaults.set(analysisV2, forKey: Key.analysisV2)
        defaults.set(captureFlowV2, forKey: Key.captureFlowV2)
        defaults.set(softTheme, forKey: Key.softTheme)
        defaults.set(sourceTraceV2, forKey: Key.sourceTraceV2)
        defaults.set(sourceTraceShadowMode, forKey: Key.sourceTraceShadowMode)
        defaults.set(shenlunV2, forKey: Key.shenlunV2)
        defaults.set(learningLoopV2, forKey: Key.learningLoopV2)
        defaults.set(politicalTheory, forKey: Key.politicalTheory)
        defaults.set(positionMatching, forKey: Key.positionMatching)
        defaults.set(examCalendar, forKey: Key.examCalendar)
        defaults.set(interviewPractice, forKey: Key.interviewPractice)
    }

    /// 清除全部覆盖，恢复生产默认。
    static func resetOverrides(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: Key.analysisV2)
        defaults.removeObject(forKey: Key.captureFlowV2)
        defaults.removeObject(forKey: Key.softTheme)
        defaults.removeObject(forKey: Key.sourceTraceV2)
        defaults.removeObject(forKey: Key.sourceTraceShadowMode)
        defaults.removeObject(forKey: Key.shenlunV2)
        defaults.removeObject(forKey: Key.learningLoopV2)
        defaults.removeObject(forKey: Key.politicalTheory)
        defaults.removeObject(forKey: Key.positionMatching)
        defaults.removeObject(forKey: Key.examCalendar)
        defaults.removeObject(forKey: Key.interviewPractice)
    }
}
