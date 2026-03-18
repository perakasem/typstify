import AppKit
import SwiftUI

private let editorBgDark  = NSColor(red: 34 / 255,  green: 34 / 255,  blue: 48 / 255,  alpha: 1)
private let editorFgDark  = NSColor(red: 226 / 255, green: 226 / 255, blue: 232 / 255, alpha: 1)
private let editorBgLight = NSColor(red: 250 / 255, green: 250 / 255, blue: 253 / 255, alpha: 1)
private let editorFgLight = NSColor(red: 28 / 255,  green: 28 / 255,  blue: 44 / 255,  alpha: 1)

// Legacy aliases used in makeNSView initial setup
private let editorBg = editorBgDark
private let editorFg = editorFgDark

// MARK: – Typing assistant constants

private let openPairs: [Character: Character] = ["(": ")", "[": "]", "{": "}"]
private let symmetricPairs: Set<Character> = ["$", "\""]
private let closingChars: Set<Character> = [")", "]", "}"]
private let allPairs: [(Character, Character)] = [
    ("(", ")"), ("[", "]"), ("{", "}"), ("$", "$"), ("\"", "\""),
]

// Characters that terminate a symbol word (. is NOT a boundary — allows arrow.r etc.)
private let wordBoundaries: Set<Character> = [
    " ", "\t", "\n", "(", ")", "[", "]", "{", "}", "$",
    "_", "^", ",", ";", "#", "+", "-", "*", "/", "=",
    "<", ">", "!", "&", "|", "@", "\"",
]

// MARK: – Text view

class TypestTextView: NSTextView {

    let completionManager = CompletionManager()
    var placeholder: String = ""

    // MARK: Placeholder

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeholder.isEmpty else { return }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: self.font ?? NSFont.monospacedSystemFont(ofSize: 13.5, weight: .regular),
            .foregroundColor: NSColor(white: 0.32, alpha: 1),
        ]
        let x = textContainerInset.width + (textContainer?.lineFragmentPadding ?? 5)
        NSAttributedString(string: placeholder, attributes: attrs)
            .draw(at: CGPoint(x: x, y: textContainerInset.height))
    }

    // MARK: Find (⌘F)

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command),
           event.charactersIgnoringModifiers == "f" {
            let item = NSMenuItem()
            item.tag = 1  // NSTextFinder.Action.showFindInterface
            performFindPanelAction(item)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    // MARK: Insert

    override func insertText(_ string: Any, replacementRange: NSRange) {
        guard let str = string as? String, str.count == 1,
            let char = str.first
        else {
            super.insertText(string, replacementRange: replacementRange)
            return
        }

        let sel = selectedRange()
        let nsStr = textStorage?.string as NSString? ?? ("" as NSString)
        let nextChar: Character? =
            sel.location < nsStr.length
            ? Character(UnicodeScalar(nsStr.character(at: sel.location))!)
            : nil

        // Wrap selection in a pair
        if sel.length > 0, let closing = openPairs[char] {
            let selected = nsStr.substring(with: sel)
            super.insertText("\(char)\(selected)\(closing)", replacementRange: replacementRange)
            setSelectedRange(NSRange(location: sel.location + 1, length: sel.length))
            completionManager.dismiss()
            return
        }

        // Skip over closing bracket
        if closingChars.contains(char), nextChar == char {
            setSelectedRange(NSRange(location: sel.location + 1, length: 0))
            return
        }

        // Symmetric pairs
        if symmetricPairs.contains(char) {
            if nextChar == char {
                setSelectedRange(NSRange(location: sel.location + 1, length: 0))
            } else {
                super.insertText("\(char)\(char)", replacementRange: replacementRange)
                setSelectedRange(NSRange(location: sel.location + 1, length: 0))
            }
            completionManager.dismiss()
            return
        }

        // Opening bracket
        if let closing = openPairs[char] {
            super.insertText("\(char)\(closing)", replacementRange: replacementRange)
            setSelectedRange(NSRange(location: sel.location + 1, length: 0))
            completionManager.dismiss()
            return
        }

        super.insertText(string, replacementRange: replacementRange)
        updateCompletion()
    }

    private func updateCompletion() {
        if UserDefaults.standard.object(forKey: "autocompleteEnabled") as? Bool ?? true {
            completionManager.update(for: self)
        } else {
            completionManager.dismiss()
        }
    }

    // MARK: Delete

    override func deleteBackward(_ sender: Any?) {
        let sel = selectedRange()
        guard sel.length == 0, sel.location > 0,
            let nsStr = textStorage?.string as NSString?,
            sel.location < nsStr.length
        else {
            super.deleteBackward(sender)
            updateCompletion()
            return
        }

        let prev = Character(UnicodeScalar(nsStr.character(at: sel.location - 1))!)
        let next = Character(UnicodeScalar(nsStr.character(at: sel.location))!)

        for (open, close) in allPairs where prev == open && next == close {
            let range = NSRange(location: sel.location - 1, length: 2)
            if shouldChangeText(in: range, replacementString: "") {
                textStorage!.replaceCharacters(in: range, with: "")
                didChangeText()
                setSelectedRange(NSRange(location: sel.location - 1, length: 0))
            }
            updateCompletion()
            return
        }

        super.deleteBackward(sender)
        updateCompletion()
    }

    // MARK: Keyboard routing

    override func keyDown(with event: NSEvent) {
        guard completionManager.isVisible else {
            super.keyDown(with: event)
            return
        }
        switch event.keyCode {
        case 125: completionManager.selectNext()  // ↓
        case 126: completionManager.selectPrev()  // ↑
        case 48: completionManager.selectNext()  // Tab → cycle
        case 49:  // Space → confirm
            let confirmSpace = UserDefaults.standard.object(forKey: "confirmOnSpace") as? Bool ?? true
            if confirmSpace && completionManager.confirm() {
                super.insertText(" ", replacementRange: selectedRange())
            } else {
                super.keyDown(with: event)
            }
        case 36:  // Return
            let confirmReturn = UserDefaults.standard.object(forKey: "confirmOnReturn") as? Bool ?? true
            if !confirmReturn || !completionManager.confirm() { super.keyDown(with: event) }
        case 53: completionManager.dismiss()  // Escape
        default: super.keyDown(with: event)
        }
    }

    override func mouseDown(with event: NSEvent) {
        completionManager.dismiss()
        super.mouseDown(with: event)
    }

    // MARK: Word extraction

    func currentWord() -> (word: String, range: NSRange) {
        let sel = selectedRange()
        guard sel.length == 0, sel.location != NSNotFound,
            let nsStr = textStorage?.string as NSString?
        else { return ("", NSRange(location: NSNotFound, length: 0)) }

        var start = sel.location
        while start > 0 {
            let c = Character(UnicodeScalar(nsStr.character(at: start - 1))!)
            if wordBoundaries.contains(c) { break }
            start -= 1
        }

        let length = sel.location - start
        guard length > 0 else { return ("", NSRange(location: NSNotFound, length: 0)) }
        let word = nsStr.substring(with: NSRange(location: start, length: length))
        return (word, NSRange(location: start, length: length))
    }
}

