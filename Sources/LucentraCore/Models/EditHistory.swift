import Foundation

public struct EditHistoryEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let label: String
    public let timestamp: Date
    public let snapshot: EditSettings

    public init(
        id: UUID = UUID(),
        label: String,
        timestamp: Date = Date(),
        snapshot: EditSettings
    ) {
        self.id = id
        self.label = label
        self.timestamp = timestamp
        self.snapshot = snapshot
    }
}

public struct EditHistoryStack: Sendable {
    public private(set) var entries: [EditHistoryEntry]
    public private(set) var currentIndex: Int
    public let maxEntries: Int

    public init(initial: EditSettings = .identity, initialLabel: String = "Original", maxEntries: Int = 80) {
        self.maxEntries = max(10, maxEntries)
        self.entries = [EditHistoryEntry(label: initialLabel, snapshot: initial)]
        self.currentIndex = 0
    }

    public var current: EditSettings {
        entries[currentIndex].snapshot
    }

    public var canUndo: Bool {
        currentIndex > 0
    }

    public var canRedo: Bool {
        currentIndex < entries.count - 1
    }

    public var undoLabel: String? {
        canUndo ? entries[currentIndex].label : nil
    }

    public var redoLabel: String? {
        canRedo ? entries[currentIndex + 1].label : nil
    }

    public mutating func record(_ settings: EditSettings, label: String, coalesceWindow: TimeInterval = 0.6) {
        guard settings != current else { return }

        if currentIndex < entries.count - 1 {
            entries.removeSubrange((currentIndex + 1)..<entries.count)
        }

        let now = Date()
        if currentIndex > 0,
           entries[currentIndex].label == label,
           now.timeIntervalSince(entries[currentIndex].timestamp) <= coalesceWindow {
            entries[currentIndex] = EditHistoryEntry(
                id: entries[currentIndex].id,
                label: label,
                timestamp: now,
                snapshot: settings
            )
            return
        }

        entries.append(EditHistoryEntry(label: label, timestamp: now, snapshot: settings))
        currentIndex = entries.count - 1

        if entries.count > maxEntries {
            let overflow = entries.count - maxEntries
            entries.removeFirst(overflow)
            currentIndex = max(0, currentIndex - overflow)
        }
    }

    @discardableResult
    public mutating func undo() -> EditSettings? {
        guard canUndo else { return nil }
        currentIndex -= 1
        return current
    }

    @discardableResult
    public mutating func redo() -> EditSettings? {
        guard canRedo else { return nil }
        currentIndex += 1
        return current
    }

    @discardableResult
    public mutating func jump(to index: Int) -> EditSettings? {
        guard entries.indices.contains(index) else { return nil }
        currentIndex = index
        return current
    }

    public mutating func reset(to settings: EditSettings, label: String = "Original") {
        entries = [EditHistoryEntry(label: label, snapshot: settings)]
        currentIndex = 0
    }
}
