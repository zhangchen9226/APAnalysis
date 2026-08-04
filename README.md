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

## 产品信息架构（V2）

- **五大产品区**：今日 / 错题 / 训练 / 素材 / 我的，iOS Tab 与 macOS 侧边栏共用同一 `AppSection` 枚举，信息架构不会漂移。
- **三步录题**：导入 → 校对 → 保存；有效题独立保存，不需要任何 API Key；后台分析队列有界并发（≤3）。
- **错题分析 V2**：首屏一句诊断 + 证据 + 行动，完整解析折叠；核心 ≤360 字、全文 ≤1200 字；分析绝不编造用户未提供的思考过程。
- **主题**：新装默认明亮，可选跟随系统与柔和暗色（不使用纯黑背景与纯白长文正文）。
- **来源溯源 V2**：只显示“最早可核验的在线发表页”证据；摘要/片段永不直接确认来源；技术失败独立显示，绝不伪装成未确认。
- **申论 V2**：一篇一分析、精确摘录定位（UTF-16 range）、语义分组不丢来源、素材库精选/筛选、答题工作台（AI 反馈不代表官方阅卷分数）。
- **学习闭环**：到期复习（3/7/15/30/60 天）、今日计划、专项训练、套卷复盘、能力画像（证据分离，不做单一“能力分”）、政治理论内容包、离线方法卡。

## 数据与隐私

- API Key 与服务令牌只存 Keychain；导出/备份**不包含** API Key、完整 AI 原始响应、完整第三方文章正文或面试音频。
- 版本化备份（`AppBackupDTO v2`）包含错题、申论分析/素材/练习、学习事件与套卷复盘；兼容旧版顶层 `[QuestionDTO]` 导入。
- 时政、考试日历、职位匹配与面试练习在来源、时效、隐私门禁通过前保持隐藏。
- 来源结论以“最早可核验的在线发表页”为表述，不承诺全互联网绝对首发。

## 配置选词填空文章来源溯源

进入 **设置页 → 选词填空文章来源溯源**，填写百度千帆 API Key。Key 仅保存在系统钥匙串，不会写入源码、UserDefaults、日志或错题导出文件。

智能识别判断题目为选词填空后，App 会自动：

1. 从题干提取最多 3 段连续原文，调用百度千帆网页搜索；
2. 去重并过滤题库、培训和聚合页面，对标明转载或其他来源的页面做排除标记；
3. 用 DeepSeek 核验最多 5 个候选的正文、发布时间和来源链；
4. 只有证据充分且来源链闭合时才显示“已确认原始发表页”，否则明确显示“未确认”。

未配置百度搜索 Key、搜索失败或证据不足，都不会影响 OCR、保存题目和后续 AI 分析。可在错题详情页查看候选与排除原因，或点击“重新溯源”。

## 功能开关

生产默认：`analysisV2` / `captureFlowV2` / `sourceTraceV2` / `shenlunV2` / `learningLoopV2` **关闭**；`softTheme` 与 `sourceTraceShadowMode` **开启**。
Debug 构建可在 **设置 → 功能开关（调试）** 覆盖；冷启动后由 `AppComposition` 重新装载。关闭某能力不会删除已有数据。

## 目录结构

```
ExamMistakeAnalyzer/
├── App/                入口、AppComposition 组合根、导航状态
├── Models/             QuestionRecord / AIAnalysisV2 / SourceTrace / Shenlun / Study*
├── Services/           OCR / DeepSeek / Analysis / SourceTrace / Shenlun / FeatureFlags
├── ViewModels/         各页面 ViewModel（MVVM）
├── Views/              Today / AddQuestion / Question* / Training / Materials / Profile
├── Utils/              PromptBuilder / Analysis* / AdaptiveReview / Source* / Shenlun*
└── Resources/          Assets.xcassets
```

## 功能概览

| 模块 | 说明 |
| --- | --- |
| 首页 Dashboard | 今日新增、总数、待复盘、已掌握；题型饼图；7 天趋势；快捷入口 |
| 添加错题 | 相册/拍照 → Vision OCR → 正则拆分题干与 A/B/C/D/E（可手动修正）→ 选答案/理由/标签 → 保存 →（可选）AI 分析 |
| AI 分析 | DeepSeek 返回结构化 JSON（错误类型/思维漏洞/知识点/对错原因/改进建议/陷阱提醒/训练建议），容错解析，失败保存原文且不影响错题保存 |
| 文章来源溯源 | 对选词填空自动搜索原文，过滤题库/聚合/转载，核验首发页面并保留候选证据；详情页支持重新溯源 |
| 错题列表 | 时间倒序、搜索、按题型/状态/标签筛选、滑动删除、进入详情 |
| 错题详情 | 图片、题干选项（正确绿/错误红高亮）、AI 分析分块、复盘信息、掌握状态切换、编辑、重新分析、删除 |
| 复盘训练 | 从「未复盘/待强化」随机抽题，隐藏答案重做，提交后揭晓 + AI 分析，自评后更新状态/次数/下次复盘时间 |
| 统计分析 | 题型分布、高频错误类型/思维漏洞/标签、30 天趋势、掌握率、待强化数 |
| 设置 | DeepSeek 与百度搜索 API Key、模型/接口配置、导出/导入 JSON、清空数据、关于 |

## 间隔复习规则

`Utils/DateReviewScheduler.swift`：新错题第 1 天、待强化第 4 天、已掌握第 7 天复盘；复盘自评后「仍然不会」2 天、「有点理解」4 天、「已掌握」7 天再现。首页「待复盘」根据 `nextReviewAt` 计算。

## 扩展云同步

`QuestionRecord` 字段均为值类型，`ExportImportService` 中已有对应的 `QuestionDTO`（Codable），可直接作为同步传输对象，后续接入 CloudKit / 自建后端时复用。
