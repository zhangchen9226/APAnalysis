import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var composition: AppComposition
    @Environment(\.appTheme) private var theme
    @StateObject private var vm = SettingsViewModel()

    @State private var showAPIKey = false
    @State private var showBaiduAPIKey = false
    @State private var showSourceTraceToken = false
    @State private var showImporter = false
    @State private var showClearConfirm = false
    @State private var showAbout = false
    @State private var editableFlags = FeatureFlags.load()

    private var storage: StorageService { StorageService(context: modelContext) }
    private var exporter: ExportImportService { ExportImportService(storage: storage) }

    @StateObject private var sync = CloudSyncStatus.shared

    var body: some View {
        Form {
            syncSection
            themeSection
            apiSection
            sourceTraceSection
            sourceTraceServiceSection
            #if DEBUG
            featureFlagsSection
            #endif
            dataSection
            aboutSection
        }
        .scrollContentBackground(.hidden)
        .background(theme.background)
        .navigationTitle("设置")
            #if os(iOS)
            .sheet(isPresented: $vm.showShareSheet) {
                if let url = vm.exportedFileURL {
                    ShareSheet(items: [url])
                }
            }
            .sheet(isPresented: $showImporter) {
                JSONDocumentPicker { url in
                    vm.importData(from: url, using: exporter)
                }
            }
            #endif
            .sheet(isPresented: $showAbout) { AboutView() }
            #if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: .appCommandImportJSON)) { notif in
                if let url = notif.object as? URL {
                    vm.importData(from: url, using: exporter)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .appCommandExportJSON)) { _ in
                exportOnMac()
            }
            #endif
            .confirmationDialog("确定清空全部本地学习数据？错题、申论、学习事件、套卷、进度和本地图片都会删除，此操作不可恢复。",
                                isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("清空全部", role: .destructive) { vm.clearAll(using: storage) }
            }
            .alert("提示", isPresented: Binding(
                get: { vm.infoMessage != nil },
                set: { if !$0 { vm.infoMessage = nil } }
            )) {
                Button("好的") { vm.infoMessage = nil }
            } message: { Text(vm.infoMessage ?? "") }
            .alert("出错了", isPresented: Binding(
                get: { vm.errorMessage != nil },
                set: { if !$0 { vm.errorMessage = nil } }
            )) {
                Button("好的") { vm.errorMessage = nil }
            } message: { Text(vm.errorMessage ?? "") }
    }

    private var themeSection: some View {
        Section {
            Picker("外观", selection: $settings.themePreference) {
                ForEach(availableThemePreferences) { preference in
                    Text(preference.title).tag(preference)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("appearance.picker")

            ThemePreviewCard(preference: settings.themePreference)
        } header: {
            Text("外观")
        } footer: {
            Text(composition.flags.softTheme
                 ? "新装默认明亮；柔和暗色不使用纯黑背景与纯白长文正文。"
                 : "柔和主题开关已关闭：仅提供明亮与跟随系统。")
        }
    }

    private var availableThemePreferences: [AppThemePreference] {
        if composition.flags.softTheme {
            return AppThemePreference.allCases
        }
        return [.light, .system]
    }

    #if DEBUG
    private var featureFlagsSection: some View {
        Section {
            Toggle("分析 V2", isOn: $editableFlags.analysisV2)
            Toggle("录题向导 V2", isOn: $editableFlags.captureFlowV2)
            Toggle("柔和主题", isOn: $editableFlags.softTheme)
            Toggle("溯源 V2", isOn: $editableFlags.sourceTraceV2)
            Toggle("溯源影子模式", isOn: $editableFlags.sourceTraceShadowMode)
            Toggle("申论 V2", isOn: $editableFlags.shenlunV2)
            Toggle("学习闭环 V2", isOn: $editableFlags.learningLoopV2)
            Toggle("政治理论内容包（实验）", isOn: $editableFlags.politicalTheory)
            Toggle("职位匹配（实验）", isOn: $editableFlags.positionMatching)
            Toggle("考试日历（实验）", isOn: $editableFlags.examCalendar)
            Toggle("面试练习（实验）", isOn: $editableFlags.interviewPractice)
            Button("保存开关（下次冷启动生效）") {
                editableFlags.save()
            }
            Button("恢复生产默认", role: .destructive) {
                FeatureFlags.resetOverrides()
                editableFlags = FeatureFlags()
            }
        } header: {
            Text("功能开关（调试）")
        } footer: {
            Text("生产默认：分析/录题/溯源/申论/学习闭环及实验入口关闭；柔和主题与溯源影子开启。开关变更需重启 App 后由组合根重新装载。")
        }
    }
    #endif

    private var sourceTraceSection: some View {
        Section {
            HStack {
                if showBaiduAPIKey {
                    TextField("百度千帆 API Key", text: $settings.baiduSearchAPIKey)
                        .plainTextInput()
                } else {
                    SecureField("百度千帆 API Key", text: $settings.baiduSearchAPIKey)
                }
                Button {
                    showBaiduAPIKey.toggle()
                } label: {
                    Image(systemName: showBaiduAPIKey ? "eye.slash" : "eye")
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("选词填空文章来源溯源")
        } footer: {
            Text(settings.hasBaiduSearchAPIKey
                 ? "百度搜索 Key 已保存在系统钥匙串。识别到选词填空后会自动查找原始发表页并过滤题库、聚合和转载页面。"
                 : "填写百度千帆 API Key 后启用自动溯源。未配置时不影响题目识别、保存和 AI 分析。")
                .foregroundStyle(settings.hasBaiduSearchAPIKey ? .green : .secondary)
        }
    }

    private var sourceTraceServiceSection: some View {
        Section {
            TextField("溯源服务地址", text: $settings.sourceTraceServiceBaseURL)
                .plainTextInput()
                .accessibilityIdentifier("sourceTrace.serviceBaseURL")
            HStack {
                if showSourceTraceToken {
                    TextField("溯源服务令牌", text: $settings.sourceTraceServiceToken)
                        .plainTextInput()
                } else {
                    SecureField("溯源服务令牌", text: $settings.sourceTraceServiceToken)
                }
                Button {
                    showSourceTraceToken.toggle()
                } label: {
                    Image(systemName: showSourceTraceToken ? "eye.slash" : "eye")
                }
                .buttonStyle(.plain)
            }
            .accessibilityIdentifier("sourceTrace.serviceToken")
        } header: {
            Text("来源溯源服务（V2）")
        } footer: {
            Text("令牌保存在 Keychain；仅 HTTPS 地址可用（Debug 允许 localhost）。")
        }
    }

    // MARK: - iCloud 同步状态
    private var syncSection: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: sync.mode == .cloud ? "checkmark.icloud.fill" : "exclamationmark.icloud")
                    .foregroundStyle(sync.mode == .cloud ? .green : .orange)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sync.mode.rawValue).font(.subheadline.weight(.semibold))
                    if !sync.containerID.isEmpty {
                        Text("容器：\(sync.containerID)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if let err = sync.lastError {
                Text(err).font(.caption).foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("iCloud 同步")
        } footer: {
            if sync.mode == .cloud {
                Text("文本类错题数据会自动通过 iCloud Private Database 跨设备同步。\n首次同步可能需要几十秒；图片只保存在各自设备本地。")
                    .foregroundStyle(.secondary)
            } else if sync.mode == .localFallback {
                Text("CloudKit 容器初始化失败，当前为本地存储，跨设备不同步。\n请检查：①Xcode → Signing & Capabilities 已添加 iCloud → CloudKit 并勾选容器；②设备登录了 iCloud；③同一开发者账号下两端 Bundle ID 一致。")
                    .foregroundStyle(.orange)
            }
        }
    }

    // MARK: - DeepSeek 配置
    private var apiSection: some View {
        Section {
            HStack {
                if showAPIKey {
                    TextField("sk-...", text: $settings.apiKey)
                        .plainTextInput()
                } else {
                    SecureField("sk-...", text: $settings.apiKey)
                }
                Button {
                    showAPIKey.toggle()
                } label: {
                    Image(systemName: showAPIKey ? "eye.slash" : "eye")
                }
                .buttonStyle(.plain)
            }
            TextField("模型名称", text: $settings.modelName)
                .plainTextInput()
            TextField("接口地址", text: $settings.baseURL)
                .plainTextInput()
                .font(.caption)
        } header: {
            Text("DeepSeek 配置")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(settings.hasAPIKey
                     ? "API Key 已安全保存在系统钥匙串中。"
                     : "请填写 DeepSeek API Key 以启用 AI 分析。Key 仅保存在本机钥匙串，不会上传。")
                .foregroundStyle(settings.hasAPIKey ? .green : .secondary)
                Text("「智能识别」由本地 Vision 把图片转成文字，再用上面的分析模型（DeepSeek 纯文本即可）整理拆分题干与选项——DeepSeek 不支持直接读图，但整理文字没问题。")
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - 数据管理
    private var dataSection: some View {
        Section("数据管理") {
            Button {
                #if os(macOS)
                exportOnMac()
                #else
                vm.exportData(using: exporter)
                #endif
            } label: {
                Label("导出全部学习数据", systemImage: "square.and.arrow.up")
            }
            Button {
                #if os(macOS)
                importOnMac()
                #else
                showImporter = true
                #endif
            } label: {
                Label("从备份导入", systemImage: "square.and.arrow.down")
            }
            Button(role: .destructive) {
                showClearConfirm = true
            } label: {
                Label("清空全部本地数据", systemImage: "trash")
            }
        }
    }

    #if os(macOS)
    /// macOS 上用 NSSavePanel 直接落盘，不走分享面板
    private func exportOnMac() {
        do {
            let tempURL = try exporter.exportBackupV2ToFile()
            let suggested = tempURL.lastPathComponent
            guard let dest = MacFilePanels.saveFile(suggestedName: suggested, contentType: .json) else { return }
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: tempURL, to: dest)
            vm.infoMessage = "已导出到 \(dest.path)"
        } catch {
            vm.errorMessage = error.localizedDescription
        }
    }

    /// macOS 上用 NSOpenPanel 选 JSON 文件
    private func importOnMac() {
        guard let url = MacFilePanels.pickFile(contentTypes: [.json]) else { return }
        vm.importData(from: url, using: exporter)
    }
    #endif

    // MARK: - 关于
    private var aboutSection: some View {
        Section {
            Button {
                showAbout = true
            } label: {
                Label("关于 App", systemImage: "info.circle")
            }
        }
    }
}

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "brain.head.profile")
                    .font(.system(size: 64)).foregroundStyle(Color.accentColor)
                Text("行测错题分析助手").font(.title2.weight(.bold))
                Text("本地优先的公考行测错题记录与分析工具。\n通过 OCR 识别题目，结合 DeepSeek AI 分析思维漏洞，帮助你系统化复盘与提分。")
                    .font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).padding(.horizontal, 24)
                Text("v1.0 · 数据全部保存在本机").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.top, 40)
            .navigationTitle("关于")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}

#Preview {
    SettingsView()
        .environmentObject(AppSettings())
        .environmentObject(AppComposition(flags: FeatureFlags()))
        .modelContainer(for: QuestionRecord.self, inMemory: true)
}
