import AppKit
import SwiftUI
import MilixCore
import UniformTypeIdentifiers

struct ColorSchemePicker: View {
    let profile: Profile
    let apply: (MilixCore.ColorScheme) -> Void
    let onError: (Error) -> Void

    @State private var schemes = ColorSchemeStore.allSchemes()

    var body: some View {
        let selected = ColorSchemeStore.matching(profile, among: schemes)
        LabeledContent(UIStrings.text("Color Scheme")) {
            Menu(selected?.name ?? UIStrings.text("Custom")) {
                ForEach(schemes) { scheme in
                    Button { apply(scheme) } label: {
                        if selected == scheme {
                            Label(scheme.name, systemImage: "checkmark")
                        } else {
                            Text(scheme.name)
                        }
                    }
                }
                Divider()
                Button(UIStrings.text("Import Color Scheme…"), action: importScheme)
                Button(UIStrings.text("Export Color Scheme…"), action: exportScheme)
            }
        }
        HStack(spacing: 2) {
            ForEach(Array(profile.palette.enumerated()), id: \.offset) { _, hex in
                if let color = TerminalColor(hex: hex) {
                    Rectangle().fill(Color(red: color.r, green: color.g, blue: color.b, opacity: color.a))
                }
            }
        }
        .frame(height: 14)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .accessibilityHidden(true)
    }

    private func importScheme() {
        guard let window = NSApp.keyWindow else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let scheme = try ColorSchemeStore.importScheme(from: url)
                schemes = ColorSchemeStore.allSchemes()
                apply(scheme)
            } catch {
                onError(error)
            }
        }
    }

    private func exportScheme() {
        guard let window = NSApp.keyWindow else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        let name = ColorSchemeStore.matching(profile, among: schemes)?.name ?? UIStrings.text("Custom")
        panel.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-") + ".json"
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try ColorSchemeStore.export(profile, name: url.deletingPathExtension().lastPathComponent, to: url)
            } catch {
                onError(error)
            }
        }
    }
}
