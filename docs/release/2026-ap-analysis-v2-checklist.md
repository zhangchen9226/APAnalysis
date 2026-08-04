# APAnalysis V2 发布检查清单

> 配套金标集与门槛见 `docs/quality/*.md`；实现位于 `codex/ap-analysis-v2` 分支。
> **实现状态（2026-08-04 静态复核修复后）：审查发现的问题已修改；编译与运行期验证按用户要求暂不执行，保持门禁待填。**

## M0 基线

- [x] 三套金标集冻结：分析 30、溯源 300、申论 30（`ExamMistakeAnalyzerTests/Fixtures/`）
- [x] 字段合同评审：`AIAnalysisV2`、`SourceTraceArtifactV2`、`ShenlunArticleAnalysisPayload`
- [x] 功能开关生产默认：破坏性迁移关闭、溯源影子运行

## M1 核心复盘（Tasks 1–5）

- [x] 核心/详情分层、校验器、Normalizer、AnalysisService、V1 兼容持久化与导出
- [ ] 核心分析 ≤360 字、完整 p95 ≤900、硬上限 1200（**运行期金标待测**）
- [ ] 完全重复 0、近重复 <5%、首遍 schema ≥97%、修复后 ≥99.5%、无推断 0（**待测**）
- [x] 首屏诊断+证据+行动；详情折叠；复习只显示必要信息
- [x] V1 记录可读可导出；degraded 不覆盖旧有效结果；导出不含原始 AI 响应
- [x] `analysisV2` 开关真实门控详情/队列分析路径（默认 off → V1）

## M2 流程与主题（Tasks 6–9）

- [x] 五个 Tab 直接可见；设置/申论两步可达
- [x] 三步录题（`captureFlowV2`）与遗留单页批量流（开关 off）
- [x] 有效题独立保存（无 Key 也可）；队列并发 ≤3、可取消/恢复
- [x] 新装默认明亮；柔和暗色无纯黑背景；`softTheme` 可关闭 softDark 选项

## M3 溯源 V2（Tasks 10–14）

- [x] 证据终态合同、Gateway、合并/打分、影子模式、UI 证据卡
- [x] `sourceTraceV2` / shadow 真实门控（默认 legacy + 影子可并行）
- [ ] candidate Recall@40 ≥95% 等指标（**后端 evaluate 待测**）

## M4 申论 V2（Tasks 15–20）

- [x] 一篇一分析管线、素材库、精确摘录、工作台、遗留迁移（仅 shenlunV2 开启时）
- [x] `shenlunV2` 门控 V2 库入口与工作台；迁移仅开关开启时执行
- [ ] 摘录匹配 ≥98% 等（**待测**）

## M5 学习闭环（Tasks 21–27）

- [x] Adaptive 间隔 3/7/15/30/60；`ReviewEvent` 值对象；DateReview 门面统一委托 Adaptive
- [x] 今日计划、套卷、能力画像、方法卡；政治理论以独立实验开关隔离
- [x] `learningLoopV2` 门控学习闭环；政治理论/职位/日历/面试另用默认关闭的独立实验开关
- [ ] 用户任务完成率与口径稳定性（**待 UAT**）

## M6 外部服务（Task 28）

- [x] 未完成的政治理论/日历/职位/面试入口由独立实验开关隔离，生产默认不可见
- [ ] 时政/日历/职位/面试正式数据合同与完整交互（尚未达到可发布实现）
- [ ] 官方来源/隐私运营门槛（**待运营验收**）

## 收尾（Tasks 29–30）

- [x] 组合根统一注入功能开关；详情/录题/申论/主题不再旁路散建服务
- [x] 备份 v2 全分区往返代码路径
- [x] `AbilityProfile` 的 Equatable 合成阻塞已在代码层处理（待实际编译确认）
- [x] 分析双轨、复习双轨、开关未门控等复核缺陷已修
- [ ] 全量 macOS 测试 / iOS 构建 / XCUITest（**按用户要求本轮不执行**）
- [ ] 密钥扫描、CloudKit 演练、用户测试（**待测**）

## 建议执行的验证命令（本轮跳过）

```bash
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```
