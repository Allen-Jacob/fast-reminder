import AppKit
import Combine
import EventKit
import ServiceManagement
import DateParsing
import CaptureSupport

struct ReminderList: Identifiable {
    let id: String
    let title: String
    let source: String
    let color: NSColor
}

final class AppModel: ObservableObject {
    enum UpcomingState {
        case loading, ready, needsAccess, failed
    }
    @Published private(set) var upcomingReminders: [PendingReminder] = []
    @Published private(set) var upcomingState: UpcomingState = .loading
    private var fetchingUpcoming = false
    @Published var text = ""
    @Published var today = false
    @Published var message: String?
    @Published var saving = false
    @Published var saved = false
    @Published var hotKeyError: String?
    @Published private(set) var lists: [ReminderList] = []
    @Published private(set) var listsLoading = false
    @Published private(set) var listMessage: String?
    @Published private(set) var defaultListTitle: String?
    @Published private(set) var selectedListID: String? {
        didSet { UserDefaults.standard.set(selectedListID, forKey: "selectedListID") }
    }
    @Published var hour: Int { didSet { UserDefaults.standard.set(hour, forKey: "defaultHour") } }
    @Published var minute: Int { didSet { UserDefaults.standard.set(minute, forKey: "defaultMinute") } }
    @Published var use24Hour: Bool { didSet { UserDefaults.standard.set(use24Hour, forKey: "use24Hour") } }
    @Published var sound: Bool { didSet { UserDefaults.standard.set(sound, forKey: "sound") } }
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    private let store = EKEventStore()
    var dismiss: (() -> Void)?
    var settings: (() -> Void)?

