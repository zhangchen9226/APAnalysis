import XCTest
@testable import ExamMistakeAnalyzer

final class AnalysisJobQueueTests: XCTestCase {

    func testQueueNeverRunsMoreThanThreeJobs() async {
        let probe = ConcurrencyProbe()
        let queue = AnalysisJobQueue(maxConcurrentJobs: 3, worker: probe.work)
        await queue.enqueue(recordIDs: (0..<20).map { _ in UUID() })
        await queue.waitUntilIdle()
        let maximum = await probe.maximumConcurrentCount
        XCTAssertLessThanOrEqual(maximum, 3)
    }

    func testCancelRemovesWaitingJob() async {
        let probe = ConcurrencyProbe(delayNanoseconds: 20_000_000)
        let queue = AnalysisJobQueue(maxConcurrentJobs: 1, worker: probe.work)
        let ids = (0..<5).map { _ in UUID() }
        await queue.enqueue(recordIDs: ids)
        await queue.cancel(recordID: ids[3])
        await queue.waitUntilIdle()
        let state = await queue.state(of: ids[3])
        XCTAssertEqual(state, .cancelled)
        XCTAssertLessThan(await probe.completedCount, 5)
    }

    func testResumePendingRequeuesRunningJobs() async {
        let probe = ConcurrencyProbe(delayNanoseconds: 50_000_000)
        let queue = AnalysisJobQueue(maxConcurrentJobs: 1, worker: probe.work)
        let ids = (0..<3).map { _ in UUID() }
        await queue.enqueue(recordIDs: ids)
        await queue.resumePending()
        await queue.waitUntilIdle()
        let pending = await queue.pendingCount
        XCTAssertEqual(pending, 0)
    }
}

// MARK: - 并发探针

final class ConcurrencyProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let delayNanoseconds: UInt64
    private var current = 0
    private var maximum = 0
    private var completed = 0

    init(delayNanoseconds: UInt64 = 10_000_000) {
        self.delayNanoseconds = delayNanoseconds
    }

    var work: @Sendable (UUID) async -> Void {
        { [self] _ in
            lock.lock()
            current += 1
            maximum = max(maximum, current)
            lock.unlock()
            try? await Task.sleep(nanoseconds: delayNanoseconds)
            lock.lock()
            current -= 1
            completed += 1
            lock.unlock()
        }
    }

    var maximumConcurrentCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return maximum
    }

    var completedCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return completed
    }
}
