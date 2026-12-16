import AppKit
import SwiftUI

/// Takes keyboard focus when the window is ready, independently of SwiftUI's focus cache.
final class AutofocusTextView: NSTextView {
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
        guard let window, window.isKeyWindow, isEditable else { return }
        if window.firstResponder === self { return }
        guard window.makeFirstResponder(self) else { return }
        // Resume at the end of a retained draft instead of selecting and overwriting it.
        setSelectedRange(NSRange(location: string.utf16.count, length: 0))
        scrollRangeToVisible(selectedRange())
    }
}

struct QuickEntryField: NSViewRepresentable {
    @Binding var text: String
    var enabled: Bool
    var submit: () -> Void
    var cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        let field = AutofocusTextView(frame: NSRect(x: 0, y: 0, width: 560, height: 32))
        field.isRichText = false
        field.importsGraphics = false
        field.allowsUndo = true
        field.isEditable = enabled
        field.isSelectable = true
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 25, weight: .medium)
        field.textColor = .labelColor
        field.textContainerInset = .zero
        field.textContainer?.lineFragmentPadding = 0
        field.textContainer?.widthTracksTextView = true
        field.textContainer?.containerSize = NSSize(width: 560, height: CGFloat.greatestFiniteMagnitude)
        field.isHorizontallyResizable = false
        field.isVerticallyResizable = true
        field.autoresizingMask = [.width]
        field.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        field.setAccessibilityLabel("Texte du rappel, date et heure")
        field.setAccessibilityHelp("Entrée pour créer le rappel. Majuscule + Entrée pour insérer un saut de ligne.")
        field.delegate = context.coordinator
        field.string = text
        scroll.documentView = field
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let field = scroll.documentView as? AutofocusTextView else { return }
        if field.string != text { field.string = text }
        let wasEnabled = field.isEditable
        field.isEditable = enabled
        if enabled && !wasEnabled { field.focusWhenReady() }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView scroll: NSScrollView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0,
              let field = scroll.documentView as? NSTextView,
              let container = field.textContainer, let layout = field.layoutManager else { return nil }
        container.containerSize = NSSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        // Include the empty line after a trailing newline, so the caret stays visible.
        let height = max(layout.usedRect(for: container).maxY, layout.extraLineFragmentRect.maxY)
        return CGSize(width: width, height: min(188, max(32, ceil(height))))
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: QuickEntryField
        init(_ parent: QuickEntryField) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextView else { return }
            parent.text = field.string
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertLineBreak(_:)) {
                textView.insertText("\n", replacementRange: textView.selectedRange())
                return true
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                // Let the native editor handle composition before submitting.
                if textView.hasMarkedText() { return false }
                if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
                    textView.insertText("\n", replacementRange: textView.selectedRange())
                } else if parent.enabled {
                    parent.submit()
                }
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
