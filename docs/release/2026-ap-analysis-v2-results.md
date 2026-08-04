# APAnalysis V2 发布结果与 Go/No-Go

> 本文件为发布证据归档。
> **2026-08-04 静态复核修复**：已处理本轮代码审查发现的问题；未执行编译、测试、Lint 或模拟器验证。

## 分支与提交

- 分支：`codex/ap-analysis-v2`（隔离 worktree：`.worktrees/ap-analysis-v2`）
- 基线：`52df28b`
- 实现范围：M0–M6 代码与合同 + 复核缺陷修复（开关门控、AbilityProfile 编译、分析/复习双轨统一）

## 复核修复摘要（待构建与测试验证）

| 问题 | 处理 |
|---|---|
| `AbilityProfile` 无法合成 Equatable | 改为 `ModuleCount` / `ErrorRecurrenceCount` / `HistoricalMasteryCounts` |
| `analysisV2` 默认关但详情强制 V2 | `QuestionDetailViewModel` 按 `AppComposition.analysisMode` 分发 V1/V2 |
| 录题队列/批量分析固定 V2 | `AddQuestionViewModel` 按 `analysisMode` 分支 |
| `captureFlowV2` 未使用 | 向导 vs 遗留单页批量流 |
| `shenlunV2` 未使用 | 门控 V2 库/工作台与遗留迁移 |
| `learningLoopV2` 仅今日计划 | 训练/我的扩展入口统一门控 |
| `softTheme` 未接主题 | 关闭时隐藏 softDark；RootView 令牌回退 |
| DateReview vs Adaptive 双轨 | DateReview 委托 Adaptive；详情改掌握度走 Adaptive |
| 缺 `ReviewEvent` | 新增值对象；`ReviewViewModel.record` 产出 |
| FeatureFlag 集成测试空壳 | 改为真实组合根断言 + legacy 路径单测 |

## 功能开关 Go/No-Go（实现默认）

| 开关 | 默认 | 实现门控 | 发布 Go/No-Go |
|---|---|---|---|
| analysisV2 | off | 详情/队列/批量 | 待金标实测后开启 |
| captureFlowV2 | off | 向导/遗留流 | 待 UAT |
| softTheme | on | 主题选项与令牌 | 可默认开 |
| sourceTraceV2 | off | V2 证据卡/后端 | 待 evaluate |
| sourceTraceShadowMode | on | 与 V1 并行影子 | 可默认开 |
| shenlunV2 | off | V2 库/工作台/迁移 | 待摘录门槛 |
| learningLoopV2 | off | 计划/套卷/画像等 | 待闭环 UAT |
| politicalTheory | off | 实验性政治理论入口 | 内容与来源验收前隐藏 |
| positionMatching | off | 实验性职位匹配入口 | 后端与隐私验收前隐藏 |
| examCalendar | off | 实验性考试日历入口 | 官方来源验收前隐藏 |
| interviewPractice | off | 实验性面试入口 | 内容与交互验收前隐藏 |

## 金标与用户测试

全部 **待测**（本轮按用户要求不跑 build/test）。任一门禁失败不得降阈值放行。

## 结论

- **实现状态**：静态修复已落盘，尚未通过编译与运行期验证，不能判定实现 Go。
- **发布 Go/No-Go**：**No-Go**，直至 macOS 全量测试、金标指标、CloudKit 演练与 UAT 回填。
