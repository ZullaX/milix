import AppKit
import SwiftUI
import MilixCore

private final class PreferencesSelection: ObservableObject {
    @Published var tab = "behavior"
    @Published var requestedProfile: String?
}

final class PreferencesWindowController: NSWindowController {
    private let selection = PreferencesSelection()

    init(settings: AppSettings, profiles: ProfileStore, preferredScreen: NSScreen? = nil) {
        let frame = NSRect(x: 0, y: 0, width: 900, height: 600)
        let window = NSWindow(contentRect: frame,
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        let view = NSHostingController(rootView: PreferencesView(settings: settings, profiles: profiles, selection: selection))
        view.view.frame = NSRect(origin: .zero, size: frame.size)
        window.contentViewController = view
        window.title = UIStrings.text("Milix Preferences")
        window.setContentSize(frame.size)
        window.contentMinSize = NSSize(width: 760, height: 460)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.center()
        if let preferredScreen { window.keepOnScreen(preferredScreen) }
    }

    required init?(coder: NSCoder) { nil }

    func show(profileID: String? = nil, editingEncodings: Bool = false) {
        if let profileID {
            selection.requestedProfile = profileID
            selection.tab = "profiles"
        } else if editingEncodings {
            selection.tab = "encodings"
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

private struct PreferencesView: View {
    let settings: AppSettings
    let profiles: ProfileStore
    @ObservedObject var selection: PreferencesSelection

    private let sections = [
        ("behavior", "Behavior", "gearshape"),
        ("appearance", "Appearance", "paintbrush"),
        ("quake", "Quake", "rectangle.topthird.inset.filled"),
        ("shortcuts", "Shortcuts", "keyboard"),
        ("profiles", "Profiles", "person.crop.rectangle"),
        ("advanced", "Advanced", "slider.horizontal.3"),
        ("encodings", "Encodings", "character.book.closed")
    ]

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(sections, id: \.0) { section in
                    Button { selection.tab = section.0 } label: {
                        Label(UIStrings.text(section.1), systemImage: section.2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(selection.tab == section.0 ? Color.accentColor.opacity(0.18) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection.tab == section.0 ? .isSelected : [])
                }
                Spacer()
            }
            .padding(12)
            .frame(width: 188)
            Divider()
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(12)
        }
        .frame(minWidth: 760, minHeight: 460)
    }

    @ViewBuilder private var page: some View {
        switch selection.tab {
        case "appearance": GlobalPreferencesView(settings: settings, page: .appearance)
        case "quake": GlobalPreferencesView(settings: settings, page: .quake)
        case "shortcuts": KeybindingsPreferencesView()
        case "profiles": ProfileListView(profiles: profiles, settings: settings, requestedSelection: $selection.requestedProfile)
        case "encodings": GlobalPreferencesView(settings: settings, page: .encodings)
        case "advanced": GlobalPreferencesView(settings: settings, page: .advanced)
        default: GlobalPreferencesView(settings: settings, page: .behavior)
        }
    }

}

func preferenceName(_ value: String) -> String {
    value.replacingOccurrences(of: "-", with: " ").capitalized
}

func preferencePicker<Option>(_ label: String, _ binding: Binding<Option>) -> some View
    where Option: CaseIterable & Hashable & RawRepresentable, Option.RawValue == String {
    Picker(UIStrings.text(label), selection: binding) {
        ForEach(Array(Option.allCases), id: \.self) { value in Text(UIStrings.text(preferenceName(value.rawValue))).tag(value) }
    }
}

func preferenceNumber(_ label: String, _ binding: Binding<Int>, in range: ClosedRange<Int>) -> some View {
    Stepper(value: binding, in: range) {
        TextField(UIStrings.text(label), value: binding, format: .number.grouping(.never))
            .frame(width: 250)
    }
}

func preferenceList(_ label: String, _ binding: Binding<[String]>) -> some View {
    VStack(alignment: .leading) {
        Text(UIStrings.text(label))
        TextEditor(text: Binding(get: { binding.wrappedValue.joined(separator: "\n") },
                                 set: { binding.wrappedValue = $0.components(separatedBy: .newlines) }))
            .frame(minHeight: 65, idealHeight: 82)
            .border(.secondary.opacity(0.25))
            .accessibilityLabel(UIStrings.text(label))
    }
}
