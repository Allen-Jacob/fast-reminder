import AppKit
import SwiftUI
import Carbon
import os
import QuartzCore
import CaptureSupport
import EventKit
import Combine

final class CapturePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let model = AppModel()
    private var statusItem: NSStatusItem?
    private var panel: CapturePanel?
    private var preferences: NSWindow?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var previousApp: NSRunningApplication?
    private var captureIsPresented = false
    private var captureTransition = 0
    private var captureRestingOrigin: NSPoint?
    private var draftLifetime = DraftLifetime()
    private var reminderChanges: AnyCancellable?
    private let logger = Logger(subsystem: "local.jacob.remindmefaster", category: "Shortcut")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        model.dismiss = { [weak self] in self?.dismissCapture() }
        model.settings = { [weak self] in self?.showPreferences() }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "bell.badge", accessibilityDescription: "Fast Reminder")
        item.button?.toolTip = "Fast Reminder · Nouveau rappel avec ⌥ Espace"
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu; statusItem = item
        reminderChanges = NotificationCenter.default.publisher(for: .EKEventStoreChanged)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in await self?.model.loadUpcomingReminders() }
            }
        Task { await model.loadUpcomingReminders() }
        configureMenu()
        registerShortcut()
        showCapture()
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === statusItem?.menu {
            buildStatusMenu(menu)
            // Refresh silently; opening the menu alone never requests permission.
            Task {
                await model.loadLists(requestAccess: false)
                await model.loadUpcomingReminders()
            }
        } else {
            buildDestinationMenu(menu)
        }
    }
    private func buildStatusMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(.sectionHeader(title: "Fast Reminder"))
        let capture = menuEntry("Nouveau rappel", action: #selector(showCapture), symbol: "square.and.pencil")
        capture.keyEquivalent = " "
        capture.keyEquivalentModifierMask = [.option]
        menu.addItem(capture)
        let today = menuEntry("Rappel pour aujourd’hui", action: #selector(showTodayCapture), symbol: "calendar")
        today.isEnabled = !model.saving && !model.saved
        today.toolTip = "Ouvre la saisie avec Aujourd’hui sélectionné, sans heure. Une date écrite reste prioritaire."
        menu.addItem(today)
        menu.addItem(.separator())
        let upcoming = NSMenuItem()
        let preview = NSHostingView(rootView: UpcomingRemindersView(model: model) { [weak self] in
            self?.statusItem?.menu?.cancelTracking()
            let status = EKEventStore.authorizationStatus(for: .reminder)
            if status == .denied || status == .restricted {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                    NSWorkspace.shared.open(url)
                }
                return
            }
            Task { @MainActor [weak self] in await self?.model.loadUpcomingReminders(requestAccess: true) }
        })
        preview.frame = NSRect(x: 0, y: 0, width: 330, height: 214)
        upcoming.view = preview
        menu.addItem(upcoming)
        menu.addItem(.separator())
        let destination = NSMenuItem(title: "Liste : \(model.destinationLabel)", action: nil, keyEquivalent: "")
        destination.image = NSImage(systemSymbolName: "list.bullet", accessibilityDescription: nil)
        let lists = NSMenu(title: "Liste de destination")
        lists.autoenablesItems = false
        lists.delegate = self
        destination.submenu = lists
        destination.isEnabled = !model.saving && !model.saved
        menu.addItem(destination)
        menu.addItem(menuEntry("Ouvrir Rappels", action: #selector(openReminders), symbol: "arrow.up.forward.app"))
        menu.addItem(.separator())
        let settings = menuEntry("Réglages…", action: #selector(showPreferences), symbol: "gearshape")
        settings.keyEquivalent = ","
        menu.addItem(settings)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quitter Fast Reminder", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }
    private func buildDestinationMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        let defaultTitle = model.defaultListTitle.map { "Par défaut (\($0))" } ?? "Liste par défaut"
        let defaultItem = menuEntry(defaultTitle, action: #selector(selectDestination(_:)))
        defaultItem.state = model.selectedListID == nil ? .on : .off
        menu.addItem(defaultItem)
        if !model.lists.isEmpty {
            menu.addItem(.separator())
            for list in model.lists {
                let duplicate = model.lists.filter { $0.title == list.title }.count > 1
                let entry = menuEntry(duplicate ? "\(list.title) — \(list.source)" : list.title,
                                      action: #selector(selectDestination(_:)))
                entry.representedObject = list.id
                entry.state = model.selectedListID == list.id ? .on : .off
                menu.addItem(entry)
            }
        }
        menu.addItem(.separator())
        if let message = model.listMessage {
            let notice = NSMenuItem(title: message, action: nil, keyEquivalent: "")
            notice.isEnabled = false
            menu.addItem(notice)
        }
        let refresh = menuEntry(model.listsLoading ? "Chargement des listes…" : "Actualiser les listes…",
                                action: #selector(refreshDestinationLists), symbol: "arrow.clockwise")
        refresh.isEnabled = !model.listsLoading
        menu.addItem(refresh)
    }
    private func menuEntry(_ title: String, action: Selector, symbol: String? = nil) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        if let symbol { entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return entry
    }
    @objc private func showTodayCapture() {
        guard !model.saving && !model.saved else { return }
        showCapture()
        // Apply after reopening, which may clear an expired draft.
        model.today = true
    }
    @objc private func selectDestination(_ sender: NSMenuItem) {
        guard !model.saving && !model.saved else { return }
        if let id = sender.representedObject as? String {
            guard let list = model.lists.first(where: { $0.id == id }) else { return }
            model.selectList(list)
        } else {
            model.selectList(nil)
        }
    }
    @objc private func refreshDestinationLists() {
        Task { await model.loadLists() }
    }
    @objc private func openReminders() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Reminders.app"))
    }
    private func configureMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle: "Quitter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Édition"); editItem.submenu = edit
        for (title, selector, key) in [("Annuler", "undo:", "z"), ("Couper", "cut:", "x"),
                                       ("Copier", "copy:", "c"), ("Coller", "paste:", "v"),
                                       ("Tout sélectionner", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: Selector(selector), keyEquivalent: key)
        }
        NSApp.mainMenu = main
    }
    private func dismissCapture(restorePreviousApp: Bool = true) {
        guard captureIsPresented, let panel else { return }
        captureIsPresented = false
        draftLifetime.dismiss()
        captureTransition += 1
        let transition = captureTransition
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.125 : 0.14
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
            panel.animator().alphaValue = 0
            if let origin = captureRestingOrigin {
                // Retarget an interrupted entrance so rapid toggles never drift.
                panel.animator().setFrame(NSRect(origin: origin, size: panel.frame.size), display: true)
            }
        } completionHandler: { [weak self, weak panel] in
            MainActor.assumeIsolated {
                guard let self, let panel, self.captureTransition == transition,
                      !self.captureIsPresented else { return }
                panel.orderOut(nil)
                panel.alphaValue = 1
                self.captureRestingOrigin = nil
            }
        }
        if restorePreviousApp, preferences?.isVisible != true { previousApp?.activate() }
    }
    private func registerShortcut() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let context, let event else { return OSStatus(eventNotHandledErr) }
            var received = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                          EventParamType(typeEventHotKeyID), nil,
                                          MemoryLayout<EventHotKeyID>.size, nil, &received)
            guard status == noErr, received.signature == 0x524D4652, received.id == 1 else {
                return OSStatus(eventNotHandledErr)
            }
            MainActor.assumeIsolated {
                let delegate = Unmanaged<AppDelegate>.fromOpaque(context).takeUnretainedValue()
                delegate.logger.notice("Global shortcut received")
                delegate.toggleCapture()
            }
            return noErr
        }, 1, &event, context, &handler)
        let id = EventHotKeyID(signature: 0x524D4652, id: 1)
        let registered = RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), id, GetApplicationEventTarget(), 0, &hotKey)
        logger.notice("Shortcut registration: handler=\(installed), key=\(registered)")
        if installed != noErr || registered != noErr {
            model.hotKeyError = "⌥ Espace est indisponible. Libère ce raccourci dans les autres apps. Tu peux toujours utiliser l’icône de cloche."
            showPreferences()
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showCapture()
        return true
    }
    func applicationDidResignActive(_ notification: Notification) {
        // A click outside dismisses quick entry without quitting or losing the draft.
        // Keep the panel available while macOS asks permission during a save.
        if !model.saving { dismissCapture(restorePreviousApp: false) }
    }
    private func toggleCapture() {
        if captureIsPresented, panel?.isKeyWindow == true, !model.saving { dismissCapture() }
        else { showCapture() }
    }
    @objc func showCapture() {
        let isOpening = !captureIsPresented
        if isOpening, draftLifetime.reopen(), !model.saving {
            model.text = ""
            model.today = false
            model.message = nil
        }
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = front
        }
        if panel == nil {
            let window = CapturePanel(contentRect: NSRect(x: 0, y: 0, width: 662, height: 150),
                                      styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = NSHostingView(rootView: CaptureView(model: model))
            window.isOpaque = false; window.backgroundColor = .clear
            window.hasShadow = true; window.level = .floating
            window.isFloatingPanel = true; window.hidesOnDeactivate = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.animationBehavior = .none
            window.title = "Nouveau rappel"
            panel = window
        }
        if panel?.isVisible != true,
           let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main {
            let rect = screen.visibleFrame
            panel?.setFrameOrigin(NSPoint(x: rect.midX - 331, y: rect.midY + rect.height * 0.15))
        }
        captureIsPresented = true
        captureTransition += 1 // Invalidates any pending exit completion when reopening quickly.
        let transition = captureTransition
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if isOpening, let panel {
            captureRestingOrigin = captureRestingOrigin ?? panel.frame.origin
        }
        panel?.ignoresMouseEvents = false
        if panel?.isVisible != true {
            panel?.alphaValue = 0
            if !reduceMotion, let origin = captureRestingOrigin {
                // Move the native window as a whole, including glass and shadow.
                panel?.setFrameOrigin(NSPoint(x: origin.x, y: origin.y - 20))
            }
            // Prepare the glass and text before making the first frame visible.
            panel?.contentView?.layoutSubtreeIfNeeded()
            panel?.displayIfNeeded()
        }
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
        if isOpening, let panel {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = reduceMotion ? 0.125 : 0.28
                // A gentler initial rise avoids the previous near-instant flash.
                context.timingFunction = reduceMotion
                    ? CAMediaTimingFunction(name: .linear)
                    : CAMediaTimingFunction(controlPoints: 0.32, 0.72, 0, 1)
                panel.animator().alphaValue = 1
                if let origin = captureRestingOrigin {
                    panel.animator().setFrame(NSRect(origin: origin, size: panel.frame.size), display: true)
                }
            } completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.captureTransition == transition,
                          self.captureIsPresented else { return }
                    self.captureRestingOrigin = nil
                }
            }
        }
        NotificationCenter.default.post(name: .captureShown, object: nil)
    }
    @objc func showPreferences() {
        dismissCapture(restorePreviousApp: false)
        if preferences == nil {
            let window = CapturePanel(contentRect: NSRect(x: 0, y: 0, width: 462, height: 480),
                                  styleMask: [.borderless], backing: .buffered, defer: false)
            window.title = "Réglages · Fast Reminder"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isOpaque = false; window.backgroundColor = .clear
            window.contentView = NSHostingView(rootView: PreferencesView(model: model))
            window.isMovableByWindowBackground = true
            window.hasShadow = true
            window.isReleasedWhenClosed = false
            window.center(); preferences = window
        }
        NSApp.activate(ignoringOtherApps: true)
        preferences?.makeKeyAndOrderFront(nil)
    }
    func applicationWillTerminate(_ notification: Notification) {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
