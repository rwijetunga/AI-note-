import Foundation
import EventKit

/// Pushes action items into Apple Reminders (syncs to iPhone, Mac and Apple Watch via iCloud).
enum RemindersExporter {
    static func add(_ items: [ActionItem], meetingTitle: String) async throws -> Int {
        let store = EKEventStore()
        let granted = try await store.requestFullAccessToReminders()
        guard granted else {
            throw APIError.other("Reminders access is off. Turn it on in Settings > Privacy & Security > Reminders.")
        }
        guard let list = store.defaultCalendarForNewReminders() else {
            throw APIError.other("No default Reminders list found. Open the Reminders app once and try again.")
        }

        for item in items {
            let reminder = EKReminder(eventStore: store)
            reminder.calendar = list
            reminder.title = item.task
            var notes = "From meeting: \(meetingTitle)"
            if !item.owner.isEmpty { notes += "\nOwner: \(item.owner)" }
            if !item.sourceQuote.isEmpty { notes += "\nSaid: \"\(item.sourceQuote)\"" }
            reminder.notes = notes
            if let due = item.dueDateValue {
                reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day], from: due)
            }
            switch item.priority {
            case "high": reminder.priority = 1
            case "medium": reminder.priority = 5
            default: reminder.priority = 9
            }
            try store.save(reminder, commit: false)
        }
        try store.commit()
        return items.count
    }
}
