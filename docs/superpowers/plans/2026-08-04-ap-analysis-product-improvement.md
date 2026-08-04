# APAnalysis 公考复盘体验升级 Implementation Plan

> **Implementation status (2026-08-04 复核修复):** 代码实现与计划交付物已在分支 `codex/ap-analysis-v2`（`.worktrees/ap-analysis-v2`）完成；复核缺陷（开关门控、AbilityProfile 编译、分析/复习双轨、ReviewEvent 等）已修。运行期 build/test/金标/UAT 按用户要求本轮不执行，发布仍为 No-Go。详见 `docs/release/2026-ap-analysis-v2-results.md`。

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将 APAnalysis 从“录入错题后生成长篇 AI 文本”的工具，升级为一套能快速指出错因、支持顺畅录题与复习、提供可核验来源证据、具备结构化申论训练和完整公考学习闭环的跨平台应用。

**Architecture:** 采用“版本化数据契约 + 纯函数校验器 + 可注入服务 + 渐进式界面”的方式改造现有 SwiftUI/SwiftData 工程。错题分析、文章来源溯源和申论分析均保留 V1 读取兼容，通过 V2 JSON 合同、显式状态机和功能开关逐步切换；文章来源溯源的网页抓取与来源图放在受控后端，App 只持久化结构化证据和短摘录。

**Tech Stack:** Swift 5、SwiftUI、SwiftData、Foundation `URLSession`、async/await、Keychain、XCTest/XCUITest；iOS 17+、macOS 14+；DeepSeek；百度千帆搜索；独立 Source Trace HTTP API 合同；不在本阶段引入第三方 iOS 依赖。

## Global Constraints

- 支持 iOS 17 及以上、macOS 14 及以上，现有 iCloud/CloudKit 本地回退能力必须继续工作。
- 不删除现有 `QuestionRecord` V1 字段；旧记录必须可读、可导出，只有在重新分析或显式迁移后才写 V2。
- 所有新增 SwiftData 非可选属性必须有默认值；数组、字典和复杂结构以版本化 JSON 字符串保存，避免 CloudKit transformable 与唯一约束问题。
- 用户未配置 DeepSeek 或溯源服务时，OCR、人工编辑、保存、复习必须正常使用；AI 与溯源永远是可选增强能力。
- 批量任务中的单题失败不得阻塞其他有效题；重新分析失败不得覆盖旧的有效结果。
- 默认主题改为“明亮”，同时提供“跟随系统”和“柔和暗色”；柔和暗色禁止使用纯黑页面背景和纯白长文正文。
- 任何分析都不得根据缺失的用户答案或用户理由编造个人思维过程；必须通过 `missingInputs` 和较低置信度显式表达信息不足。
- 错题核心分析不超过 360 个中文字符；完整分析 p95 不超过 900 字、硬上限 1200 字。
- 文章来源的产品表述统一使用“最早可核验的在线发表页”，不得承诺无法证明的绝对首发。
- 未获取候选网页正文时，来源结论不得为 `verifiedSource`；未解决上游转载线索时，来源结论不得为 `verifiedSource`。
- 不在日志、导出、测试夹具中保存 API Key、用户完整题干、完整 AI 原始响应或完整第三方文章正文。
- 后端抓取不得绕过登录、付费墙、验证码或反爬控制；必须限制跳转、响应大小、MIME、DNS/IP、并发和每站请求频率。
- 正误、状态和优先级不得只依赖颜色表达；所有主要控件支持 VoiceOver、Dynamic Type XXXL、键盘导航和“减少动态效果”。
- 不引入与本计划无关的架构重写；按任务逐个交付、逐个测试、逐个提交。
- 执行时必须保留用户已有的 `ExamMistakeAnalyzer.xcodeproj/project.pbxproj` 和 `UserInterfaceState.xcuserstate` 修改，合并前先人工检查重叠差异。

## Release Order and Gates

| 里程碑 | 范围 | 必须通过的发布门槛 |
|---|---|---|
| M0 基线 | 金标集、指标、功能开关、V2 合同评审 | 三套样本和字段合同冻结 |
| M1 核心复盘 | 错题分析 V2、统计迁移、详情分层 | 30 道金标集质量与长度达标 |
| M2 流程与主题 | 五 Tab、三步录题、后台队列、主题 | 关键任务完成率 ≥90%，小屏无阻挡 |
| M3 溯源 V2 | 查询、合并、证据后端、来源图、影子运行 | candidate `Recall@40 ≥95%`、verified 精确率 ≥98% |
| M4 申论 V2 | 分篇分析、去重、素材库、原文定位、答题工作台 | 摘录匹配 ≥98%、定位成功 ≥95% |
| M5 学习闭环 | 今日计划、间隔复习、专项训练、能力画像、套卷复盘 | 计划可解释、训练可完成、统计口径稳定 |
| M6 外部服务 | 时政、考试日历、职位匹配、面试 | 官方来源、更新频率、隐私与免责声明齐备 |

## Current Verified Baseline

