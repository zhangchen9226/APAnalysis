import Foundation

/// 版本化功能开关。生产默认保持破坏性迁移关闭，并把来源溯源置于影子运行模式，
/// 直到对应质量门禁通过。开发者可用命名空间化的 UserDefaults 键逐项覆盖。
struct FeatureFlags: Equatable {
    var analysisV2 = false
    var captureFlowV2 = false
    var softTheme = true
    var sourceTraceV2 = false
    var sourceTraceShadowMode = true
    var shenlunV2 = false
    var learningLoopV2 = false

    private enum Key {
        static let namespace = "featureFlags"
        static let analysisV2 = namespace + ".analysisV2"
        static let captureFlowV2 = namespace + ".captureFlowV2"
        static let softTheme = namespace + ".softTheme"
        static let sourceTraceV2 = namespace + ".sourceTraceV2"
        static let sourceTraceShadowMode = namespace + ".sourceTraceShadowMode"
        static let shenlunV2 = namespace + ".shenlunV2"
        static let learningLoopV2 = namespace + ".learningLoopV2"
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
    }
}
