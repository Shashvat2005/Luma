import SwiftUI
import AppKit

struct Poster: View {
    let wallpaper: Wallpaper

    var body: some View {
        Color.black.overlay {
            if let image = NSImage(data: wallpaper.thumbnail) {
                Image(nsImage: image).resizable().scaledToFill()
            }
        }
        .clipped().accessibilityHidden(true)
    }
}

struct MoviePreview: NSViewRepresentable {
    let url: URL
    let wallpaper: Wallpaper
    let config: DisplayConfiguration
    let speed: Double

    func makeNSView(context: Context) -> LoopView { LoopView(frame: .zero) }

    func updateNSView(_ view: LoopView, context: Context) {
        view.configuration = config
        view.speed = Float(speed)
        view.load(url, metadata: wallpaper.metadata, thumbnail: wallpaper.thumbnail)
        view.playing = true
    }

    static func dismantleNSView(_ view: LoopView, coordinator: ()) { view.stop() }
}

struct PreviewSurface: View {
    let model: WallpaperCoordinator
    let wallpaper: Wallpaper
    var detail = false
    var lock = false
    @State private var playing = true
    @State private var onScreen = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Poster(wallpaper: wallpaper)
            .overlay {
                if let url = model.url(for: wallpaper), playing && onScreen && model.previewVisible &&
                    !model.suspended && model.hovered == nil && !model.onboarding {
                    MoviePreview(url: url, wallpaper: wallpaper,
                                 config: DisplayConfiguration(id: wallpaper.id, scaling: detail && !lock ? model.preferences.scaling : .fill,
                                                              cropX: model.cropX, cropY: model.cropY),
                                 speed: detail && !lock ? model.preferences.speed : 1)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) {
                if lock {
                    VStack(spacing: 0) {
                        Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day()).font(.title3.weight(.medium))
                        Text(Date.now, format: .dateTime.hour().minute()).font(.system(size: 58, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(.white).shadow(color: .black.opacity(0.45), radius: 7, y: 3)
                    .padding(.top, 36).allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if model.url(for: wallpaper) != nil && !model.suspended {
                    Button(playing ? "Pause Preview" : "Play Preview", systemImage: playing ? "pause.fill" : "play.fill") {
                        playing.toggle()
                    }
                    .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
                    .controlSize(.large).padding(16)
                }
            }
            .clipShape(.rect(cornerRadius: 18))
            .onScrollVisibilityChange(threshold: 0.1) { onScreen = $0 }
            .onAppear { playing = !reduceMotion }
    }
}

struct Gallery: View {
    @Bindable var model: WallpaperCoordinator
    let query: String
    @State private var sort = 0
    @State private var filter = 0

    var items: [Wallpaper] {
        var result = model.wallpapers.filter { item in
            switch model.section {
            case .discover: item.sample != nil
            case .favourites: item.favourite
            case .recent: item.lastUsed != nil
            default: true
            }
        }
        result = result.filter { item in
            (query.isEmpty || item.title.localizedStandardContains(query)) &&
                (filter == 0 || (filter == 1 && item.sample == nil) || (filter == 2 && item.metadata.width >= 3840)
                 || (filter == 3 && item.bookmark != nil))
        }
        if model.section == .recent {
            result.sort { ($0.lastUsed ?? .distantPast) > ($1.lastUsed ?? .distantPast) }
        } else if sort == 1 {
            result.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        } else if sort == 2 {
            result.sort { $0.metadata.width > $1.metadata.width }
        } else if model.section == .discover {
            result.sort { $0.added < $1.added }
        }
        return result
    }

    var body: some View {
        let list = items
        let featured = list.first(where: { $0.id == model.selection?.id }) ?? list.first
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let featured {
                        VStack(alignment: .leading, spacing: 14) {
                            PreviewSurface(model: model, wallpaper: featured)
                                .frame(height: min(455, max(100, floor((geometry.size.width - 56) / 2.28))))
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(featured.title).font(.title2.bold()).lineLimit(1)
                                    MovieSummary(video: featured.metadata)
                                }
                                Spacer(minLength: 10)
                                Button("Preview") { model.detail = featured }.accessibilityIdentifier("preview-detail")
                                if model.url(for: featured) != nil {
                                    Button("Set Desktop") { model.applyDesktop(featured) }
                                        .buttonStyle(.borderedProminent).disabled(model.busy != nil)
                                } else {
                                    Button("Locate…") { model.chooseVideos(relink: featured) }
                                }
                            }
                            .controlSize(.large)
                        }
                    }
                    HStack {
                        Text(model.section == .discover ? "Luma Originals" : "Wallpapers").font(.title3.bold())
                        Spacer()
                        if model.section != .discover {
                            Picker("Filter", selection: $filter) {
                                Text("All Videos").tag(0)
                                Text("Imported").tag(1)
                                Text("4K").tag(2)
                                Text("Referenced").tag(3)
                            }.labelsHidden().fixedSize()
                        }
                        if model.section != .recent {
                            Menu("Sort", systemImage: "arrow.up.arrow.down") {
                                Picker("Sort by", selection: $sort) {
                                    Text(model.section == .discover ? "Original Order" : "Newest First").tag(0)
                                    Text("Name").tag(1)
                                    Text("Resolution").tag(2)
                                }
                            }.menuStyle(.borderlessButton).fixedSize()
                        }
                    }
                    .padding(.top, 6)
                    if list.isEmpty {
                        ContentUnavailableView {
                            Label("No wallpapers here", systemImage: "rectangle.stack")
                        } description: {
                            Text("Try another search or filter, mark a favourite, or import a local video.")
                        } actions: {
                            Button("Select Video…") { model.chooseVideos() }
                        }
                        .frame(maxWidth: .infinity, minHeight: 300)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 212, maximum: 350), spacing: 18)],
                                  alignment: .leading, spacing: 22) {
                            ForEach(list) { wallpaper in
                                WallpaperCard(model: model, wallpaper: wallpaper, selected: featured?.id == wallpaper.id)
                            }
                        }
                    }
                }
                .frame(width: max(100, geometry.size.width - 56))
                .padding(.horizontal, 28).padding(.vertical, 20)
            }
        }
        .onChange(of: model.section) { _, _ in filter = 0 }
    }
}

