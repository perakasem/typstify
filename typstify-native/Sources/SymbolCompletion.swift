import AppKit
import SwiftUI

// MARK: – Symbol data

let typstSymbols: [(name: String, glyph: String)] = [
    // Greek lowercase
    ("alpha", "α"), ("beta", "β"), ("gamma", "γ"), ("delta", "δ"),
    ("epsilon", "ε"), ("zeta", "ζ"), ("eta", "η"), ("theta", "θ"),
    ("iota", "ι"), ("kappa", "κ"), ("lambda", "λ"), ("mu", "μ"),
    ("nu", "ν"), ("xi", "ξ"), ("pi", "π"), ("rho", "ρ"),
    ("sigma", "σ"), ("tau", "τ"), ("upsilon", "υ"), ("phi", "φ"),
    ("chi", "χ"), ("psi", "ψ"), ("omega", "ω"),
    // Greek uppercase
    ("Alpha", "Α"), ("Beta", "Β"), ("Gamma", "Γ"), ("Delta", "Δ"),
    ("Epsilon", "Ε"), ("Zeta", "Ζ"), ("Eta", "Η"), ("Theta", "Θ"),
    ("Iota", "Ι"), ("Kappa", "Κ"), ("Lambda", "Λ"), ("Mu", "Μ"),
    ("Nu", "Ν"), ("Xi", "Ξ"), ("Pi", "Π"), ("Rho", "Ρ"),
    ("Sigma", "Σ"), ("Tau", "Τ"), ("Upsilon", "Υ"), ("Phi", "Φ"),
    ("Chi", "Χ"), ("Psi", "Ψ"), ("Omega", "Ω"),
    // Math
    ("infinity", "∞"), ("partial", "∂"), ("nabla", "∇"),
    ("sum", "∑"), ("product", "∏"),
    ("integral", "∫"), ("integral.double", "∬"), ("integral.triple", "∭"),
    ("integral.cont", "∮"),
    // Set / logic
    ("union", "∪"), ("inter", "∩"),
    ("subset", "⊂"), ("supset", "⊃"), ("subset.eq", "⊆"), ("supset.eq", "⊇"),
    ("in", "∈"), ("in.not", "∉"),
    ("and", "∧"), ("or", "∨"), ("not", "¬"),
    ("forall", "∀"), ("exists", "∃"), ("exists.not", "∄"),
    ("tack", "⊢"), ("tack.r", "⊣"), ("models", "⊨"),
    ("nothing", "∅"),
    // Number sets
    ("NN", "ℕ"), ("ZZ", "ℤ"), ("QQ", "ℚ"), ("RR", "ℝ"), ("CC", "ℂ"), ("HH", "ℍ"),
    // Relations
    ("eq.not", "≠"), ("lt.eq", "≤"), ("gt.eq", "≥"),
    ("approx", "≈"), ("approx.not", "≉"),
    ("sim", "∼"), ("tilde.eq", "≃"), ("cong", "≅"),
    ("prec", "≺"), ("succ", "≻"), ("prec.eq", "⪯"), ("succ.eq", "⪰"),
    ("perp", "⊥"), ("parallel", "∥"), ("angle", "∠"),
    ("mid", "∣"), ("nmid", "∤"),
    // Arrows
    ("arrow.r", "→"), ("arrow.l", "←"), ("arrow.t", "↑"), ("arrow.b", "↓"),
    ("arrow.lr", "↔"), ("arrow.tb", "↕"),
    ("arrow.r.long", "⟶"), ("arrow.l.long", "⟵"), ("arrow.lr.long", "⟷"),
    ("arrow.double.r", "⇒"), ("arrow.double.l", "⇐"), ("arrow.double.lr", "⇔"),
    ("arrow.double.r.long", "⟹"), ("arrow.double.l.long", "⟸"), ("arrow.double.lr.long", "⟺"),
    ("arrow.hook.r", "↪"), ("arrow.hook.l", "↩"),
    ("arrow.twohead.r", "↠"), ("arrow.twohead.l", "↞"),
    ("arrow.bar.r", "↦"), ("arrow.squiggly", "↝"),
    ("arrow.r.dashed", "⇢"), ("arrow.l.dashed", "⇠"),
    // Operators
    ("plus.minus", "±"), ("minus.plus", "∓"),
    ("times", "×"), ("div", "÷"),
    ("compose", "∘"), ("star", "⋆"), ("bullet", "∙"),
    ("circle.plus", "⊕"), ("circle.times", "⊗"), ("circle.minus", "⊖"), ("circle.dot", "⊙"),
    ("square.plus", "⊞"), ("square.times", "⊠"),
    ("dagger", "†"), ("ddagger", "‡"),
    ("dot.op", "⋅"), ("dot.double", "⨯"),
    // Delimiters / misc
    ("floor.l", "⌊"), ("floor.r", "⌋"), ("ceil.l", "⌈"), ("ceil.r", "⌉"),
    ("angle.l", "⟨"), ("angle.r", "⟩"),
    ("norm", "‖"),
    // Dots
    ("dots.h", "…"), ("dots.v", "⋮"), ("dots.up", "⋱"), ("dots.down", "⋰"),
    ("dot.c", "·"),
    // Physics / misc
    ("hbar", "ℏ"), ("planck.reduce", "ℏ"),
    ("Re", "ℜ"), ("Im", "ℑ"),
    ("aleph", "ℵ"), ("beth", "ℶ"),
    ("sqrt", "√"),
    ("degree", "°"), ("prime", "′"), ("prime.double", "″"),
    ("checkmark", "✓"),
]

