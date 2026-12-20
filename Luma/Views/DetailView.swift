import SwiftUI

struct DisplayPicker: View {
    @Bindable var model: WallpaperCoordinator
    var body: some View {
        Picker("Display", selection: $model.display) {
            Text("All Displays").tag("*")
            ForEach(model.screens, id: \.displayKey) { screen in Text(screen.localizedName).tag(screen.displayKey) }
        }
    }
}

struct ScalingPicker: View {
    @Bindable var model: WallpaperCoordinator
    var body: some View {
        Picker("Scaling", selection: $model.preferences.scaling) {
            Text("Fill").tag(Scaling.fill)
            Text("Fit").tag(Scaling.fit)
            Text("Custom Crop").tag(Scaling.crop)
        }
        if model.preferences.scaling == .crop {
            Slider(value: $model.cropX) { Text("Horizontal position") }
            Slider(value: $model.cropY) { Text("Vertical position") }
        }
    }
}

struct DetailView: View {
    @Bindable var model: WallpaperCoordinator
    let wallpaper: Wallpaper
    @State private var lock = false
    @State private var trimming = false
    @State private var start = 0.0
    @State private var end = 1.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Picker("Preview", selection: $lock) {
                    Text("Desktop").tag(false)
                    Text("Lock Screen").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 260).frame(maxWidth: .infinity)
                PreviewSurface(model: model, wallpaper: wallpaper, detail: true, lock: lock)
                    .aspectRatio(16 / 9, contentMode: .fit).frame(maxHeight: 460)
                if lock {
                    Text("Appearance preview only. macOS controls the clock, playback and authentication.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(wallpaper.title).font(.title2.bold()).lineLimit(2)
                        MovieSummary(video: wallpaper.metadata)
                    }
                    Spacer()
                    Text(wallpaper.metadata.codec)
                    Text(wallpaper.metadata.bytes, format: .byteCount(style: .file))
                    FavouriteButton(model: model, wallpaper: wallpaper)
                    Menu("More", systemImage: "ellipsis.circle") {
                        WallpaperActions(model: model, wallpaper: wallpaper)
                    }.labelStyle(.iconOnly).menuStyle(.borderlessButton).fixedSize()
                }
                Divider()
                if model.url(for: wallpaper) != nil {
                    HStack(spacing: 12) {
                        Button("Set Desktop") { model.applyDesktop(wallpaper) }
                            .buttonStyle(.borderedProminent).accessibilityIdentifier("set-desktop")
                        Button("Set Lock Screen…") { model.checkLock(wallpaper) }
                        Button("Set Both…") { model.checkLock(wallpaper, both: true) }
                        Spacer()
                        Button("Trim…", systemImage: "scissors") { trimming.toggle() }
                            .disabled(wallpaper.metadata.duration < 0.4)
                    }
                    .controlSize(.large).disabled(model.busy != nil)
                    if !model.preferences.experiment {
                        Text("Lock screen actions open Settings for a one-time review of the experimental integration.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    if trimming {
                        VStack(alignment: .leading) {
                            Slider(value: $start, in: 0...max(0.001, end - 0.2)) {
                                Text("Start \(start, format: .number.precision(.fractionLength(2))) s")
                            }
                            Slider(value: $end, in: min(start + 0.2, wallpaper.metadata.duration - 0.001)...wallpaper.metadata.duration) {
                                Text("End \(end, format: .number.precision(.fractionLength(2))) s")
                            }
                            HStack {
                                Poster(wallpaper: wallpaper).frame(width: 84, height: 48).clipShape(.rect(cornerRadius: 8))
                                Button("Use Start Frame When Paused") { model.choosePoster(wallpaper, seconds: start) }
                                Spacer()
                                Button("Save Trimmed Copy") { model.trim(wallpaper, range: start..<end) }
                                    .disabled(end - start < 0.2)
                            }.disabled(model.busy != nil)
                        }
                    }
                    VStack(alignment: .leading) {
                        DisplayPicker(model: model)
                        ScalingPicker(model: model)
                    }
                    .disabled(lock)
                } else {
                    Button("Locate Missing Video…") { model.chooseVideos(relink: wallpaper) }
                }
            }
            .padding(28)
        }
        .onAppear { end = wallpaper.metadata.duration }
    }
}