struct MovieSummary: View {
    let video: VideoMetadata
    var body: some View {
        HStack(spacing: 10) {
            Text(video.resolution)
            Text("\(video.fps, format: .number.precision(.fractionLength(0...2))) fps")
            Text(Duration.seconds(video.duration), format: .time(pattern: .minuteSecond))
        }
        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
    }
}

struct WallpaperCard: View {
    let model: WallpaperCoordinator
    let wallpaper: Wallpaper
    let selected: Bool
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                model.hovered = nil
                if selected { model.detail = wallpaper } else { model.selection = wallpaper }
            } label: {
                Poster(wallpaper: wallpaper)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay {
                        if model.hovered == wallpaper.id, let url = model.url(for: wallpaper), !model.suspended,
                           model.previewVisible, !reduceMotion {
                            MoviePreview(url: url, wallpaper: wallpaper,
                                         config: DisplayConfiguration(id: wallpaper.id, scaling: .fill), speed: 1)
                        }
                    }
                    .overlay(alignment: .bottomLeading) {
                        Text(wallpaper.metadata.resolution).font(.caption2.weight(.medium))
                            .foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 4)
                            .background(.black.opacity(0.55), in: .capsule).padding(9)
                    }
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12).strokeBorder(.tint, lineWidth: selected ? 2 : 0)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(wallpaper.title)
            HStack {
                if model.isActive(wallpaper) {
                    Image(systemName: "desktopcomputer").foregroundStyle(.tint).accessibilityLabel("On desktop")
                }
                if model.url(for: wallpaper) == nil { Image(systemName: "externaldrive.badge.exclamationmark") }
                Text(wallpaper.title).lineLimit(1).font(.headline)
                Spacer()
                FavouriteButton(model: model, wallpaper: wallpaper)
            }
            .padding(.horizontal, 2)
        }
        .onHover { hovering = $0 }
        .task(id: hovering) {
            if hovering && !selected && !reduceMotion {
                do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                model.hovered = wallpaper.id
            } else if model.hovered == wallpaper.id { model.hovered = nil }
        }
        .onDisappear { if model.hovered == wallpaper.id { model.hovered = nil } }
        .contextMenu { WallpaperActions(model: model, wallpaper: wallpaper) }
    }
}

struct FavouriteButton: View {
    let model: WallpaperCoordinator
    let wallpaper: Wallpaper
    var body: some View {
        Button(wallpaper.favourite ? "Remove from Favourites" : "Add to Favourites",
               systemImage: wallpaper.favourite ? "heart.fill" : "heart") {
            wallpaper.favourite.toggle()
            model.save()
        }
        .buttonStyle(.plain).labelStyle(.iconOnly)
        .foregroundStyle(wallpaper.favourite ? Color.pink : Color.secondary)
    }
}

struct WallpaperActions: View {
    let model: WallpaperCoordinator
    let wallpaper: Wallpaper
    var body: some View {
        Button("Preview") { model.detail = wallpaper }
        if let url = model.url(for: wallpaper) {
            Button("Set Desktop") { model.applyDesktop(wallpaper) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        } else { Button("Locate Video…") { model.chooseVideos(relink: wallpaper) } }
        if !model.playlists.isEmpty {
            Menu("Playlists") {
                ForEach(model.playlists) { list in
                    Toggle(list.title, isOn: Binding(get: { list.members.contains(wallpaper.id) }, set: { included in
                        if included { list.members.append(wallpaper.id) } else { list.members.removeAll { $0 == wallpaper.id } }
                        model.save()
                    }))
                }
            }
        }
        if wallpaper.sample == nil {
            Button("Remove from Library…", role: .destructive) { model.removal = wallpaper }
                .disabled(model.busy != nil)
        }
    }
}
