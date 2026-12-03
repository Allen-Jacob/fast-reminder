import AppKit
import SwiftUI

/// Takes keyboard focus when the window is ready, independently of SwiftUI's focus cache.
final class AutofocusTextField: NSTextField {
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 32)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard let window else { return }
        window.initialFirstResponder = self
        for name in [NSWindow.didBecomeKeyNotification, NSApplication.didBecomeActiveNotification, .captureShown] {
            NotificationCenter.default.addObserver(self, selector: #selector(focusWhenReady), name: name, object: nil)
        }
        focusWhenReady()
    }

    @objc func focusWhenReady() {
        guard let window, window.isKeyWindow, isEnabled else { return }
        if let editor = currentEditor(), window.firstResponder === editor { return }
        guard window.makeFirstResponder(self) else { return }
        selectText(nil)
        // Resume at the end of a retained draft instead of selecting and overwriting it.
        (currentEditor() as? NSTextView)?.setSelectedRange(NSRange(location: stringValue.utf16.count, length: 0))
    }
}

struct QuickEntryField: NSViewRepresentable {
    @Binding var text: String
    var enabled: Bool
    var submit: () -> Void
    var cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> AutofocusTextField {
        let field = AutofocusTextField()
        field.isBezeled = false
        field.isEditable = true
        field.isSelectable = true
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 25, weight: .medium)
        field.textColor = .labelColor
        field.placeholderString = "Qu’as-tu à faire ?"
        field.setAccessibilityLabel("Texte du rappel, date et heure")
        field.maximumNumberOfLines = 1
        field.cell?.usesSingleLineMode = true
        field.delegate = context.coordinator
        field.stringValue = text
        field.isEnabled = enabled
        return field
    }

    func updateNSView(_ field: AutofocusTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        let wasEnabled = field.isEnabled
        field.isEnabled = enabled
        if enabled && !wasEnabled { field.focusWhenReady() }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: QuickEntryField
        init(_ parent: QuickEntryField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.submit()
                return true
            }
            if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                parent.cancel()
                return true
            }
            return false
        }
    }
}
