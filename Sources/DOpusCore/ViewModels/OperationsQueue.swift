import Foundation
import OSLog

/// Central store for all in-flight and recently completed file/shell operations.
/// ContentView creates one as @StateObject and passes it down to strip/drawer views.
@MainActor package final class OperationsQueue: ObservableObject {
    package init() {}

    @Published package private(set) var operations: [FileOperation] = []

    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var autoDismissTasks: [UUID: Task<Void, Never>] = [:]

    // MARK: - Computed helpers

    package var isEmpty: Bool { operations.isEmpty }

    package var hasRunning: Bool {
        operations.contains { if case .running = $0.state { return true }; return false }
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
        tasks[id] = task
    }

    package func update(id: UUID, _ transform: (inout FileOperation) -> Void) {
        guard let idx = operations.firstIndex(where: { $0.id == id }) else { return }
        let wasTerminal = operations[idx].state.isTerminal
        transform(&operations[idx])
        if !wasTerminal && operations[idx].state.isTerminal {
            let op = operations[idx]
            Logger.operations.info("finished \(op.kind.label, privacy: .public) [\(op.state.label, privacy: .public)]: \(op.description, privacy: .public)")
            if op.output.isEmpty {
                scheduleAutoDismiss(id: id)
            }
        }
    }

    private func scheduleAutoDismiss(id: UUID, after seconds: Double = 3.0) {
        autoDismissTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            self?.dismiss(id: id)
        }
    }

    package func cancel(id: UUID) {
        tasks[id]?.cancel()
        tasks.removeValue(forKey: id)
        update(id: id) {
            $0.state = .cancelled
            $0.completedAt = Date()
        }
        // update() triggers scheduleAutoDismiss for the cancelled op
    }

    package func dismiss(id: UUID) {
        autoDismissTasks[id]?.cancel()
        autoDismissTasks.removeValue(forKey: id)
        operations.removeAll { $0.id == id }
        tasks.removeValue(forKey: id)
    }

    package func dismissDone() {
        let done = operations.filter { $0.state.isTerminal }.map(\.id)
        done.forEach {
            autoDismissTasks[$0]?.cancel()
            autoDismissTasks.removeValue(forKey: $0)
            tasks.removeValue(forKey: $0)
        }
        operations.removeAll { done.contains($0.id) }
    }
}
