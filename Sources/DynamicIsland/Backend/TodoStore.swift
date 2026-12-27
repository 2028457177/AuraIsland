import Foundation

// MARK: - Persistent To-Do Store (待办清单)

public enum TodoPriority: String, Codable, CaseIterable, Sendable, Equatable {
    case normal
    case high

    public var label: String {
        switch self {
        case .normal: return "普通"
        case .high: return "重要"
        }
    }
}

public struct TodoItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var isCompleted: Bool
    public var priority: TodoPriority
    public let createdAt: Date
    public var completedAt: Date?

    public init(
        id: UUID = UUID(),
        title: String,
        isCompleted: Bool = false,
        priority: TodoPriority = .normal,
        createdAt: Date = Date(),
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
        self.priority = priority
        self.createdAt = createdAt
        self.completedAt = completedAt
    }
}

@MainActor
public final class TodoStore: ObservableObject {
    private static let persistedItemsKey = "com.auraisland.todo.items.v1"

    @Published public private(set) var items: [TodoItem] = [] {
        didSet { rebuildDerivedCache() }
    }

    public var onAllTasksCompleted: ((Int) -> Void)?

    private let persistToDefaults: Bool
    private var cachedSortedItems: [TodoItem] = []
    private var cachedPendingItems: [TodoItem] = []
    private var cachedPendingCount: Int = 0
    private var cachedCompletedCount: Int = 0
    private var cachedHighPriorityPendingCount: Int = 0

    public init(persistToDefaults: Bool = true) {
        self.persistToDefaults = persistToDefaults
        if persistToDefaults {
            loadPersistedItems()
        }
    }

    public var totalCount: Int { items.count }
    public var pendingCount: Int { cachedPendingCount }
    public var completedCount: Int { cachedCompletedCount }
    public var highPriorityPendingCount: Int { cachedHighPriorityPendingCount }
    public var isEmpty: Bool { items.isEmpty }

    public var completionRatio: Double {
        guard !items.isEmpty else { return 0 }
        return Double(cachedCompletedCount) / Double(items.count)
    }

    public var topPendingItem: TodoItem? {
        cachedPendingItems.first
    }

    /// Smart ordering: incomplete high-priority → incomplete normal → completed (most recent first).
    public var sortedItems: [TodoItem] { cachedSortedItems }

    /// Pre-filtered incomplete items in smart priority order.
    public var pendingItems: [TodoItem] { cachedPendingItems }

    @discardableResult
    public func addItem(title: String, priority: TodoPriority = .normal) -> TodoItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let newItem = TodoItem(title: trimmed, isCompleted: false, priority: priority)
        items.insert(newItem, at: 0)
        savePersistedItems()
        return newItem
    }

    public func toggleCompleted(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let wasAllDone = !items.isEmpty && pendingCount == 0
        items[idx].isCompleted.toggle()
        items[idx].completedAt = items[idx].isCompleted ? Date() : nil
        savePersistedItems()

        if !wasAllDone && !items.isEmpty && pendingCount == 0 {
            onAllTasksCompleted?(completedCount)
        }
    }

    public func togglePriority(id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].priority = (items[idx].priority == .high) ? .normal : .high
        savePersistedItems()
    }

    public func removeItem(id: UUID) {
        items.removeAll { $0.id == id }
        savePersistedItems()
    }

    public func clearCompleted() {
        items.removeAll { $0.isCompleted }
        savePersistedItems()
    }

    /// Internal QA snapshot loader (never persisted or exposed to production UI).
    internal func loadSnapshotItems(_ previewItems: [TodoItem]) {
        items = previewItems
    }

    private func rebuildDerivedCache() {
        let sorted = items.sorted { lhs, rhs in
            if lhs.isCompleted != rhs.isCompleted {
                return !lhs.isCompleted
            }
            if !lhs.isCompleted && lhs.priority != rhs.priority {
                return lhs.priority == .high
            }
            return lhs.createdAt > rhs.createdAt
        }
        cachedSortedItems = sorted
        var pending: [TodoItem] = []
        pending.reserveCapacity(sorted.count)
        var completed = 0
        var highPriorityPending = 0
        for item in sorted {
            if item.isCompleted {
                completed += 1
            } else {
                pending.append(item)
                if item.priority == .high {
                    highPriorityPending += 1
                }
            }
        }
        cachedPendingItems = pending
        cachedPendingCount = pending.count
        cachedCompletedCount = completed
        cachedHighPriorityPendingCount = highPriorityPending
    }

    private func loadPersistedItems() {
        guard let data = UserDefaults.standard.data(forKey: Self.persistedItemsKey) else {
            return
        }
        if let decoded = try? JSONDecoder().decode([TodoItem].self, from: data) {
            items = decoded
        }
    }

    private func savePersistedItems() {
        guard persistToDefaults else { return }
        if let encoded = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(encoded, forKey: Self.persistedItemsKey)
        }
    }
}
