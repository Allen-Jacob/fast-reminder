import SwiftUI
import DateParsing
import Combine
import EventKit
import CaptureSupport

private let ink = Color.primary
private let accent = Color(red: 0.24, green: 0.32, blue: 0.94)

struct UpcomingRemindersView: View {
    @ObservedObject var model: AppModel
    var requestAccess: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("À faire").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("Toutes les listes").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            if model.upcomingState == .ready, !model.upcomingReminders.isEmpty {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    VStack(spacing: 8) {
                        ForEach(model.upcomingReminders) { reminder in
                            reminderRow(reminder, now: context.date)
                        }
                    }
                }
            } else {
                VStack(spacing: 8) {
                    switch model.upcomingState {
                    case .loading:
                        ProgressView().controlSize(.small)
                        Text("Chargement des tâches…")
                    case .needsAccess:
                        Image(systemName: "lock").font(.system(size: 20))
                        Text("Autorise l’accès à Rappels pour voir tes tâches.")
                        Button(EKEventStore.authorizationStatus(for: .reminder) == .notDetermined
                               ? "Afficher mes tâches" : "Ouvrir les réglages", action: requestAccess)
                            .buttonStyle(.bordered)
                    case .failed:
                        Image(systemName: "exclamationmark.circle").font(.system(size: 20))
                        Text("Impossible de charger les tâches.")
                        Button("Réessayer", action: requestAccess).buttonStyle(.bordered)
                    case .ready:
                        Image(systemName: "checkmark.circle").font(.system(size: 22)).foregroundStyle(accent)
                        Text("Tout est à jour !")
                        Text("Aucune tâche à faire.").foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .frame(width: 330, height: 214, alignment: .topLeading)
    }

    private func reminderRow(_ reminder: PendingReminder, now: Date) -> some View {
        let overdue = reminder.dueDate.map {
            reminder.isAllDay ? $0 < Calendar.current.startOfDay(for: now) : $0 < now
        } ?? false
        return HStack(alignment: .top, spacing: 9) {
            Image(systemName: overdue ? "clock.badge.exclamationmark" : "circle")
                .foregroundStyle(overdue ? Color.orange : .secondary)
                .font(.system(size: 13)).frame(width: 18).padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(reminder.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text("\(dueLabel(reminder, now: now)) · \(reminder.list)")
                    .font(.system(size: 10)).foregroundStyle(overdue ? Color.orange : .secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 44, alignment: .top)
        .help("\(reminder.title)\n\(dueLabel(reminder, now: now)) · \(reminder.list)")
        .accessibilityElement(children: .combine)
    }

    private func dueLabel(_ reminder: PendingReminder, now: Date) -> String {
        guard let due = reminder.dueDate else { return "Sans date" }
        let calendar = Calendar.current
        let day: String
        if calendar.isDate(due, inSameDayAs: now) { day = "Aujourd’hui" }
        else if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
                calendar.isDate(due, inSameDayAs: tomorrow) { day = "Demain" }
        else { day = model.dateLabel(due) }
        let label = reminder.isAllDay ? day : "\(day), \(model.timeLabel(due))"
        let overdue = reminder.isAllDay ? due < calendar.startOfDay(for: now) : due < now
        return overdue ? "En retard · \(label)" : label
    }
}

final class PassthroughGlassView: NSVisualEffectView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

struct DesktopGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> PassthroughGlassView {
        let view = PassthroughGlassView()
        view.blendingMode = .behindWindow
        view.material = .popover
        view.state = .active
        return view
    }
    func updateNSView(_ view: PassthroughGlassView, context: Context) {}
}

struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .background(DesktopGlass().allowsHitTesting(false))
            .clipShape(RoundedRectangle(cornerRadius: 23))
            .overlay(RoundedRectangle(cornerRadius: 23).stroke(.white.opacity(0.25), lineWidth: 1))
            .foregroundStyle(ink)
    }
}