    init() {
        let prefs = UserDefaults.standard
        prefs.register(defaults: ["defaultHour": 9, "defaultMinute": 0, "use24Hour": true, "sound": true])
        hour = prefs.integer(forKey: "defaultHour")
        minute = prefs.integer(forKey: "defaultMinute")
        use24Hour = prefs.bool(forKey: "use24Hour")
        sound = prefs.bool(forKey: "sound")
        selectedListID = prefs.string(forKey: "selectedListID")
    }
    var parsed: ParsedReminder {
        parse(now: Date())
    }
    func parse(now: Date) -> ParsedReminder {
        FrenchDateParser().parse(text, now: now, defaultHour: hour, defaultMinute: minute,
                                 fallbackToToday: today)
    }
    var canSave: Bool { !saving && !saved && !parsed.title.isEmpty && parsed.warning == nil }
    var destinationLabel: String {
        if let selectedListID {
            return lists.first(where: { $0.id == selectedListID })?.title
                ?? UserDefaults.standard.string(forKey: "selectedListTitle") ?? "Liste choisie"
        }
        return defaultListTitle ?? "Liste par défaut"
    }
    func selectList(_ list: ReminderList?) {
        guard !saving else { return }
        selectedListID = list?.id
        UserDefaults.standard.set(list?.title, forKey: "selectedListTitle")
        listMessage = nil
    }
    func loadLists(requestAccess: Bool = true) async {
        guard !listsLoading else { return }
        listsLoading = true
        listMessage = nil
        defer { listsLoading = false }
        do {
            let status = EKEventStore.authorizationStatus(for: .reminder)
            if status == .notDetermined, requestAccess {
                guard try await store.requestFullAccessToReminders() else {
                    listMessage = "Autorise l’accès à Rappels pour afficher tes listes."
                    return
                }
            }
            guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
                if requestAccess {
                    listMessage = "Autorise Fast Reminder dans Réglages Système → Confidentialité et sécurité → Rappels."
                }
                return
            }
            lists = store.calendars(for: .reminder)
                .filter(\.allowsContentModifications)
                .map { ReminderList(id: $0.calendarIdentifier, title: $0.title,
                                    source: $0.source.title, color: NSColor(cgColor: $0.cgColor) ?? .systemBlue) }
                .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            defaultListTitle = store.defaultCalendarForNewReminders()?.title
            if let selectedListID, !lists.contains(where: { $0.id == selectedListID }) {
                listMessage = "La liste choisie n’est plus disponible. Choisis une autre liste."
            } else if lists.isEmpty {
                listMessage = "Aucune liste modifiable. Crée une liste dans Rappels, puis actualise."
            }
        } catch {
            listMessage = "Impossible de charger les listes : \(error.localizedDescription)"
        }
    }
    func timeLabel(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_CA")
        f.dateFormat = use24Hour ? "HH:mm" : "h:mm a"
        return f.string(from: date)
    }
    func loadUpcomingReminders(requestAccess: Bool = false) async {
        guard !fetchingUpcoming else { return }
        fetchingUpcoming = true
        defer { fetchingUpcoming = false }
        if requestAccess, EKEventStore.authorizationStatus(for: .reminder) == .notDetermined {
            do { _ = try await store.requestFullAccessToReminders() }
            catch { upcomingState = .failed; return }
        }
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            upcomingReminders = []
            upcomingState = .needsAccess
            return
        }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        let reminders: [PendingReminder]? = await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                // Only value snapshots cross back from EventKit’s callback.
                let snapshots = reminders?.map { reminder in
                    let components = reminder.dueDateComponents
                    var calendar = components?.calendar ?? Calendar.current
                    if let zone = components?.timeZone { calendar.timeZone = zone }
                    return PendingReminder(id: reminder.calendarItemIdentifier,
                                           title: reminder.title ?? "Sans titre",
                                           list: reminder.calendar.title,
                                           dueDate: components.flatMap { calendar.date(from: $0) },
                                           isAllDay: components?.hour == nil)
                }
                continuation.resume(returning: snapshots)
            }
        }
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            upcomingReminders = []
            upcomingState = .needsAccess
            return
        }
        guard let reminders else { upcomingState = .failed; return }
        upcomingReminders = PendingReminder.next(reminders)
        upcomingState = .ready
    }
    func dateLabel(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_CA")
        f.dateFormat = "EEE d MMM"
        return f.string(from: date).capitalized
    }
    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            launchAtLogin = SMAppService.mainApp.status == .enabled
            if SMAppService.mainApp.status == .requiresApproval {
                message = "Autorise le démarrage dans Réglages Système → Général → Ouverture et extensions."
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch { message = "Démarrage automatique : \(error.localizedDescription)" }
    }
    func save() {
        guard canSave else { return }
        let draft = parsed
        let destinationID = selectedListID
        saving = true; message = nil
        Task {
            defer { saving = false }
            do {
                let granted = try await store.requestFullAccessToReminders()
                guard granted else {
                    message = "Autorise l’accès dans Réglages Système → Confidentialité et sécurité → Rappels."
                    return
                }
                let destination = destinationID.flatMap { store.calendar(withIdentifier: $0) }
                    ?? (destinationID == nil ? store.defaultCalendarForNewReminders() : nil)
                guard let list = destination, list.allowedEntityTypes.contains(.reminder), list.allowsContentModifications else {
                    message = "Cette liste n’est plus disponible. Clique sur la cloche pour en choisir une autre."
                    return
                }
                let reminder = EKReminder(eventStore: store)
                reminder.title = draft.title
                reminder.calendar = list
                if let due = draft.dueDate {
                    let fields: Set<Calendar.Component> = draft.isAllDay
                        ? [.year, .month, .day] : [.year, .month, .day, .hour, .minute]
                    var components = Calendar.current.dateComponents(fields, from: due)
                    components.timeZone = .current
                    reminder.dueDateComponents = components
                    if !draft.isAllDay { reminder.addAlarm(EKAlarm(absoluteDate: due)) }
                }
                try store.save(reminder, commit: true)
                saved = true
                message = "Ajouté à « \(list.title) »"
                if sound { NSSound(named: "Pop")?.play() }
                try? await Task.sleep(for: .milliseconds(900))
                text = ""; today = false; saved = false; message = nil
                dismiss?()
            } catch { message = "Le rappel n’a pas été enregistré : \(error.localizedDescription)" }
        }
    }
}
