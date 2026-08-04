import SwiftUI

// MARK: - 环境注入

private struct AppThemeKey: EnvironmentKey {
    static let defaultValue = AppThemeTokens.light
}

extension EnvironmentValues {
    var appTheme: AppThemeTokens {
        get { self[AppThemeKey.self] }
        set { self[AppThemeKey.self] = newValue }
    }
}

// MARK: - Color 工具

extension Color {
    /// 从 "#RRGGBB" 构造。
    init(hex: String) {
        let hexString = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: hexString).scanHexInt64(&value)
        let red: Double
        let green: Double
        let blue: Double
        switch hexString.count {
        case 3:
            red = Double((value >> 8) & 0xF) / 15
            green = Double((value >> 4) & 0xF) / 15
            blue = Double(value & 0xF) / 15
        case 6:
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
        default:
            red = 1
            green = 1
            blue = 1
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }

    /// WCAG 对比度（含 0.05 修正）。
    func contrastRatio(with other: Color) -> Double {
        let first = rgbaComponents
        let second = other.rgbaComponents
        let l1 = Self.relativeLuminance(first)
        let l2 = Self.relativeLuminance(second)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private static func relativeLuminance(_ c: (r: Double, g: Double, b: Double, a: Double)) -> Double {
        func channel(_ value: Double) -> Double {
            let v = value / 255
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        // 用 alpha 做简单合成（与白色背景）
        let alpha = c.a
        let r = channel(c.r) * alpha + channel(255) * (1 - alpha)
        let g = channel(c.g) * alpha + channel(255) * (1 - alpha)
        let b = channel(c.b) * alpha + channel(255) * (1 - alpha)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    private var rgbaComponents: (r: Double, g: Double, b: Double, a: Double) {
        #if canImport(UIKit)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (Double(red * 255), Double(green * 255), Double(blue * 255), Double(alpha))
        #else
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        NSColor(self).usingColorSpace(.sRGB)?.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (Double(red * 255), Double(green * 255), Double(blue * 255), Double(alpha))
        #endif
    }
}

// MARK: - 主题预览卡

/// 设置页的外观预览卡。
struct ThemePreviewCard: View {
    let preference: AppThemePreference
    @Environment(\.colorScheme) private var systemScheme

    private var tokens: AppThemeTokens {
        AppThemeTokens.tokens(for: preference, systemDark: systemScheme == .dark)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(tokens.accent).frame(width: 12, height: 12)
                Text("示例卡片")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tokens.primaryText)
                Spacer()
                Text("柔和层级")
                    .font(.caption2)
                    .foregroundStyle(tokens.secondaryText)
            }
            Divider().overlay(tokens.divider)
            Text("正文使用高对比度文字，暗色背景不使用纯黑。")
                .font(.caption)
                .foregroundStyle(tokens.secondaryText)
        }
        .padding(12)
        .background(tokens.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(tokens.divider, lineWidth: 1)
        )
    }
}
