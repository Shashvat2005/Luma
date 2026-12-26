import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension SectionID {
    var label: LocalizedStringResource {
        switch self {
        case .discover: "Discover"
        case .library: "My Library"
        case .favourites: "Favourites"
        case .recent: "Recently Used"
        case .playlists: "Playlists"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .discover: "sparkles"
        case .library: "rectangle.stack"
        case .favourites: "heart"
        case .recent: "clock"
        case .playlists: "play.rectangle.on.rectangle"
        case .settings: "gearshape"
        }
    }
}

struct ContentView: View {
    @Bindable var model: WallpaperCoordinator
    @State private var query = ""
    @State private var targeted = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 172, ideal: 205, max: 255)
        } detail: {
            Group {
                if !model.loaded {
                    ProgressView("Opening library…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.onboarding {
                    WelcomeView(model: model)
                } else if let detail = model.detail {
                    DetailView(model: model, wallpaper: detail)
                } else {
                    switch model.section {
                    case .settings: SettingsView(model: model)
                    case .playlists: PlaylistsView(model: model)
                    default: Gallery(model: model, query: query)
                            .searchable(text: $query, prompt: "Search wallpapers")
                    }
                }
            }
            .navigationTitle(model.detail?.title ?? String(localized: (model.section ?? .discover).label))
            .toolbar {
                if model.detail != nil {
                    ToolbarItem(placement: .navigation) {
                        Button("Back", systemImage: "chevron.backward") { model.detail = nil }
                            .keyboardShortcut("[")
                    }
                }
                ToolbarItem {
                    Button("Import", systemImage: "plus") { model.chooseVideos() }
                        .labelStyle(.titleAndIcon)
                        .accessibilityIdentifier("import-video")
                        .disabled(model.busy != nil)
                }
            }
            .overlay(alignment: .bottom) {
                if let task = model.busy {
                    HStack(spacing: 12) {
                        if model.progress > 0 {
                            ProgressView(value: model.progress).frame(width: 130)
                        } else { ProgressView().controlSize(.small) }
                        Text(task)
                        Spacer()
                        Button("Cancel") { model.cancel() }
                    }
                    .padding(12).glassEffect(in: .rect(cornerRadius: 16)).padding()
                }
            }
        }
        .frame(minWidth: 810, minHeight: 580)
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius: 16).stroke(.tint, lineWidth: 3).padding(8)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard model.busy == nil, !urls.isEmpty else { return false }
            model.welcome()
            model.importVideos(urls)
            return true
        } isTargeted: { targeted = $0 }
        .onChange(of: model.section) { _, _ in
            if model.onboarding { model.welcome() }
            model.detail = nil
            model.hovered = nil
            query = ""
        }
        .onChange(of: phase, initial: true) { _, value in model.previewVisible = value == .active }
        .onDisappear { model.previewVisible = false }
        .onAppear { model.previewVisible = true }
        .alert("Luma couldn’t finish", isPresented: Binding(get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.errorMessage ?? "") }
        .alert("Replace this Apple aerial?", isPresented: Binding(get: { model.pending != nil },
                set: { if !$0 { model.pending = nil } }), presenting: model.pending) { request in
            Button("Back Up and Replace", role: .destructive) { model.confirm(request) }
            if model.recovery?.phase == .installed, model.recovery?.id == request.selection.id {
                Button("Check Installed Video Instead…") {
                    model.reviewInstalledVideo(VerifiedMovie(message: model.lockStatus, folder: request.folder,
                                                            companion: request.companion))
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { request in
            let review = request.companion == nil ? "" : String(localized: "\n\nLuma Player will check which video macOS has open. If the old video is still open, you can approve a one-time restart there.")
            Text("Replace \(request.name) with a silent movie of \(request.wallpaper.title)?\n\nTarget\n\(request.selection.movie.path)\n\nOriginal backup location\n\(model.storage.backups.appending(path: request.selection.movie.lastPathComponent).path)\n\nThis can affect the system desktop and screen saver across Spaces. Stop other wallpaper managers first. Use Restore Original Wallpaper to undo the change.\(review)")
        }
        .alert("Movie verified on disk", isPresented: Binding(get: { model.installedNotice != nil },
                set: { if !$0 { model.installedNotice = nil } }), presenting: model.installedNotice) { notice in
            Button("Check Wallpaper Player…") { model.reviewInstalledVideo(notice) }
            Button("Later", role: .cancel) {}
        } message: { notice in
            Text(notice.message)
        }
        .alert("Remove from Library?", isPresented: Binding(get: { model.removal != nil },
                set: { if !$0 { model.removal = nil } }), presenting: model.removal) { item in
            Button("Remove", role: .destructive) { model.remove(item) }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text("Luma will remove \(item.title) and its managed copy, if any. Referenced originals and lock screen backups stay in place.")
        }
    }
}

struct Sidebar: View {
    @Bindable var model: WallpaperCoordinator

    var body: some View {
        List(selection: $model.section) {
            ForEach([SectionID.discover, .library, .favourites, .recent, .playlists], id: \.self) { section in
                Label(section.label, systemImage: section.symbol).tag(section)
            }
            Section {
                Label("Settings", systemImage: "gearshape").tag(SectionID.settings)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top, alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(nsImage: LumaIcon.image)
                    .resizable()
                    .frame(width: 36, height: 36)
                    .accessibilityHidden(true)
                Text("Luma").font(.headline)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .overlay(alignment: .bottom) {
            if let current = model.current {
                HStack(spacing: 9) {
                    Poster(wallpaper: current).frame(width: 42, height: 34).clipShape(.rect(cornerRadius: 7))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(current.title).font(.headline).lineLimit(1)
                        Text(model.pauseReason?.label ?? String(localized: "On desktop"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button(model.preferences.paused ? "Resume" : "Pause",
                           systemImage: model.preferences.paused ? "play.fill" : "pause.fill") {
                        model.preferences.paused.toggle()
                    }
                    .labelStyle(.iconOnly).buttonStyle(.plain)
                }
                .padding(14)
            }
        }
    }
}

struct WelcomeView: View {
    let model: WallpaperCoordinator
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let sample = model.wallpapers.first(where: { $0.sample == "Solstice" }) {
                Poster(wallpaper: sample)
                    .frame(width: 450, height: 192)
                    .clipShape(.rect(cornerRadius: 16))
            }
            Text("Welcome to Luma").font(.largeTitle.bold())
            Text("Bring a video to your desktop. Try an original loop or drag a movie into your library. Everything stays on this Mac.")
                .font(.body).fixedSize(horizontal: false, vertical: true)
            Label("Control playback from the menu bar, even after closing this window.", systemImage: "menubar.rectangle")
            Label("Lock screen support is experimental and off by default. Review it in Settings.", systemImage: "lock")
            HStack {
                Button("Import a Video…") { model.welcome(); model.chooseVideos() }
                Spacer()
                Button("Explore Wallpapers") { model.welcome() }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("explore")
            }
            .controlSize(.large).padding(.top, 6)
        }
        .frame(width: 450, alignment: .leading).padding(24)
    }
}

#Preview {
    @Previewable @State var model = WallpaperCoordinator()
    ContentView(model: model)
        .frame(width: 1100, height: 760)
        .task { await model.start(); model.welcome() }
}
