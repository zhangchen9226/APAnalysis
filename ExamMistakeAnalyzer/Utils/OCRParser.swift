import Foundation

/// OCR 文本解析结果
struct ParsedQuestion {
    var stem: String = ""
    var optionA: String = ""
    var optionB: String = ""
    var optionC: String = ""
    var optionD: String = ""
    var optionE: String? = nil

    /// 是否成功识别出至少 A/B 两个选项
    var isUsable: Bool {
        !optionA.trimmingCharacters(in: .whitespaces).isEmpty &&
        !optionB.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

/// 基于正则把 OCR 文本拆分成题干与 A/B/C/D/E 选项。
/// 解析失败时调用方应把完整文本放进编辑框让用户手动修改。
enum OCRParser {

    /// 匹配选项前缀：A. / A、/ A： / A空格 / （A） / (A) 等
    /// 行首、换行后，或行内出现 2+ 空格（双栏布局的列间距）后都可作为选项起点
    /// 捕获组 1 = 选项字母
    private static let optionPattern = #"(?:^|[\n\r]|\s{2,})\s*[（(\[]?\s*([A-EＡ-Ｅ])\s*[）)\].、:：．.\s]"#

    static func parse(_ rawText: String) -> ParsedQuestion {
        var result = ParsedQuestion()
        guard !rawText.isEmpty else { return result }

        let normalized = normalize(rawText)

        guard let regex = try? NSRegularExpression(pattern: optionPattern, options: []) else {
            result.stem = normalized
            return result
        }

        let nsText = normalized as NSString
        let matches = regex.matches(in: normalized, options: [], range: NSRange(location: 0, length: nsText.length))

        guard !matches.isEmpty else {
            // 没有任何选项标记，全部当题干
            result.stem = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
            return result
        }

        // 题干 = 第一个选项标记之前的内容
        let firstMatchStart = matches[0].range.location
        result.stem = nsText.substring(to: firstMatchStart).trimmingCharacters(in: .whitespacesAndNewlines)

        // 逐个选项切片
        for (index, match) in matches.enumerated() {
            let letterRange = match.range(at: 1)
            let letter = normalizeLetter(nsText.substring(with: letterRange))

            // 选项内容范围：本匹配结束 -> 下一匹配开始
            let contentStart = match.range.location + match.range.length
            let contentEnd = (index + 1 < matches.count) ? matches[index + 1].range.location : nsText.length
            guard contentStart <= contentEnd else { continue }
            let content = nsText
                .substring(with: NSRange(location: contentStart, length: contentEnd - contentStart))
                .trimmingCharacters(in: .whitespacesAndNewlines)

            switch letter {
            case "A": result.optionA = content
            case "B": result.optionB = content
            case "C": result.optionC = content
            case "D": result.optionD = content
            case "E": result.optionE = content
            default: break
            }
        }

        // 如果连题干都没识别出来，退而求其次保留全文
        if result.stem.isEmpty && !result.isUsable {
            result.stem = normalized
        }
        return result
    }

    private static func normalize(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    /// 全角字母转半角
    private static func normalizeLetter(_ s: String) -> String {
        let map: [Character: String] = ["Ａ": "A", "Ｂ": "B", "Ｃ": "C", "Ｄ": "D", "Ｅ": "E"]
        if let first = s.first, let mapped = map[first] { return mapped }
        return s.uppercased()
    }
}
