import AppKit
import SwiftUI
import MilixCore

struct ProfileListView: View {
    let profiles: ProfileStore
    let settings: AppSettings
    @Binding var requestedSelection: String?
    @State private var ids: [String] = []
    @State private var names: [String: String] = [:]
    @State private var defaultID: String?
    @State private var selected: String?
    @State private var deletion: String?
    @State private var pendingName = ""
    @State private var renaming = false
    @State private var error: String?

    var body: some View {
        HSplitView {
            VStack(alignment: .leading, spacing: 8) {
                List(selection: $selected) {
                    ForEach(ids, id: \.self) { id in
                        HStack {
                            Text(names[id] ?? id)
                            if id == defaultID {
                                Spacer()
                                Image(systemName: "checkmark").accessibilityLabel(UIStrings.text("Default profile"))
                            }
                        }.tag(id)
                    }
                }
                HStack {
                    Button(action: add) { Image(systemName: "plus").accessibilityLabel(UIStrings.text("Add profile")) }
                    Button(action: requestDelete) { Image(systemName: "minus").accessibilityLabel(UIStrings.text("Delete profile")) }
                        .disabled(selected == nil || ids.count <= 1)
                    Menu {
                        Button(UIStrings.text("Import Tilix Profiles…"), action: importProfiles)
                        Divider()
                        Button(UIStrings.text("Duplicate"), action: duplicate)
                        Button(UIStrings.text("Rename…"), action: requestRename)
                        Button(UIStrings.text("Set as Default")) { if let selected { profiles.defaultProfileID = selected } }
                            .disabled(selected == defaultID)
                    } label: { Image(systemName: "ellipsis.circle").accessibilityLabel(UIStrings.text("Profile actions")) }
                    .disabled(selected == nil)
                }.padding(.horizontal, 6)
            }.frame(minWidth: 150, idealWidth: 185, maxWidth: 240)
            if let selected {
                ProfileEditorView(profiles: profiles, id: selected, onError: { error = $0.localizedDescription })
                    .id(selected)
                    .frame(minWidth: 390, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            refresh()
            applyRequestedSelection()
        }
        .onChange(of: requestedSelection) { _ in applyRequestedSelection() }
        .onReceive(NotificationCenter.default.publisher(for: ProfileStore.didChange)) { _ in refresh() }
        .alert(UIStrings.text("Rename Profile"), isPresented: $renaming) {
            TextField(UIStrings.text("Profile name"), text: $pendingName)
            Button(UIStrings.text("Rename")) { rename() }
            Button(UIStrings.text("Cancel"), role: .cancel) {}
        }
        .alert(UIStrings.text("Delete Profile?"), isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } })) {
            Button(UIStrings.text("Delete"), role: .destructive) { if let deletion { profiles.deleteProfile(id: deletion) }; deletion = nil }
            Button(UIStrings.text("Cancel"), role: .cancel) { deletion = nil }
        }
        .alert(UIStrings.text("Could Not Save Profile"), isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button(UIStrings.text("OK")) { error = nil }
        } message: { Text(error ?? "") }
    }

    private func applyRequestedSelection() {
        guard let requestedSelection, profiles.allProfileIDs().contains(requestedSelection) else { return }
        selected = requestedSelection
        self.requestedSelection = nil
    }

    private func refresh() {
        ids = profiles.allProfileIDs()
        names = Dictionary(uniqueKeysWithValues: ids.map { ($0, profiles.profile(id: $0).name) })
        defaultID = profiles.defaultProfileID
        if selected.map({ !ids.contains($0) }) ?? true { selected = profiles.defaultProfileID }
    }

    private func importProfiles() {
        guard let window = NSApp.keyWindow else { return }
        let panel = NSOpenPanel()
        let commands = addTilixImportCommandOption(to: panel)
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            do { selected = try profiles.importTilixProfiles(from: url, includeCommands: commands.state == .on).first?.id }
            catch { self.error = error.localizedDescription }
        }
    }

    private func add() {
        selected = profiles.createProfile(name: UIStrings.text("New Profile")).id
        requestRename()
    }

    private func duplicate() {
        guard let selected else { return }
        self.selected = profiles.duplicateProfile(id: selected).id
    }

    private func requestRename() {
        guard let selected else { return }
        pendingName = profiles.profile(id: selected).name
        renaming = true
    }

    private func rename() {
        let name = pendingName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let selected, !name.isEmpty else { return }
        var profile = profiles.profile(id: selected)
        profile.name = name
        do { try profiles.update(profile, id: selected) }
        catch { self.error = error.localizedDescription }
    }

    private func requestDelete() {
        guard let selected, ids.count > 1 else { return }
        if settings.promptOnDeleteProfile { deletion = selected }
        else { profiles.deleteProfile(id: selected) }
    }
}
