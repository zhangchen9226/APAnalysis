import Foundation

/// 有界并发后台分析队列（进程内；进程终止后由下次启动把 stale running 转回 queued）。
actor AnalysisJobQueue {
    typealias JobWorker = @Sendable (UUID) async -> Void

    private let maxConcurrentJobs: Int
    private let worker: JobWorker
    private var pending: [UUID] = []
    private var running: [UUID: Task<Void, Never>] = [:]
    private var cancelledIDs: Set<UUID> = []
    private var states: [UUID: AnalysisJobState] = [:]
    private var idleWaiters: [CheckedContinuation<Void, Never>] = []

    init(maxConcurrentJobs: Int = 3, worker: @escaping JobWorker) {
        self.maxConcurrentJobs = max(1, maxConcurrentJobs)
        self.worker = worker
    }

    func enqueue(recordIDs: [UUID]) async {
        for id in recordIDs where !pending.contains(id) && running[id] == nil {
            pending.append(id)
            states[id] = .queued
        }
        await drain()
    }

    func cancel(recordID: UUID) async {
        cancelledIDs.insert(recordID)
        if let index = pending.firstIndex(of: recordID) {
            pending.remove(at: index)
        }
        running[recordID]?.cancel()
        states[recordID] = .cancelled
        notifyIfIdle()
    }

    /// 进程重启后恢复：残留的 running 任务实际不存在，转回 queued 重新排队。
    func resumePending() async {
        for (id, task) in running {
            task.cancel()
            if !cancelledIDs.contains(id) {
                pending.append(id)
                states[id] = .queued
            }
        }
        running.removeAll()
        await drain()
    }

    func waitUntilIdle() async {
        if pending.isEmpty && running.isEmpty {
            return
        }
        await withCheckedContinuation { continuation in
            idleWaiters.append(continuation)
        }
    }

    func state(of recordID: UUID) -> AnalysisJobState {
        states[recordID] ?? .none
    }

    var pendingCount: Int { pending.count }

    // MARK: - 私有

    private func drain() async {
        while running.count < maxConcurrentJobs, !pending.isEmpty {
            let next = pending.removeFirst()
            if cancelledIDs.remove(next) != nil {
                states[next] = .cancelled
                continue
            }
            states[next] = .running
            let task = Task { [worker] in
                await worker(next)
            }
            running[next] = task
            Task { [weak self] in
                _ = await task.value
                await self?.finish(next)
            }
        }
        notifyIfIdle()
    }

    private func finish(_ id: UUID) async {
        running.removeValue(forKey: id)
        await drain()
        notifyIfIdle()
    }

    private func notifyIfIdle() {
        guard pending.isEmpty && running.isEmpty else { return }
        let waiters = idleWaiters
        idleWaiters = []
        for waiter in waiters {
            waiter.resume()
        }
    }
}
