import Foundation
import Combine

/// 共享导航状态：App 外壳拥有根导航栈与弹层，各 Hub 只切换选中区。
final class AppNavigationState: ObservableObject {
    @Published var selectedSection: AppSection = .today
    @Published var presentedSheet: AppSheet?

    enum AppSheet: Identifiable, Hashable {
        case addQuestion

        var id: Self { self }
    }

    func showAddQuestion() {
        presentedSheet = .addQuestion
    }

    func dismissSheet() {
        presentedSheet = nil
    }
}