struct CaptureView: View {
    @ObservedObject var model: AppModel
    @State private var now = Date()
    @State private var showingLists = false
    private let clock = Timer.publish(every: 15, on: .main, in: .common).autoconnect()
    var body: some View {
        let parsed = model.parse(now: now)
        GlassCard {
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 15) {
                    Button { showingLists.toggle() } label: {
                        Image(systemName: model.saved ? "checkmark.circle" : "bell")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(accent)
                            .frame(width: 26, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(model.saving || model.saved)
                    .help("Choisir la liste · \(model.destinationLabel)")
                    .accessibilityLabel("Choisir la liste de rappels")
                    .popover(isPresented: $showingLists, arrowEdge: .bottom) {
                        ListChooser(model: model) { showingLists = false }
                    }
                    QuickEntryField(text: $model.text, enabled: !model.saving && !model.saved,
                                    submit: { model.save() },
                                    cancel: { if !model.saving { model.dismiss?() } })
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .topLeading) {
                            if model.text.isEmpty {
                                Text("Qu’as-tu à faire ?")
                                    .font(.system(size: 25, weight: .medium))
                                    .foregroundStyle(.tertiary)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                        }
                        .help("Entrée pour créer · ⇧ Entrée pour un saut de ligne")
                }
                .padding(.horizontal, 25).padding(.vertical, 23)
                Rectangle().fill(ink.opacity(0.08)).frame(height: 1)
                HStack(spacing: 9) {
                    if let due = parsed.dueDate, !parsed.isAllDay {
                        pill(model.timeLabel(due), icon: "clock")
                        pill(model.dateLabel(due), icon: "calendar")
                    } else {
                        Button {
                            model.today.toggle()
                            now = Date()
                            NotificationCenter.default.post(name: .captureShown, object: nil)
                        } label: {
                            Label("Aujourd’hui", systemImage: model.today ? "checkmark.circle.fill" : "calendar.badge.plus")
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(model.today ? accent.opacity(0.12) : ink.opacity(0.06), in: Capsule())
                                .foregroundStyle(model.today ? accent : ink.opacity(0.65))
                        }
                        .buttonStyle(.plain).disabled(model.saving || model.saved)
                        .keyboardShortcut("t", modifiers: .command)
                        .help(model.today ? "Retirer la date · ⌘ T" : "Prévoir pour aujourd’hui, sans heure · ⌘ T")
                        .accessibilityValue(model.today ? "Sélectionné, sans heure" : "Non sélectionné, sans date")
                    }
                    Text(model.destinationLabel).font(.system(size: 11)).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle).frame(maxWidth: 130, alignment: .leading)
                        .help("Liste de destination : \(model.destinationLabel)")
                    Spacer(minLength: 4)
                    Button { model.settings?() } label: { Image(systemName: "gearshape").font(.system(size: 14)) }
                        .buttonStyle(.plain).help("Réglages").accessibilityLabel("Réglages")
                    Button { model.save() } label: {
                        HStack(spacing: 10) {
                            Text(model.saving ? "Enregistrement…" : model.saved ? "Ajouté" : "Créer le rappel")
                            Image(systemName: model.saved ? "checkmark" : "return")
                                .frame(width: 25, height: 25).background(ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                        }.font(.system(size: 13))
                    }.buttonStyle(.plain).disabled(!model.canSave)
                        .opacity(model.canSave || model.saved ? 1 : 0.45)
                }.padding(.horizontal, 23).frame(height: 57)
                if let notice = model.message ?? parsed.warning {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: model.saved ? "checkmark.circle.fill" : "info.circle")
                        Text(notice).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }.font(.system(size: 12)).padding(.horizontal, 25).padding(.bottom, 16)
                        .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(width: 660).padding(1)
        .task { await model.loadLists(requestAccess: false) }
        .onChange(of: showingLists) { _, visible in
            if !visible { NotificationCenter.default.post(name: .captureShown, object: nil) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .captureShown)) { _ in now = Date() }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            Task { await model.loadLists(requestAccess: false) }
        }
        .onReceive(clock) { now = $0 }
        .onExitCommand { if !model.saving { model.dismiss?() } }
    }
    private func pill(_ label: String, icon: String) -> some View {
        Label(label, systemImage: icon).font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(ink.opacity(0.06), in: Capsule())
    }
}