// MARK: – State (drives SwiftUI view reactively)

class CompletionState: ObservableObject {
    @Published var items:         [(name: String, glyph: String)] = []
    @Published var selectedIndex: Int = 0
}

// MARK: – SwiftUI popup view

struct CompletionListView: View {
    @ObservedObject var state: CompletionState
    var onSelect: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(state.items.indices, id: \.self) { i in
                HStack(spacing: 10) {
                    Text(state.items[i].name)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.white)
                    Spacer()
                    Text(state.items[i].glyph)
                        .font(.system(size: 15))
                        .foregroundStyle(Color(white: 0.55))
                }
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(i == state.selectedIndex
                    ? Color(white: 0.28)
                    : Color.clear)
                .contentShape(Rectangle())
                .onTapGesture { onSelect(i) }
            }
        }
        .padding(.vertical, 4)
        .background(Color(white: 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.5), radius: 12, x: 0, y: 4)
    }
}

// MARK: – Manager

class CompletionManager {
    private var panel:        NSPanel?
    private var hostingView:  NSHostingView<CompletionListView>?
    private weak var parentWindow: NSWindow?
    private let state = CompletionState()

    private(set) var wordRange = NSRange(location: NSNotFound, length: 0)
    weak var textView: TypestTextView?

    var isVisible: Bool { panel?.isVisible == true && !state.items.isEmpty }

    // MARK: Update

    func update(for tv: TypestTextView) {
        let (word, range) = tv.currentWord()
        guard word.count >= 2 else { dismiss(); return }

        let matches = typstSymbols
            .filter { $0.name.lowercased().hasPrefix(word.lowercased()) }
            .prefix(8)

        guard !matches.isEmpty else { dismiss(); return }

        state.items         = Array(matches)
        state.selectedIndex = 0
        wordRange           = range
        textView            = tv

        show(near: tv)
    }

    // MARK: Navigation

    func selectNext() {
        guard isVisible else { return }
        state.selectedIndex = (state.selectedIndex + 1) % state.items.count
    }

    func selectPrev() {
        guard isVisible else { return }
        state.selectedIndex = (state.selectedIndex - 1 + state.items.count) % state.items.count
    }

    @discardableResult
    func confirm() -> Bool {
        guard isVisible else { return false }
        apply(state.items[state.selectedIndex].name)
        return true
    }

    func dismiss() {
        panel?.orderOut(nil)
        state.items = []
    }

    // MARK: Private

    private func apply(_ name: String) {
        guard let tv = textView, wordRange.location != NSNotFound else { return }
        if tv.shouldChangeText(in: wordRange, replacementString: name) {
            tv.textStorage?.replaceCharacters(in: wordRange, with: name)
            tv.didChangeText()
            tv.setSelectedRange(NSRange(location: wordRange.location + name.count, length: 0))
        }
        dismiss()
    }

    private func show(near tv: NSTextView) {
        guard let window = tv.window,
              let lm = tv.layoutManager,
              let tc = tv.textContainer,
              wordRange.location != NSNotFound
        else { return }

        let glyphRange = lm.glyphRange(forCharacterRange: wordRange, actualCharacterRange: nil)
        var cursorRect = lm.boundingRect(forGlyphRange: glyphRange, in: tc)
        cursorRect.origin.x += tv.textContainerInset.width
        cursorRect.origin.y += tv.textContainerInset.height

        let inWindow  = tv.convert(cursorRect, to: nil)
        let onScreen  = window.convertToScreen(inWindow)

        let rowH:    CGFloat = 24
        let panelH = CGFloat(state.items.count) * rowH + 8
        let panelW:  CGFloat = 250
        let origin = CGPoint(x: onScreen.minX, y: onScreen.minY - panelH - 4)
        let frame  = CGRect(origin: origin, size: CGSize(width: panelW, height: panelH))

        if panel == nil {
            let p = NSPanel(
                contentRect: frame,
                styleMask: [.nonactivatingPanel, .borderless],
                backing: .buffered,
                defer: false
            )
            p.isFloatingPanel        = true
            p.becomesKeyOnlyIfNeeded = true
            p.backgroundColor        = .clear
            p.hasShadow              = false  // SwiftUI view owns the shadow

            let hv = NSHostingView(rootView: CompletionListView(state: state) { [weak self] i in
                self?.state.selectedIndex = i
                self?.confirm()
            })
            hv.autoresizingMask = [.width, .height]
            p.contentView = hv
            hostingView = hv
            panel = p
        }

        let p = panel!
        // Re-attach as child if detached (after dismiss) or if window changed
        if p.parent !== window {
            parentWindow?.removeChildWindow(p)
            window.addChildWindow(p, ordered: .above)
            parentWindow = window
        }

        p.setFrame(frame, display: true)
        if !p.isVisible { p.orderFront(nil) }
    }
}
