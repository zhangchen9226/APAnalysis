# Batch Question Import Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add ordered multi-image import, resilient batch Vision/DeepSeek recognition, per-question paged editing, and save-then-batch-analysis.

**Architecture:** Replace the single mutable question state with an ordered array of `QuestionDraft` reference objects. Keep orchestration in `AddQuestionViewModel`, reuse the existing OCR/DeepSeek/storage services, and rebuild `AddQuestionView` around multi-selection plus a paging editor.

**Tech Stack:** Swift 5, SwiftUI, PhotosUI, SwiftData, Vision, XCTest, async/await; iOS 17.0 and macOS 14.0.

## Global Constraints

- One selected image maps to exactly one question.
- Recognition always runs Vision OCR followed by DeepSeek text structuring.
- A failed recognition does not stop later drafts and can be retried independently.
- Every draft owns all editable question fields.
- All drafts must be valid before save and batch analysis begins.
- No third-party dependencies and no `QuestionRecord` schema changes.
- Preserve the existing user-owned `UserInterfaceState.xcuserstate` modification.

---

### Task 1: Test Target and Independent Draft State

**Files:**
- Create: `ExamMistakeAnalyzerTests/AddQuestionViewModelTests.swift`
- Modify: `ExamMistakeAnalyzer.xcodeproj/project.pbxproj`
- Modify: `ExamMistakeAnalyzer/ViewModels/AddQuestionViewModel.swift`

**Interfaces:**
- Produces: `RecognitionState`, `QuestionDraft`, `AddQuestionViewModel.drafts`, `addImages(_:)`, `canBatchAnalyze`, `invalidDraftNumbers`.

- [ ] Add an XCTest target named `ExamMistakeAnalyzerTests` to the project and shared scheme.
- [ ] Write failing tests proving two drafts retain independent fields and preserve input order, and proving empty/failed/running drafts block `canBatchAnalyze`.
- [ ] Run `xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -only-testing:ExamMistakeAnalyzerTests/AddQuestionViewModelTests` and verify the missing draft API causes failure.
- [ ] Add `RecognitionState` (`pending`, `recognizing`, `recognized`, `failed(String)`) and an observable `QuestionDraft` holding image, OCR text, question fields, tags, and recognition state.
- [ ] Change `AddQuestionViewModel` to store ordered drafts and compute batch validity/invalid one-based indices.
- [ ] Re-run the focused tests and verify they pass.

### Task 2: Resilient Sequential Recognition

**Files:**
- Modify: `ExamMistakeAnalyzerTests/AddQuestionViewModelTests.swift`
- Modify: `ExamMistakeAnalyzer/ViewModels/AddQuestionViewModel.swift`

**Interfaces:**
- Produces: `recognizeAll(settings:) async`, `recognize(draft:settings:) async`, `recognitionProgress`, `isRecognizingBatch`.
- Consumes: `OCRService.recognizeText(from:)`, `DeepSeekService.structureQuestion(ocrText:model:)`.

- [ ] Introduce injectable async OCR and structuring closures in the view model initializer, defaulting to existing services in production.
- [ ] Write a failing async test with three drafts where the second recognizer throws; assert the first and third are recognized, the second is failed, call order is stable, and retry changes only the failed draft.
- [ ] Run the focused test and verify it fails because batch recognition is absent.
- [ ] Implement sequential `recognizeAll` and single-draft `recognize`, applying structured fields on success and localized error text on failure without throwing out of the loop.
- [ ] Re-run the focused test and full test target; verify both pass.

### Task 3: Batch Record Creation and Analysis

**Files:**
- Modify: `ExamMistakeAnalyzerTests/AddQuestionViewModelTests.swift`
- Modify: `ExamMistakeAnalyzer/ViewModels/AddQuestionViewModel.swift`
- Modify: `ExamMistakeAnalyzer/Services/StorageService.swift`

**Interfaces:**
- Produces: `makeRecordsForSaving() -> [QuestionRecord]?`, `analyze(records:settings:storage:) async -> BatchAnalysisSummary`, `StorageService.insert(_ records: [QuestionRecord])`.

- [ ] Write failing tests that validate draft-to-record field mapping/order and reject a batch containing an invalid draft.
- [ ] Run the focused tests and verify failure because batch record creation is missing.
- [ ] Implement ordered batch record creation by moving the existing single-record mapping onto `QuestionDraft`; add one batch insert/save operation to `StorageService`.
- [ ] Implement sequential analysis returning success/failure counts while continuing after individual request failures.
- [ ] Re-run all tests and verify they pass.

### Task 4: Multi-Image Picker and Paged Editor UI

**Files:**
- Modify: `ExamMistakeAnalyzer/Views/AddQuestion/AddQuestionView.swift`
- Modify: `ExamMistakeAnalyzer/Utils/Platform.swift`

**Interfaces:**
- Consumes: all task 1–3 view-model APIs.
- Produces: multi-selection, progress/status UI, paged complete editor, retry, and batch save/analyze action.

- [ ] Change `PhotosPicker` selection to `[PhotosPickerItem]` with ordered multi-selection and load all successful images into drafts.
- [ ] Add macOS multi-file selection support using a minimal `MacFilePanels.pickFiles(contentTypes:)` helper while retaining camera capture as a single appended draft.
- [ ] Replace the single-question form bindings with draft-specific bindings and a horizontally paged `TabView`; add question count, state badge, thumbnail jump strip, and macOS previous/next controls.
- [ ] Remove the local-only OCR controls and expose only batch smart recognition plus failed-draft retry.
- [ ] Wire “批量分析” to validate, batch insert, sequentially analyze, show progress, and present a success/failure summary.
- [ ] Run `xcodebuild test -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=iOS Simulator,name=iPhone 16 Pro'` and verify zero failures.
- [ ] Run `xcodebuild -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'generic/platform=iOS Simulator' build` and verify `BUILD SUCCEEDED`.
- [ ] Run `xcodebuild -project ExamMistakeAnalyzer.xcodeproj -scheme ExamMistakeAnalyzer -destination 'platform=macOS' build` and verify `BUILD SUCCEEDED`.
- [ ] Review `git diff --check` and `git status --short`, ensuring the pre-existing xcuserstate change remains unstaged.
