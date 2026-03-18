import SwiftUI

struct SettingsView: View {
    @AppStorage("autocompleteEnabled") private var autocompleteEnabled = true
    @AppStorage("confirmOnSpace")      private var confirmOnSpace      = true
    @AppStorage("confirmOnReturn")     private var confirmOnReturn     = true

    var body: some View {
        Form {
            Section("Symbol Autocomplete") {
                Toggle("Enable symbol autocomplete", isOn: $autocompleteEnabled)
            }

            Section("Autocomplete Keybindings") {
                keybindRow("Cycle suggestions",     keys: ["Tab", "↑", "↓"])
                Toggle("Confirm with Space",  isOn: $confirmOnSpace)
                Toggle("Confirm with Return", isOn: $confirmOnReturn)
                keybindRow("Dismiss",               keys: ["Esc"])
            }
        }
        .formStyle(.grouped)
        .frame(width: 360, height: 260)
    }

    private func keybindRow(_ label: String, keys: [String]) -> some View {
        HStack {
            Text(label)
            Spacer()
            HStack(spacing: 4) {
                ForEach(keys, id: \.self) { key in
                    Text(key)
                        .font(.system(size: 11, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(white: 0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
        }
    }
}
