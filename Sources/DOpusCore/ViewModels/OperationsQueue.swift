import Foundation
import OSLog

/// Central store for all in-flight and recently completed file/shell operations.
/// ContentView creates one as @StateObject and passes it down to strip/drawer views.
@MainActor package final class OperationsQueue: ObservableObject {
    package init() {}

    @Published package private(set) var operations: [FileOperation] = []
    @Published package var sequentialQueueEnabled: Bool = false {
        didSet {
            if oldValue && !sequentialQueueEnabled {
                drainPendingJobs()
            }
        }
    }

    private struct PendingJob {
        let id: UUID
        let work: @Sendable (UUID) async -> Void
    }

    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var autoDismissTasks: [UUID: Task<Void, Never>] = [:]
    private var pendingJobs: [PendingJob] = []
    private var activeSequentialTaskID: UUID?

    // MARK: - Computed helpers

    package var isEmpty: Bool { operations.isEmpty }

    package var hasRunning: Bool {
        operations.contains { if case .running = $0.state { return true }; return false }
    }

    package var hasFailures: Bool {
        operations.contains { if case .failed = $0.state { return true }; return false }
    }

    package var hasOutput: Bool {
        operations.contains { !$0.output.isEmpty }
    }

    package var firstRunning: FileOperation? {
        operations.first { if case .running = $0.state { return true }; return false }
    }

    package var queuedCount: Int {
        operations.filter { if case .queued = $0.state { return true }; return false }.count
    }

    // MARK: - Mutation

    package func add(_ op: FileOperation) {
        Logger.operations.info("queued \(op.kind.label, privacy: .public): \(op.description, privacy: .public)")
        operations.append(op)
    }

    package func register(id: UUID, task: Task<Void, Never>) {
        guard let op = operations.first(where: { $0.id == id }), !op.state.isTerminal else {
            task.cancel()
            return
        }
        tasks[id] = task
    }

    /// Enqueues an operation for execution. When `sequentialQueueEnabled` is `true`,
    /// queued jobs execute strictly FIFO one at a time. When `false`, they launch immediately.
    @discardableResult
    package func enqueue(
        operation: FileOperation,
        work: @escaping @Sendable (UUID) async -> Void
    ) -> UUID {
        add(operation)
        let id = operation.id
        if sequentialQueueEnabled {
            pendingJobs.append(PendingJob(id: id, work: work))
            startNextSequentialIfIdle()
        } else {
            launchJob(id: id, work: work, isSequential: false)
        }
        return id
    }

    private func startNextSequentialIfIdle() {
        guard activeSequentialTaskID == nil else { return }
        while !pendingJobs.isEmpty {
            let job = pendingJobs.removeFirst()
            guard let op = operations.first(where: { $0.id == job.id }), !op.state.isTerminal else {
                continue
            }
            activeSequentialTaskID = job.id
            launchJob(id: job.id, work: job.work, isSequential: true)
            return
        }
    }

    private func drainPendingJobs() {
        let jobs = pendingJobs
        pendingJobs.removeAll()
        for job in jobs {
            guard let op = operations.first(where: { $0.id == job.id }), !op.state.isTerminal else {
                continue
            }
            launchJob(id: job.id, work: job.work, isSequential: false)
        }
    }

    private func launchJob(
        id: UUID,
        work: @escaping @Sendable (UUID) async -> Void,
        isSequential: Bool
    ) {
        let task = Task { [weak self] in
            if !Task.isCancelled {
                await work(id)
            }
            guard let self else { return }
            self.tasks.removeValue(forKey: id)
            if self.activeSequentialTaskID == id {
                self.activeSequentialTaskID = nil
            }
            if isSequential || self.sequentialQueueEnabled {
                self.startNextSequentialIfIdle()
            }
        }
        register(id: id, task: task)
    }

    package func update(id: UUID, _ transform: (inout FileOperation) -> Void) {
        guard let idx = operations.firstIndex(where: { $0.id == id }) else { return }
        guard !operations[idx].state.isTerminal else { return }
        transform(&operations[idx])
        if operations[idx].state.isTerminal {
            let op = operations[idx]
            tasks.removeValue(forKey: id)
            pendingJobs.removeAll { $0.id == id }
            Logger.operations.info("finished \(op.kind.label, privacy: .public) [\(op.state.label, privacy: .public)]: \(op.description, privacy: .public)")
            if op.output.isEmpty {
                switch op.state {
                case .completed, .cancelled:
                    scheduleAutoDismiss(id: id)
                case .failed, .queued, .running:
                    break
                }
            }
        }
    }

    private func scheduleAutoDismiss(id: UUID, after seconds: Double = 3.0) {
        autoDismissTasks[id]?.cancel()
        autoDismissTasks[id] = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(seconds))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.dismiss(id: id)
        }
    }

    package func cancel(id: UUID) {
        pendingJobs.removeAll { $0.id == id }
        tasks[id]?.cancel()
        tasks.removeValue(forKey: id)
        update(id: id) {
            $0.state = .cancelled
            $0.completedAt = Date()
        }
    }

    package func dismiss(id: UUID) {
        autoDismissTasks[id]?.cancel()
        autoDismissTasks.removeValue(forKey: id)
        pendingJobs.removeAll { $0.id == id }
        tasks[id]?.cancel()
        tasks.removeValue(forKey: id)
        operations.removeAll { $0.id == id }
    }

    package func dismissDone() {
        let done = Set(operations.filter { $0.state.isTerminal }.map(\.id))
        pendingJobs.removeAll { done.contains($0.id) }
        for id in done {
            autoDismissTasks[id]?.cancel()
            autoDismissTasks.removeValue(forKey: id)
            tasks.removeValue(forKey: id)
        }
        operations.removeAll { done.contains($0.id) }
    }
}
