import Foundation
@preconcurrency import Vision
import CoreImage
import CoreGraphics

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

enum OCRError: LocalizedError {
    case invalidImage
    case recognitionFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidImage: return "无法读取该图片"
        case .recognitionFailed(let msg): return "文字识别失败：\(msg)"
        }
    }
}

/// 使用 Vision Framework 进行中文/英文 OCR。
/// 做了三件事提升准确率：
/// 1) 预处理：摆正方向 + 低分辨率放大 + 轻度去色增对比；
/// 2) 使用最新识别 revision + 选项字母作为自定义词；
/// 3) 按阅读顺序（先上后下、先左后右）重组文本，避免 Vision 返回乱序导致拆题失败。
///
/// 跨平台：用 PlatformImage 抽象 UIImage / NSImage。
final class OCRService {

    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    func recognizeText(from image: PlatformImage) async throws -> String {
        guard let cgImage = preprocess(image) ?? PlatformImageBridge.cgImage(image) else {
            throw OCRError.invalidImage
        }

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: OCRError.recognitionFailed(error.localizedDescription))
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                continuation.resume(returning: Self.assembleReadingOrder(observations))
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            if #available(iOS 16.0, macOS 13.0, *) {
                request.revision = VNRecognizeTextRequestRevision3
            }
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.minimumTextHeight = 0.0
            request.customWords = ["A", "B", "C", "D", "E"]

            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: OCRError.recognitionFailed(error.localizedDescription))
                }
            }
        }
    }

    // MARK: - 预处理
    private func preprocess(_ image: PlatformImage) -> CGImage? {
        guard let cg = PlatformImageBridge.cgImage(image) else { return nil }

        // iOS 下根据拍摄方向摆正；macOS 没有 imageOrientation，直接使用
        #if canImport(UIKit)
        var ci = CIImage(cgImage: cg).oriented(image.cgImageOrientation)
        #else
        var ci = CIImage(cgImage: cg)
        #endif

        // 低分辨率放大
        let minSide = min(ci.extent.width, ci.extent.height)
        let targetMinSide: CGFloat = 1400
        if minSide > 0 && minSide < targetMinSide {
            let scale = targetMinSide / minSide
            ci = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }

        // 去色 + 增对比
        if let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(ci, forKey: kCIInputImageKey)
            filter.setValue(0.0, forKey: kCIInputSaturationKey)
            filter.setValue(1.1, forKey: kCIInputContrastKey)
            filter.setValue(0.0, forKey: kCIInputBrightnessKey)
            if let output = filter.outputImage { ci = output }
        }

        return ciContext.createCGImage(ci, from: ci.extent)
    }

    // MARK: - 阅读顺序重组
    private static func assembleReadingOrder(_ observations: [VNRecognizedTextObservation]) -> String {
        let items: [(text: String, midY: CGFloat, minX: CGFloat, height: CGFloat)] =
            observations.compactMap { obs in
                guard let text = obs.topCandidates(1).first?.string else { return nil }
                let box = obs.boundingBox
                return (text, box.midY, box.minX, box.height)
            }
        guard !items.isEmpty else { return "" }

        let sorted = items.sorted { $0.midY > $1.midY }

        var lines: [[(text: String, midY: CGFloat, minX: CGFloat, height: CGFloat)]] = []
        for item in sorted {
            if var last = lines.last,
               let ref = last.first,
               abs(item.midY - ref.midY) < max(ref.height, item.height) * 0.6 {
                last.append(item)
                lines[lines.count - 1] = last
            } else {
                lines.append([item])
            }
        }

        let rows = lines.map { line in
            line.sorted { $0.minX < $1.minX }
                .map(\.text)
                .joined(separator: " ")
        }
        return rows.joined(separator: "\n")
    }
}

#if canImport(UIKit)
extension UIImage {
    /// 将 UIImage.Orientation 转换为 CGImagePropertyOrientation，保证旋转过的照片识别正确。
    var cgImageOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
#endif
