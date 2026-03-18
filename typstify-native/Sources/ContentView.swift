import AppKit
import SwiftUI

// MARK: – Mode

enum EditorMode: String, CaseIterable {
    case equation = "equation"
    case diagram = "diagram"
}

// MARK: – Defaults

private let defaultEqConfig = "#set page(width: auto, height: auto, margin: 0.5cm)"
private let defaultDiagConfig = """
#import "@preview/cetz:0.4.2": canvas, draw, tree
#import "@preview/fletcher:0.5.8": diagram, node, edge
#import "@preview/plotst:0.2.0": *
#set page(width: auto, height: auto, margin: 0.5cm)
"""

private let defaultEqSource = """
e^(i pi) + 1 = 0
"""

private let defaultDiagSource = """
// Example by @samuelireson
#canvas(length: 2cm, {
  import draw: *
  let phi = (1 + calc.sqrt(5)) / 2

  ortho({
    hide({
      line(
        (-phi, -1, 0), (-phi, 1, 0), (phi, 1, 0), (phi, -1, 0), close: true, name: "xy",
      )
      line(
        (-1, 0, -phi), (1, 0, -phi), (1, 0, phi), (-1, 0, phi), close: true, name: "xz",
      )
      line(
        (0, -phi, -1), (0, -phi, 1), (0, phi, 1), (0, phi, -1), close: true, name: "yz",
      )
    })

    intersections("a", "yz", "xy")
    intersections("b", "xz", "yz")
    intersections("c", "xy", "xz")

    set-style(stroke: (thickness: 0.5pt, cap: "round", join: "round"))
    line((0, 0, 0), "c.1", (phi, 1, 0), (phi, -1, 0), "c.3")
    line("c.0", (-phi, 1, 0), "a.2")
    line((0, 0, 0), "b.1", (1, 0, phi), (-1, 0, phi), "b.3")
    line("b.0", (1, 0, -phi), "c.2")
    line((0, 0, 0), "a.1", (0, phi, 1), (0, phi, -1), "a.3")
    line("a.0", (0, -phi, 1), "b.2")

    anchor("A", (0, phi, 1))
    content("A", [$A$], anchor: "north", padding: .1)
    anchor("B", (-1, 0, phi))
    content("B", [$B$], anchor: "south", padding: .1)
    anchor("C", (1, 0, phi))
    content("C", [$C$], anchor: "south", padding: .1)
    line("A", "B", stroke: (dash: "dashed"))
    line("A", "C", stroke: (dash: "dashed"))
  })
})
"""

// MARK: – View

struct ContentView: View {
    @StateObject private var renderer = TypstRenderer()
    @Environment(\.colorScheme) private var colorScheme

    @State private var mode = EditorMode.equation
    @State private var eqSource = defaultEqSource
    @State private var diagSource = defaultDiagSource
    @State private var eqConfig = defaultEqConfig
    @State private var diagConfig = defaultDiagConfig

    @State private var pixelPerPt: Float = 288.0 / 72.0
    @AppStorage("transparentBg")      private var transparentBg      = false  // export
    @AppStorage("transparentPreview") private var transparentPreview = false  // live preview
    @State private var showConfig = false

    private var source: Binding<String> {
        mode == .equation ? $eqSource : $diagSource
    }
    private var config: Binding<String> {
        mode == .equation ? $eqConfig : $diagConfig
    }

    var body: some View {
        HSplitView {
            editorPane
                .frame(minWidth: 280, idealWidth: 480)
            previewPane
                .frame(minWidth: 280)
        }
        .onChange(of: eqSource)   { _, _ in rerender() }
        .onChange(of: diagSource) { _, _ in rerender() }
        .onChange(of: eqConfig)   { _, _ in rerender() }
        .onChange(of: diagConfig) { _, _ in rerender() }
        .onChange(of: pixelPerPt)         { _, v in renderer.render(source: fullSource(transparent: transparentPreview && transparentBg), pixelPerPt: v) }
        .onChange(of: transparentPreview) { _, _ in rerender() }
        .onChange(of: transparentBg)      { _, _ in rerender() }
        .onChange(of: mode) { _, _ in
            renderer.clearPages()
            rerender()
        }
        .onAppear { rerender() }
        .toolbar { toolbarItems }
    }

    // MARK: – Editor pane

    private var editorPane: some View {
        VStack(spacing: 0) {
            paneHeader {
                Text(mode.rawValue).monoLabel()
                Spacer()
                StatusDot(renderer: renderer)
            }

            // Collapsible config section
            VStack(spacing: 0) {
                Button(action: { withAnimation(.easeInOut(duration: 0.15)) { showConfig.toggle() } }
                ) {
                    HStack(spacing: 6) {
                        Image(systemName: showConfig ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .frame(width: 10)
                        Text("page config")
                            .monoLabel()
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 26)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(Color(nsColor: .controlBackgroundColor))

                if showConfig {
                    CodeEditorView(text: config, showLineNumbers: mode == .diagram)
                        .frame(height: 80)
                        .opacity(0.75)
                        .id(mode)
                }

                Divider()
            }

            if let err = renderer.startupError {
                Text(err)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.red)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Color(red: 34 / 255, green: 34 / 255, blue: 48 / 255))
            } else {
                CodeEditorView(
                    text: source,
                    showLineNumbers: true,
                    lineOffset: mode == .diagram
                        ? diagConfig.components(separatedBy: "\n").count
                        : eqConfig.components(separatedBy: "\n").count,
                    placeholder: mode == .equation ? "type equation here..." : "#canvas({ import draw: * })"
                )
                .id(mode)
            }
        }
    }

    // MARK: – Preview pane