- 2026-08-04 在临时 DerivedData 下完成 iOS Simulator build；macOS 测试基线为 37 tests、0 failures。现有测试不覆盖提示词质量、真实网页证据、申论语义去重或关键 UI 流程，因此“测试通过”不等于六个体验问题已解决。
- `PromptBuilder.swift` 要求 11 个长文本字段、逐选项和全面分析；`QuestionDetailView` 默认顺序展示全部区块，个人化错因不在首屏。
- iOS 根导航有 6 个 Tab，系统会生成“更多”；批量录题把导入、识别、编辑、保存和分析放在同一页面，且保存路径要求 AI 配置。
- 主题完全依赖平台系统色，没有外观偏好或应用级语义令牌；暗色背景/卡片层级过低。
- 来源流程只读取搜索摘要并把最多五个候选摘要交给普通 Chat Completions；没有候选网页 GET、正文抽取、canonical/redirect、署名日期证据或来源图。
- 内置申论语料 200 篇；当前最多一次处理 20 篇、每篇只取前 900 字、四类数组累加进 UserDefaults、只做去空白后的完全相等去重。
- 2026 年国考公共科目大纲明确把行测列为政治理论、常识判断、言语理解、数量关系、判断推理、资料分析等部分，因此本计划把当前缺失的政治理论作为一等模块，参考：[国家公务员局来源大纲](https://www.forestry.gov.cn/c/www/gsgg/645383.jhtml)。

## File Structure Map

### Foundation and quality

- Create `ExamMistakeAnalyzer/Services/FeatureFlags.swift`: 版本化功能开关与影子运行开关。
- Create `ExamMistakeAnalyzer/Models/QualityMetrics.swift`: 不含正文的分析、溯源、申论质量指标。
- Create `ExamMistakeAnalyzerTests/Fixtures/analysis-goldens.json`: 30 道脱敏错题金标集。
- Create `ExamMistakeAnalyzerTests/Fixtures/source-trace-goldens.json`: 300 道带人工来源标签的溯源集。
- Create `ExamMistakeAnalyzerTests/Fixtures/shenlun-goldens.json`: 30 篇申论文章期望项与原文定位集。
- Create `ExamMistakeAnalyzerTests/TestFixtures.swift`: 跨任务共享的固定日期、Calendar、FixtureLoader 和网络/存储 spy 基础；仅编入测试 target。
- Create `docs/quality/analysis-v2-rubric.md`: 盲评量表、标注流程和发布门槛。
- Create `docs/quality/source-trace-v2-rubric.md`: 来源证据等级与人工标注规范。
- Create `docs/quality/shenlun-v2-rubric.md`: 申论素材质量、重复与定位规范。

### Wrong-question analysis V2

- Create `ExamMistakeAnalyzer/Models/AIAnalysisV2.swift`: V2 结构、稳定枚举和生成状态。
- Create `ExamMistakeAnalyzer/Utils/AnalysisNormalizer.swift`: NFKC、分句、精确与近似去重。
- Create `ExamMistakeAnalyzer/Utils/AnalysisValidator.swift`: schema、枚举、选项、字数、条数和忠实性校验。
- Create `ExamMistakeAnalyzer/Services/AnalysisService.swift`: 核心分析、详情分析、一次修复与降级编排。
- Modify `ExamMistakeAnalyzer/Utils/PromptBuilder.swift`: 按题型构建 V2 核心/详情/修复提示词。
- Modify `ExamMistakeAnalyzer/Services/DeepSeekService.swift`: `max_tokens`、`finish_reason`、`usage`、请求 ID 和 V2 解码。
- Modify `ExamMistakeAnalyzer/Models/QuestionRecord.swift`: V2 JSON、版本、稳定错因与核心摘要持久化。
- Modify `ExamMistakeAnalyzer/Services/ExportImportService.swift`: V1/V2 导入导出兼容。
- Modify `ExamMistakeAnalyzer/ViewModels/QuestionDetailViewModel.swift`: 核心/详情状态、取消、重试和旧结果保护。
- Modify `ExamMistakeAnalyzer/ViewModels/StatisticsViewModel.swift`: 按稳定代码和知识标签聚合。
- Modify `ExamMistakeAnalyzer/Views/QuestionDetail/QuestionDetailView.swift`: 核心首屏与可折叠详情。
- Modify `ExamMistakeAnalyzer/Views/Review/ReviewView.swift`: 复习场景只展示必要信息。
- Modify `ExamMistakeAnalyzer/Views/Statistics/PeriodicReviewView.swift`: 结构化阶段报告。
- Modify `ExamMistakeAnalyzer/Views/Statistics/WeaknessDrillView.swift`: 结构化一题一卡训练。
- Create tests: `AIAnalysisV2Tests.swift`, `AnalysisNormalizerTests.swift`, `AnalysisValidatorTests.swift`, `PromptBuilderTests.swift`, `AnalysisServiceTests.swift`, `AnalysisPersistenceTests.swift`, `StatisticsV2Tests.swift`。

### Navigation, capture flow, and theme

- Create `ExamMistakeAnalyzer/Models/AppSection.swift`: 五大产品区和跨平台导航映射。
- Create `ExamMistakeAnalyzer/Models/QuestionCaptureState.swift`: 导入、校对、保存状态和单题任务状态。
- Create `ExamMistakeAnalyzer/Services/AnalysisJobQueue.swift`: 有界并发后台分析队列。
- Split `ExamMistakeAnalyzer/Views/AddQuestion/AddQuestionView.swift` into `QuestionImportStepView.swift`, `QuestionVerificationStepView.swift`, `QuestionSaveStepView.swift`, `QuestionDraftStatusView.swift`。
- Modify `ExamMistakeAnalyzer/Views/MainTabView.swift`: 今日、错题、训练、素材、我的五 Tab。
- Modify `ExamMistakeAnalyzer/Views/Desktop/DesktopMainView.swift`: 相同信息架构的分栏导航。
- Create `ExamMistakeAnalyzer/Views/Training/TrainingHubView.swift` and `ExamMistakeAnalyzer/Views/Materials/MaterialsHubView.swift`。
- Create `ExamMistakeAnalyzer/Models/AppTheme.swift`, `ExamMistakeAnalyzer/Views/Components/ThemeEnvironment.swift`。
- Modify `ExamMistakeAnalyzer/Services/AppSettings.swift`, `ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift`, `ExamMistakeAnalyzer/Utils/Platform.swift`, `ExamMistakeAnalyzer/Views/Components/UIComponents.swift`, `ExamMistakeAnalyzer/Views/Settings/SettingsView.swift`。
- Create tests: `QuestionCaptureStateTests.swift`, `AnalysisJobQueueTests.swift`, `AppSectionTests.swift`, `AppThemeTests.swift`；Create XCUITest target files `ExamMistakeAnalyzerUITests/CaptureFlowUITests.swift`, `NavigationUITests.swift`, `ThemeAccessibilityUITests.swift`。

### Source tracing V2

- Extend `ExamMistakeAnalyzer/Models/SourceTrace.swift`: V2 attempt/search/candidate/evidence/edge/decision types。
- Create `ExamMistakeAnalyzer/Utils/SourceQueryBuilder.swift`, `SourceCandidateMerger.swift`, `SourceEvidenceScorer.swift`。
- Create `ExamMistakeAnalyzer/Services/SourceTraceGateway.swift`: App 与受控后端之间的协议和 HTTP 客户端。
- Modify `ExamMistakeAnalyzer/Services/BaiduWebSearchService.swift`, `SourceTracingService.swift`, `AppSettings.swift`。
- Modify `ExamMistakeAnalyzer/Models/QuestionRecord.swift`, `ExportImportService.swift`, `AddQuestionViewModel.swift`, `QuestionDetailViewModel.swift`, `QuestionDetailView.swift`。
- Create `docs/api/source-trace-v2.openapi.yaml`: 后端请求、状态、证据和错误合同。
- Create tests: `SourceQueryBuilderTests.swift`, `SourceCandidateMergerTests.swift`, `SourceEvidenceScorerTests.swift`, `SourceTraceGatewayTests.swift`, `SourceTraceV2PersistenceTests.swift`, `SourceTraceShadowRunTests.swift`。

### Shenlun V2

- Create `ExamMistakeAnalyzer/Models/ShenlunMaterialV2.swift`: 文章分析、主题、角色、写作位置、来源摘录。
- Create `ExamMistakeAnalyzer/Models/ShenlunArticleAnalysisRecord.swift` and `ShenlunMaterialRecord.swift`: 扁平、CloudKit 安全的逐文章/逐素材 SwiftData 记录。
- Create `ExamMistakeAnalyzer/Services/ShenlunMaterialRepository.swift`: 基于 SwiftData 的事务式、幂等 repository。
- Create `ExamMistakeAnalyzer/Services/ShenlunLegacyMigrationService.swift`: 旧 UserDefaults 缓存的一次性可回滚迁移。
- Create `ExamMistakeAnalyzer/Utils/ShenlunContextSelector.swift`, `ShenlunMaterialNormalizer.swift`, `ShenlunMaterialMerger.swift`。
- Create `ExamMistakeAnalyzer/ViewModels/ShenlunMaterialViewModel.swift`, `ShenlunWorkbenchViewModel.swift`。
- Split `ExamMistakeAnalyzer/Views/Shenlun/ShenlunMaterialView.swift` into library, article, card, filter, and workbench views。
- Modify `ExamMistakeAnalyzer/Services/DeepSeekService.swift`: 单篇 V2 申论分析和结构化答题反馈。
- Create tests: `ShenlunMaterialV2Tests.swift`, `ShenlunRepositoryTests.swift`, `ShenlunContextSelectorTests.swift`, `ShenlunMaterialMergerTests.swift`, `ShenlunWorkbenchTests.swift`；Create `ExamMistakeAnalyzerUITests/ShenlunFlowUITests.swift`。

### Learning loop and added public-exam features

- Add `QuestionType.zhengzhiLilun` in `ExamMistakeAnalyzer/Models/QuestionType.swift` and update every switch/case mapping。
- Create `ExamMistakeAnalyzer/Models/ReviewEvent.swift`, `StudyPlan.swift`, `PracticeSession.swift`, `ExamPaperReview.swift`。
- Create `ExamMistakeAnalyzer/Utils/AdaptiveReviewScheduler.swift`, `DailyPlanBuilder.swift`, `AbilityProfileCalculator.swift`。
- Create `ExamMistakeAnalyzer/Views/Today/TodayView.swift`, `Training/PracticeSessionView.swift`, `Training/ExamPaperReviewView.swift`, `Profile/AbilityProfileView.swift`。
- Create `ExamMistakeAnalyzer/Services/OfficialContentService.swift`: 只消费带来源和更新时间的外部内容合同。
- Create tests: `AdaptiveReviewSchedulerTests.swift`, `DailyPlanBuilderTests.swift`, `AbilityProfileCalculatorTests.swift`, `ExamPaperReviewTests.swift`, `OfficialContentServiceTests.swift`。

### Test Fixture Convention

All `.fixture`, `.fixtureWith...` and named scenario values shown below are concrete test-only factory extensions defined at the bottom of the test file listed in that task. Each factory must initialize every required property with synthetic text and deterministic IDs/dates. Shared date/calendar, JSON loading and spy transport helpers live in `ExamMistakeAnalyzerTests/TestFixtures.swift`; production targets must never import test helpers.

---

## Phase A — Baselines and Analysis V2

### Task 1: Freeze quality rubrics, golden datasets, and feature flags

**Files:**
- Create: `ExamMistakeAnalyzer/Services/FeatureFlags.swift`
- Create: `ExamMistakeAnalyzer/Models/QualityMetrics.swift`
- Create: `ExamMistakeAnalyzerTests/Fixtures/analysis-goldens.json`
- Create: `ExamMistakeAnalyzerTests/Fixtures/source-trace-goldens.json`
- Create: `ExamMistakeAnalyzerTests/Fixtures/shenlun-goldens.json`
- Create: `ExamMistakeAnalyzerTests/TestFixtures.swift`
- Create: `docs/quality/analysis-v2-rubric.md`
- Create: `docs/quality/source-trace-v2-rubric.md`
- Create: `docs/quality/shenlun-v2-rubric.md`
- Test: `ExamMistakeAnalyzerTests/QualityFixtureTests.swift`

**Interfaces:**
- Produces: `FeatureFlags.analysisV2`, `captureFlowV2`, `softTheme`, `sourceTraceV2`, `shenlunV2`, `learningLoopV2`。
- Produces: `AnalysisQualitySample`, `SourceTraceQualitySample`, `ShenlunQualitySample` decodable fixtures。
- Produces: deterministic shared dates/calendars, fixture loader and spy bases used by later test files。
- Produces: the release gates consumed by every later task。

- [ ] **Step 1: Write fixture decoding tests before adding fixtures**

```swift
func testAnalysisGoldenSetHasThirtyLayeredSamples() throws {
    let samples: [AnalysisQualitySample] = try FixtureLoader.decode("analysis-goldens")
    XCTAssertEqual(samples.count, 30)
    XCTAssertTrue(samples.contains { $0.missingInputs.contains("userReason") })
    XCTAssertTrue(samples.contains { $0.hasOCRNoise })
}

func testSourceTraceGoldenSetCoversUnverifiableCases() throws {
    let samples: [SourceTraceQualitySample] = try FixtureLoader.decode("source-trace-goldens")
    XCTAssertGreaterThanOrEqual(samples.count, 300)
    XCTAssertTrue(samples.contains { $0.expectedStatus == .unavailable })
    XCTAssertTrue(samples.contains { $0.expectedEvidence.contains("repost") })
}

func testShenlunGoldenSetHasExactExcerptOffsets() throws {
    let samples: [ShenlunQualitySample] = try FixtureLoader.decode("shenlun-goldens")
    XCTAssertEqual(samples.count, 30)
    XCTAssertTrue(samples.allSatisfy { !$0.expectedExcerpts.isEmpty })
}
```

- [ ] **Step 2: Run the focused test and confirm the expected failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/QualityFixtureTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because fixture files and fixture value types do not exist.

- [ ] **Step 3: Add feature flags with safe defaults**

```swift
struct FeatureFlags: Equatable {
    var analysisV2 = false
    var captureFlowV2 = false
    var softTheme = true
    var sourceTraceV2 = false
    var sourceTraceShadowMode = true
    var shenlunV2 = false
    var learningLoopV2 = false
}
```

Persist developer overrides under namespaced UserDefaults keys; production defaults keep destructive migrations off and source tracing in shadow mode until its quality gate passes.

Create `TestFixtures.swift` in this same step with only types that already exist: fixture JSON loader, fixed Beijing Calendar/Date, deterministic UUID generator, fake URLSession transport and in-memory spy protocols. Do not copy production secrets or real user text into these factories.

- [ ] **Step 4: Build the three labeled datasets**

For every sample, store only a synthetic or licensed stem/article excerpt, expected codes/status, expected source URL where licensed, and hashes. The analysis set must cover six question modules, missing answer/reason, OCR noise, long calculation, malformed options and prompt injection. The source set must cover central/local media, government sites, repost-only pages, redirects, dead links, JS, PDF, paid/login content and no public online original. The Shenlun set must cover repeated paraphrases, multi-source identical material, different numeric cases and exact paragraph offsets.

- [ ] **Step 5: Write the three reviewer rubrics**

`analysis-v2-rubric.md` scores faithfulness, focus, executability and non-repetition from 1–5. `source-trace-v2-rubric.md` defines `verifiedSource/probableSource/unresolved/notFound/accessRestricted` plus the separate technical-failure UI state. `shenlun-v2-rubric.md` defines valid roles, source excerpt rules, semantic duplicate rules and highlight success.

- [ ] **Step 6: Run fixture tests and commit only baseline artifacts**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/QualityFixtureTests CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Services/FeatureFlags.swift ExamMistakeAnalyzer/Models/QualityMetrics.swift ExamMistakeAnalyzerTests/TestFixtures.swift ExamMistakeAnalyzerTests/Fixtures ExamMistakeAnalyzerTests/QualityFixtureTests.swift docs/quality
git commit -m "test: establish product quality baselines"
```

Expected: PASS; no real user content, credentials or full third-party articles appear in the commit.

### Task 2: Define Analysis V2 and deterministic normalization

**Files:**
- Create: `ExamMistakeAnalyzer/Models/AIAnalysisV2.swift`
- Create: `ExamMistakeAnalyzer/Utils/AnalysisNormalizer.swift`
- Create: `ExamMistakeAnalyzer/Utils/AnalysisValidator.swift`
- Test: `ExamMistakeAnalyzerTests/AIAnalysisV2Tests.swift`
- Test: `ExamMistakeAnalyzerTests/AnalysisNormalizerTests.swift`
- Test: `ExamMistakeAnalyzerTests/AnalysisValidatorTests.swift`

**Interfaces:**
- Produces: `AIAnalysisV2`, `AnalysisDiagnosis`, `AnswerContrast`, `AnalysisSolution`, `AnalysisAction`, `OptionNote`。
- Produces: `AnalysisNormalizer.normalize(_:) -> AIAnalysisV2`。
- Produces: `AnalysisValidator.validate(_:input:) -> AnalysisValidationResult`。
- Produces: `AnalysisValidator.validateAndNormalize(_:input:) -> AnalysisValidationResult`, where result is `.valid(AIAnalysisV2)` or `.invalid([AnalysisValidationError])`。
- Consumed by: `AnalysisService`, `QuestionRecord`, details UI, review UI and statistics。

- [ ] **Step 1: Write failing Codable and limit tests**

```swift
func testCoreAnalysisRoundTripsWithoutLegacyFields() throws {
    let value = AIAnalysisV2.fixture(
        headline: "未抓住转折后的结论句",
        evidence: ["题干用“但”转向后半段"],
        actions: [.init(action: "练习10道转折主旨题", trigger: "看到但、然而、却", check: "先口述主旨")]
    )
    let data = try JSONEncoder().encode(value)
    XCTAssertEqual(try JSONDecoder().decode(AIAnalysisV2.self, from: data), value)
}

func testValidatorRejectsOverlongAndInventedOption() {
    var value = AIAnalysisV2.fixture(headline: String(repeating: "长", count: 37))
    value.optionNotes = [.init(option: "F", verdict: .wrong, reason: "输入不存在")]
    let result = AnalysisValidator.validate(value, input: .fixture(options: ["A", "B", "C", "D"]))
    XCTAssertTrue(result.errors.contains(.headlineTooLong))
    XCTAssertTrue(result.errors.contains(.unknownOption("F")))
}
```

- [ ] **Step 2: Run the focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/AIAnalysisV2Tests -only-testing:ExamMistakeAnalyzerTests/AnalysisNormalizerTests -only-testing:ExamMistakeAnalyzerTests/AnalysisValidatorTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because V2 types and validators are absent.

- [ ] **Step 3: Add the exact V2 contract**

```swift
struct AIAnalysisV2: Codable, Equatable {
    var schemaVersion: Int = 2
    var diagnosis: AnalysisDiagnosis
    var contrast: AnswerContrast
    var solution: AnalysisSolution
    var actions: [AnalysisAction]
    var knowledgeTags: [String]
    var trap: String
    var optionNotes: [OptionNote]
}

struct AnalysisDiagnosis: Codable, Equatable {
    var errorCode: ErrorCategory
    var thinkingCode: ThinkingErrorCode
    var headline: String
    var evidence: [String]
    var confidence: Double
    var missingInputs: [AnalysisInputField]
}

enum ThinkingErrorCode: String, Codable, CaseIterable {
    case evidenceSkipped, ruleMisapplied, prematureConclusion, overAssociation
    case calculationPathInefficient, timeAllocationError, unknown
}

struct AnswerContrast: Codable, Equatable {
    var userChoice: String
    var correctChoice: String
    var decisiveDifference: String
}

struct AnalysisSolution: Codable, Equatable {
    var key: String
    var steps: [String]
}

struct AnalysisAction: Codable, Equatable {
    var action: String
    var trigger: String
    var check: String
}

struct OptionNote: Codable, Equatable {
    enum Verdict: String, Codable { case correct, wrong }
    var option: String
    var verdict: Verdict
    var reason: String
}
```

- [ ] **Step 4: Implement normalization in a deterministic order**

Apply Unicode precomposition, whitespace collapse and punctuation normalization; split sentences; remove exact duplicates; then compare character 3-gram Jaccard similarity across fields. Similarity `>= 0.82` keeps the sentence only in the field with the highest fixed ownership priority: diagnosis evidence → decisive difference → solution → action → trap → option note. Do not merge sentences whose Arabic numbers, percentages, named entities or option letters differ.

- [ ] **Step 5: Implement exact validation limits**

Validate `schemaVersion == 2`, `headline <= 36`, at most two evidence items of at most 50 characters, at most two actions, ordinary solution steps `<= 4`, quantity/data steps `<= 6`, only input option letters, confidence in `0...1`, core text `<= 360`, total text `<= 1200`. If `userAnswer` or `userReason` is blank, require the matching `missingInputs` entry and cap confidence at `0.65`.

- [ ] **Step 6: Add near-duplicate and different-fact regression cases**

```swift
func testNormalizerDropsParaphrasedCrossSectionDuplicate() {
    let normalized = AnalysisNormalizer.normalize(.fixtureWithRepeatedTurnEvidence)
    XCTAssertEqual(normalized.allSentences.filter { $0.contains("转折后") }.count, 1)
}

func testNormalizerKeepsSimilarSentencesWithDifferentPercentages() {
    let normalized = AnalysisNormalizer.normalize(.fixtureWithValues("增长10%", "增长12%"))
    XCTAssertTrue(normalized.allSentences.contains("增长10%"))
    XCTAssertTrue(normalized.allSentences.contains("增长12%"))
}
```

- [ ] **Step 7: Run focused and full tests, then commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/AIAnalysisV2Tests -only-testing:ExamMistakeAnalyzerTests/AnalysisNormalizerTests -only-testing:ExamMistakeAnalyzerTests/AnalysisValidatorTests CODE_SIGNING_ALLOWED=NO
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/AIAnalysisV2.swift ExamMistakeAnalyzer/Utils/AnalysisNormalizer.swift ExamMistakeAnalyzer/Utils/AnalysisValidator.swift ExamMistakeAnalyzerTests
git commit -m "feat: define concise analysis v2 contract"
```

Expected: focused and full tests PASS.

### Task 3: Build type-specific prompts and a repairing AnalysisService

**Files:**
- Create: `ExamMistakeAnalyzer/Services/AnalysisService.swift`
- Modify: `ExamMistakeAnalyzer/Utils/PromptBuilder.swift`
- Modify: `ExamMistakeAnalyzer/Services/DeepSeekService.swift`
- Test: `ExamMistakeAnalyzerTests/PromptBuilderTests.swift`
- Test: `ExamMistakeAnalyzerTests/DeepSeekAnalysisV2Tests.swift`
- Test: `ExamMistakeAnalyzerTests/AnalysisServiceTests.swift`

**Interfaces:**
- Consumes: `AIAnalysisV2`, `AnalysisNormalizer`, `AnalysisValidator` from Task 2。
- Produces: `AnalysisInput`, `AnalysisRequestMode`, `DeepSeekAnalysisResponse`, `AnalysisOutcome`。
- Produces: `AnalysisService.analyze(input:) async throws -> AnalysisOutcome` and `AnalysisService.loadDetails(input:core:) async throws -> AnalysisOutcome`。
- Consumed by: question detail, background queue, periodic report and drill generators。

- [ ] **Step 1: Write request-contract tests**

```swift
func testOrdinaryAnalysisRequestHasTokenLimitAndJSONFormat() async throws {
    let request = try DeepSeekService.makeAnalysisV2Request(
        input: .fixture(type: .yuyan), mode: .core
    )
    XCTAssertEqual(request.maxTokens, 1_000)
    XCTAssertEqual(request.responseFormat.type, "json_object")
}

func testPromptOnlyContainsCurrentQuestionTypeMethod() {
    let prompt = PromptBuilder.analysisV2(input: .fixture(type: .ziliao), mode: .core)
    XCTAssertTrue(prompt.contains("ABRX"))
    XCTAssertFalse(prompt.contains("图形推理"))
    XCTAssertFalse(prompt.contains("逻辑填空语境"))
}

func testMissingReasonPromptForbidsInventedThinking() {
    let prompt = PromptBuilder.analysisV2(input: .fixture(userReason: ""), mode: .core)
    XCTAssertTrue(prompt.contains("missingInputs"))
    XCTAssertTrue(prompt.contains("不得推测用户未提供的思考过程"))
}
```

- [ ] **Step 2: Run the tests and verify expected failures**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/PromptBuilderTests -only-testing:ExamMistakeAnalyzerTests/DeepSeekAnalysisV2Tests -only-testing:ExamMistakeAnalyzerTests/AnalysisServiceTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because V2 prompt, request metadata and orchestrator do not exist.

- [ ] **Step 3: Define generation modes, response metadata, and outcomes**

```swift
enum AnalysisRequestMode: String, Codable { case core, details, repair }

struct AnalysisRequestMetadata: Equatable {
    var finishReason: String
    var promptTokens: Int
    var completionTokens: Int
    var requestID: String
    var latencyMilliseconds: Int
}

struct DeepSeekAnalysisResponse: Equatable {
    var content: String
    var metadata: AnalysisRequestMetadata
    var finishReason: String { metadata.finishReason }
}

enum AnalysisOutcome: Equatable {
    case valid(AIAnalysisV2, AnalysisRequestMetadata)
    case degraded(errors: [AnalysisValidationError], metadata: AnalysisRequestMetadata)
    case cancelled
}
```

Extend the chat DTO so `choices[].finish_reason` and `usage.prompt_tokens/completion_tokens` are decoded. Add `max_tokens` to the request body using one unambiguous mapping: core `1,000`; ordinary details `1,200`; quantity/data details `1,400`; repair inherits the failed request's limit. Log only request ID, mode, type, counts and timing.

- [ ] **Step 4: Replace the monolithic prompt with explicit builders**

Implement `PromptBuilder.analysisV2(input:mode:)` with a shared contract section and exactly one module section. The contract assigns each fact to one field, limits lengths, analyzes only correct/user options in core mode, treats the stem as untrusted data, and requires `missingInputs`. `details` requests receive the validated core and ask only for missing steps/options/knowledge; `repair` receives invalid JSON plus validation error codes and runs at temperature `0`.

- [ ] **Step 5: Implement one-repair orchestration**

```swift
func analyze(input: AnalysisInput) async throws -> AnalysisOutcome {
    let first = try await client.requestAnalysisV2(input: input, mode: .core)
    if Task.isCancelled { return .cancelled }
    if first.finishReason != "length",
       let decoded = decode(first.content),
       case .valid(let normalized) = validator.validateAndNormalize(decoded, input: input) {
        return .valid(normalized, first.metadata)
    }
    let repaired = try await client.repairAnalysisV2(input: input, invalid: first.content)
    guard let decoded = decode(repaired.content) else {
        return .degraded(errors: [.invalidJSON], metadata: repaired.metadata)
    }
    switch validator.validateAndNormalize(decoded, input: input) {
    case .valid(let normalized):
        return .valid(normalized, repaired.metadata)
    case .invalid(let errors):
        return .degraded(errors: errors, metadata: repaired.metadata)
    }
}
```

The production implementation must not return an empty `AIAnalysisResult()` on parse failure. Cancellation exits without persistence; a transport error is propagated to the caller so the old valid result stays visible. Invalid model content exists only in request-local memory for the single repair attempt and is never persisted, logged or exported.

- [ ] **Step 6: Add malformed, truncated, duplicate and cancellation tests**

Stub the first response with `{}`, fenced JSON, truncated JSON, unknown enum, `finish_reason=length`, overlong fields and cross-section duplicates. Assert one repair at most, temperature `0` for repair, valid output after repair, explicit degraded output after two failures, and zero persistence callback after cancellation.

- [ ] **Step 7: Run focused, full and golden tests, then commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/PromptBuilderTests -only-testing:ExamMistakeAnalyzerTests/DeepSeekAnalysisV2Tests -only-testing:ExamMistakeAnalyzerTests/AnalysisServiceTests CODE_SIGNING_ALLOWED=NO
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Services/AnalysisService.swift ExamMistakeAnalyzer/Services/DeepSeekService.swift ExamMistakeAnalyzer/Utils/PromptBuilder.swift ExamMistakeAnalyzerTests
git commit -m "feat: generate focused repairable analysis"
```

Expected: PASS; golden report shows core `<=360` characters and no fully repeated sentence.

### Task 4: Persist V2 safely and migrate statistics without destroying V1

**Files:**
- Modify: `ExamMistakeAnalyzer/Models/QuestionRecord.swift`
- Modify: `ExamMistakeAnalyzer/Services/ExportImportService.swift`
- Modify: `ExamMistakeAnalyzer/ViewModels/StatisticsViewModel.swift`
- Test: `ExamMistakeAnalyzerTests/AnalysisPersistenceTests.swift`
- Test: `ExamMistakeAnalyzerTests/StatisticsV2Tests.swift`
- Test: `ExamMistakeAnalyzerTests/ExportImportV2Tests.swift`
- Fixture: `ExamMistakeAnalyzerTests/Fixtures/question-export-v1.json`

**Interfaces:**
- Consumes: `AIAnalysisV2` and `AnalysisOutcome`。
- Produces: `QuestionRecord.analysisV2`, `applyAnalysisV2(_:metadata:)`, `legacyAnalysisProjection`。
- Produces: statistics grouped by `ErrorCategory`, `ThinkingErrorCode` and `knowledgeTags`。

- [ ] **Step 1: Write migration and old-data compatibility tests**

```swift
func testLegacyRecordRemainsReadableWithoutV2JSON() {
    let record = QuestionRecord(errorType: "关键词忽略", thinkingBug: "忽略了转折")
    XCTAssertNil(record.analysisV2)
    XCTAssertEqual(record.legacyAnalysisProjection.diagnosis.errorCode, .keywordIgnored)
}

func testFailedReanalysisDoesNotEraseValidV2() {
    let record = QuestionRecord()
    record.applyAnalysisV2(.fixture(headline: "旧的有效诊断"), metadata: .fixture)
    record.applyAnalysisOutcome(.degraded(errors: [.missingDiagnosis], metadata: .fixture))
    XCTAssertEqual(record.analysisV2?.diagnosis.headline, "旧的有效诊断")
}

func testStatisticsGroupsDifferentWordingByStableCode() {
    let records = [
        QuestionRecord.fixture(errorCode: .keywordIgnored, headline: "漏看但"),
        QuestionRecord.fixture(errorCode: .keywordIgnored, headline: "忽略然而")
    ]
    XCTAssertEqual(StatisticsViewModel().compute(from: records).topErrorTypes.first?.count, 2)
}

func testV2ExportNeverContainsLegacyRawResponseSentinel() throws {
    let record = QuestionRecord(aiAnalysis: "RAW_RESPONSE_SENTINEL")
    record.applyAnalysisV2(.fixture, metadata: .fixture)
    let data = try ExportImportService.export([record])
    XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("RAW_RESPONSE_SENTINEL"))
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/AnalysisPersistenceTests -only-testing:ExamMistakeAnalyzerTests/StatisticsV2Tests -only-testing:ExamMistakeAnalyzerTests/ExportImportV2Tests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because V2 persistence fields and aggregation do not exist.

- [ ] **Step 3: Add CloudKit-safe fields with defaults**

```swift
var analysisSchemaVersion: Int = 1
private var analysisV2JSON: String = ""
var analysisStateRaw: String = "none"
var analysisErrorCodeRaw: String = ""
var analysisThinkingCodeRaw: String = ""
var analysisCoreSummary: String = ""
var analysisUpdatedAt: Date?
var analysisJobStateRaw: String = "none"
```

Expose `analysisV2` as a computed Codable property. `applyAnalysisV2` writes V2 JSON, codes, core summary and timestamps atomically. Keep all legacy fields readable; do not bulk-delete or zero them in this milestone.

For the exported `QuestionDTO`, make every added V2 property optional so the checked-in V1 fixture decodes through `decodeIfPresent`:

```swift
var analysisSchemaVersion: Int?
var analysisV2: AIAnalysisV2?
var analysisStateRaw: String?
var analysisUpdatedAt: Date?
```

- [ ] **Step 4: Define migration behavior**

On read: prefer valid V2; otherwise project V1 to a read-only legacy view using `ErrorCategory.normalize`. On new analysis: write V2 plus a stable V1 projection so disabling the flag still leaves readable content; retain original V1 fields for at least two release cycles. On degraded analysis: persist only validation error codes, request ID, time and token counts; never persist model text. On import: accept `schemaVersion` 1 or 2 and reject unsupported future versions with an explicit error. This phase uses additive fields with defaults only, does not introduce `VersionedSchema`, does not bulk backfill, and never spends API quota automatically on V1 records.

- [ ] **Step 5: Replace long-text aggregation**

`StatisticsViewModel.compute` groups V2 by stable error/thinking raw values and normalized knowledge tags. Legacy records use `ErrorCategory.normalize(errorType)` and map unrecognized thinking text to `.unknown`. Add repeated-error count, last occurrence and 30-day recurrence rate; never use the full diagnosis paragraph as a dictionary key.

- [ ] **Step 6: Verify in-memory SwiftData, export/import, and CloudKit defaults**

Create an in-memory `ModelContainer`; insert V1 and V2 records; save/reload; export/import; assert data equivalence. Decode the checked-in `question-export-v1.json` fixture directly. Inspect the generated schema so every new nonoptional field has a default and no unique/transformable attribute was introduced. Before production, export V1 data, upgrade, and assert record count, UUID, stem, review state and every V1 analysis field are byte-for-byte unchanged.

- [ ] **Step 7: Run all tests and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/QuestionRecord.swift ExamMistakeAnalyzer/Services/ExportImportService.swift ExamMistakeAnalyzer/ViewModels/StatisticsViewModel.swift ExamMistakeAnalyzerTests
git commit -m "feat: persist analysis v2 compatibly"
```

Expected: PASS; a V1 export can still be imported, a V2 round-trip loses no fields, and degraded reanalysis preserves old valid content.

### Task 5: Present core insight first and structure reports/drills

**Files:**
- Create: `ExamMistakeAnalyzer/Models/PeriodicReportV2.swift`
- Create: `ExamMistakeAnalyzer/Models/PracticeQuestionV2.swift`
- Create: `ExamMistakeAnalyzer/Views/Components/AnalysisSummaryCard.swift`
- Create: `ExamMistakeAnalyzer/Views/Components/ExpandableAnalysisSection.swift`
- Modify: `ExamMistakeAnalyzer/Services/DeepSeekService.swift`
- Modify: `ExamMistakeAnalyzer/Utils/PromptBuilder.swift`
- Modify: `ExamMistakeAnalyzer/ViewModels/QuestionDetailViewModel.swift`
- Modify: `ExamMistakeAnalyzer/Views/QuestionDetail/QuestionDetailView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Review/ReviewView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Statistics/PeriodicReviewView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Statistics/WeaknessDrillView.swift`
- Test: `ExamMistakeAnalyzerTests/QuestionDetailAnalysisV2Tests.swift`
- Test: `ExamMistakeAnalyzerTests/StructuredReportTests.swift`

**Interfaces:**
- Consumes: V2 analysis and `AnalysisService`。
- Produces: `AnalysisGenerationState = idle|loadingCore|coreReady|loadingDetails|complete|degraded|cancelled`。
- Produces: structured `PeriodicReportV2` and `[PracticeQuestionV2]` instead of free-form Markdown blobs。

- [ ] **Step 1: Write ViewModel state and ordering tests**

```swift
func testCoreBecomesVisibleBeforeDetailsRequestCompletes() async {
    let vm = QuestionDetailViewModel(analysisService: .coreFastDetailsSuspended)
    await vm.reanalyze(record: .fixture)
    XCTAssertEqual(vm.analysisState, .coreReady)
    XCTAssertEqual(vm.visibleSections.prefix(4), [.diagnosis, .evidence, .action, .contrast])
}

func testDetailsAreCollapsedByDefault() {
    let vm = QuestionDetailViewModel.fixtureWithV2
    XCTAssertFalse(vm.isExpanded(.solution))
    XCTAssertFalse(vm.isExpanded(.otherOptions))
}
```

- [ ] **Step 2: Run tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/QuestionDetailAnalysisV2Tests -only-testing:ExamMistakeAnalyzerTests/StructuredReportTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because generation state and structured report types are absent.

- [ ] **Step 3: Add progressive ViewModel states**

Keep old valid content while a new request runs. After valid core arrives, persist and render it immediately. Request details only when the user expands an unavailable section or chooses “生成完整解析”. Cancellation changes state within 300 ms and cannot call persistence. A degraded result displays a compact warning and retry action, not raw `{}`.

- [ ] **Step 4: Build the exact first-screen hierarchy**

`AnalysisSummaryCard` renders error/thinking tags, headline, up to two evidence bullets, first action and decisive difference. Below it, `ExpandableAnalysisSection` renders solution, all options, knowledge/trap and additional actions. The initial accessibility order is diagnosis → evidence → action → contrast → expansion controls.

- [ ] **Step 5: Replace free-form periodic report and weakness drill**

Define `PeriodicReportV2` sections with 1–3 bullet items and stable metric IDs. Define `PracticeQuestionV2` with stem, options, answer, user response, explanation and target error code. Add strict PromptBuilder/DeepSeek request and decoding paths for these two models; do not reuse the free-form Markdown methods. Render one question per card; answer and explanation remain hidden until submission. Retain the legacy Markdown view only behind the V1 feature flag.

- [ ] **Step 6: Add UI accessibility identifiers**

Use `analysis.headline`, `analysis.primaryAction`, `analysis.expand.solution`, `analysis.expand.options`, `report.section.<id>` and `practice.question.<index>` so XCUITests can assert first-screen ordering without matching translated body copy.

- [ ] **Step 7: Run tests, build both platforms, and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/PeriodicReportV2.swift ExamMistakeAnalyzer/Models/PracticeQuestionV2.swift ExamMistakeAnalyzer/Services/DeepSeekService.swift ExamMistakeAnalyzer/Utils/PromptBuilder.swift ExamMistakeAnalyzer/Views ExamMistakeAnalyzer/ViewModels/QuestionDetailViewModel.swift ExamMistakeAnalyzerTests
git commit -m "feat: surface concise review insights"
```

Expected: tests and both platform builds PASS; the headline, evidence and next action appear without expanding any section.

## Phase B — Navigation, Capture Flow, and Theme

### Task 6: Replace six tabs with a five-section information architecture

**Files:**
- Create: `ExamMistakeAnalyzer/Models/AppSection.swift`
- Create: `ExamMistakeAnalyzer/App/AppNavigationState.swift`
- Create: `ExamMistakeAnalyzer/Views/Training/TrainingHubView.swift`
- Create: `ExamMistakeAnalyzer/Views/Materials/MaterialsHubView.swift`
- Create: `ExamMistakeAnalyzer/Views/Profile/ProfileHubView.swift`
- Modify: `ExamMistakeAnalyzer/Views/MainTabView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Desktop/DesktopMainView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Dashboard/DashboardView.swift`
- Modify: `ExamMistakeAnalyzer/Views/QuestionList/QuestionListView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Review/ReviewView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Statistics/StatisticsView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Shenlun/ShenlunMaterialView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Settings/SettingsView.swift`
- Modify: `ExamMistakeAnalyzer.xcodeproj/project.pbxproj` only to add the `ExamMistakeAnalyzerUITests` target/TestAction after preserving the user's current diff。
- Test: `ExamMistakeAnalyzerTests/AppSectionTests.swift`
- UI Test: `ExamMistakeAnalyzerUITests/NavigationUITests.swift`

**Interfaces:**
- Produces: `AppSection.today`, `.questions`, `.training`, `.materials`, `.profile`。
- Produces: shared `AppNavigationState.selectedSection`, `presentedSheet`, and section-local route paths。
- Consumes existing Dashboard, QuestionList, Review, Statistics, Shenlun and Settings views through hub views。

- [ ] **Step 1: Write section uniqueness and navigation UI tests**

```swift
func testFiveSectionsHaveUniqueTitlesAndIcons() {
    XCTAssertEqual(AppSection.allCases.count, 5)
    XCTAssertEqual(Set(AppSection.allCases.map(\.title)).count, 5)
    XCTAssertEqual(Set(AppSection.allCases.map(\.systemImage)).count, 5)
}
```

In XCUITest, launch with `-uiTesting`, assert five tab buttons named 今日、错题、训练、素材、我的 and assert the system “更多” tab does not exist.

Before this test can run, add a standard XCTest UI Testing Bundle named `ExamMistakeAnalyzerUITests`, set the host application to `ExamMistakeAnalyzer`, add it to the shared scheme TestAction, and verify the existing user-owned project-file diff is retained line by line.

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/AppSectionTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because `AppSection` is absent.

- [ ] **Step 3: Define one shared section model**

```swift
enum AppSection: String, CaseIterable, Identifiable {
    case today, questions, training, materials, profile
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
```

Use the same enum in iOS tabs and macOS sidebar so information architecture cannot drift.

- [ ] **Step 4: Build hub screens without duplicating data logic**

`TrainingHubView` links Review, Weakness Drill, Periodic Review and later Practice/Exam Paper. `MaterialsHubView` links Shenlun, method cards, current affairs and formula/word cards. `ProfileHubView` contains Statistics, goals, sync status and Settings. The existing Dashboard temporarily becomes the Today content until Task 23 replaces it.

- [ ] **Step 5: Update iOS and macOS navigation**

Move ownership of root `NavigationStack` and capture/settings presentation to the App shell. The six existing root views must expose content/routes rather than wrapping another root stack when embedded in a hub. Replace Dashboard's `goToList/goToReview` pushes with `AppNavigationState.selectedSection`, and remove duplicated `showAddSheet` ownership from Dashboard/List. Render exactly five iOS tabs. Update the macOS `Section` usage to `AppSection`; keep question list/detail split behavior. Add Shenlun/materials to the macOS sidebar, which is currently missing it. Preserve global menu commands by redirecting settings to `.profile`.

- [ ] **Step 6: Run unit/UI tests, build both platforms, and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/AppSection.swift ExamMistakeAnalyzer/App/AppNavigationState.swift ExamMistakeAnalyzer/Views ExamMistakeAnalyzerTests ExamMistakeAnalyzerUITests ExamMistakeAnalyzer.xcodeproj/project.pbxproj
git commit -m "feat: establish five-section navigation"
```

Expected: five tabs are directly visible on iPhone; settings and Shenlun are reachable in at most two taps; macOS shows the same five product sections.

### Task 7: Make capture a three-step state machine and save before optional AI

**Files:**
- Create: `ExamMistakeAnalyzer/Models/QuestionCaptureState.swift`
- Create: `ExamMistakeAnalyzer/Services/AnalysisJobQueue.swift`
- Modify: `ExamMistakeAnalyzer/ViewModels/AddQuestionViewModel.swift`
- Modify: `ExamMistakeAnalyzer/Models/QuestionRecord.swift`
- Modify: `ExamMistakeAnalyzer/Services/StorageService.swift`
- Modify: `ExamMistakeAnalyzer/Services/ImageFileStorage.swift`
- Test: `ExamMistakeAnalyzerTests/QuestionCaptureStateTests.swift`
- Test: `ExamMistakeAnalyzerTests/AnalysisJobQueueTests.swift`
- Modify Test: `ExamMistakeAnalyzerTests/AddQuestionViewModelTests.swift`

**Interfaces:**
- Produces: `CaptureStep.import`, `.verify(index:)`, `.save`。
- Produces: `DraftValidity.valid|needsReview(reason:)|invalid(reason:)`。
- Produces: `AnalysisJobState.none|queued|running|succeeded|degraded|failed|cancelled`。
- Produces: `AnalysisJobQueue.enqueue(recordIDs:)`, `cancel(recordID:)`, `resumePending()` with maximum concurrency 3。
- Produces: throwing `StorageService.insertAtomically(_:)` and rollback behavior。

- [ ] **Step 1: Write state transition and partial-save tests**

```swift
func testOneInvalidDraftDoesNotBlockSavingValidDrafts() {
    let vm = AddQuestionViewModel.fixture(valid: 2, invalid: 1)
    let result = vm.prepareSave()
    XCTAssertEqual(result.validRecords.count, 2)
    XCTAssertEqual(result.invalidDraftIndexes, [2])
}

func testSavingDoesNotRequireAnyAPIKey() async throws {
    let vm = AddQuestionViewModel.fixture(valid: 1, hasDeepSeekKey: false)
    let result = try await vm.saveValidDrafts(analyzeAfterSave: false)
    XCTAssertEqual(result.savedCount, 1)
}

func testQueueNeverRunsMoreThanThreeJobs() async {
    let probe = ConcurrencyProbe()
    let queue = AnalysisJobQueue(maxConcurrentJobs: 3, worker: probe.work)
    await queue.enqueue(recordIDs: (0..<20).map { _ in UUID() })
    await queue.waitUntilIdle()
    let maximum = await probe.maximumConcurrentCount
    XCTAssertLessThanOrEqual(maximum, 3)
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/QuestionCaptureStateTests -only-testing:ExamMistakeAnalyzerTests/AnalysisJobQueueTests -only-testing:ExamMistakeAnalyzerTests/AddQuestionViewModelTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because current `canBatchAnalyze` blocks partial saves and analysis is sequential/in-page.

- [ ] **Step 3: Separate recognition, source tracing, saving and analysis statuses**

Change `QuestionDraft.image` to optional so paste/manual records can exist without a fake image. Give every draft independent recognition, validation and source-trace states. A draft is save-valid whenever its trimmed stem is nonempty, including a recognition failure that the user manually corrected. Recognition completes as soon as OCR/structuring returns; source tracing is enqueued separately and cannot delay the next draft. `prepareSave()` returns valid records plus invalid indexes instead of returning nil for the entire batch.

- [ ] **Step 4: Implement the exact state transitions**

```text
empty → import(selected images) → recognizing
recognizing → verify(first draft) when first usable draft is ready
verify(n) → verify(n+1) or verify(n-1)
verify(any) → save(summary of valid/invalid)
save → saved immediately
saved + analyzeAfterSave → queue(record IDs) → dismiss capture
```

Do not await source tracing or AI analysis before a successful atomic save. Replace the current error-swallowing save path with a throwing transaction; on database failure call `rollback()` and delete image files created for records that were not committed. Store `analysisJobStateRaw=queued`; resume queued/running jobs as queued on next app launch. A failed record keeps its question data and exposes an individual retry.

- [ ] **Step 5: Implement an actor-backed bounded queue**

Use `withTaskGroup` or an actor worker pool capped at three jobs. Inject record loading, analysis and saving closures for deterministic tests. Emit per-record updates on `MainActor`; cancel removes waiting jobs or cancels a running task. Never use detached tasks that outlive their owning persistence context without reloading by record ID. This is an in-process queue, not an iOS `BGTask` guarantee: it continues while the process is active; suspension/termination pauses work and the next launch converts stale `running` jobs back to `queued`.

- [ ] **Step 6: Add failure, cancellation, resume and source-isolation tests**

Verify one AI failure does not stop later jobs, cancellation does not persist a result, a valid old V2 survives a failed job, source tracing failure does not alter recognition state, app launch converts stale `running` jobs back to `queued`, manual no-image records save, database errors rollback, and orphan image files are removed.

- [ ] **Step 7: Run focused/full tests and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/QuestionCaptureState.swift ExamMistakeAnalyzer/Services/AnalysisJobQueue.swift ExamMistakeAnalyzer/Services/StorageService.swift ExamMistakeAnalyzer/Services/ImageFileStorage.swift ExamMistakeAnalyzer/ViewModels/AddQuestionViewModel.swift ExamMistakeAnalyzer/Models/QuestionRecord.swift ExamMistakeAnalyzerTests
git commit -m "feat: decouple capture saving and analysis"
```

Expected: valid drafts save without keys; no batch-wide blocker; queue concurrency and resume behavior are deterministic.

### Task 8: Build the full-space capture wizard and per-item status UI

**Files:**
- Modify: `ExamMistakeAnalyzer/Views/AddQuestion/AddQuestionView.swift`
- Create: `ExamMistakeAnalyzer/Views/AddQuestion/QuestionImportStepView.swift`
- Create: `ExamMistakeAnalyzer/Views/AddQuestion/QuestionVerificationStepView.swift`
- Create: `ExamMistakeAnalyzer/Views/AddQuestion/QuestionSaveStepView.swift`
- Create: `ExamMistakeAnalyzer/Views/AddQuestion/QuestionDraftStatusView.swift`
- UI Test: `ExamMistakeAnalyzerUITests/CaptureFlowUITests.swift`

**Interfaces:**
- Consumes: Task 7 state machine and job queue。
- Produces: full-screen mobile wizard and iPad/macOS split presentation。

- [ ] **Step 1: Add deterministic UI-testing launch fixtures**

When launched with `-uiTesting -captureFixture mixed`, bypass photo permissions and inject three synthetic drafts: recognized valid, recognition failed but manually corrected to a valid stem, and recognized invalid. Keep this factory compiled only for Debug/UI testing. The expected valid count is therefore exactly 2.

- [ ] **Step 2: Write XCUITests for space, navigation and partial save**

```swift
func testCaptureShowsOneTitleAndExplicitPreviousNextControls() {
    app.launchArguments = ["-uiTesting", "-captureFixture", "mixed"]
    app.launch()
    app.buttons["today.quickCapture"].tap()
    XCTAssertEqual(app.staticTexts.matching(identifier: "capture.title").count, 1)
    XCTAssertTrue(app.buttons["capture.previous"].exists)
    XCTAssertTrue(app.buttons["capture.next"].exists)
}

func testValidDraftsCanSaveWhileInvalidDraftRemainsEditable() {
    app.buttons["capture.saveStep"].tap()
    XCTAssertEqual(app.staticTexts["capture.validCount"].label, "2")
    app.switches["capture.analyzeAfterSave"].tap()
    app.buttons["capture.saveValid"].tap()
    XCTAssertTrue(app.staticTexts["capture.savedConfirmation"].waitForExistence(timeout: 2))
}
```

- [ ] **Step 3: Run UI tests and confirm failure**

```bash
xcrun simctl list devices available
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=latest' -only-testing:ExamMistakeAnalyzerUITests/CaptureFlowUITests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because the wizard and UI test target do not yet exist.

- [ ] **Step 4: Implement import, verification and save screens**

Import offers photos, camera, paste and manual entry. Once verification starts, the import content collapses to a 44–56 pt summary. Verification uses one editor occupying all remaining height with compact `n/total` progress. Previous/Next and primary action use `safeAreaInset(edge:.bottom)`; keyboard toolbar provides Done/Previous/Next. Save displays valid and invalid counts, primary “保存有效题目”, and optional “保存后后台分析”.

- [ ] **Step 5: Implement adaptive presentation**

On compact-width iPhone use a full-screen three-step flow without nested `ScrollView` + `Form`. Maintain at least 320 pt editor viewport on the smallest supported simulator. On regular-width iPad/macOS use a draft list on the left and editor on the right; the same ViewModel and accessibility identifiers must be shared.

- [ ] **Step 6: Add per-item queue status and recovery actions**

`QuestionDraftStatusView` displays recognition, source and AI states independently. Provide retry recognition, retry source, retry analysis and cancel analysis actions only when valid. Never use a single global spinner after at least one draft is editable.

- [ ] **Step 7: Test keyboard, small screen, Max, iPad and commit**

```bash
xcrun simctl list devices available
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=iOS Simulator,name=iPhone 16e,OS=latest' -only-testing:ExamMistakeAnalyzerUITests/CaptureFlowUITests CODE_SIGNING_ALLOWED=NO
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max,OS=latest' -only-testing:ExamMistakeAnalyzerUITests/CaptureFlowUITests CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=iOS Simulator,name=iPad (A16),OS=latest' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Views/AddQuestion ExamMistakeAnalyzerUITests ExamMistakeAnalyzer.xcodeproj/project.pbxproj
git commit -m "feat: add full-space capture wizard"
```

Expected: one title only, fixed actions never obscured, valid records save independently, and no system More tab appears after dismissal.

### Task 9: Add explicit light, system, and soft-dark themes

**Files:**
- Create: `ExamMistakeAnalyzer/Models/AppTheme.swift`
- Create: `ExamMistakeAnalyzer/Views/Components/ThemeEnvironment.swift`
- Modify: `ExamMistakeAnalyzer/Services/AppSettings.swift`
- Modify: `ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift`
- Modify: `ExamMistakeAnalyzer/Utils/Platform.swift`
- Modify: `ExamMistakeAnalyzer/Views/Components/UIComponents.swift`
- Modify: `ExamMistakeAnalyzer/Views/Settings/SettingsView.swift`
- Test: `ExamMistakeAnalyzerTests/AppThemeTests.swift`
- UI Test: `ExamMistakeAnalyzerUITests/ThemeAccessibilityUITests.swift`

**Interfaces:**
- Produces: `AppThemePreference.light|system|softDark` and `AppThemeTokens` environment value。
- Consumed by all screens through semantic tokens only。

- [ ] **Step 1: Write preference migration and token tests**

```swift
func testFreshInstallDefaultsToLight() {
    let settings = AppSettings(defaults: .empty, keychain: .stub)
    XCTAssertEqual(settings.themePreference, .light)
}

func testSoftDarkNeverUsesPureBlackOrPureWhite() {
    let tokens = AppThemeTokens.softDark
    XCTAssertNotEqual(tokens.backgroundHex, "#000000")
    XCTAssertNotEqual(tokens.primaryTextHex, "#FFFFFF")
}

func testThemeContrastMeetsWCAGAA() {
    for tokens in [AppThemeTokens.light, .softDark] {
        XCTAssertGreaterThanOrEqual(tokens.primaryText.contrastRatio(with: tokens.background), 4.5)
        XCTAssertGreaterThanOrEqual(tokens.secondaryText.contrastRatio(with: tokens.surface), 4.5)
        XCTAssertGreaterThanOrEqual(tokens.divider.contrastRatio(with: tokens.surface), 3.0)
    }
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/AppThemeTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because theme preference and tokens do not exist.

- [ ] **Step 3: Define exact theme values**

```swift
enum AppThemePreference: String, Codable, CaseIterable {
    case light, system, softDark
}

// Light: background #F6F7FB, surface #FFFFFF, elevated #F1F3F8,
// primaryText #1A1C1E, secondaryText #667085, divider #E3E7EE.
// Soft dark: background #181A20, surface #23262E, elevated #2C303A,
// primaryText #F2F4F7, secondaryText #B6BDC8, divider #3A404B,
// accent #6EA8FF.
```

Add semantic success/warning/error colors with light/dark variants. The tokens expose `background`, `surface`, `elevatedSurface`, `primaryText`, `secondaryText`, `divider`, `accent`, `success`, `warning`, `error`.

- [ ] **Step 4: Apply theme at the app root**

Map `.light` to `.preferredColorScheme(.light)`, `.softDark` to `.preferredColorScheme(.dark)`, and `.system` to nil. Inject matching tokens at `RootView`. Keep API keys in Keychain; persist only the raw theme preference in UserDefaults. Add a segmented theme picker to Settings with a short preview card.

- [ ] **Step 5: Replace direct grouped-background and card colors**

Migrate page, card, elevated, text and divider usage in shared components first, then inspect every screen. Every themed view reads `@Environment(\.appTheme)`; static `Color.platform*` properties cannot read SwiftUI Environment and therefore must be removed from themed call sites rather than pretending to be dynamic aliases. Do not leave hardcoded `.black`, `.white`, `.red` or `.green` as the sole semantic signal.

- [ ] **Step 6: Add contrast and accessibility UI checks**

Create reference screenshots for home, capture, question detail, review, statistics, Shenlun and Settings in light/soft dark on iPhone 16e, iPhone 16 Pro Max and iPad. Manually verify normal text contrast ≥4.5:1, large text/icons ≥3:1, Dynamic Type XXXL does not hide controls, and “Increase Contrast/Reduce Transparency” remains legible.

- [ ] **Step 7: Run tests, build and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcrun simctl list devices available
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=latest' -only-testing:ExamMistakeAnalyzerUITests/ThemeAccessibilityUITests CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/AppTheme.swift ExamMistakeAnalyzer/Services/AppSettings.swift ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift ExamMistakeAnalyzer/Utils/Platform.swift ExamMistakeAnalyzer/Views ExamMistakeAnalyzerTests ExamMistakeAnalyzerUITests
git commit -m "feat: add light and soft-dark themes"
```

Expected: new installs open in light mode; soft dark retains visible surface hierarchy and passes contrast review.

## Phase C — Source Tracing V2

### Task 10: Define auditable trace attempts, evidence, decisions, and redacted telemetry

**Files:**
- Modify: `ExamMistakeAnalyzer/Models/SourceTrace.swift`
- Create: `ExamMistakeAnalyzer/Services/SourceTraceTelemetry.swift`
- Create: `docs/api/source-trace-v2.openapi.yaml`
- Test: `ExamMistakeAnalyzerTests/SourceTraceV2ContractTests.swift`
- Test: `ExamMistakeAnalyzerTests/SourceTraceTelemetryTests.swift`

**Interfaces:**
- Produces: `SourceTraceResolution`, `SourceTraceArtifactV2`, `SearchRunEvidence`, `CandidatePageEvidence`, `TraceEvidence`, `ProvenanceEdge`, `SourceTraceDecisionV2`。
- Produces: redacted `SourceTraceTelemetryEvent` consumed by rollout dashboards。
- Produces: OpenAPI contract consumed by the iOS gateway and the separate source service。

- [ ] **Step 1: Write Codable, hard-gate and redaction tests**

```swift
func testVerifiedDecisionRequiresFetchedBodyAndClosedSourceChain() {
    var result = SourceTraceArtifactV2.fixture(resolution: .verifiedSource)
    result.candidates[0].fetchStatus = .notFetched
    XCTAssertThrowsError(try result.validatedForPersistence())

    result.candidates[0].fetchStatus = .succeeded
    result.decision.hasUnresolvedUpstream = true
    XCTAssertThrowsError(try result.validatedForPersistence())
}

func testTelemetryContainsNoKeyStemOrFullArticle() throws {
    let event = SourceTraceTelemetryEvent.make(from: .fixtureWithSecrets)
    let json = String(data: try JSONEncoder().encode(event), encoding: .utf8)!
    XCTAssertFalse(json.contains("sk-"))
    XCTAssertFalse(json.contains("完整题干"))
    XCTAssertFalse(json.contains("完整文章正文"))
}
```

- [ ] **Step 2: Run tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/SourceTraceV2ContractTests -only-testing:ExamMistakeAnalyzerTests/SourceTraceTelemetryTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because V2 evidence and telemetry contracts do not exist.

- [ ] **Step 3: Add the exact decision and evidence enums**

```swift
enum SourceTraceResolution: String, Codable {
    case verifiedSource, probableSource, unresolved, notFound, accessRestricted
}

enum TraceEvidenceType: String, Codable {
    case exactSpan, bodyCoverage, metadataDate, attribution
    case canonical, redirect, sitemap, sameText, archive
}

enum ProvenanceRelation: String, Codable {
    case redirectedTo, canonicalOf, repostsFrom, cites, sameText
}

struct TraceEvidence: Codable, Equatable, Identifiable {
    var id: UUID
    var type: TraceEvidenceType
    var candidateID: UUID
    var excerpt: String              // <= 160 chars
    var sourceURL: String
    var observedAt: Date
    var weight: Double
}
```

`CandidatePageEvidence` contains discovered/final/canonical URLs, HTTP status, MIME, fetch state, title, author, published/modified dates plus provenance of each date, body hash, text coverage, matched spans, robots decision and exclusion reason. `SourceTraceDecisionV2` contains selected candidate ID, resolution, score, reason codes, missing evidence and `hasUnresolvedUpstream`. HTTP/auth/provider/timeouts are client/service errors and must not be serialized as evidence resolutions.

- [ ] **Step 4: Encode the hard confidence caps**

`validatedForPersistence()` enforces: not fetched or no body match caps score at `0.49`; unresolved upstream caps at `0.69`; `verifiedSource` requires score `>=0.85`, public GET success, body coverage `>=0.60` with at least two nonoverlapping anchors, a unique source root, at least two metadata/lineage evidence families, best/second score gap `>=0.15`, no excluded URL and no unresolved upstream. A model-reported confidence cannot override these rules.

- [ ] **Step 5: Write the OpenAPI lifecycle**

Define one bounded request:

```text
POST /v2/source-traces → 200 SourceTraceArtifactV2
```

The request carries schema version, a random `clientRequestId`, raw stem capped at 4,000 Unicode scalars, at most five options of 256 characters, subtype and locale. It does not carry image, correct answer, tags, error reason, AI analysis, record UUID or an arbitrary candidate URL. Body is capped at 16 KiB and uses a random `Idempotency-Key`. The response carries no full article body; only page metadata, hashes, up to 160-character evidence excerpts, at most eight documents, 24 edges and six facts per document. Cap response at 96 KiB and persisted artifact at 64 KiB. Enumerate 401, 422, 429, 503 and 504 `application/problem+json` errors with stable codes and no upstream body/internal stack.

- [ ] **Step 6: Implement redacted telemetry events**

Record attempt ID, pipeline version, stage, provider, query kind, request ID, result count, ranking position, latency, cost units, HTTP/error category and final reason codes. Use a salted question hash and query hash; never log query text in production. Preserve raw query text only in local Debug golden tests.

- [ ] **Step 7: Run contract tests, lint OpenAPI and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/SourceTraceV2ContractTests -only-testing:ExamMistakeAnalyzerTests/SourceTraceTelemetryTests CODE_SIGNING_ALLOWED=NO
npx --yes @redocly/cli lint docs/api/source-trace-v2.openapi.yaml
git add ExamMistakeAnalyzer/Models/SourceTrace.swift ExamMistakeAnalyzer/Services/SourceTraceTelemetry.swift ExamMistakeAnalyzerTests docs/api/source-trace-v2.openapi.yaml
git commit -m "feat: define auditable source trace contract"
```

Expected: tests PASS and OpenAPI reports no errors. If Node tooling is unavailable, validate the YAML in CI using the same pinned Redocly CLI version before merge.

### Task 11: Improve immediate recall with adaptive queries and multi-hit candidate merging

**Files:**
- Create: `ExamMistakeAnalyzer/Utils/SourceQueryBuilder.swift`
- Create: `ExamMistakeAnalyzer/Utils/SourceCandidateMerger.swift`
- Create: `ExamMistakeAnalyzer/Utils/SourceEvidenceScorer.swift`
- Modify: `ExamMistakeAnalyzer/Utils/SourceTraceEngine.swift`
- Modify: `ExamMistakeAnalyzer/Services/BaiduWebSearchService.swift`
- Modify: `ExamMistakeAnalyzer/Services/SourceTracingService.swift`
- Test: `ExamMistakeAnalyzerTests/SourceQueryBuilderTests.swift`
- Test: `ExamMistakeAnalyzerTests/SourceCandidateMergerTests.swift`
- Test: `ExamMistakeAnalyzerTests/SourceEvidenceScorerTests.swift`
- Modify Test: `ExamMistakeAnalyzerTests/BaiduWebSearchServiceTests.swift`

**Interfaces:**
- Produces: `SourceQuery(kind:text:)` with `exactFragment`, `restoredFragment`, `rareTerms`, `attributedSource` kinds。
- Produces: `SourceCandidateMerger.merge(_:) -> [MergedSourceCandidate]` retaining all query/provider hits。
- Produces: deterministic ranking consumed by V1 quick improvement and V2 server parity tests。

- [ ] **Step 1: Write OCR, blank, answer-restoration and merge tests**

```swift
func testBuilderAvoidsBlankAndUsesRareSixteenToTwentyFourCharacterFragment() {
    let queries = SourceQueryBuilder.build(
        stem: "公共服务既要____群众需求，也要提高治理精度。",
        options: ["回应", "忽略", "替代", "回避"], correctAnswer: "A"
    )
    XCTAssertTrue(queries.contains { $0.kind == .restoredFragment && $0.text.contains("回应群众需求") })
    XCTAssertTrue(queries.allSatisfy { !$0.text.contains("____") })
    XCTAssertTrue(queries.filter { $0.kind == .exactFragment }.allSatisfy { (16...24).contains($0.text.count) })
}

func testSameURLMergesSnippetsQueriesAndRanks() {
    let merged = SourceCandidateMerger.merge([
        .fixture(url: "https://example.com/a?utm_source=x", queryID: "q1", snippet: "前半段"),
        .fixture(url: "https://example.com/a", queryID: "q2", snippet: "后半段")
    ])
    XCTAssertEqual(merged.count, 1)
    XCTAssertEqual(Set(merged[0].queryIDs), Set(["q1", "q2"]))
    XCTAssertEqual(merged[0].snippets.count, 2)
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/SourceQueryBuilderTests -only-testing:ExamMistakeAnalyzerTests/SourceCandidateMergerTests -only-testing:ExamMistakeAnalyzerTests/SourceEvidenceScorerTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because current engine uses fixed front/back fragments and first-win URL deduplication.

- [ ] **Step 3: Implement normalization and adaptive query rounds**

Normalize OCR punctuation, whitespace, repeated underscores, `——` and visually confusable characters without silently changing meaningful Chinese characters. Select high-information fragments away from blanks; use the correct option to create a restored fragment when known. Send one exact query first; send a second/restored or rare-term query only if the first result set has insufficient coverage; use an attributed-source query only after a page/snippet exposes a source name. Target average search calls `<=1.5` per question.

- [ ] **Step 4: Normalize URLs conservatively**

Remove only a reviewed allowlist of tracking parameters: `utm_*`, `spm`, `ref`, `share_token`. Do not remove generic `source` or `from` parameters unless a host-specific rule proves they are tracking-only. Lowercase scheme/host, remove fragments/default ports and preserve functional path/query components.

- [ ] **Step 5: Merge instead of first-win deduplication**

For equal normalized URLs, preserve all snippets, providers, query IDs, best provider rank, titles, site names and date strings. Compute coverage over the union of snippets, not a single snippet. Keep conflicts as explicit arrays for later page verification.

- [ ] **Step 6: Decode provider business errors and run queries best-effort**

Decode Baidu `code`, `message` and `request_id`; distinguish HTTP error, 2xx business error, zero results and decoding failure. Run independent query tasks with bounded concurrency; one failed query contributes an error event but never discards successful results. Do not call DeepSeek if its configuration is absent.

- [ ] **Step 7: Recalibrate local ranking with the golden set**

Use body evidence only in V2; for V1 snippets, label the result `probable/unconfirmed`, never confirmed solely from snippet. Tune recall-oriented ranking on the 300-case set and freeze thresholds in a versioned config. Add regression cases for one-of-two fragment hits, functional `source/from` parameters, OCR errors and conflicting dates.

- [ ] **Step 8: Run focused/full tests and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Utils/SourceQueryBuilder.swift ExamMistakeAnalyzer/Utils/SourceCandidateMerger.swift ExamMistakeAnalyzer/Utils/SourceEvidenceScorer.swift ExamMistakeAnalyzer/Utils/SourceTraceEngine.swift ExamMistakeAnalyzer/Services/BaiduWebSearchService.swift ExamMistakeAnalyzer/Services/SourceTracingService.swift ExamMistakeAnalyzerTests
git commit -m "fix: improve source recall and candidate merging"
```

Expected: all tests PASS; a provider/query failure retains other candidates; current correct URLs are no longer discarded by first-win snippets.

### Task 12: Implement the iOS SourceTraceGateway contract, timeout, and cancellation

**Files:**
- Create: `ExamMistakeAnalyzer/Services/SourceTraceGateway.swift`
- Modify: `ExamMistakeAnalyzer/Services/AppSettings.swift`
- Modify: `ExamMistakeAnalyzer/Utils/KeychainHelper.swift`
- Test: `ExamMistakeAnalyzerTests/SourceTraceGatewayTests.swift`
- Reuse: `ExamMistakeAnalyzerTests/URLProtocolStub.swift`

**Interfaces:**
- Consumes: `docs/api/source-trace-v2.openapi.yaml` and Task 10 models。
- Produces: `trace(_:) async throws -> SourceTraceArtifactV2` and parent-task cancellation。
- Consumed by: Add Question and Question Detail ViewModels in Task 14。

- [ ] **Step 1: Write HTTP contract, size, cancellation and auth tests**

Stub a completed response and assert POST `/v2/source-traces`, random `Idempotency-Key`, Authorization, schema version and the minimal allowed question fields. Assert image, answer, tags, user reason and record UUID are absent. Test all five resolutions, 96 KiB response limit, 25-second client timeout, parent-task cancellation, unknown schema rejection and mapping of 401/422/429/503/504 to distinct `SourceTraceGatewayError` cases. Assert service auth tokens are read from Keychain and never included in `localizedDescription`.

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/SourceTraceGatewayTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because the gateway does not exist.

- [ ] **Step 3: Add V2 service configuration**

Store `sourceTraceServiceBaseURL` in UserDefaults and a per-user/per-install short-lived `sourceTraceServiceToken` in Keychain; never compile a shared production token into the App. Validate HTTPS except for explicit Debug localhost fixtures. `AppSettings.makeSourceTraceGateway()` injects an ephemeral URLSession configuration with 25-second resource timeout and no credential logging.

- [ ] **Step 4: Implement one bounded request**

Encode only the approved request fields, add idempotency and auth headers, send one async request and honor parent-task cancellation. Technical failures stay as gateway errors so callers retain old evidence; they are never converted to `unresolved` or `notFound`. A process restart simply requeues the record and issues a new idempotent request through the in-process queue.

- [ ] **Step 5: Validate every completed response locally**

Decode strict enums and reject unknown schema versions. Run `validatedForPersistence()` so a compromised or buggy server cannot mark a snippet-only result verified. Reject evidence excerpts over 160 characters, non-HTTP(S) source URLs, artifacts over 64 KiB after bounded trimming, and selected candidate IDs absent from the candidate list.

- [ ] **Step 6: Run focused/full tests and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Services/SourceTraceGateway.swift ExamMistakeAnalyzer/Services/AppSettings.swift ExamMistakeAnalyzer/Utils/KeychainHelper.swift ExamMistakeAnalyzerTests
git commit -m "feat: add source trace service gateway"
```

Expected: deterministic contract, timeout and cancellation tests PASS; no token or stem appears in captured logs/errors.

### Task 13: Build the separate evidence-fetching source service

**External repository:** `APAnalysisSourceTraceBackend` using Node 22, TypeScript, Fastify and Vitest (separate deployment; the iOS repository remains the source of truth for `docs/api/source-trace-v2.openapi.yaml`).

**Recommended backend files:**
- Create: `openapi/source-trace-v2.yaml`, `src/contracts/sourceTraceV2.ts`, `src/api/sourceTraceRoute.ts`
- Create: `src/recall/queryPlanner.ts`, `searchProvider.ts`, `baiduSearchProvider.ts`, `candidateMerger.ts`
- Create: `src/fetch/urlPolicy.ts`, `robotsPolicy.ts`, `restrictedFetcher.ts`
- Create: `src/extract/articleEvidenceExtractor.ts`, `src/graph/sourceGraphBuilder.ts`, `src/decision/sourceResolver.ts`
- Create: `src/observability/redaction.ts`, `shadowMetrics.ts`, `src/storage/cache.ts`
- Test: `tests/contracts`, `tests/recall`, `tests/fetch`, `tests/extract`, `tests/graph`, `tests/decision`, `tests/api`, `tests/observability`, `tests/evaluation`

**Interfaces:**
- Consumes: the exact OpenAPI contract from Task 10。
- Produces: searchable candidate pages with deterministic evidence and provenance graph; never returns full article body to the App。

- [ ] **Step 1: Create contract tests before service implementation**

Validate example requests/responses against the OpenAPI schema. Add a fake provider and local HTTP fixtures representing direct original, redirect, canonical duplicate, explicit repost, recursive repost loop, conflicting dates, JS-only shell, robots denial, 403, paid page and no-match page. The tests use fake DNS and transport and never access the live internet.

- [ ] **Step 2: Implement provider abstraction and budgets**

Use Baidu as primary Chinese recall. Build at most four initial queries and at most two source-hint follow-ups; merge at most 40 candidates with reciprocal-rank fusion and fetch at most eight, normally no more than two from one registrable domain. Invoke an approved fallback provider only after primary recall fails or a provider circuit is open. Enforce per-attempt cost, 20-second wall-clock budget, global rate limits, cache hits and circuit breakers. Search output is recall evidence only and cannot establish verification.

- [ ] **Step 3: Implement a safe fetcher**

The public Trace API accepts no arbitrary URL; fetch targets can originate only from configured search providers or already-fetched canonical/explicit-source links. The isolated fetch worker allows public HTTP/HTTPS on ports 80/443 only, rejects user info, IP literals, loopback/link-local/private/multicast/reserved/metadata addresses, and rejects a target if any A/AAAA result is nonpublic. Disable automatic redirects; manually follow at most three and resolve/revalidate each target. Accept HTML/XHTML only in the initial release, cap decompressed content at 2 MiB, use 2-second connect and 5-second page deadlines, per-domain concurrency 1 and at most one request/second, and respect `429 Retry-After`. Evaluate robots before正文 GET; never bypass authentication, CAPTCHA, paywall or explicit denial. Add network-level egress blocking in addition to application checks. Treat the [OWASP SSRF Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html) and [RFC 9309 Robots Exclusion Protocol](https://www.rfc-editor.org/rfc/rfc9309.html) as mandatory security references.

- [ ] **Step 4: Extract reproducible page evidence**

Extract final URL, redirect chain, `rel=canonical`, OpenGraph, title, byline, JSON-LD `datePublished/dateModified`, semantic `<time>`, visible article body and source/转载/原载于 text/links. `Last-Modified` is not a publication date. Normalize text and calculate at least two nonoverlapping 12-character anchors, exact offsets and n-gram coverage; keep the full body in memory only for the attempt and return/store at most 160-character excerpts.

- [ ] **Step 5: Build the provenance graph**

Create nodes for pages and edges for redirect, canonical, explicit source and same-text; edge direction is current page → upstream/canonical page. Dates score nodes but never create a lineage edge by themselves. Recursively follow explicit upstream clues to depth 2 within the eight-fetch initial budget, with cycle detection. An external canonical or source hint that budget/policy prevents fetching becomes a hard source-chain limitation.

- [ ] **Step 6: Implement deterministic decision rules**

Use deterministic gates before weighted ranking. `verifiedSource` requires coverage `>=0.60`, at least two anchors, unique root, no unresolved repost/canonical/source clue, two non-body evidence families and best/second gap `>=0.15`. `probableSource` requires coverage `>=0.45`, two anchors, unique leader, no hard conflict and gap `>=0.10`. Zero non-question-bank candidates is `notFound`; all candidates blocked by robots/login/paywall/CAPTCHA/policy is `accessRestricted`; conflicting/multiple roots is `unresolved`. The decision layer must not depend on an LLM.

- [ ] **Step 7: Add licensed-corpus fast path**

For sites with permitted RSS/sitemap/API ingestion, index normalized text hashes and fingerprints incrementally. Query the licensed corpus before live search; return the same evidence contract. Document source license, retention, refresh interval and deletion procedure per corpus.

- [ ] **Step 8: Run security, contract and benchmark tests**

```bash
npm test
npm run lint
npm run build
npm run evaluate -- --corpus tests/evaluation/corpus.json
```

Expected: all tests PASS; SSRF, DNS rebinding, redirect-to-private, IPv6, metadata, redirect loop, robots denial, login/paid/CAPTCHA, oversized and decompression-bomb cases terminate safely. The 300-case evaluation command exits nonzero unless candidate `recall@40 >=95%`, fetch-top-8 recall `>=90%` and verified precision `>=98%`.

- [ ] **Step 9: Deploy a non-production environment and verify operations**

Enable authentication, per-user budget, encrypted secrets, cache TTL, structured redacted logs, alerts for provider failures and a kill switch. Run only synthetic/golden traffic first. Confirm no full article bodies or API keys are present in persistent logs/backups. Record provider terms and privacy review approval before shadow integration.

### Task 14: Persist and present evidence, then shadow-run before switching

**Files:**
- Modify: `ExamMistakeAnalyzer/Models/QuestionRecord.swift`
- Modify: `ExamMistakeAnalyzer/Services/ExportImportService.swift`
- Modify: `ExamMistakeAnalyzer/ViewModels/AddQuestionViewModel.swift`
- Modify: `ExamMistakeAnalyzer/ViewModels/QuestionDetailViewModel.swift`
- Modify: `ExamMistakeAnalyzer/Views/AddQuestion/QuestionDraftStatusView.swift`
- Modify: `ExamMistakeAnalyzer/Views/QuestionDetail/QuestionDetailView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Settings/SettingsView.swift`
- Test: `ExamMistakeAnalyzerTests/SourceTraceV2PersistenceTests.swift`
- Test: `ExamMistakeAnalyzerTests/SourceTraceShadowRunTests.swift`
- UI Test: `ExamMistakeAnalyzerUITests/SourceTraceEvidenceUITests.swift`

**Interfaces:**
- Consumes: `SourceTraceGateway`, V2 evidence contract and feature flags。
- Produces: nonblocking trace states and an evidence-first result card。

- [ ] **Step 1: Write persistence, status and shadow isolation tests**

```swift
func testTechnicalFailureIsNotDisplayedAsUnconfirmed() {
    let state = SourceTraceCoordinator.fixture(result: .failure(.providerUnavailable)).presentationState
    XCTAssertEqual(state, .technicalFailure)
}

func testShadowResultNeverOverwritesVisibleV1Result() async {
    let record = QuestionRecord.fixture(sourceTraceV1Status: .confirmed)
    await SourceTraceCoordinator.shadowFixture.run(on: record)
    XCTAssertEqual(record.sourceTraceResult.status, .confirmed)
    XCTAssertNil(record.sourceTraceV2Artifact)
    XCTAssertEqual(SourceTraceTelemetryProbe.shared.shadowComparisonCount, 1)
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/SourceTraceV2PersistenceTests -only-testing:ExamMistakeAnalyzerTests/SourceTraceShadowRunTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because V2 JSON, coordinator and distinct states do not exist.

- [ ] **Step 3: Add CloudKit-safe V2 trace fields**

Add `sourceTraceSchemaVersion`, `sourceTraceArtifactJSON`, `sourceTracePipelineVersion` and `sourceTraceUpdatedAt`, all with safe defaults. Computed accessors decode V2 and fall back to V1. Bound the artifact to 64 KiB by trimming nonselected candidates, then weak facts, then excerpts while always retaining resolution and selected-document evidence. Export metadata, short excerpts and hashes only; never export service tokens or full page bodies. V2 verified writes the legacy `.confirmed` projection; every other V2 resolution writes legacy `.unconfirmed` so an older App cannot overclaim.

- [ ] **Step 4: Decouple automatic tracing from OCR**

After a recognized cloze draft becomes editable, enqueue tracing independently. Saving never awaits tracing. The detail page can retry technical failures or start a new request after input changes. Hash the normalized input so a stale result cannot attach to an edited question. A gateway cancellation or technical failure preserves the last valid artifact byte-for-byte.

- [ ] **Step 5: Build the evidence-first result card**

Display evidence resolutions with exact wording: 已核验最可信来源页、较可能来源（仍缺闭链证据）、候选存在但证据未闭合、未检索到非题库候选、找到候选但正文受访问策略限制. Technical failure is a separate temporary UI state; V1 confirmed displays “旧版摘要判定，建议重新核验”. For verified/probable results show title/site/final URL, body coverage, matched excerpt, published-date evidence, canonical/redirect chain and upstream relationship. Put alternatives and exclusion reasons in a collapsed section. Only locally validated HTTP/HTTPS URLs become Links.

- [ ] **Step 6: Run V1 and V2 in shadow mode**

For opted-in golden/internal records, run both pipelines but show and persist only V1. Send only redacted comparison metrics: V1 status, V2 resolution, whether normalized selected URLs agree, latency bucket and failure code. Do not persist the V2 shadow artifact on `QuestionRecord`, upload stem/URL, or run shadow traffic on general user records before explicit privacy approval and budgets.

- [ ] **Step 7: Apply rollout gates**

After at least 300 double-reviewed offline samples and 500 internal/TestFlight shadow requests over 14 days, enable V2 to internal, 5%, 25%, then 100%. Require candidate `recall@40 >=95%`, fetch-top-8 recall `>=90%`, verified precision `>=98%` with Wilson lower bound `>=95%`, zero verified question-bank/repost/unclosed-canonical samples, p50 `<=6s`, p95 `<=15s`, p99 `<=20s`, technical failure `<3%`, 5xx `<2%`, response `<=96 KiB`, artifact `<=64 KiB`, and zero credential/stem/full-body logging incidents. Any verified false positive, 5xx `>=2%` or p95 `>20s` returns to the previous rollout mode.

- [ ] **Step 8: Run full tests, platform builds and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/QuestionRecord.swift ExamMistakeAnalyzer/Services/ExportImportService.swift ExamMistakeAnalyzer/ViewModels ExamMistakeAnalyzer/Views ExamMistakeAnalyzerTests ExamMistakeAnalyzerUITests
git commit -m "feat: present auditable source evidence"
```

Expected: all tests/builds PASS; V2 remains invisible in shadow mode and can be disabled instantly without changing saved questions.

## Phase D — Shenlun Analysis and Writing Workbench V2

### Task 15: Define the per-article contract and exact source quote locator

**Files:**
- Create: `ExamMistakeAnalyzer/Models/ShenlunMaterialV2.swift`
- Create: `ExamMistakeAnalyzer/Utils/ShenlunQuoteLocator.swift`
- Test: `ExamMistakeAnalyzerTests/ShenlunAnalysisContractTests.swift`
- Test: `ExamMistakeAnalyzerTests/ShenlunQuoteLocatorTests.swift`

**Interfaces:**
- Produces: `ShenlunArticleAnalysisPayload`, `ShenlunMaterialDraft`, `ShenlunMaterialCategory`, `ShenlunTheme`, `ShenlunArgumentRole`, `ShenlunWritingPosition`。
- Produces: `ShenlunQuoteLocator.locate(excerpt:hintedParagraphIndex:in:) -> ShenlunQuoteLocation?`。
- Consumed by: analysis pipeline, repository, material library and article highlighting。

- [ ] **Step 1: Write tolerant decode and exact-location tests**

```swift
func testUnknownRoleFallsBackToOtherWithoutLosingItem() throws {
    let payload = try JSONDecoder().decode(
        ShenlunArticleAnalysisPayload.self,
        from: Data(#"{"schemaVersion":2,"items":[{"role":"future_role"}]}"#.utf8)
    )
    XCTAssertEqual(payload.items.first?.role, .other)
}

func testLocatorFallsBackFromWrongParagraphHintToWholeArticle() {
    let paragraphs = ["第一段", "推进基层治理需要精准回应群众需求。", "第三段"]
    let result = ShenlunQuoteLocator.locate(
        excerpt: "精准回应群众需求", hintedParagraphIndex: 0, in: paragraphs
    )
    XCTAssertEqual(result?.paragraphIndex, 1)
}

func testInventedExcerptIsRejected() {
    XCTAssertNil(ShenlunQuoteLocator.locate(
        excerpt: "原文从未出现的规范表述", hintedParagraphIndex: 1, in: ["真实原文"]
    ))
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/ShenlunAnalysisContractTests -only-testing:ExamMistakeAnalyzerTests/ShenlunQuoteLocatorTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because the V2 contract and locator are absent.

- [ ] **Step 3: Define the exact taxonomy**

```swift
enum ShenlunMaterialCategory: String, Codable {
    case viewpoint, countermeasure, standardSentence, example, framework, other
}

enum ShenlunArgumentRole: String, Codable {
    case background, problem, cause, impact, countermeasure, example
    case thesis, transition, summary, other
}

enum ShenlunWritingPosition: String, Codable {
    case title, opening, argument, countermeasure, conclusion, general
}

struct ShenlunMaterialDraft: Codable, Equatable {
    var title: String
    var text: String                    // <= 100 chars
    var category: ShenlunMaterialCategory
    var themeIDs: [String]
    var role: ShenlunArgumentRole
    var position: ShenlunWritingPosition
    var usageInstruction: String
    var sourceExcerpt: String           // exact continuous original quote
    var paragraphIndex: Int
    var semanticKey: String
    var priority: Int                   // 1...3
}
```

`ShenlunArticleAnalysisPayload` contains schema version 2, exact input article URL, thesis `<=60` characters, themes and items. Decode unknown enum raw values as `.other` through explicit custom decoding; reject unknown schema versions.

- [ ] **Step 4: Implement exact continuous quote location**

Normalize only Unicode representation and line endings for matching; do not remove meaningful punctuation before computing offsets. Search the hinted paragraph first, then all paragraphs. Return paragraph index plus UTF-16 `NSRange` for SwiftUI/UIKit interoperability. If multiple exact matches exist, prefer the hinted paragraph; otherwise return the earliest match and expose `isAmbiguous=true`.

- [ ] **Step 5: Add punctuation, emoji, repeated quote and UTF-16 tests**

Verify offsets against NSString for Chinese punctuation, surrogate pairs and repeated excerpts. A generated paraphrase that is semantically similar but not continuous original text must return nil.

- [ ] **Step 6: Run focused/full tests and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/ShenlunMaterialV2.swift ExamMistakeAnalyzer/Utils/ShenlunQuoteLocator.swift ExamMistakeAnalyzerTests
git commit -m "feat: define traceable shenlun material contract"
```

Expected: contract and quote tests PASS; no invalid excerpt can become a valid location.

### Task 16: Analyze one article independently and reject unsupported output

**Files:**
- Create: `ExamMistakeAnalyzer/Services/ShenlunAnalysisPipeline.swift`
- Create: `ExamMistakeAnalyzer/Utils/ShenlunContextSelector.swift`
- Modify: `ExamMistakeAnalyzer/Services/DeepSeekService.swift`
- Modify: `ExamMistakeAnalyzer/Utils/PromptBuilder.swift`
- Test: `ExamMistakeAnalyzerTests/ShenlunContextSelectorTests.swift`
- Test: `ExamMistakeAnalyzerTests/DeepSeekShenlunAnalysisTests.swift`
- Test: `ExamMistakeAnalyzerTests/ShenlunAnalysisPipelineTests.swift`

**Interfaces:**
- Consumes: `OpinionArticle`, V2 payload and quote locator。
- Produces: `DeepSeekService.generateShenlunAnalysis(article:context:) async throws -> ShenlunArticleAnalysisPayload`。
- Produces: `ShenlunAnalysisPipeline.analyze(_:) async -> ShenlunArticleAnalysisOutcome` with accepted and rejected counts。

- [ ] **Step 1: Write one-article and complete-context request tests**

Use `URLProtocolStub` with an article whose tail contains `TAIL_MARKER_AFTER_900`. Assert the request contains one URL only and includes the tail marker for all built-in articles. Assert the prompt asks for thesis, themes, category, argument role, writing position, semantic key and an exact original excerpt.

- [ ] **Step 2: Write invalid-output filtering tests**

Stub a response with one valid exact excerpt, one invented excerpt, an out-of-input URL, an overlong text and excess items. Assert the pipeline accepts only supported/capped items, returns rejection reason codes, and does not mark the article fully successful when every item is rejected.

- [ ] **Step 3: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/ShenlunContextSelectorTests -only-testing:ExamMistakeAnalyzerTests/DeepSeekShenlunAnalysisTests -only-testing:ExamMistakeAnalyzerTests/ShenlunAnalysisPipelineTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because current API batches up to 20 articles and truncates each to 900 characters.

- [ ] **Step 4: Select context without blind prefix truncation**

Send the complete body for built-in articles and future articles up to 6,000 characters. For longer articles, send title, first paragraph, last paragraph and 2–4 highest information-density paragraphs while retaining original paragraph indexes; never concatenate text without boundary/index markers. Store a normalized body fingerprint so unchanged content can be skipped idempotently.

- [ ] **Step 5: Implement single-article generation and limits**

One request analyzes exactly one article. Permit a UI batch to schedule 3–5 independent article tasks, each persisting independently. Enforce per-article caps: countermeasures `<=3`, standard sentences `<=3`, examples `<=2`, frameworks `<=1`, total accepted items `3...9`, thesis `<=60`, item text `<=100`, excerpt continuous and URL equal to the input article URL.

- [ ] **Step 6: Validate before accepting**

Run quote location, enum/length/count checks and URL equality locally. Return rejection counts by `inventedExcerpt`, `invalidURL`, `overLimit`, `unknownSchema`, `duplicateWithinArticle`. A transport or parse failure leaves the last successful article result untouched and allows individual retry.

- [ ] **Step 7: Run focused/full tests and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Services/ShenlunAnalysisPipeline.swift ExamMistakeAnalyzer/Utils/ShenlunContextSelector.swift ExamMistakeAnalyzer/Services/DeepSeekService.swift ExamMistakeAnalyzer/Utils/PromptBuilder.swift ExamMistakeAnalyzerTests
git commit -m "feat: analyze shenlun articles independently"
```

Expected: built-in article tails are available to the model; one article failure does not affect any other article.

### Task 17: Group semantic duplicates without discarding source records

**Files:**
- Create: `ExamMistakeAnalyzer/Utils/ShenlunMaterialNormalizer.swift`
- Create: `ExamMistakeAnalyzer/Utils/ShenlunMaterialMerger.swift`
- Create: `ExamMistakeAnalyzerTests/Fixtures/shenlun-dedup-cases.json`
- Test: `ExamMistakeAnalyzerTests/ShenlunMaterialMergerTests.swift`

**Interfaces:**
- Produces: `ShenlunMaterialMerger.assignGroups(_:) -> [GroupedShenlunMaterial]`。
- Consumed by: repository upsert and material library grouping。

- [ ] **Step 1: Create labeled positive and negative pairs**

Add at least 30 pairs that should group and 30 pairs that must remain separate. Positive cases are paraphrased countermeasures with the same theme/role/fact. Negative cases include different themes, different roles, different entities, different places, different years, different percentages and opposing claims.

- [ ] **Step 2: Write grouping, source-preservation and stability tests**

```swift
func testParaphrasesShareGroupButKeepTwoSources() {
    let grouped = ShenlunMaterialMerger.assignGroups(.twoSourceParaphrase)
    XCTAssertEqual(Set(grouped.map(\.groupKey)).count, 1)
    XCTAssertEqual(grouped.flatMap(\.sourceRecords).count, 2)
}

func testSimilarCasesWithDifferentNumbersDoNotMerge() {
    XCTAssertEqual(Set(ShenlunMaterialMerger.assignGroups(.differentNumbers).map(\.groupKey)).count, 2)
}
```

- [ ] **Step 3: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/ShenlunMaterialMergerTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because current deduplication only compares whitespace-stripped exact text inside four separate arrays.

- [ ] **Step 4: Implement explainable candidate grouping**

Only compare items with matching category, at least one theme ID and the same argument role. Normalize NFKC, whitespace and punctuation; group when model-provided `semanticKey` matches after normalization or local character bigram/Jaccard similarity exceeds the calibrated threshold. Use entity/number/year/percentage differences as hard blockers. Generate a stable group key from normalized category/theme/role/semantic key.

- [ ] **Step 5: Preserve every source and user state**

Never delete a material record for semantic deduplication. Choose a representative for the UI by priority, exact quote length and source date; expose “共 N 个来源”. Favorite/featured state belongs to the group and survives reanalysis. Expanding a group lists all source records and their exact excerpts.

- [ ] **Step 6: Calibrate and commit**

Tune the local similarity threshold on the labeled fixture until precision `>=95%` and recall `>=85%`; freeze the threshold and algorithm version. Then run full tests and commit.

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Utils/ShenlunMaterialNormalizer.swift ExamMistakeAnalyzer/Utils/ShenlunMaterialMerger.swift ExamMistakeAnalyzerTests
git commit -m "feat: group duplicate shenlun materials safely"
```

### Task 18: Persist per-article results in SwiftData and migrate the legacy cache

**Files:**
- Create: `ExamMistakeAnalyzer/Models/ShenlunArticleAnalysisRecord.swift`
- Create: `ExamMistakeAnalyzer/Models/ShenlunMaterialRecord.swift`
- Create: `ExamMistakeAnalyzer/Services/ShenlunMaterialRepository.swift`
- Create: `ExamMistakeAnalyzer/Services/ShenlunLegacyMigrationService.swift`
- Modify: `ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift`
- Modify: `ExamMistakeAnalyzer/Models/ShenlunMaterialAnalysis.swift`
- Modify: `ExamMistakeAnalyzer/Services/ExportImportService.swift`
- Test: `ExamMistakeAnalyzerTests/ShenlunRepositoryTests.swift`
- Test: `ExamMistakeAnalyzerTests/ShenlunLegacyMigrationTests.swift`
- Test: `ExamMistakeAnalyzerTests/ExportImportV2Tests.swift`

**Interfaces:**
- Consumes: validated article outcomes and semantic groups。
- Produces: idempotent article/material upsert and read filters。
- Produces: one-time migration from `shenlun_analyzed_article_urls` and `shenlun_material_analysis` UserDefaults keys。

- [ ] **Step 1: Write in-memory persistence and migration tests**

Test unchanged body fingerprint rerun adds zero records; changed body permits reanalysis; failed reanalysis retains old successful records; matching semantic group inherits featured state; V1 cache migration creates `legacyNeedsReanalysis` records without fabricated paragraph/range; a migration failure leaves both old UserDefaults keys untouched.

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/ShenlunRepositoryTests -only-testing:ExamMistakeAnalyzerTests/ShenlunLegacyMigrationTests -only-testing:ExamMistakeAnalyzerTests/ExportImportV2Tests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because per-article SwiftData records do not exist.

- [ ] **Step 3: Add flat CloudKit-safe records**

`ShenlunArticleAnalysisRecord` stores article URL, body fingerprint, state, schema/pipeline version, analyzed time, error code and accepted/rejected counts. `ShenlunMaterialRecord` stores source URL/title/date, category, theme IDs JSON, role, position, item text, usage, exact excerpt, paragraph index, UTF-16 location, semantic key, group key, priority and featured state. Give every nonoptional field a default, do not add `.unique`, and avoid SwiftData relationships; join through stable string IDs.

- [ ] **Step 4: Add models to the shared container**

Add both record types to the `Schema` in `ExamMistakeAnalyzerApp`. Run an in-memory and local-disk migration test before CloudKit. In CloudKit development, verify additive fields/models, then test old and new app versions against a dedicated development container before deploying the production schema.

- [ ] **Step 5: Implement transactional upsert and safe legacy migration**

Insert a new per-article result only after all accepted items are validated; preserve old data until commit succeeds. Migrate legacy items as visible but unverified records with no fake excerpt location and a “需重新分析” label. Mark migration complete only after save succeeds, then retain a rollback export before removing old keys in a later release.

- [ ] **Step 6: Expand versioned backup**

Add optional `shenlunArticles` and `shenlunMaterials` to backup version 2; preserve legacy `[QuestionDTO]` import. Do not export built-in article bodies. Verify full round trip and that old backup decoding uses `decodeIfPresent ?? default`.

- [ ] **Step 7: Run full tests and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models ExamMistakeAnalyzer/Services/ShenlunMaterialRepository.swift ExamMistakeAnalyzer/Services/ShenlunLegacyMigrationService.swift ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift ExamMistakeAnalyzer/Services/ExportImportService.swift ExamMistakeAnalyzerTests
git commit -m "feat: persist shenlun results per article"
```

Expected: repeat runs are idempotent, failures preserve old results, and legacy cache remains recoverable.

### Task 19: Build the featured, filterable material library and reliable article highlight

**Files:**
- Create: `ExamMistakeAnalyzer/ViewModels/ShenlunMaterialViewModel.swift`
- Create: `ExamMistakeAnalyzer/Views/Shenlun/ShenlunArticleAnalysisView.swift`
- Create: `ExamMistakeAnalyzer/Views/Shenlun/ShenlunMaterialLibraryView.swift`
- Create: `ExamMistakeAnalyzer/Views/Shenlun/ShenlunMaterialFilterSheet.swift`
- Create: `ExamMistakeAnalyzer/Views/Shenlun/ShenlunMaterialRow.swift`
- Modify: `ExamMistakeAnalyzer/Views/Shenlun/ShenlunMaterialView.swift`
- Test: `ExamMistakeAnalyzerTests/ShenlunMaterialViewModelTests.swift`
- UI Test: `ExamMistakeAnalyzerUITests/ShenlunFlowUITests.swift`

**Interfaces:**
- Consumes: repository, per-article states, grouped materials and exact locations。
- Produces: featured-first library with theme/category/role/position/source filters。

- [ ] **Step 1: Write ViewModel intersection and group-state tests**

```swift
func testCombinedFiltersUseIntersection() {
    let vm = ShenlunMaterialViewModel.fixture
    vm.filter = .init(query: "治理", categories: [.countermeasure], themeIDs: ["grassroots"], roles: [.countermeasure], positions: [.argument], featuredOnly: true)
    XCTAssertTrue(vm.visibleGroups.allSatisfy { $0.matchesAll(vm.filter) })
}

func testTogglingFeaturedUpdatesWholeSemanticGroup() async throws {
    let vm = ShenlunMaterialViewModel.fixtureWithTwoSourcesOneGroup
    try await vm.toggleFeatured(groupKey: "group-1")
    XCTAssertTrue(vm.records(in: "group-1").allSatisfy { $0.isFeatured })
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/ShenlunMaterialViewModelTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because the current private model only exposes four flat arrays.

- [ ] **Step 3: Split article analysis from the global library**

The Shenlun hub shows article count and per-article `pending/running/succeeded/partial/failed/legacyNeedsReanalysis` states. Each article can be analyzed or retried independently. The library defaults to Featured, then supports All; filters combine by intersection and can be cleared in one action.

- [ ] **Step 4: Build compact grouped cards**

Each row initially displays title, up to two lines of text, theme/role/position tags, priority, featured action and “N 个来源”. Expand to show usage and all source records. Sort by featured, priority, latest source date and title. Paginate or incrementally load beyond the first 10 groups.

- [ ] **Step 5: Navigate to exact original context**

Open the source article, scroll to stored paragraph index and highlight only the stored UTF-16 range. If body fingerprint/range no longer matches, display “原文已变化，无法可靠定位” and offer reanalysis; never silently highlight a nearby paraphrase.

- [ ] **Step 6: Add accessibility and performance tests**

Use accessibility order title → text → usage → sources → expand. Verify Dynamic Type XXXL, VoiceOver labels, empty/loading/error/partial states and 2,000 material records filtering p95 `<100ms` on the performance test host.

- [ ] **Step 7: Run tests/build and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/ViewModels/ShenlunMaterialViewModel.swift ExamMistakeAnalyzer/Views/Shenlun ExamMistakeAnalyzerTests ExamMistakeAnalyzerUITests
git commit -m "feat: add focused shenlun material library"
```

Expected: users can find a material by theme/role/position, inspect all sources and jump to a verified original excerpt.

### Task 20: Add a structured Shenlun answer and rewrite workbench

**Files:**
- Create: `ExamMistakeAnalyzer/Models/ShenlunPracticeRecord.swift`
- Create: `ExamMistakeAnalyzer/Models/ShenlunPracticeV2.swift`
- Create: `ExamMistakeAnalyzer/ViewModels/ShenlunWorkbenchViewModel.swift`
- Create: `ExamMistakeAnalyzer/Views/Shenlun/ShenlunWorkbenchView.swift`
- Create: `ExamMistakeAnalyzer/Views/Shenlun/ShenlunAnnotationView.swift`
- Create: `ExamMistakeAnalyzer/Views/Shenlun/ShenlunAnswerEditorView.swift`
- Create: `ExamMistakeAnalyzer/Views/Shenlun/ShenlunFeedbackView.swift`
- Modify: `ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift`
- Modify: `ExamMistakeAnalyzer/Services/DeepSeekService.swift`
- Test: `ExamMistakeAnalyzerTests/ShenlunWorkbenchTests.swift`

**Interfaces:**
- Produces: task requirement, material annotations, candidate points, draft versions and structured auxiliary feedback。
- Consumed later by: study events, Today plan and ability profile。

- [ ] **Step 1: Write the workbench state-machine tests**

```swift
func testCannotCompareBeforeUserSubmitsOwnDraft() {
    let vm = ShenlunWorkbenchViewModel.fixture
    XCTAssertFalse(vm.canRequestFeedback)
    vm.answerDraft = "用户自己的答案"
    vm.markSubmitted()
    XCTAssertTrue(vm.canRequestFeedback)
}

func testFeedbackNeverClaimsOfficialScore() {
    let feedback = ShenlunFeedbackV2.fixture
    XCTAssertFalse(feedback.displayTitle.contains("官方"))
    XCTAssertEqual(feedback.disclaimer, "AI 辅助分析，不代表官方阅卷分数")
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/ShenlunWorkbenchTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because practice records and workbench state do not exist.

- [ ] **Step 3: Implement the fixed workflow**

The user moves through: read requirement → mark material passages as problem/cause/impact/countermeasure/example → organize candidate points → write answer with word count → submit → compare against structured reference points → inspect missing/repeated/structure/expression feedback → create version 2. Do not generate a full finished essay before the user writes; reference points remain collapsed until submission.

- [ ] **Step 4: Store versions and annotations safely**

Persist prompt/source IDs, user annotations, draft v1, submitted time, structured feedback, draft v2 and diff summary in a flat CloudKit-safe record with JSON arrays. Never overwrite v1. If feedback fails, keep annotations/drafts and permit retry.

- [ ] **Step 5: Add structured feedback, not a free-form score essay**

Feedback fields are requirement interpretation, matched points, missing points, duplicated points, organization observations, wording observations and up to three rewrite actions. Any numeric score is labeled “辅助估计” with rubric version and sample limitations; default UI emphasizes point coverage rather than one total number.

- [ ] **Step 6: Run full tests/build and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/ShenlunPracticeRecord.swift ExamMistakeAnalyzer/Models/ShenlunPracticeV2.swift ExamMistakeAnalyzer/ViewModels/ShenlunWorkbenchViewModel.swift ExamMistakeAnalyzer/Views/Shenlun ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift ExamMistakeAnalyzer/Services/DeepSeekService.swift ExamMistakeAnalyzerTests
git commit -m "feat: add shenlun answer workbench"
```

Expected: the user can complete and compare two answer versions; AI failure never loses user-authored work.

## Phase E — Public-Exam Learning Loop and Added Features

### Task 21: Add Political Theory as a first-class module and a versioned content package

**Files:**
- Modify: `ExamMistakeAnalyzer/Models/QuestionType.swift`
- Create: `ExamMistakeAnalyzer/Models/PoliticalTheory.swift`
- Create: `ExamMistakeAnalyzer/Services/PoliticalTheoryStore.swift`
- Create: `ExamMistakeAnalyzer/ViewModels/PoliticalTheoryViewModel.swift`
- Create: `ExamMistakeAnalyzer/Views/Training/PoliticalTheoryView.swift`
- Create: `ExamMistakeAnalyzer/Views/Training/PoliticalTheoryTopicView.swift`
- Create: `ExamMistakeAnalyzer/Resources/political_theory_v1.json`
- Test: `ExamMistakeAnalyzerTests/QuestionTypeMigrationTests.swift`
- Test: `ExamMistakeAnalyzerTests/PoliticalTheoryStoreTests.swift`
- Fixture: `ExamMistakeAnalyzerTests/Fixtures/political-theory-valid.json`

**Interfaces:**
- Produces: `QuestionType.zhengzhiLilun` with icon, prompts, filters and statistics。
- Produces: versioned, source-backed `PoliticalTheoryCatalog` and progress events。

- [ ] **Step 1: Write enum exhaustiveness and content-schema tests**

```swift
func testPoliticalTheoryIsAFirstClassQuestionType() {
    XCTAssertTrue(QuestionType.allCases.contains(.zhengzhiLilun))
    XCTAssertFalse(QuestionType.zhengzhiLilun.systemImage.isEmpty)
}

func testCatalogEntriesHaveUniqueIDsSourcesDatesAndValidAnswers() throws {
    let catalog = try PoliticalTheoryStore.decodeFixture("political-theory-valid")
    XCTAssertEqual(Set(catalog.items.map(\.id)).count, catalog.items.count)
    XCTAssertTrue(catalog.items.allSatisfy { !$0.publisher.isEmpty && $0.sourceURL.scheme == "https" })
    XCTAssertTrue(catalog.questions.allSatisfy { $0.options.indices.contains($0.correctIndex) })
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/QuestionTypeMigrationTests -only-testing:ExamMistakeAnalyzerTests/PoliticalTheoryStoreTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because political theory is absent.

- [ ] **Step 3: Add the module across every exhaustive switch**

Add raw value `政治理论`, icon and PromptBuilder strategy. Update type pickers, filters, statistics colors/icons, dashboard summaries, export/import and test fixtures. Old `.qita` records remain unchanged; no text-based automatic recategorization runs without user confirmation.

- [ ] **Step 4: Define the content package**

Each item has stable ID, category, title, short explanation, key points, publisher, source URL, published/effective date, checked date and catalog version. Each question has options, correct index, evidence-based explanation and source IDs. The App never asks a model to invent current political facts on demand.

- [ ] **Step 5: Add validation and review gates**

The store rejects duplicate IDs, missing sources, unsupported schema versions, invalid answers and stale items beyond a declared review window. Ship only a small reviewed catalog first; if no approved package exists, display “内容包尚未安装或审核” rather than an empty/AI-generated page.

- [ ] **Step 6: Add topic/search/progress UI and training entry**

Support category/search, source/date display, learn then quiz, and event-based completion. Link from Training and Today; update capability metrics only after actual answers.

- [ ] **Step 7: Run tests/build and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models ExamMistakeAnalyzer/Services/PoliticalTheoryStore.swift ExamMistakeAnalyzer/ViewModels/PoliticalTheoryViewModel.swift ExamMistakeAnalyzer/Views/Training ExamMistakeAnalyzer/Resources ExamMistakeAnalyzerTests
git commit -m "feat: add sourced political theory module"
```

Expected: content is source-backed and versioned; the module appears consistently in capture, filters, prompts, training and statistics.

### Task 22: Record unified learning events and make spaced review truly due-based

**Files:**
- Create: `ExamMistakeAnalyzer/Models/StudyEventRecord.swift`
- Create: `ExamMistakeAnalyzer/Services/StudyEventStore.swift`
- Create: `ExamMistakeAnalyzer/Utils/AdaptiveReviewScheduler.swift`
- Modify: `ExamMistakeAnalyzer/Models/QuestionRecord.swift`
- Modify: `ExamMistakeAnalyzer/ViewModels/ReviewViewModel.swift`
- Modify: `ExamMistakeAnalyzer/Views/Review/ReviewView.swift`
- Modify: `ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift`
- Modify: `ExamMistakeAnalyzer/Services/ExportImportService.swift`
- Test: `ExamMistakeAnalyzerTests/AdaptiveReviewSchedulerTests.swift`
- Test: `ExamMistakeAnalyzerTests/ReviewViewModelTests.swift`
- Test: `ExamMistakeAnalyzerTests/StudyEventPersistenceTests.swift`

**Interfaces:**
- Produces: `StudyEventRecord(kind:occurredAt:module:sourceID:planTaskKey:attemptedCount:correctCount:durationSeconds:outcome:metadataJSON:)`。
- Produces: pure `AdaptiveReviewScheduler.transition(stage:lapses:outcome:now:) -> ReviewTransition`。
- Consumed by: Today plan, weakness analysis and ability profile。

- [ ] **Step 1: Write deterministic interval and queue tests**

```swift
func testMasteredIntervalsAdvanceThreeSevenFifteenThirtySixtyDays() {
    let intervals = (0..<5).map { stage in
        AdaptiveReviewScheduler.transition(stage: stage, lapses: 0, outcome: .mastered, now: .fixture).intervalDays
    }
    XCTAssertEqual(intervals, [3, 7, 15, 30, 60])
}

func testDueMasteredRecordReturnsButFutureRecordDoesNot() {
    let vm = ReviewViewModel(now: .fixture)
    XCTAssertEqual(vm.queue(from: [.dueMastered, .futureNeedsWork]).map(\.id), [.dueMastered.id])
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/AdaptiveReviewSchedulerTests -only-testing:ExamMistakeAnalyzerTests/ReviewViewModelTests -only-testing:ExamMistakeAnalyzerTests/StudyEventPersistenceTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because the current queue ignores due dates and mastered records do not re-enter long-term review.

- [ ] **Step 3: Add review state with additive defaults**

Add `reviewStage: Int = 0` and `reviewLapseCount: Int = 0` to `QuestionRecord`. New mistakes receive next-day review. Outcomes: still confused resets stage and schedules 1 day; partial keeps stage and schedules 3 days; mastered advances stage through 3/7/15/30/60-day intervals. A mastered due record remains eligible.

- [ ] **Step 4: Make the queue due-based and stable**

Include only `nextReviewAt <= now`, with missing dates scheduled deterministically instead of showing all records. Sort overdue first, then scheduled time, repeated lapse count and creation time. Use an injected Calendar/time zone in tests.

- [ ] **Step 5: Record one event per completed action**

Every review submission stores attempted count, outcome, duration, module, question ID and optional plan task key. Store IDs/metadata, not question body. Update event and question schedule in one save operation; on save error rollback both and show retry.

- [ ] **Step 6: Add backup and CloudKit-safe schema tests**

Include study events in backup v2, preserve old question-only import and verify the new SwiftData model has defaults/no unique relationships. Test old/new app versions in a development CloudKit container before production schema deployment.

- [ ] **Step 7: Run tests and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models ExamMistakeAnalyzer/Services/StudyEventStore.swift ExamMistakeAnalyzer/Utils/AdaptiveReviewScheduler.swift ExamMistakeAnalyzer/ViewModels/ReviewViewModel.swift ExamMistakeAnalyzer/Views/Review ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift ExamMistakeAnalyzer/Services/ExportImportService.swift ExamMistakeAnalyzerTests
git commit -m "feat: add due-based spaced review events"
```

Expected: future items do not appear, due mastered items return, and every real review produces exactly one learning event.

### Task 23: Generate an explainable daily plan from real evidence and time budget

**Files:**
- Create: `ExamMistakeAnalyzer/Models/StudyPlan.swift`
- Create: `ExamMistakeAnalyzer/Utils/DailyPlanBuilder.swift`
- Create: `ExamMistakeAnalyzer/ViewModels/TodayPlanViewModel.swift`
- Create: `ExamMistakeAnalyzer/Views/Today/TodayView.swift`
- Create: `ExamMistakeAnalyzer/Views/Today/TodayPlanSection.swift`
- Modify: `ExamMistakeAnalyzer/Services/AppSettings.swift`
- Modify: `ExamMistakeAnalyzer/Views/MainTabView.swift`
- Test: `ExamMistakeAnalyzerTests/DailyPlanBuilderTests.swift`
- Test: `ExamMistakeAnalyzerTests/TodayPlanViewModelTests.swift`

**Interfaces:**
- Consumes: due reviews, study events, validated weakness evidence, political catalog state and Shenlun state。
- Produces: stable day-keyed `DailyStudyPlan` without duplicating source records。

- [ ] **Step 1: Write fixed-calendar priority and stability tests**

```swift
func testPlanPriorityAndBudgetAreDeterministic() {
    let plan = DailyPlanBuilder(calendar: .beijingFixture).build(
        date: .fixture, availableMinutes: 45, dueReviews: .ten,
        weakness: .supported(.ziliao), political: .available, shenlun: .available
    )
    XCTAssertEqual(plan.tasks.first?.kind, .dueReview)
    XCTAssertLessThanOrEqual(plan.tasks.map(\.estimatedMinutes).reduce(0, +), 45)
}

func testNoEvidenceDoesNotCreateFakeWeaknessTask() {
    XCTAssertFalse(DailyPlanBuilder.fixture.build(weakness: .insufficientData).tasks.contains { $0.kind == .weaknessDrill })
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/DailyPlanBuilderTests -only-testing:ExamMistakeAnalyzerTests/TodayPlanViewModelTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because daily plan models and builder are absent.

- [ ] **Step 3: Define stable tasks and priority**

Each task has a stable key derived from local date, task kind and source IDs; title, reason, source section, estimated minutes and completion rule. Priority is due review → supported weakness drill → unfinished political topic → Shenlun reading/workbench. Truncate lower priorities when over budget; never accumulate unlimited missed tasks.

- [ ] **Step 4: Add user settings and plan explanations**

Store exam date, target score, current baseline score, daily available minutes and preferred study days. Defaults must not fabricate a target. Each task states why it appears, for example “8 道已到复习时间” or “最近 12 次资料分析中 5 次为读数错误”.

- [ ] **Step 5: Mark progress only from evidence**

Review/practice/Political/Shenlun events with the task key mark completion automatically; manual reading tasks may be explicitly confirmed. Rebuilding on the same calendar day keeps keys and progress stable. Time-zone changes use the configured study timezone rather than silently creating a second day.

- [ ] **Step 6: Replace Dashboard with Today and wire navigation state**

Show at most three primary tasks, due count, current streak based on actual completed days, and quick capture. Selecting a task changes the shared app section and opens the target screen without nesting a new root `NavigationStack`.

- [ ] **Step 7: Run tests/build and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/StudyPlan.swift ExamMistakeAnalyzer/Utils/DailyPlanBuilder.swift ExamMistakeAnalyzer/ViewModels/TodayPlanViewModel.swift ExamMistakeAnalyzer/Views/Today ExamMistakeAnalyzer/Services/AppSettings.swift ExamMistakeAnalyzer/Views/MainTabView.swift ExamMistakeAnalyzerTests
git commit -m "feat: add evidence-driven daily plan"
```

Expected: the plan fits the time budget, does not invent weakness, and links each task to a real completion event.

### Task 24: Turn weakness drills into interactive, answer-hidden practice sessions

**Files:**
- Create: `ExamMistakeAnalyzer/Models/PracticeSession.swift`
- Create: `ExamMistakeAnalyzer/Utils/WeaknessAnalyzer.swift`
- Create: `ExamMistakeAnalyzer/ViewModels/WeaknessDrillViewModel.swift`
- Modify: `ExamMistakeAnalyzer/Views/Statistics/WeaknessDrillView.swift`
- Modify: `ExamMistakeAnalyzer/Services/DeepSeekService.swift`
- Modify: `ExamMistakeAnalyzer/Utils/PromptBuilder.swift`
- Test: `ExamMistakeAnalyzerTests/WeaknessAnalyzerTests.swift`
- Test: `ExamMistakeAnalyzerTests/DeepSeekWeaknessPracticeTests.swift`
- Test: `ExamMistakeAnalyzerTests/WeaknessDrillViewModelTests.swift`

**Interfaces:**
- Consumes: V2 stable codes/tags and study events。
- Produces: up to five valid `PracticeQuestionV2` values and a `PracticeSessionResult` event。

- [ ] **Step 1: Write evidence ranking and answer-visibility tests**

```swift
func testWeaknessRankingUsesStableCodesAndSampleCount() {
    let result = WeaknessAnalyzer().rank(records: .fixture, events: .fixture)
    XCTAssertEqual(result.first?.errorCode, .keywordIgnored)
    XCTAssertGreaterThanOrEqual(result.first?.sampleCount ?? 0, 5)
}

func testAnswerIsHiddenUntilSubmission() {
    let vm = WeaknessDrillViewModel.fixture
    XCTAssertNil(vm.visibleAnswer(for: 0))
    vm.choose(option: "B", for: 0)
    vm.submit(question: 0)
    XCTAssertNotNil(vm.visibleAnswer(for: 0))
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/WeaknessAnalyzerTests -only-testing:ExamMistakeAnalyzerTests/DeepSeekWeaknessPracticeTests -only-testing:ExamMistakeAnalyzerTests/WeaknessDrillViewModelTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because the current view shows a generated Markdown blob with answers.

- [ ] **Step 3: Extract deterministic weakness evidence**

Rank unmastered/recent/repeated stable error codes and knowledge tags; expose sample size and date range. Require a minimum sample count before calling something a weakness. Empty/unreliable codes are ignored. Provide modes: due mistakes, repeated error, low confidence, overtime, never retried.

- [ ] **Step 4: Generate or reuse structured questions**

First support redoing existing questions without any API. Optional similar-question generation returns strict JSON with at most five questions; every correct answer must be one input option and every explanation names its target code/tag. Validate/dedupe before display; malformed questions are rejected individually.

- [ ] **Step 5: Implement the practice state machine**

Render one question per card; user selects and submits before answer/explanation appears. Record correctness, confidence, duration, target code and source type. Completion creates one study event and can update Today's plan and ability profile.

- [ ] **Step 6: Run tests/build and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/PracticeSession.swift ExamMistakeAnalyzer/Utils/WeaknessAnalyzer.swift ExamMistakeAnalyzer/ViewModels/WeaknessDrillViewModel.swift ExamMistakeAnalyzer/Views/Statistics/WeaknessDrillView.swift ExamMistakeAnalyzer/Services/DeepSeekService.swift ExamMistakeAnalyzer/Utils/PromptBuilder.swift ExamMistakeAnalyzerTests
git commit -m "feat: make weakness practice interactive"
```

Expected: answers are never visible early; API-free mistake redo works; every completed session produces measurable evidence.

### Task 25: Add structured timed paper review

**Files:**
- Create: `ExamMistakeAnalyzer/Models/ExamPaperReview.swift`
- Create: `ExamMistakeAnalyzer/Utils/ExamPaperReviewAnalyzer.swift`
- Create: `ExamMistakeAnalyzer/ViewModels/ExamPaperReviewViewModel.swift`
- Create: `ExamMistakeAnalyzer/Views/Training/ExamPaperReviewListView.swift`
- Create: `ExamMistakeAnalyzer/Views/Training/ExamPaperReviewEditorView.swift`
- Create: `ExamMistakeAnalyzer/Views/Training/ExamPaperReviewDetailView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Training/TrainingHubView.swift`
- Modify: `ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift`
- Test: `ExamMistakeAnalyzerTests/ExamPaperReviewTests.swift`

**Interfaces:**
- Produces: validated per-module question/correct/time counts, four error-cause counts and next-paper targets。
- Consumed by: ability profile and Today plan。

- [ ] **Step 1: Write invariant and calculation tests**

Test correct count cannot exceed question count, time cannot be negative, module totals equal paper totals, accuracy and seconds/question are exact, cause counts do not exceed incorrect count, and an empty paper cannot be marked complete.

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/ExamPaperReviewTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because structured paper review does not exist.

- [ ] **Step 3: Define the record**

Store paper name, exam type, date, total score/time, per-module question/correct/time, knowledge gap/method unfamiliar/careless/time shortage counts, notes, next-paper accuracy/time targets and linked question UUID JSON. Use stable module raw values and safe defaults.

- [ ] **Step 4: Build editor, validation and detail**

The editor validates fields inline and computes totals live. Detail compares target vs actual and identifies which of accuracy or speed requires attention, without generating a long AI report. Save produces a `.paperReview` study event.

- [ ] **Step 5: Add backup, Training entry and tests**

Include paper reviews in backup v2. Link from Training and Today. Test in-memory SwiftData round trip and event creation.

- [ ] **Step 6: Run tests/build and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/ExamPaperReview.swift ExamMistakeAnalyzer/Utils/ExamPaperReviewAnalyzer.swift ExamMistakeAnalyzer/ViewModels/ExamPaperReviewViewModel.swift ExamMistakeAnalyzer/Views/Training ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift ExamMistakeAnalyzerTests
git commit -m "feat: add structured paper review"
```

Expected: totals and cause counts are valid, and paper evidence is available to the profile.

### Task 26: Build an evidence-separated ability profile

**Files:**
- Create: `ExamMistakeAnalyzer/Models/AbilityProfile.swift`
- Create: `ExamMistakeAnalyzer/Utils/AbilityProfileCalculator.swift`
- Create: `ExamMistakeAnalyzer/ViewModels/AbilityProfileViewModel.swift`
- Create: `ExamMistakeAnalyzer/Views/Profile/AbilityProfileView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Profile/ProfileHubView.swift`
- Modify: `ExamMistakeAnalyzer/Views/Statistics/StatisticsView.swift`
- Test: `ExamMistakeAnalyzerTests/AbilityProfileCalculatorTests.swift`

**Interfaces:**
- Consumes: QuestionRecord, study events and paper reviews as separate evidence sources。
- Produces: optional metrics with sample counts and date ranges; never invents an overall score from an error-only dataset。

- [ ] **Step 1: Write zero/partial/full data tests**

```swift
func testMistakesAloneCannotProducePaperAccuracy() {
    let profile = AbilityProfileCalculator().compute(questions: .mistakesOnly, events: [], papers: [])
    XCTAssertNil(profile.paperAccuracy)
    XCTAssertNotNil(profile.mistakeMasteryRate)
}

func testEveryMetricExposesSampleSizeAndSource() {
    let profile = AbilityProfileCalculator().compute(questions: .fixture, events: .fixture, papers: .fixture)
    XCTAssertTrue(profile.metrics.allSatisfy { $0.sampleSize > 0 && !$0.sourceDescription.isEmpty })
}
```

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/AbilityProfileCalculatorTests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because the current statistics are error-record counts only.

- [ ] **Step 3: Define separate evidence metrics**

Paper accuracy/speed come only from paper reviews. Review retention comes from review/practice events. Mistake mastery comes from QuestionRecord. Repeated-error rate comes from stable error codes over time. Every metric includes sample size, date range, source and `insufficientData` reason.

- [ ] **Step 4: Build profile hierarchy and actions**

First show supported weaknesses and trends, then module cards, error recurrence, speed/accuracy and historical counts. Selecting a supported weakness opens Training with a prefilled practice filter; completion creates events and recomputes the profile. Do not use a single opaque “能力分”.

- [ ] **Step 5: Run tests/performance build and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/AbilityProfile.swift ExamMistakeAnalyzer/Utils/AbilityProfileCalculator.swift ExamMistakeAnalyzer/ViewModels/AbilityProfileViewModel.swift ExamMistakeAnalyzer/Views/Profile ExamMistakeAnalyzer/Views/Statistics/StatisticsView.swift ExamMistakeAnalyzerTests
git commit -m "feat: add evidence-based ability profile"
```

Expected: “数据不足” is shown instead of fabricated accuracy; every visible claim is traceable to a sample set.

### Task 27: Add an offline method/card library before dynamic external services

**Files:**
- Create: `ExamMistakeAnalyzer/Models/StudyCard.swift`
- Create: `ExamMistakeAnalyzer/Services/StudyCardStore.swift`
- Create: `ExamMistakeAnalyzer/Views/Materials/StudyCardLibraryView.swift`
- Create: `ExamMistakeAnalyzer/Views/Materials/StudyCardReviewView.swift`
- Create: `ExamMistakeAnalyzer/Resources/study_cards_v1.json`
- Modify: `ExamMistakeAnalyzer/Views/Materials/MaterialsHubView.swift`
- Test: `ExamMistakeAnalyzerTests/StudyCardStoreTests.swift`

**Interfaces:**
- Produces: versioned cards for methods, formulas, word distinctions and common traps with source/reviewer metadata。
- Consumed by: Materials, Today and study events。

- [ ] **Step 1: Define and validate the catalog**

Cards contain stable ID, module, subtype, front, concise back, worked example, trap, source/reviewer, version and review date. Validate unique IDs, nonempty content, known module and version. Initial reviewed groups: data ABRX/truncation division/415/assumption allocation; quantity engineering/travel/profit/permutation/inclusion-exclusion; verbal context/center/word distinction; judgment graphic/definition/translation; common knowledge source-backed facts.

- [ ] **Step 2: Write failing schema and review-state tests**

Verify invalid/duplicate cards fail, answer stays hidden until flip, confidence response creates a study event and schedules the next card review.

- [ ] **Step 3: Implement bundle store and card UI**

Provide module/subtype search, bookmark, due-card review and worked-example expansion. The feature works offline and does not require an AI key.

- [ ] **Step 4: Run tests/build and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/StudyCardStoreTests CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer/Models/StudyCard.swift ExamMistakeAnalyzer/Services/StudyCardStore.swift ExamMistakeAnalyzer/Views/Materials ExamMistakeAnalyzer/Resources/study_cards_v1.json ExamMistakeAnalyzerTests
git commit -m "feat: add offline public exam study cards"
```

Expected: cards are usable offline, answer-hidden and versioned; no unreviewed generated facts ship in the bundle.

### Task 28: Gate current affairs, exam calendar, position matching, and interview practice behind sourced contracts

**Files:**
- Create: `ExamMistakeAnalyzer/Models/OfficialContent.swift`
- Create: `ExamMistakeAnalyzer/Services/OfficialContentService.swift`
- Create: `ExamMistakeAnalyzer/Views/Materials/CurrentAffairsView.swift`
- Create: `ExamMistakeAnalyzer/Views/Today/ExamCalendarView.swift`
- Create: `ExamMistakeAnalyzer/Views/Profile/PositionEligibilityView.swift`
- Create: `ExamMistakeAnalyzer/Views/Training/InterviewPracticeView.swift`
- Test: `ExamMistakeAnalyzerTests/OfficialContentServiceTests.swift`
- Test: `ExamMistakeAnalyzerTests/PositionEligibilityTests.swift`

**Interfaces:**
- Produces: source/date/version-aware external records and explicit stale/unavailable states。
- These features remain hidden until their individual content and compliance gates pass。

- [ ] **Step 1: Define one minimum provenance contract**

Every current-affairs item, calendar event and position rule contains stable ID, official publisher, canonical source URL, published/effective/checked dates, jurisdiction/exam, version, normalized facts and expiration/review policy. The client rejects missing source, future unsupported schema and stale critical records.

- [ ] **Step 2: Write contract and stale-data tests first**

Test missing source rejection, expired calendar warning, conflicting position rules, last-known data displayed with checked time, network failure preserving cached verified data and no model-only eligibility conclusion.

- [ ] **Step 3: Implement read-through cache and explicit freshness UI**

Fetch signed/versioned content, validate, save compact records, and display source plus last checked time. Current affairs supports topic digest and a quiz whose explanation cites item sources. Calendar reminders are created only after user confirmation. Position matching lists matched/uncertain/failed conditions and links every rule; it never tells the user they are definitively eligible without checking the official announcement.

- [ ] **Step 4: Keep interview practice in a separate privacy boundary**

Start with local timer, question prompt, recording consent and self-review rubric. Audio upload/transcription/scoring requires a separate opt-in, retention period and deletion control. Generated feedback is labeled auxiliary and must not share source-tracing credentials or storage.

- [ ] **Step 5: Run tests and pass product/content/privacy review**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/OfficialContentServiceTests -only-testing:ExamMistakeAnalyzerTests/PositionEligibilityTests CODE_SIGNING_ALLOWED=NO
```

Expected: tests PASS. Do not enable a feature flag until official data agreements, update SLA, stale-data behavior, privacy text and human content review are approved.

- [ ] **Step 6: Release one external feature at a time**

Recommended order: exam calendar → sourced current-affairs digest/quiz → position eligibility assistant → opt-in interview audio. Give each its own kill switch, rollout metrics and rollback; do not bundle all four into one release.

## Phase F — Backup, Flag Integration, Verification, and Rollout

### Task 29: Integrate feature flags and one versioned backup container

**Files:**
- Modify: `ExamMistakeAnalyzer/Services/FeatureFlags.swift`
- Modify: `ExamMistakeAnalyzer/Services/ExportImportService.swift`
- Modify: `ExamMistakeAnalyzer/App/ExamMistakeAnalyzerApp.swift`
- Modify: `ExamMistakeAnalyzer/App/AppNavigationState.swift`
- Modify: `ExamMistakeAnalyzer/ViewModels/AddQuestionViewModel.swift`
- Modify: `ExamMistakeAnalyzer/ViewModels/QuestionDetailViewModel.swift`
- Modify: `ExamMistakeAnalyzer/Views/MainTabView.swift`
- Modify: `README.md`
- Test: `ExamMistakeAnalyzerTests/FeatureFlagIntegrationTests.swift`
- Test: `ExamMistakeAnalyzerTests/ExportImportV2Tests.swift`
- UI Test: `ExamMistakeAnalyzerUITests/AppStartupMatrixUITests.swift`

**Interfaces:**
- Produces: reversible switch points for every V2 subsystem。
- Produces: `AppBackupDTO(version:questions:shenlunArticles:shenlunMaterials:shenlunPractices:studyEvents:paperReviews:)`。

- [ ] **Step 1: Write all-off, one-on and all-on launch tests**

```swift
func testAllFlagsOffUsesOnlyLegacyPaths() {
    let app = AppComposition(flags: .allOff, dependencies: .spies)
    XCTAssertTrue(app.analysisService is LegacyAnalysisService)
    XCTAssertTrue(app.sourceCoordinator.mode == .legacy)
    XCTAssertTrue(app.capturePresentation == .legacy)
}

func testAllFlagsOnUsesV2PathsWithoutChangingStoredRecordCount() async throws {
    let store = InMemoryStore.v1Fixture
    _ = AppComposition(flags: .allOn, store: store)
    XCTAssertEqual(try store.questionCount(), InMemoryStore.v1FixtureCount)
}
```

Add a UI startup matrix for all-off, analysis-only, capture-only, source shadow, Shenlun-only, learning-only and all-on. Each launch asserts the expected entry exists and no unavailable V2 page is accidentally exposed.

- [ ] **Step 2: Run focused tests and confirm failure**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' -only-testing:ExamMistakeAnalyzerTests/FeatureFlagIntegrationTests -only-testing:ExamMistakeAnalyzerTests/ExportImportV2Tests CODE_SIGNING_ALLOWED=NO
```

Expected: FAIL because flags currently have no composition switch points and backup is question-only.

- [ ] **Step 3: Connect every flag to one explicit boundary**

- `analysisV2`: selects V1/V2 analysis service in detail and job queue.
- `captureFlowV2`: App shell presents legacy AddQuestion or the new wizard; both share saved records.
- `softTheme`: hides soft-dark preference and maps an existing disabled value back to system/light tokens.
- `sourceTraceV2/sourceTraceShadowMode`: selects legacy, shadow or V2 coordinator; technical V2 failure never becomes V1 confirmed.
- `shenlunV2`: selects legacy read-only material view or V2 repository/UI; migration does not run when off.
- `learningLoopV2`: controls Today plan, events, practice, paper and ability entry points without deleting records when off.

No subsystem reads scattered UserDefaults directly; a single composition root creates flags and dependencies.

- [ ] **Step 4: Define the backup v2 container**

```swift
struct AppBackupDTO: Codable {
    var version: Int = 2
    var exportedAt: Date
    var questions: [QuestionDTO]
    var shenlunArticles: [ShenlunArticleDTO]
    var shenlunMaterials: [ShenlunMaterialDTO]
    var shenlunPractices: [ShenlunPracticeDTO]
    var studyEvents: [StudyEventDTO]
    var paperReviews: [ExamPaperReviewDTO]
}
```

Every added V2 property in nested DTOs is optional for old JSON compatibility. Continue detecting/importing legacy top-level `[QuestionDTO]`. Do not export API keys, provider tokens, raw AI responses, full built-in articles, political/method content packages or interview audio; export only user progress/annotations for bundled content.

- [ ] **Step 5: Add fixture-based round-trip and secret-sentinel tests**

Import the checked-in V1 fixture; export v2; import into an empty in-memory container; assert UUIDs/counts/content/states. Add unique sentinels for API key, raw AI response, full article body and service token, then assert none appear in output. Corrupted section data must abort the import transaction without partially inserting records.

- [ ] **Step 6: Update README and in-app boundaries**

Document five sections, optional AI, concise V2 analysis, soft theme, source evidence limitations, Shenlun V2, backup contents and data-source disclaimers. Remove any claim that a snippet-only model verifies full正文 or absolute internet first publication.

- [ ] **Step 7: Run tests and commit**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
git add ExamMistakeAnalyzer README.md ExamMistakeAnalyzerTests ExamMistakeAnalyzerUITests
git commit -m "feat: integrate rollout flags and backup v2"
```

Expected: all flag combinations start, disabling a feature never deletes data, and V1/V2 backups are both recoverable.

### Task 30: Complete cross-platform, CloudKit, privacy, performance, and user-acceptance gates

**Files:**
- Create: `docs/release/2026-ap-analysis-v2-checklist.md`
- Create: `docs/release/2026-ap-analysis-v2-results.md`
- Modify tests only when a real uncovered defect requires a regression case; do not weaken expectations to make the gate pass。

**Interfaces:**
- Consumes: every milestone artifact and golden set。
- Produces: auditable release evidence and a go/no-go decision per feature flag。

- [ ] **Step 1: Establish a clean verification worktree and inspect user changes**

Create an isolated worktree at execution time. Compare the final `project.pbxproj` with the user's preexisting diff, confirm no user setting/state was overwritten, and list every changed/new file by subsystem. Do not include `xcuserdata` in a commit.

- [ ] **Step 2: Run the complete local verification**

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
xcrun simctl list devices available
```

Then run the full XCUITest target on one available small iPhone, one available Max iPhone and one available iPad using `OS=latest`. Record the resolved simulator names/OS in the results document. Build macOS and inspect Today, capture, question detail, source evidence, Training, Materials/Shenlun and Profile.

- [ ] **Step 3: Run golden/evaluation gates**

Generate machine-readable reports for all 30 analysis samples, 300 source samples and 30 Shenlun samples. Require:

- Analysis: core `<=360`, full p95 `<=900`, hard `<=1200`, exact duplicate 0, near-duplicate `<5%`, first schema pass `>=97%`, repaired pass `>=99.5%`, unsupported inference 0, teacher blind-review mean `>=4/5`.
- Source: candidate recall@40 `>=95%`, fetch-top-8 `>=90%`, verified precision `>=98%` with Wilson lower bound `>=95%`, zero verified excluded/unclosed samples, p95 `<=15s`, p99 `<=20s`.
- Shenlun: every displayed new V2 item has a valid exact quote, source URL validity 100%, excerpt match `>=98%`, UI highlight `>=95%`, semantic grouping precision `>=95%`, recall `>=85%`, no source record loss.

- [ ] **Step 4: Run secret/privacy/copyright checks**

Search source, fixtures, logs, backups and result bundles for key prefixes and sentinel strings. Confirm production telemetry has no stem, URL query, raw response, HTML/full正文 or credentials. Confirm source/official-content/interview privacy notices, retention and deletion behavior. Confirm third-party article data retained outside memory is limited to hashes, metadata and short evidence excerpts.

- [ ] **Step 5: Run accessibility and visual checks**

For light and soft dark, capture Today, capture wizard, question detail, review, Training, ability/statistics, Shenlun article/library/workbench and Settings at default and XXXL text. Verify WCAG contrast, keyboard/safe-area behavior, VoiceOver order, Reduce Motion, Increase Contrast, color-independent status, no clipped controls and no duplicate navigation titles.

- [ ] **Step 6: Run CloudKit compatibility rehearsals**

Against a dedicated development container: install/load V1 data, upgrade to V2, sync to a second device, edit with the old App, sync back to the new App, export/import and compare record UUID/count/content. Verify additive schema first in development; deploy production schema only after the rehearsal. Never test destructive schema changes on the production container.

- [ ] **Step 7: Conduct task-based user testing**

Recruit 5–8 active public-exam candidates. Have each: import ten screenshots; correct a later OCR error; save valid drafts without a key; identify one error and next action in ten seconds; complete a due review; start a weakness drill; locate a Shenlun material by theme and jump to its exact excerpt; inspect why a source is not verified. Record completion, time, taps, errors and comments. Require core task completion `>=90%` and 80% of users to correctly state the diagnosis/action within ten seconds.

- [ ] **Step 8: Roll out by independent gates**

Ship light/system/soft theme and five-section navigation first after UI gates. Enable analysis V2 next; capture V2 next; source V2 remains shadow until its dedicated gate; Shenlun V2 follows migration/quote gates; learning modules enable one at a time; dynamic external features remain off until their content/privacy gates. Each flag has owner, metric dashboard, rollback instruction and previous stable version retained.

- [ ] **Step 9: Request final review and merge only after evidence is attached**

Run a code review per subsystem, resolve high-priority findings, rerun affected focused tests and the full suite, and attach commands/results/golden metrics/user-test summary to `2026-ap-analysis-v2-results.md`. Only then prepare the integration branch/PR; do not combine unrelated cleanup.

## Definition of Done by Original Problem

| 用户问题 | 完成条件 | 主要任务 |
|---|---|---|
| 1. 分析过长、重复、无重点 | 首屏一句诊断+证据+行动；长度/重复/忠实性金标达标；统计使用稳定代码 | Tasks 1–5 |
| 2. 越往后越拥挤、不流畅 | 五个直接入口；三步录题；顶部导入收起；有效题独立保存；队列可取消/恢复 | Tasks 6–8 |
| 3. 暗色太暗 | 新装默认明亮；可选跟随系统/柔和暗色；全屏对比度和无障碍通过 | Task 9 |
| 4. 功能单一 | 今日计划、间隔复习、互动弱项、套卷、能力、政治理论、方法卡形成闭环 | Tasks 21–28 |
| 5. 找不到最终来源 | 后端正文证据、日期/canonical/署名、来源图和五种明确证据终态；不再摘要即确认 | Tasks 10–14 |
| 6. 申论排版混乱 | 一篇一分析、精确摘录、语义分组不丢来源、精选筛选、答题改写工作台 | Tasks 15–20 |

## Explicit Non-goals and Product Boundaries

- 不承诺找到“全互联网绝对首发”；只确认本次可访问证据图中最可信、最早可核验页面。
- 本阶段分析队列不是 iOS 系统级持续后台任务；进程终止后通过持久化状态在下次启动恢复。
- 不把 AI 申论分数、面试评分或职位资格判断描述为官方结论。
- 不绕过 robots、登录、付费墙、验证码或站点访问限制。
- 不在本计划内建设社区、排行榜、社交关系或内容交易市场。
- 不用错题库数量推导整体正确率；只有套卷/练习的完整分母才能产生正确率。
- 不同时上线所有 P2 外部服务；每项必须独立通过来源、时效、隐私和运营门槛。

## Execution Notes

- Recommended execution: Tasks 1–5 → 6–9 → 10–14 → 15–20 → 21–27; Task 28 is an independent gated program; Tasks 29–30 close every milestone.
- Each task is a reviewable unit. Run its focused red test, implement the smallest behavior, rerun focused/full tests, then commit exactly the listed scope.
- Before any implementation, create an isolated worktree with `superpowers:using-git-worktrees`; for same-session execution prefer `superpowers:subagent-driven-development`, otherwise use `superpowers:executing-plans` with checkpoints.
- If a gate fails, do not lower the threshold to ship. Keep the feature flag off, add a labeled regression sample, correct the contract/implementation, and rerun the affected gate.
