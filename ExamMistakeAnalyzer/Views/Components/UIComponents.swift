import SwiftUI

// MARK: - 颜色映射
extension MasteryStatus {
    var color: Color {
        switch self {
        case .notReviewed: return .gray
        case .needsWork: return .orange
        case .mastered: return .green
        }
    }
}

extension QuestionType {
    var color: Color {
        switch self {
        case .yuyan: return .blue
        case .panduan: return .purple
        case .shuliang: return .pink
        case .ziliao: return .teal
        case .changshi: return .indigo
        case .zhengzhiLilun: return .red
        case .qita: return .gray
        }
    }
}

// MARK: - 卡片容器
struct CardContainer<Content: View>: View {
    let content: Content
    @Environment(\.appTheme) private var theme
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - 题型标签
struct TypeBadge: View {
    let type: QuestionType
    var body: some View {
        Label(type.rawValue, systemImage: type.systemImage)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(type.color.opacity(0.15))
            .foregroundStyle(type.color)
            .clipShape(Capsule())
    }
}

// MARK: - 掌握状态标签
struct StatusBadge: View {
    let status: MasteryStatus
    var body: some View {
        Text(status.rawValue)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(status.color.opacity(0.15))
            .foregroundStyle(status.color)
            .clipShape(Capsule())
    }
}

// MARK: - 答案徽章（正确 / 错误视觉区分）
struct AnswerBadge: View {
    let label: String      // "正确答案" / "我的答案"
    let value: String
    let isCorrect: Bool
    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value.isEmpty ? "—" : value)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(isCorrect ? Color.green : Color.red)
        }
    }
}

// MARK: - 标签 Chip
struct TagChip: View {
    let text: String
    var onDelete: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 4) {
            Text(text).font(.caption)
            if let onDelete {
                Button(action: onDelete) {
                    Image(systemName: "xmark.circle.fill").font(.caption2)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.accentColor.opacity(0.12))
        .foregroundStyle(Color.accentColor)
        .clipShape(Capsule())
    }
}

// MARK: - 选项选择器（A/B/C/D/E 圆点）
struct AnswerOptionPicker: View {
    let options: [String]            // ["A","B","C","D"]
    @Binding var selection: String
    var tint: Color = .accentColor

    var body: some View {
        HStack(spacing: 10) {
            ForEach(options, id: \.self) { opt in
                let isSelected = selection.uppercased() == opt
                Button {
                    selection = isSelected ? "" : opt
                } label: {
                    Text(opt)
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .background(isSelected ? tint : Color.platformTertiaryFill)
                        .foregroundStyle(isSelected ? .white : .primary)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 信息块（AI 分析分块展示）
struct InfoBlock: View {
    let title: String
    let systemImage: String
    let content: String
    var tint: Color = .accentColor

    var body: some View {
        if !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Text(content)
                    .font(.callout)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 空状态
struct EmptyStateView: View {
    let systemImage: String
    let title: String
    var subtitle: String = ""
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}

// MARK: - 日期格式化
extension Date {
    var shortDateTime: String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: self)
    }
    var shortDate: String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd"
        return f.string(from: self)
    }
}
