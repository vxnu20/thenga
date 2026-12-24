import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var launchAtLogin = AppModel.shared.launchAtLogin
    @State private var trusted = SelectionReader.isTrusted

    var body: some View {
        Form {
            Section("Look up selection") {
                Picker("Shortcut", selection: $model.hotKey) {
                    ForEach(HotKeyPreset.allCases) { Text($0.label).tag($0) }
                }
                LabeledContent("Accessibility") {
                    if trusted {
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Grant Access…") {
                            SelectionReader.requestPermission()
                            SelectionReader.openAccessibilitySettings()
                        }
                    }
                }
                Text("Select a word in any app and press the shortcut. You can also use the “Look Up in Thenga” item in the Services menu (right-click › Services) — it needs no permissions.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Menu bar") {
                Toggle("Hide Dock icon when the window is closed", isOn: $model.hideDockWhenClosed)
                Toggle("Open at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, v in model.launchAtLogin = v; launchAtLogin = model.launchAtLogin }
                if let error = model.loginItemError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }
            Section {
                LabeledContent("Dictionary", value: "\(ThengaDictionary.shared.wordCount.formatted()) words · Olam")
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            trusted = SelectionReader.isTrusted
        }
    }
}