struct ListChooser: View {
    @ObservedObject var model: AppModel
    var close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Liste").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                Spacer()
                Button { Task { await model.loadLists() } } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 10))
                        .frame(width: 22, height: 22).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(model.listsLoading)
                    .foregroundStyle(.secondary).accessibilityLabel("Actualiser les listes")
            }.padding(.leading, 6)
            if model.listsLoading {
                HStack { ProgressView().controlSize(.small); Text("Chargement des listes…").font(.system(size: 12)) }
            }
            if let message = model.listMessage {
                Text(message).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !model.lists.isEmpty {
                ScrollView {
                    VStack(spacing: 1) {
                        listRow(title: "Par défaut", subtitle: model.defaultListTitle ?? "Rappels d’Apple",
                                color: .secondary, selected: model.selectedListID == nil) {
                            model.selectList(nil); close()
                        }
                        Divider().padding(.vertical, 3).padding(.horizontal, 6)
                        ForEach(model.lists) { list in
                            listRow(title: list.title,
                                    subtitle: model.lists.filter { $0.title == list.title }.count > 1 ? list.source : nil,
                                    color: Color(nsColor: list.color),
                                    selected: model.selectedListID == list.id) {
                                model.selectList(list); close()
                            }
                        }
                    }
                }.frame(height: min(CGFloat(model.lists.count) * 30 + 50, 240))
            }
        }.padding(8).frame(width: 220)
            .task { await model.loadLists() }
    }
    private func listRow(title: String, subtitle: String?, color: Color, selected: Bool,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 6, height: 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 12)).lineLimit(2)
                    if let subtitle {
                        Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(accent).opacity(selected ? 1 : 0)
            }.padding(.horizontal, 7).padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 29, alignment: .leading)
                .contentShape(Rectangle())
                .background(selected ? accent.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain)
            .accessibilityLabel("\(title)\(subtitle.map { ", " + $0 } ?? "")\(selected ? ", sélectionnée" : "")")
    }
}

struct PreferencesView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Image(systemName: "bell").foregroundStyle(accent)
                    Text("Fast Reminder").font(.system(size: 20, weight: .semibold))
                    Spacer()
                    Button { NSApp.keyWindow?.close() } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .medium))
                            .padding(7).background(ink.opacity(0.06), in: Circle())
                    }.buttonStyle(.plain).accessibilityLabel("Fermer les réglages")
                }.padding(.top, 4)
                VStack(spacing: 1) {
                    row("Raccourci clavier") { Text("⌥ Espace").padding(.horizontal, 12).padding(.vertical, 6).background(ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 8)) }
                    row("Heure par défaut") {
                        HStack(spacing: 2) {
                            Picker("Heure", selection: $model.hour) { ForEach(0..<24) { Text(String(format: "%02d", $0)).tag($0) } }.labelsHidden().frame(width: 64)
                            Text(":")
                            Picker("Minute", selection: $model.minute) { ForEach(0..<60) { Text(String(format: "%02d", $0)).tag($0) } }.labelsHidden().frame(width: 64)
                        }
                    }
                    row("Format de l’heure") {
                        Picker("Format de l’heure", selection: $model.use24Hour) { Text("24 h").tag(true); Text("12 h").tag(false) }.labelsHidden().frame(width: 90)
                    }
                    row("Langue de détection") { Text("Français").foregroundStyle(ink.opacity(0.6)) }
                }.clipShape(RoundedRectangle(cornerRadius: 15))
                VStack(spacing: 1) {
                    row("Son à l’ajout") { Toggle("Son à l’ajout", isOn: $model.sound).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(accent) }
                    row("Lancer au démarrage") {
                        Toggle("Lancer au démarrage", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                            .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(accent)
                    }
                }.clipShape(RoundedRectangle(cornerRadius: 15))
                Text("Clique sur la cloche de la fenêtre de saisie pour choisir la liste de destination. Les notifications sont gérées par Rappels.")
                    .font(.system(size: 12)).foregroundStyle(ink.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
                if let error = model.hotKeyError { Text(error).font(.system(size: 12)).foregroundStyle(.red) }
                if let message = model.message { Text(message).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true) }
                HStack {
                    Text("Tout se passe sur ton Mac.").font(.system(size: 11)).foregroundStyle(ink.opacity(0.5))
                    Spacer()
                    Button("Ouvrir Rappels") { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Reminders.app")) }
                        .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(accent)
                }
            }.padding(23)
        }.frame(width: 460).padding(1)
            .onExitCommand { NSApp.keyWindow?.close() }
    }
    private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack { Text(label); Spacer(); content() }.font(.system(size: 13))
            .padding(.horizontal, 17).frame(height: 49).background(ink.opacity(0.04))
    }
}

extension Notification.Name { static let captureShown = Notification.Name("captureShown") }