    private var previewPane: some View {
        VStack(spacing: 0) {
            paneHeader {
                Text("preview").monoLabel()
                Spacer()
                if renderer.pages.count > 1 {
                    Text("\(renderer.pages.count) pages").monoLabel()
                }
            }

            let previewBg = colorScheme == .light ? Color(white: 0.93) : Color(white: 0.15)
            if renderer.pages.isEmpty && renderer.diagnostics.isEmpty {
                Text("Start typing to preview")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(previewBg)
            } else {
                GeometryReader { geo in
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 20) {
                            ForEach(renderer.pages.indices, id: \.self) { i in
                                Image(nsImage: renderer.pages[i])
                                    .resizable()
                                    .scaledToFit()
                                    .frame(
                                        maxWidth: geo.size.width - 48,
                                        maxHeight: geo.size.height - 48
                                    )
                            }
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity)
                    }
                    .background(previewBg)
                    .overlay(alignment: .bottom) {
                        if !renderer.diagnostics.isEmpty {
                            DiagnosticsView(diagnostics: renderer.diagnostics)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .animation(.easeInOut(duration: 0.2), value: renderer.diagnostics.isEmpty)
                }
            }
        }
    }

    // MARK: – Toolbar

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .automatic) {
            Picker("Mode", selection: $mode) {
                ForEach(EditorMode.allCases, id: \.self) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 156)
        }
        ToolbarItem(placement: .automatic) {
            Picker("Quality", selection: $pixelPerPt) {
                Text("96 ppi").tag(Float(96.0 / 72.0))
                Text("144 ppi").tag(Float(144.0 / 72.0))
                Text("216 ppi").tag(Float(216.0 / 72.0))
                Text("288 ppi").tag(Float(288.0 / 72.0))
                Text("432 ppi").tag(Float(432.0 / 72.0))
                Text("576 ppi").tag(Float(576.0 / 72.0))
            }
            .pickerStyle(.menu)
        }
        ToolbarItem(placement: .automatic) {
            NativeCheckbox(title: "Transparent", isOn: $transparentBg)
                .padding(.horizontal, 8)
        }
        ToolbarItem(placement: .automatic) {
            Button("Copy") { copyPage() }
                .disabled(renderer.pages.isEmpty)
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Save PNG") { savePNG() }
                .disabled(renderer.pages.isEmpty)
        }
    }

    // MARK: – Actions

    private func copyPage() {
        guard !renderer.pages.isEmpty else { return }
        renderer.renderForExport(source: fullSource(transparent: transparentBg)) { pages in
            guard let png = pages.first else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(png, forType: .png)
        }
    }

    private func savePNG() {
        guard !renderer.pages.isEmpty else { return }
        let panel = NSSavePanel()
        panel.title = "Save PNG"
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "typstify-export.png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        renderer.renderForExport(source: fullSource(transparent: transparentBg)) { pages in
            do {
                if pages.count == 1 {
                    try pages[0].write(to: url)
                } else {
                    let base = url.deletingPathExtension()
                    for (i, png) in pages.enumerated() {
                        let dest = base.appendingPathExtension("").deletingPathExtension()
                            .appendingPathComponent("\(base.lastPathComponent)-\(i + 1).png")
                        try png.write(to: dest)
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    let alert = NSAlert()
                    alert.messageText = "Export Failed"
                    alert.informativeText = error.localizedDescription
                    alert.alertStyle = .warning
                    alert.runModal()
                }
            }
        }
    }

    // MARK: – Source assembly

    private func fullSource(transparent: Bool = false) -> String {
        let currentSource = mode == .equation ? eqSource : diagSource
        let currentConfig = mode == .equation ? eqConfig : diagConfig
        let fill = transparent ? "\n#set page(fill: none)" : ""

        switch mode {
        case .equation:
            return currentConfig + fill + "\n$ \(currentSource) $"
        case .diagram:
            return currentConfig + fill + "\n" + currentSource
        }
    }

    private func rerender() {
        renderer.render(source: fullSource(transparent: transparentPreview && transparentBg), pixelPerPt: pixelPerPt)
    }

    // MARK: – Helpers

    private func paneHeader<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 8) { content() }
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(.bar)
            .overlay(alignment: .bottom) { Divider() }
    }
}

// MARK: – Sub-views

private struct StatusDot: View {
    @ObservedObject var renderer: TypstRenderer

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
    }

    private var color: Color {
        if renderer.isRendering { return .yellow }
        if renderer.diagnostics.contains(where: { $0.severity == "error" }) { return .red }
        if !renderer.pages.isEmpty { return .green }
        return Color(white: 0.4)
    }
}

private struct DiagnosticsView: View {
    let diagnostics: [TypstRenderer.DiagnosticMsg]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(diagnostics) { d in
                HStack(alignment: .top, spacing: 10) {
                    // Severity + span stacked, top-aligned as a unit
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.severity.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(d.severity == "error" ? .red : .yellow)
                        if let span = d.span {
                            Text(span)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .fixedSize()
                    Text(d.message)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(d.severity == "error" ? .red : .yellow)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial)
        .cornerRadius(8)
    }
}

private struct NativeCheckbox: NSViewRepresentable {
    let title: String
    @Binding var isOn: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSButton {
        let btn = NSButton(
            checkboxWithTitle: title, target: context.coordinator,
            action: #selector(Coordinator.toggle(_:)))
        btn.controlSize = .small
        return btn
    }

    func updateNSView(_ btn: NSButton, context: Context) {
        btn.state = isOn ? .on : .off
    }

    class Coordinator: NSObject {
        var parent: NativeCheckbox
        init(_ parent: NativeCheckbox) { self.parent = parent }
        @objc func toggle(_ sender: NSButton) { parent.isOn = sender.state == .on }
    }
}

extension Text {
    fileprivate func monoLabel() -> some View {
        self.font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.secondary)
    }
}
