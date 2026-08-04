import SwiftUI

/// 职位匹配助手：列出命中/不确定/不满足条件并链接规则，绝不给出确定结论。
struct PositionEligibilityView: View {
    let rules: [OfficialContentRecord]
    @State private var userFacts: [String: String] = [:]
    @State private var keyInput = ""
    @State private var valueInput = ""

    var body: some View {
        List {
            Section("我的条件") {
                HStack {
                    TextField("条件名（如 学历）", text: $keyInput)
                        .plainTextInput()
                    TextField("取值（如 本科）", text: $valueInput)
                        .plainTextInput()
                    Button("添加") {
                        userFacts[keyInput] = valueInput
                        keyInput = ""
                        valueInput = ""
                    }
                    .disabled(keyInput.isEmpty || valueInput.isEmpty)
                }
                ForEach(userFacts.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                    Text("\(key)：\(value)")
                }
            }
            Section("匹配结果") {
                let result = PositionEligibilityMatcher.match(userFacts: userFacts, rules: rules)
                ForEach(result.matches, id: \.condition) { match in
                    HStack {
                        Text(match.condition).font(.callout)
                        Spacer()
                        statusLabel(match.status)
                    }
                    Link("查看规则", destination: match.ruleSourceURL)
                        .font(.caption)
                }
                Text("提示：本工具不提供确定结论，请以官方招考公告为准。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .platformGroupedListStyle()
        .navigationTitle("职位匹配")
    }

    @ViewBuilder
    private func statusLabel(_ status: PositionMatchStatus) -> some View {
        switch status {
        case .matched:
            Label("命中", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .uncertain:
            Label("不确定", systemImage: "questionmark.circle").foregroundStyle(.orange)
        case .failed:
            Label("不满足", systemImage: "xmark.circle.fill").foregroundStyle(.red)
        }
    }
}
