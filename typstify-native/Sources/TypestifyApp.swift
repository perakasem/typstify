import AppKit
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            NSApp.mainMenu?.items.first?.title = "Typstify"
        }
        // Apply saved appearance so AppKit and SwiftUI start in sync
        AppDelegate.applyAppearance(UserDefaults.standard.string(forKey: "appearanceMode") ?? "system")
    }

    static func applyAppearance(_ mode: String) {
        switch mode {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark":  NSApp.appearance = NSAppearance(named: .darkAqua)
        default:      NSApp.appearance = nil
        }
    }
}

@main
struct TypestifyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @AppStorage("autocompleteEnabled") private var autocompleteEnabled = true
    @AppStorage("appearanceMode") private var appearanceMode = "system"
    @AppStorage("transparentBg") private var transparentBg = false
    @AppStorage("transparentPreview") private var transparentPreview = false

    private var preferredScheme: ColorScheme? {
        switch appearanceMode {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var body: some Scene {
        WindowGroup("typstify") {
            ContentView()
                .preferredColorScheme(preferredScheme)
                .onChange(of: appearanceMode) { _, newValue in
                    AppDelegate.applyAppearance(newValue)
                }
        }
        .defaultSize(width: 1200, height: 780)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            // App menu – About
            CommandGroup(replacing: .appInfo) {
                Button("About Typstify") {
                    NSApp.orderFrontStandardAboutPanel(options: [
                        .applicationName: "Typstify",
                        .applicationVersion: "1.0",
                        .version: "",
                        .credits: NSAttributedString(
                            string: """
                                Version 1.0.0
                                Rendering Engine: Typst

                                Copyright © 2026 Pera Kasemsripitak. Licensed under MIT.

                                Typstify is made possible by the Typst open source project, CeTZ, Fletcher, Plotst, as well as other open source software.
                                """,
                            attributes: [
                                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
                            ]
                        ),
                    ])
                }
            }

            // Editor menu
            CommandMenu("Editor") {
                Toggle("Symbol Autocomplete", isOn: $autocompleteEnabled)
                    .keyboardShortcut("\\", modifiers: [.command, .shift])
            }

            // View menu additions
            CommandGroup(after: .toolbar) {
                Divider()
                Picker("Appearance", selection: $appearanceMode) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                Divider()
                // Transparent Preview: live preview shows alpha
                Toggle("Transparent Preview", isOn: $transparentPreview)
            }

            // Help menu – replace default "typstify-native Help" with doc links
            CommandGroup(replacing: .help) {
                Button("Typst Documentation") {
                    NSWorkspace.shared.open(URL(string: "https://typst.app/docs/")!)
                }
                Button("Typst Reference") {
                    NSWorkspace.shared.open(URL(string: "https://typst.app/docs/reference/")!)
                }
                Divider()
                Button("CeTZ Documentation") {
                    NSWorkspace.shared.open(URL(string: "https://cetz-package.github.io/docs/")!)
                }
                Button("Fletcher Documentation") {
                    NSWorkspace.shared.open(
                        URL(string: "https://typst.app/universe/package/fletcher/")!)
                }
                Button("Plotst Documentation") {
                    NSWorkspace.shared.open(
                        URL(string: "https://typst.app/universe/package/plotst/")!)
                }
            }
        }

        Settings {
            SettingsView()
        }
    }
}
