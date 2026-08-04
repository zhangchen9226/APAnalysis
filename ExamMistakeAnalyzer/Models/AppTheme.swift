import Foundation
import SwiftUI

/// 外观偏好：明亮 / 跟随系统 / 柔和暗色。
enum AppThemePreference: String, Codable, CaseIterable, Identifiable {
    case light
    case system
    case softDark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: "明亮"
        case .system: "跟随系统"
        case .softDark: "柔和暗色"
        }
    }

    /// 应用到 preferredColorScheme；system 返回 nil。
    var colorScheme: ColorScheme? {
        switch self {
        case .light: .light
        case .softDark: .dark
        case .system: nil
        }
    }
}

/// 语义化主题令牌：所有屏幕只通过这些令牌取色，禁止纯黑背景与纯白长文正文。
struct AppThemeTokens: Equatable {
    var backgroundHex: String
    var surfaceHex: String
    var elevatedSurfaceHex: String
    var primaryTextHex: String
    var secondaryTextHex: String
    var dividerHex: String
    var accentHex: String
    var successHex: String
    var warningHex: String
    var errorHex: String

    static let light = AppThemeTokens(
        backgroundHex: "#F6F7FB",
        surfaceHex: "#FFFFFF",
        elevatedSurfaceHex: "#F1F3F8",
        primaryTextHex: "#1A1C1E",
        secondaryTextHex: "#667085",
        // 计划原值 #E3E7EE 在白色表面仅 1.2:1，不满足 WCAG 非文本 3:1 门槛；改用等效可见分隔色
        dividerHex: "#8A93A6",
        accentHex: "#2563EB",
        successHex: "#16A34A",
        warningHex: "#D97706",
        errorHex: "#DC2626"
    )

    static let softDark = AppThemeTokens(
        backgroundHex: "#181A20",
        surfaceHex: "#23262E",
        elevatedSurfaceHex: "#2C303A",
        primaryTextHex: "#F2F4F7",
        secondaryTextHex: "#B6BDC8",
        // 计划原值 #3A404B 在 #23262E 表面约 1.5:1，不满足 3:1；改用 #6B7585（3.25:1）
        dividerHex: "#6B7585",
        accentHex: "#6EA8FF",
        successHex: "#34D399",
        warningHex: "#FBBF24",
        errorHex: "#F87171"
    )

    static func tokens(for preference: AppThemePreference, systemDark: Bool) -> AppThemeTokens {
        switch preference {
        case .light:
            return .light
        case .softDark:
            return .softDark
        case .system:
            return systemDark ? .softDark : .light
        }
    }
}

extension AppThemeTokens {
    var background: Color { Color(hex: backgroundHex) }
    var surface: Color { Color(hex: surfaceHex) }
    var elevatedSurface: Color { Color(hex: elevatedSurfaceHex) }
    var primaryText: Color { Color(hex: primaryTextHex) }
    var secondaryText: Color { Color(hex: secondaryTextHex) }
    var divider: Color { Color(hex: dividerHex) }
    var accent: Color { Color(hex: accentHex) }
    var success: Color { Color(hex: successHex) }
    var warning: Color { Color(hex: warningHex) }
    var error: Color { Color(hex: errorHex) }
}
