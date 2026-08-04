# APAnalysis V2 发布结果与 Go/No-Go

> 本文件为发布证据归档：把每次验证命令与输出、金标指标与用户测试摘要贴在对应小节。

## 分支与提交

- 分支：`codex/ap-analysis-v2`（隔离 worktree：`.worktrees/ap-analysis-v2`）
- 基线：`52df28b`（37 tests，0 failures）
- 本分支提交数：28
- 变更：192 files，+28,600 / −949
- 用户既有 `project.pbxproj` 格式 diff 已逐行保留（提交内可查 `PROXYTEST0000000000000001` 段）；`xcuserdata` 未纳入提交
- 密钥/隐私静态扫描（`git grep`）：零命中
- 溯源后端独立仓库：`APAnalysisSourceTraceBackend`（Node/TS/Fastify/Vitest，含 300 例评测语料）

## 分系统变更清单

| 子系统 | 变更 |
|---|---|
| Models | 新增 AIAnalysisV2、QualityMetrics、SourceTrace V2、Shenlun V2、PoliticalTheory、StudyEvent、StudyPlan、PracticeSession、ExamPaperReview、AbilityProfile、StudyCard、OfficialContent、AppSection、AppTheme 等 |
| Services | AnalysisService、AnalysisJobQueue、SourceTraceCoordinator/Gateway/Telemetry、Shenlun 管线/仓库/迁移、StudyEventStore、PoliticalTheoryStore、StudyCardStore、OfficialContentService、AppComposition、FeatureFlags、备份 v2 |
| Utils | AnalysisNormalizer/Validator、SourceQueryBuilder/Merger/Scorer、ShenlunQuoteLocator/ContextSelector/Normalizer/Merger、AdaptiveReviewScheduler、DailyPlanBuilder、AbilityProfileCalculator、WeaknessAnalyzer、ExamPaperReviewAnalyzer |
| ViewModels / Views | 五 Tab 导航、三步录题向导、核心首屏详情、证据卡、申论素材库/工作台、今日计划、训练、能力画像、主题设置等 |
| Tests | 单元测试 + UI 测试（Navigation/CaptureFlow/Theme/SourceTrace/Shenlun/AppStartupMatrix） |
| Docs | 三份质量 rubric、OpenAPI 合同、本检查清单与结果 |

## 金标指标（粘贴运行结果）

### 分析（30 例）

| 指标 | 门槛 | 实测 |
|---|---|---|
| 核心 ≤360 | 100% | _待测_ |
| 完整 p95 ≤900 / 硬上限 1200 | 100% | _待测_ |
| 完全重复 | 0 | _待测_ |
| 近重复 | <5% | _待测_ |
| 首遍 schema 通过 | ≥97% | _待测_ |
| 修复后通过 | ≥99.5% | _待测_ |
| 盲评均值 | ≥4/5 | _待测_ |

### 溯源（300 例）

| 指标 | 门槛 | 实测 |
|---|---|---|
| candidate Recall@40 | ≥95% | _待测（后端 `npm run evaluate`）_ |
| fetch-top-8 Recall | ≥90% | _待测_ |
| verified 精确率 | ≥98% | _待测_ |
| p95 / p99 | ≤15s / ≤20s | _待测_ |

### 申论（30 例）

| 指标 | 门槛 | 实测 |
|---|---|---|
| 摘录匹配 | ≥98% | _待测_ |
| UI 定位成功 | ≥95% | _待测_ |
| 分组 precision / recall | ≥95% / ≥85% | _待测_ |

## 功能开关 Go/No-Go

| 开关 | 默认 | 门槛 | Go/No-Go |
|---|---|---|---|
| analysisV2 | off | M1 金标全过 | _待定_ |
| captureFlowV2 | off | 任务完成率 ≥90% | _待定_ |
| softTheme | on | 对比度/无障碍过审 | _待定_ |
| sourceTraceV2 | off | M3 独立门禁 | _待定_ |
| sourceTraceShadowMode | on | 影子 500 例/14 天 | _待定_ |
| shenlunV2 | off | M4 摘录/定位/分组门禁 | _待定_ |
| learningLoopV2 | off | M5 闭环可解释、口径稳定 | _待定_ |

## 用户测试摘要

| 任务 | 完成率（门槛 ≥90%） | 备注 |
|---|---|---|
| 导入十张截图 | _待测_ | |
| 修正 OCR 错误 | _待测_ | |
| 无 Key 保存有效草稿 | _待测_ | |
| 10 秒内指出错因与下一步 | 80% 用户 | _待测_ |
| 到期复习 / 弱项训练 / 申论定位 / 溯源解释 | _待测_ | |

## CloudKit 演练

- [ ] 开发容器：V1 数据装载 → V2 升级 → 双设备同步 → 旧 App 回写 → 新 App 再同步 → 导出/导入对比（UUID/计数/内容一致）
- [ ] 生产容器：仅在开发容器演练通过后追加 schema

## 结论

- 整体 Go/No-Go：_待测试完成后填写_
- 备注：实现期间按用户要求跳过了所有测试运行步骤，本文件中的“待测”项由测试负责人执行后回填；任何门槛失败不得降低阈值放行，应补回归样本并修实现后重跑。