// MARK: – Line number gutter

class LineNumberRulerView: NSRulerView {
    weak var textView: NSTextView?
    var lineOffset: Int = 0
    var isDark: Bool = true

    private var gutterBg: NSColor {
        isDark ? NSColor(red: 28/255, green: 28/255, blue: 40/255, alpha: 1)
               : NSColor(red: 238/255, green: 238/255, blue: 245/255, alpha: 1)
    }
    private var numColor: NSColor {
        isDark ? NSColor(white: 0.38, alpha: 1) : NSColor(white: 0.52, alpha: 1)
    }
    private var dividerColor: NSColor {
        isDark ? NSColor(white: 0.2, alpha: 0.8) : NSColor(white: 0.72, alpha: 0.8)
    }
    private let numFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)

    init(scrollView: NSScrollView, textView: NSTextView) {
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        self.textView = textView
        self.clientView = textView
        self.ruleThickness = 40
        NotificationCenter.default.addObserver(
            self, selector: #selector(invalidate),
            name: NSText.didChangeNotification, object: textView)
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(invalidate),
            name: NSView.boundsDidChangeNotification, object: scrollView.contentView)
    }
    required init(coder: NSCoder) { fatalError() }
    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func invalidate() { needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        gutterBg.setFill()
        bounds.fill()
        dividerColor.setFill()
        NSRect(x: bounds.maxX - 1, y: dirtyRect.minY, width: 1, height: dirtyRect.height).fill()

        guard let tv = textView,
            let lm = tv.layoutManager,
            tv.textContainer != nil
        else { return }

        // Subtract scroll offset so numbers track with the scrolled content
        let scrollOffset = scrollView?.contentView.bounds.origin.y ?? 0
        let insetY = tv.textContainerInset.height
        let nsText = tv.string as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: numFont, .foregroundColor: numColor,
        ]

        if nsText.length == 0 {
            let y = insetY - scrollOffset
            drawLineNumber(lineOffset + 1, y: y, height: lm.defaultLineHeight(for: numFont), attrs: attrs)
            return
        }

        var lineNumber = lineOffset + 1
        var charIdx = 0
        while charIdx < nsText.length {
            let glyphIdx = lm.glyphIndexForCharacter(at: charIdx)
            guard glyphIdx < lm.numberOfGlyphs else { break }
            let frag = lm.lineFragmentRect(forGlyphAt: glyphIdx, effectiveRange: nil)
            let y = frag.minY + insetY - scrollOffset
            if y <= dirtyRect.maxY && y + frag.height >= dirtyRect.minY {
                drawLineNumber(lineNumber, y: y, height: frag.height, attrs: attrs)
            }
            lineNumber += 1
            charIdx = NSMaxRange(nsText.lineRange(for: NSRange(location: charIdx, length: 0)))
        }
        // Extra line after trailing newline
        if nsText.character(at: nsText.length - 1) == 10, lm.numberOfGlyphs > 0 {
            let frag = lm.lineFragmentRect(forGlyphAt: lm.numberOfGlyphs - 1, effectiveRange: nil)
            let y = frag.maxY + insetY - scrollOffset
            drawLineNumber(lineNumber, y: y, height: frag.height, attrs: attrs)
        }
    }

    private func drawLineNumber(
        _ n: Int, y: CGFloat, height: CGFloat, attrs: [NSAttributedString.Key: Any]
    ) {
        let s = NSAttributedString(string: "\(n)", attributes: attrs)
        let size = s.size()
        s.draw(
            at: CGPoint(
                x: ruleThickness - size.width - 6,
                y: y + (height - size.height) / 2))
    }
}

