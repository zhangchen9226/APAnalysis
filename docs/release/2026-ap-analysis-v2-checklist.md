# APAnalysis V2 发布检查清单

> 配套金标集与门槛见 `docs/quality/*.md`；实现按任务逐个提交于 `codex/ap-analysis-v2` 分支。

## M0 基线

- [ ] 三套金标集冻结：分析 30、溯源 300、申论 30（`ExamMistakeAnalyzerTests/Fixtures/`）
- [ ] 字段合同评审：`AIAnalysisV2`、`SourceTraceArtifactV2`、`ShenlunArticleAnalysisPayload`
- [ ] 功能开关生产默认：破坏性迁移关闭、溯源影子运行

## M1 核心复盘（Tasks 1–5）

- [ ] 核心分析 ≤360 字、完整 p95 ≤900、硬上限 1200
- [ ] 完全重复 0、近重复 <5%、首遍 schema ≥97%、修复后 ≥99.5%、无推断 0
- [ ] 首屏诊断+证据+行动；详情折叠；复习只显示必要信息
- [ ] V1 记录可读可导出；degraded 不覆盖旧有效结果；导出不含原始 AI 响应

## M2 流程与主题（Tasks 6–9）

- [ ] 五个 Tab 直接可见，无系统“更多”；设置/申论两步可达
- [ ] 三步录题；有效题独立保存（无 Key 也可）；队列并发 ≤3、可取消/恢复
- [ ] 小屏 ≥320pt 编辑视口；键盘工具栏；单标题
- [ ] 新装默认明亮；柔和暗色无纯黑背景；WCAG AA 对比度通过

## M3 溯源 V2（Tasks 10–14）

- [ ] 证据终态五种 + 独立技术失败态；摘要绝不确认
- [ ] candidate Recall@40 ≥95%、fetch-top-8 ≥90%、verified 精确率 ≥98%（Wilson 下限 ≥95%）
- [ ] p50 ≤6s、p95 ≤15s、p99 ≤20s；技术失败 <3%
- [ ] 影子运行不覆盖 V1；遥测无题干/密钥/正文

## M4 申论 V2（Tasks 15–20）

- [ ] 一篇一分析；摘录精确连续；定位 UTF-16 range
- [ ] 摘录匹配 ≥98%、UI 定位 ≥95%；语义分组 precision ≥95%、recall ≥85%
- [ ] 去重不丢来源；精选继承；答题工作台不宣称官方分数

## M5 学习闭环（Tasks 21–27）

- [ ] 到期复习 3/7/15/30/60 天；事件与调度同事务
- [ ] 今日计划可解释、不虚构弱项；能力画像证据分离、无单一“能力分”
- [ ] 套卷口径：正确率/秒题精确；错因合计 ≤ 错题数
- [ ] 方法卡离线可用、答案隐藏、来源/审核齐备

## M6 外部服务（Task 28）

- [ ] 时政/日历/职位/面试各自来源、时效、隐私门禁通过前保持隐藏
- [ ] 职位匹配不给出确定结论；面试音频上传需单独 opt-in 与删除控制

## 收尾（Tasks 29–30）

- [ ] 组合根统一注入功能开关；各子系统不散读 UserDefaults
- [ ] 备份 v2 全分区往返；无密钥/原始响应/全文/音频；损坏分区不产生部分记录
- [ ] 全量 macOS 测试通过；iOS Simulator 构建通过；XCUITest 三机型通过
- [ ] 密钥/隐私扫描零命中；CloudKit 开发容器演练通过；用户测试完成率 ≥90%

## 建议执行的验证命令

```bash
# macOS 单元测试
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
# iOS 构建
xcodebuild build -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
# 可用模拟器
xcrun simctl list devices available
# 专项 UI 测试（iPhone 16e / 16 Pro / Max）
xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=latest' -only-testing:ExamMistakeAnalyzerUITests CODE_SIGNING_ALLOWED=NO
# 溯源后端（独立仓库）
cd ../APAnalysisSourceTraceBackend && npm install && npm test && npm run lint && npm run build && npm run evaluate
```
