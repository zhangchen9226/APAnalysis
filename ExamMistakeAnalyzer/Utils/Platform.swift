import Foundation
import SwiftUI
import CoreGraphics
import ImageIO

#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
#elseif canImport(AppKit)
import AppKit
typealias PlatformImage = NSImage
#endif

/// 跨平台的 UIImage / NSImage 适配工具。各处用 `PlatformImage` 替代 UIImage 即可双平台编译。
enum PlatformImageBridge {

    /// 从 Data 构造
    static func image(from data: Data) -> PlatformImage? {
        PlatformImage(data: data)
    }

    /// 取 JPEG 数据
    static func jpegData(_ image: PlatformImage, compressionQuality: CGFloat = 0.8) -> Data? {
        #if canImport(UIKit)
        return image.jpegData(compressionQuality: compressionQuality)
        #elseif canImport(AppKit)
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg,
                                  properties: [.compressionFactor: compressionQuality])
        #endif
    }

    /// 取 CGImage（OCR 用）
    static func cgImage(_ image: PlatformImage) -> CGImage? {
        #if canImport(UIKit)
        return image.cgImage
        #elseif canImport(AppKit)
        var rect = CGRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        #endif
    }

    /// SwiftUI Image 包装
    static func swiftUIImage(_ image: PlatformImage) -> Image {
        #if canImport(UIKit)
        return Image(uiImage: image)
        #elseif canImport(AppKit)
        return Image(nsImage: image)
        #endif
    }
}

// MARK: - SwiftUI Image 跨平台扩展
extension Image {
    init(platform image: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: image)
        #elseif canImport(AppKit)
        self.init(nsImage: image)
        #endif
    }
}

// MARK: - 跨平台颜色
extension Color {
    /// 分组背景色：iOS 用 systemGroupedBackground，macOS 用 underPageBackgroundColor
    static var platformGroupedBackground: Color {
        #if canImport(UIKit)
        return Color(uiColor: .systemGroupedBackground)
        #else
        return Color(nsColor: .underPageBackgroundColor)
        #endif
    }

    /// 次级分组背景色（卡片底色）
    static var platformSecondaryGroupedBackground: Color {
        #if canImport(UIKit)
        return Color(uiColor: .secondarySystemGroupedBackground)
        #else
        return Color(nsColor: .controlBackgroundColor)
        #endif
    }

    /// 三级填充色（按钮底色）
    static var platformTertiaryFill: Color {
        #if canImport(UIKit)
        return Color(uiColor: .tertiarySystemFill)
        #else
        return Color(nsColor: .quaternaryLabelColor).opacity(0.5)
        #endif
    }
}

// MARK: - 跨平台 View 修饰
extension View {
    /// iOS 上调用 navigationBarTitleDisplayMode(.inline)，macOS 上空操作。
    @ViewBuilder
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// iOS 上应用 .insetGrouped 列表样式；macOS 上保持默认。
    @ViewBuilder
    func platformGroupedListStyle() -> some View {
        #if os(iOS)
        self.listStyle(.insetGrouped)
        #else
        self.listStyle(.inset)
        #endif
    }

    /// 关闭大小写自动转换 + 自动纠错。iOS 用 textInputAutocapitalization；macOS 不需要前者。
    @ViewBuilder
    func plainTextInput() -> some View {
        #if os(iOS)
        self.textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        self.autocorrectionDisabled()
        #endif
    }
}

// MARK: - 固定时区日历（生产与测试共用，避免系统时区导致复习间隔漂移）

extension Calendar {
    /// 北京时区公历。调度、今日计划、官方内容过期判断统一使用。
    static var beijingFixture: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        calendar.locale = Locale(identifier: "zh_CN")
        return calendar
    }
}
