import Foundation
import Testing
@testable import CaptureSupport

struct PendingReminderTests {
    private func task(_ id: String, due: TimeInterval? = nil) -> PendingReminder {
        PendingReminder(id: id, title: id, list: "Personnel",
                        dueDate: due.map { Date(timeIntervalSince1970: $0) }, isAllDay: false)
    }

    @Test func earliestDeadlinesComeBeforeUndatedTasks() {
        let tasks = [task("Sans date"), task("Plus tard", due: 300),
                     task("En retard", due: 100), task("Bientôt", due: 200)]
        #expect(PendingReminder.next(tasks).map(\.id) == ["En retard", "Bientôt", "Plus tard"])
    }

    @Test func undatedTasksFillRemainingPlaces() {
        #expect(PendingReminder.next([task("B"), task("C", due: 10), task("A")]).map(\.id) == ["C", "A", "B"])
    }

    @Test func equalDatesHaveStableOrdering() {
        let a = PendingReminder(id: "a", title: "Même titre", list: "École", dueDate: nil, isAllDay: true)
        let b = PendingReminder(id: "b", title: "Même titre", list: "Personnel", dueDate: nil, isAllDay: true)
        #expect(PendingReminder.next([b, a]).map(\.id) == ["a", "b"])
    }

    @Test func emptyListsAndLimits() {
        #expect(PendingReminder.next([]).isEmpty)
        #expect(PendingReminder.next([task("A")], limit: 0).isEmpty)
        #expect(PendingReminder.next([task("A")], limit: -1).isEmpty)
    }
}
