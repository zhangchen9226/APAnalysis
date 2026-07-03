# 行测错题分析助手 (ExamMistakeAnalyzer)

本地优先的公考行测错题记录与分析 App。用 OCR 识别题目图片，结合你录入的正确答案、错误答案与选择理由，调用 DeepSeek API 分析思维漏洞，形成可复盘、可统计、可训练的错题系统。

- **技术栈**：Swift · SwiftUI · MVVM · SwiftData · Vision OCR · PhotosUI · async/await · Keychain
- **最低系统**：iOS 17.0（SwiftData / Swift Charts 需要）
- **数据**：全部保存在本机，无账号、无云端

## 运行方式

1. 用 Xcode 打开 `ExamMistakeAnalyzer.xcodeproj`
2. 选择一个 iOS 17+ 模拟器或真机
3. 直接 ⌘R 运行

> 项目使用 Xcode 的「文件系统同步分组」(File System Synchronized Group)，
> `ExamMistakeAnalyzer/` 目录下新增的 `.swift` 文件会被自动纳入编译，无需手动添加引用。

命令行构建验证：

```bash
xcodebuild -project ExamMistakeAnalyzer.xcodeproj \
  -scheme ExamMistakeAnalyzer \
  -destination 'generic/platform=iOS Simulator' build
```

## 配置 DeepSeek

API Key **没有硬编码**。首次使用请进入 **设置页 → DeepSeek 配置**：

- 填写 API Key（保存在系统钥匙串 Keychain）
- 模型名称默认 `deepseek-chat`
- 接口地址默认 `https://api.deepseek.com/v1/chat/completions`（兼容 OpenAI Chat Completions 风格）

未配置 Key 时，错题的录入、OCR、复盘、统计均可正常使用，仅 AI 分析不可用。

## 目录结构

```
ExamMistakeAnalyzer/
├── App/                ExamMistakeAnalyzerApp.swift（入口 + ModelContainer）
├── Models/             QuestionRecord / AIAnalysisResult / QuestionType 等
├── Services/           OCR / DeepSeek / Storage / ExportImport / AppSettings
├── ViewModels/         各页面 ViewModel（MVVM）
├── Views/              Dashboard / AddQuestion / QuestionList / QuestionDetail
│                       / Review / Statistics / Settings / Components
├── Utils/              PromptBuilder / OCRParser / KeychainHelper / DateReviewScheduler
└── Resources/          Assets.xcassets（AppIcon / AccentColor）
```

## 功能概览

| 模块 | 说明 |
| --- | --- |
| 首页 Dashboard | 今日新增、总数、待复盘、已掌握；题型饼图；7 天趋势；快捷入口 |
| 添加错题 | 相册/拍照 → Vision OCR → 正则拆分题干与 A/B/C/D/E（可手动修正）→ 选答案/理由/标签 → 保存 →（可选）AI 分析 |
| AI 分析 | DeepSeek 返回结构化 JSON（错误类型/思维漏洞/知识点/对错原因/改进建议/陷阱提醒/训练建议），容错解析，失败保存原文且不影响错题保存 |
| 错题列表 | 时间倒序、搜索、按题型/状态/标签筛选、滑动删除、进入详情 |
| 错题详情 | 图片、题干选项（正确绿/错误红高亮）、AI 分析分块、复盘信息、掌握状态切换、编辑、重新分析、删除 |
| 复盘训练 | 从「未复盘/待强化」随机抽题，隐藏答案重做，提交后揭晓 + AI 分析，自评后更新状态/次数/下次复盘时间 |
| 统计分析 | 题型分布、高频错误类型/思维漏洞/标签、30 天趋势、掌握率、待强化数 |
| 设置 | API Key/模型/接口配置、导出/导入 JSON、清空数据、关于 |

## 间隔复习规则

`Utils/DateReviewScheduler.swift`：新错题第 1 天、待强化第 4 天、已掌握第 7 天复盘；复盘自评后「仍然不会」2 天、「有点理解」4 天、「已掌握」7 天再现。首页「待复盘」根据 `nextReviewAt` 计算。

## 扩展云同步

`QuestionRecord` 字段均为值类型，`ExportImportService` 中已有对应的 `QuestionDTO`（Codable），可直接作为同步传输对象，后续接入 CloudKit / 自建后端时复用。
