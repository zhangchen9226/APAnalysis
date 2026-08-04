import Foundation

/// 五大产品区：iOS Tab 与 macOS 侧边栏共用，避免信息架构漂移。
enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case today
    case questions
    case training
    case materials
    case profile

    var id: Self { self }

    var title: String {
        switch self {
        case .today: "今日"
        case .questions: "错题"
        case .training: "训练"
        case .materials: "素材"
        case .profile: "我的"
        }
    }

    var systemImage: String {
        switch self {
        case .today: "house"
        case .questions: "rectangle.stack"
        case .training: "target"
        case .materials: "books.vertical"
        case .profile: "person"
        }
    }
}
