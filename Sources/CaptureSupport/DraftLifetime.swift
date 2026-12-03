import Foundation

/// Uses elapsed time, including sleep, independently of changes to the system clock.
public struct DraftLifetime: Sendable {
    private var dismissedAt: ContinuousClock.Instant?

    public init() {}

    public mutating func dismiss(at now: ContinuousClock.Instant = .now) {
        // Repeated deactivation callbacks must not extend a hidden draft's lifetime.
        if dismissedAt == nil { dismissedAt = now }
    }

    /// Returns whether the caller should clear its draft on this reopening.
    public mutating func reopen(at now: ContinuousClock.Instant = .now) -> Bool {
        defer { dismissedAt = nil }
        guard let dismissedAt else { return false }
        return dismissedAt.duration(to: now) > .seconds(120)
    }
}