// MARK: – Cursor-reset container

class CursorResetView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        wantsLayer = true
        layer?.masksToBounds = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(
            NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                owner: self,
                userInfo: nil
            ))
    }
    override func mouseExited(with event: NSEvent) { NSCursor.arrow.set() }
}

// MARK: – SwiftUI wrapper

struct CodeEditorView: NSViewRepresentable {
    @Binding var text: String
    var showLineNumbers: Bool = false
    var lineOffset: Int = 0
    var placeholder: String = ""
    @Environment(\.colorScheme) private var colorScheme

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> CursorResetView {
        let container = CursorResetView()

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.backgroundColor = editorBg
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: container.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        let tv = TypestTextView()
        tv.delegate = context.coordinator
        tv.isRichText = false
        tv.allowsUndo = true
        tv.drawsBackground = true
        tv.backgroundColor = editorBg
        tv.textColor = editorFg
        tv.font = .monospacedSystemFont(ofSize: 13.5, weight: .regular)
        tv.insertionPointColor = .systemPurple
        tv.textContainerInset = NSSize(width: 14, height: 14)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = .width
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.heightTracksTextView = false

        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.isGrammarCheckingEnabled = false
        tv.usesFindBar = true
        tv.isIncrementalSearchingEnabled = true

        tv.string = text
        tv.placeholder = placeholder
        scrollView.documentView = tv

        if showLineNumbers {
            let ruler = LineNumberRulerView(scrollView: scrollView, textView: tv)
            scrollView.verticalRulerView = ruler
            scrollView.hasVerticalRuler = true
            scrollView.rulersVisible = true
        }

        DispatchQueue.main.async { tv.window?.makeFirstResponder(tv) }

        return container
    }

    func updateNSView(_ container: CursorResetView, context: Context) {
        guard let scrollView = container.subviews.first as? NSScrollView,
              let tv = scrollView.documentView as? TypestTextView
        else { return }

        // Sync placeholder
        if tv.placeholder != placeholder {
            tv.placeholder = placeholder
            if tv.string.isEmpty { tv.needsDisplay = true }
        }

        // Sync colors on scheme change
        let bg = colorScheme == .light ? editorBgLight : editorBgDark
        let fg = colorScheme == .light ? editorFgLight : editorFgDark
        if tv.backgroundColor != bg {
            tv.backgroundColor   = bg
            tv.textColor         = fg
            scrollView.backgroundColor = bg
        }

        // Sync ruler
        if let ruler = scrollView.verticalRulerView as? LineNumberRulerView {
            let dark = colorScheme == .dark
            if ruler.lineOffset != lineOffset || ruler.isDark != dark {
                ruler.lineOffset = lineOffset
                ruler.isDark     = dark
                ruler.needsDisplay = true
            }
        }

        guard !context.coordinator.isEditing else { return }
        if tv.string != text { tv.string = text }
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditorView
        var isEditing = false

        init(_ parent: CodeEditorView) { self.parent = parent }

        func textDidBeginEditing(_ notification: Notification) { isEditing = true }
        func textDidEndEditing(_ notification: Notification) { isEditing = false }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.text = tv.string
        }
    }
}
