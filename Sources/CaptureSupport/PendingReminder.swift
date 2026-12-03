import Foundation

public struct PendingReminder: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let list: String
    public let dueDate: Date?
    public let isAllDay: Bool

    public init(id: String, title: String, list: String, dueDate: Date?, isAllDay: Bool) {
        self.id = id
        self.title = title
        self.list = list
        self.dueDate = dueDate
        self.isAllDay = isAllDay
    }

    public static func next(_ reminders: [Self], limit: Int = 3) -> [Self] {
        Array(reminders.sorted { lhs, rhs in
            if lhs.dueDate != rhs.dueDate {
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            }
            let order = lhs.title.localizedStandardCompare(rhs.title)
            return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
        }.prefix(max(0, limit)))
    }
}
