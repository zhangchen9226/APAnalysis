import SwiftUI
import SwiftData

@main
struct ExamMistakeAnalyzerApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var navigation = AppNavigationState()
    @StateObject private var composition = AppComposition(
        flags: FeatureFlags.load(),
        dependencies: .live
    )

    /// SwiftData 容器：默认启用 iCloud + CloudKit Private DB 自动同步文本类错题数据。
    /// 图片不进 SwiftData/CloudKit（见 ImageFileStorage），只同步小字符串字段。
    /// 若用户未登录 iCloud 或同步初始化失败，回退到本地存储，不影响 App 使用。
    let container: ModelContainer = {
        let schema = Schema([
            QuestionRecord.self,
            ShenlunArticleAnalysisRecord.self,
            ShenlunMaterialRecord.self,
            ShenlunPracticeRecord.self,
            StudyEventRecord.self,
            ExamPaperReview.self
        ])
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            return try! ModelContainer(for: schema, configurations: [memory])
        }
        let containerID = "iCloud.com.zhangchen.apanalysis"
        let cloudConfig = ModelConfiguration(
            "ExamMistakeCloud",
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .private(containerID)
        )
        do {
            let c = try ModelContainer(for: schema, configurations: [cloudConfig])
            CloudSyncStatus.shared.configure(mode: .cloud, containerID: containerID)
            print("✅ SwiftData + CloudKit 容器已创建，后台同步初始化中：\(containerID)")
            return c
        } catch {
            print("⚠️ CloudKit 容器创建失败，回退本地存储：\(error)")
            let localConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            do {
                let c = try ModelContainer(for: schema, configurations: [localConfig])
                CloudSyncStatus.shared.configure(mode: .localFallback, containerID: containerID, error: error)
                return c
            } catch let localError {
                print("⚠️ 本地容器也创建失败，回退内存存储：\(localError)")
                let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                CloudSyncStatus.shared.configure(mode: .memoryFallback, containerID: containerID, error: localError)
                // swiftlint:disable:next force_try
                return try! ModelContainer(for: schema, configurations: [memory])
            }
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(navigation)
                .environmentObject(composition)
        }
        .modelContainer(container)
        #if os(macOS)
        // macOS 菜单命令：导入/导出/设置 入口
        .commands {
            AppCommands()
        }
        // 默认窗口尺寸适合桌面端
        .defaultSize(width: 1100, height: 720)
        #endif
    }
}

/// 按平台分发根视图：iOS 用 TabView，macOS 用 NavigationSplitView。
private struct RootView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var systemScheme

    private var tokens: AppThemeTokens {
        AppThemeTokens.tokens(for: settings.themePreference, systemDark: systemScheme == .dark)
    }

    var body: some View {
        Group {
            #if os(macOS)
            DesktopMainView()
            #else
            MainTabView()
            #endif
        }
        .environment(\.appTheme, tokens)
        .preferredColorScheme(settings.themePreference.colorScheme)
    }
}
