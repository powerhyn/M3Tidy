import AppKit
import SwiftUI

/// 직접 타이핑만 받는 입력칸. 붙여넣기·드래그 앤 드롭·서비스·자동완성·인라인 예측을 막는다.
struct NoPasteTextField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var onSubmit: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NoPasteTextView {
        let view = NoPasteTextView()
        view.delegate = context.coordinator
        view.placeholder = placeholder
        view.string = text
        DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        return view
    }

    func updateNSView(_ view: NoPasteTextView, context: Context) {
        context.coordinator.parent = self
        // 한글 조합 중에는 건드리지 않는다.
        if view.string != text, !view.hasMarkedText() {
            view.string = text
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NoPasteTextField
        init(_ parent: NoPasteTextField) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NoPasteTextView else { return }
            parent.text = view.string
            view.invalidateIntrinsicContentSize()
            view.needsDisplay = true
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit()
                return true
            case #selector(NSResponder.insertTab(_:)):
                textView.window?.selectNextKeyView(nil)
                return true
            case #selector(NSResponder.insertBacktab(_:)):
                textView.window?.selectPreviousKeyView(nil)
                return true
            default:
                return false
            }
        }
    }
}

final class NoPasteTextView: NSTextView {
    var placeholder = ""

    convenience init() {
        self.init(frame: NSRect(x: 0, y: 0, width: 300, height: 36))
        isRichText = false
        importsGraphics = false
        allowsUndo = true
        isEditable = true
        isSelectable = true
        font = .systemFont(ofSize: 17)
        textContainerInset = NSSize(width: 10, height: 11)
        textContainer?.widthTracksTextView = true
        isHorizontallyResizable = false
        isVerticallyResizable = true
        drawsBackground = true
        backgroundColor = Theme.nsCard
        insertionPointColor = Theme.nsAccent
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.borderWidth = 1.5
        updateBorder()

        isAutomaticTextCompletionEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isGrammarCheckingEnabled = false
        inlinePredictionType = .no
        if #available(macOS 15.0, *) {
            writingToolsBehavior = .none
        }
        unregisterDraggedTypes()
    }

    // MARK: 붙여넣기·드래그 차단

    override func paste(_ sender: Any?) { NSSound.beep() }
    override func pasteAsPlainText(_ sender: Any?) { NSSound.beep() }
    override func pasteAsRichText(_ sender: Any?) { NSSound.beep() }
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [] }
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [] }
    override func readSelection(from pboard: NSPasteboard) -> Bool { false }
    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool { false }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { [] }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { false }
    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?, returnType: NSPasteboard.PasteboardType?) -> Any? { nil }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(paste(_:)), #selector(pasteAsPlainText(_:)), #selector(pasteAsRichText(_:)):
            return false
        default:
            return super.validateUserInterfaceItem(item)
        }
    }

    // MARK: 테두리 (포커스되면 강조색)

    private var isFocused = false

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { isFocused = true; updateBorder() }
        return ok
    }

    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok { isFocused = false; updateBorder() }
        return ok
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    private func updateBorder() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = (isFocused ? Theme.nsAccent.withAlphaComponent(0.7) : Theme.nsLine).cgColor
        }
    }

    // MARK: 크기와 안내 문구

    override var intrinsicContentSize: NSSize {
        guard let container = textContainer, let manager = layoutManager else { return super.intrinsicContentSize }
        manager.ensureLayout(for: container)
        let used = manager.usedRect(for: container).height
        let line = (font?.boundingRectForFont.height ?? 22)
        return NSSize(width: NSView.noIntrinsicMetric, height: max(used, line) + textContainerInset.height * 2)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !hasMarkedText() else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font ?? .systemFont(ofSize: 18),
            .foregroundColor: NSColor.placeholderTextColor,
        ]
        let origin = NSPoint(x: textContainerInset.width + (textContainer?.lineFragmentPadding ?? 5), y: textContainerInset.height)
        (placeholder as NSString).draw(at: origin, withAttributes: attributes)
    }
}
