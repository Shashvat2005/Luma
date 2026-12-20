import SwiftUI

struct PlaylistsView: View {
    @Bindable var model: WallpaperCoordinator
    @State private var name = ""
    @State private var removing: Playlist?
    var body: some View {
        Form {
            Section {
                HStack {
                    TextField("New playlist name", text: $name)
                    Button("Create Playlist") {
                        model.createPlaylist(name.trimmingCharacters(in: .whitespacesAndNewlines))
                        name = ""
                    }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            } footer: { Text("Select videos in playback order. Rotation changes the desktop across all displays.") }
            ForEach(model.playlists) { list in
                PlaylistEditor(model: model, list: list, removing: $removing)
            }
        }
        .formStyle(.grouped)
        .alert("Delete playlist?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
               presenting: removing) { list in
            Button("Delete", role: .destructive) { model.deletePlaylist(list) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("The videos will stay in your library.") }
    }
}

struct PlaylistEditor: View {
    let model: WallpaperCoordinator
    @Bindable var list: Playlist
    @Binding var removing: Playlist?
    var body: some View {
        let active = model.preferences.rotation == list.id
        Section {
            DisclosureGroup("Choose Videos (\(list.members.count))") {
                ForEach(model.wallpapers) { wallpaper in
                    HStack {
                        Toggle(wallpaper.title, isOn: Binding(get: { list.members.contains(wallpaper.id) }, set: { include in
                            if include { list.members.append(wallpaper.id) }
                            else { list.members.removeAll { $0 == wallpaper.id } }
                            model.save()
                        }))
                        if let position = list.members.firstIndex(of: wallpaper.id) {
                            Text(position + 1, format: .number).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .disabled(active)
            Toggle("Day and Night", isOn: $list.dayNight).disabled(active)
            if list.dayNight {
                Text("The first video starts at 7 AM and the second at 7 PM, local time.").foregroundStyle(.secondary)
            } else {
                Stepper("Change every \(list.minutes) min", value: $list.minutes, in: 1...1440)
                    .disabled(active)
                Toggle("Shuffle", isOn: $list.shuffle).disabled(active)
            }
            HStack {
                Button(active ? "Stop Rotation" : "Start Rotation") {
                    model.save()
                    if active { model.stopRotation() } else { model.beginRotation(list) }
                }
                .disabled(!active && (list.members.isEmpty || (list.dayNight && list.members.count != 2)))
                if active, let next = model.preferences.nextChange {
                    Text("Next change \(next, format: .dateTime.hour().minute())").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Delete Playlist…", role: .destructive) { removing = list }
            }
        } header: { Text(list.title) }
    }
}
