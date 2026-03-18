import AppKit
import Foundation

@MainActor
class TypstRenderer: ObservableObject {
    @Published var pages: [NSImage] = []
    @Published var diagnostics: [DiagnosticMsg] = []
    @Published var isRendering = false
    @Published var startupError: String? = nil

    struct DiagnosticMsg: Decodable, Identifiable {
        let severity: String
        let message: String
        let span: String?
        var id: String { "\(severity)\(message)\(span ?? "")" }
        enum CodingKeys: String, CodingKey { case severity, message, span }
    }

    private struct Response: Decodable {
        let success: Bool
        let pages: [String]
        let diagnostics: [DiagnosticMsg]
    }

    private var process: Process?
    private var inputHandle: FileHandle?
    private var outputBuffer = ""
    private var renderTask: Task<Void, Never>?
    private var exportCompletion: (([Data]) -> Void)?

    init() {
        Task { await startProcess() }
    }

    deinit { process?.terminate() }

    // MARK: – Public

    func clearPages() { pages = [] }

    func renderForExport(source: String, pixelPerPt: Float = 4.0, completion: @escaping ([Data]) -> Void) {
        exportCompletion = completion
        send(source: source, pixelPerPt: pixelPerPt)
    }

    func render(source: String, pixelPerPt: Float = 2.0) {
        renderTask?.cancel()
        renderTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            self.send(source: source, pixelPerPt: pixelPerPt)
        }
    }

    // MARK: – Private

    private func startProcess() async {
        guard let binary = findBinary() else {
            startupError = """
                typstify-server binary not found.

                Build it first:
                  cd src-tauri && cargo build --bin typstify-server --no-default-features
                """
            return
        }

        let proc = Process()
        let inPipe = Pipe()
        let outPipe = Pipe()

        proc.executableURL = binary
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = Pipe()

        do {
            try proc.run()
        } catch {
            startupError = "Failed to launch typstify-server: \(error.localizedDescription)"
            return
        }

        process = proc
        inputHandle = inPipe.fileHandleForWriting

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let s = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor [weak self] in self?.receive(s) }
        }
    }

    private func send(source: String, pixelPerPt: Float) {
        guard process?.isRunning == true, let handle = inputHandle else { return }
        isRendering = true
        let req: [String: Any] = ["source": source, "pixel_per_pt": pixelPerPt]
        guard let data = try? JSONSerialization.data(withJSONObject: req),
              let line = String(data: data, encoding: .utf8) else { return }
        handle.write(Data((line + "\n").utf8))
    }

    private func receive(_ chunk: String) {
        outputBuffer += chunk
        var lines = outputBuffer.components(separatedBy: "\n")
        outputBuffer = lines.removeLast()
        for line in lines {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty else { continue }
            parse(t)
        }
    }

    private func parse(_ json: String) {
        isRendering = false
        guard let data = json.data(using: .utf8),
              let resp = try? JSONDecoder().decode(Response.self, from: data) else { return }
        if let completion = exportCompletion {
            exportCompletion = nil
            completion(resp.pages.compactMap(decodeRawPNG))
            return
        }
        let images = resp.pages.compactMap(decodeImage)
        diagnostics = resp.diagnostics
        if resp.success { pages = images }
    }

    private func decodeRawPNG(_ dataURL: String) -> Data? {
        guard let comma = dataURL.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...]))
    }

    private func decodeImage(_ dataURL: String) -> NSImage? {
        guard let data = decodeRawPNG(dataURL) else { return nil }
        return NSImage(data: data)
    }

    private func findBinary() -> URL? {
        let fm = FileManager.default
        let candidates: [URL?] = [
            ProcessInfo.processInfo.environment["TYPSTIFY_SERVER"]
                .map { URL(fileURLWithPath: $0) },
            Bundle.main.url(forResource: "typstify-server", withExtension: nil),
        ]
        return candidates.compactMap { $0 }.first { fm.isExecutableFile(atPath: $0.path) }
    }
}
