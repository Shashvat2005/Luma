import AppKit
import SwiftData
import SwiftUI
import OSLog
import ServiceManagement
import UniformTypeIdentifiers

enum SectionID: Hashable {
    case discover, library, favourites, recent, playlists, settings
}

struct Installation: Identifiable {
    let id = UUID()
    let wallpaper: Wallpaper
    let selection: AerialSelection
    let source: LockMovieSource
    let name: String
    let both: Bool
    let folder: FileAccess
    let companion: FileAccess?
}

/// Keep the user's temporary grants through a review or recovery notice.
struct VerifiedMovie {
    let message: String
    let folder: FileAccess
    let companion: FileAccess?
}

@MainActor @Observable
final class WallpaperCoordinator {
    let storage: Storage
    let library: LibraryService
    let desktop = DesktopWallpaperEngine()
    let monitor = PowerMonitor()
    let lock: LockScreenEngine
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: "Luma", category: "Application")
    private var container: ModelContainer?
    private var context: ModelContext? { container?.mainContext }
    private var operation: Task<Void, Never>?
    private var schedule: Task<Void, Never>?
    private var started = false
    var loaded = false
    private var access: [UUID: FileAccess] = [:]
    private var power = PowerState()
    private let isolated: Bool
    var preferences: Preferences {
        didSet {
            do { try preferences.save(defaults) } catch { report(error) }
            updatePlayback()
            if oldValue.mode != preferences.mode { reconcile() }
        }
    }
    var wallpapers: [Wallpaper] = []
    var playlists: [Playlist] = []
    var section: SectionID? = .discover
    var selection: Wallpaper?
    var detail: Wallpaper?
    var pending: Installation?
    var removal: Wallpaper?
    var screens = NSScreen.screens
    var display = "*"
    var cropX = 0.5
    var cropY = 0.5
    private(set) var pauseReason: PlaybackPause?
    var suspended: Bool { pauseReason != nil }
    var busy: String?
    var progress = 0.0
    var errorMessage: String?
    var lockStatus = String(localized: "Check the selected aerial before replacing a movie.")
    private(set) var aerialDiagnostics: AerialDiagnostics?
    private var setupFolder: FileAccess?
    private var choosingFolder = false
    private var requestedWallpaperID: UUID?
    private(set) var requestedBoth = false
    var installedNotice: VerifiedMovie?
    private(set) var lockProgress = LockProgress()
    private var refreshObserver: NSObjectProtocol?
    var recovery: WallpaperBackup?
    var log: [String] = []
    var loginEnabled = SMAppService.mainApp.status == .enabled
    var onboarding = false
    var previewVisible = true
    var hovered: UUID?
    var usage: [Int64] = []
    var reviewLock = false
    var activePlaylist: Playlist? { playlists.first { $0.id == preferences.rotation } }
    var current: Wallpaper? {
        let key = screens.first?.displayKey ?? "*"
        let id = (preferences.displays[key] ?? preferences.displays["*"] ?? preferences.displays.values.first)?.id
        return wallpapers.first { $0.id == id }
    }

    init(testing: Bool = false) {
        let test = testing || ProcessInfo.processInfo.arguments.contains("--ui-testing") ||
            NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil ||
            ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        isolated = test
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let paths = test ? Storage(support: root, cache: root.appending(path: "Cache")) : Storage()
        storage = paths
        library = LibraryService(storage: paths)
        let store = AerialStore(root: test ? root.appending(path: "Fixture") : AerialStore.userFolder,
                                majorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
        lock = LockScreenEngine(store: store, support: paths.support)
        let prefs = test ? UserDefaults(suiteName: UUID().uuidString) ?? .standard : .standard
        defaults = prefs
        preferences = Preferences()
        do {
            preferences = try Preferences.load(prefs)
            let schema = Schema([Wallpaper.self, Playlist.self])
            let directory = paths.support.appending(path: "Database")
            if !test { try Files.directory(directory) }
            let config = test ? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true) :
                ModelConfiguration(schema: schema, url: directory.appending(path: "Luma.store"), cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [config])
            self.container = container
            wallpapers = try container.mainContext.fetch(FetchDescriptor<Wallpaper>(sortBy: [SortDescriptor(\.added, order: .reverse)]))
            playlists = try container.mainContext.fetch(FetchDescriptor<Playlist>(sortBy: [SortDescriptor(\.title)]))
        } catch { report(error) }
    }

    func start() async {
        guard !started else { return }
        if !isolated { observeRefresh() }
        guard context != nil else {
            loaded = true
            section = .settings
            do { recovery = try await lock.record(); loadLockProgress() }
            catch { lockProgress.advance(.recoveryRequired); report(error) }
            return
        }
        started = true
        desktop.onRecovery = { [weak self] action in
            guard let self else { return }
            switch action {
            case .resume: self.record(String(localized: "Desktop playback stalled. Retrying playback."))
            case .rebuild: self.record(String(localized: "Recreated a stalled desktop player."))
            case .exhausted:
                self.report(LumaError(String(localized: "A desktop video stopped responding. Check that the file is available, then choose Set Desktop to restart it. Your lock screen is unchanged.")))
            }
        }
        monitor.changed = { [weak self] state in
            self?.power = state
            self?.updatePlayback()
        }
        monitor.occlusionChanged = { [weak self] in self?.desktop.refresh() }
        monitor.screensChanged = { [weak self] in
            self?.screens = NSScreen.screens
            self?.reconcile()
        }
        monitor.start()
        updatePlayback()
        do {
            recovery = try await lock.record()
            loadLockProgress()
            if lockProgress.stage == .recoveryRequired { section = .settings }
        } catch {
            lockProgress.advance(.recoveryRequired)
            report(error)
        }
        for name in LocalCatalog.names where !wallpapers.contains(where: { $0.sample == name }) {
            do {
                let item = try await library.ingest(LocalCatalog.url(name), known: [], reference: false, sample: name)
                try insert(item)
            } catch { report(error) }
        }
        selection = current ?? wallpapers.first { $0.sample == LocalCatalog.names.first }
        if wallpapers.contains(where: { $0.sample == nil }) && section == .discover { section = .library }
        await refreshFiles()
        loaded = true
        onboarding = section != .settings && !defaults.bool(forKey: "welcomed")
        await restoreDisplays()
        scheduleRotation()
    }

    func welcome() {
        defaults.set(true, forKey: "welcomed")
        onboarding = false
    }

    func shutdown() {
        operation?.cancel()
        schedule?.cancel()
        desktop.stop()
        monitor.stop()
        if let refreshObserver { DistributedNotificationCenter.default().removeObserver(refreshObserver) }
        refreshObserver = nil
        access.removeAll()
        endLockSetup()
    }

    func updatePlayback() {
        let reason = power.pauseReason(preferences)
        if reason != pauseReason {
            pauseReason = reason
            if !desktop.surfaces.isEmpty {
                if let reason { record(String(localized: "Desktop paused. \(reason.label)")) }
                else { record(String(localized: "Desktop playback resumed.")) }
            }
        }
        desktop.suspended = suspended
        desktop.speed = Float(preferences.speed)
        desktop.pauseCovered = preferences.pauseCovered
    }

    func record(_ text: String) {
        logger.info("\(text, privacy: .private)")
        log = Array((log + [Date.now.formatted() + "  " + text]).suffix(80))
    }

    func report(_ error: Error) {
        guard !(error is CancellationError) else { return }
        errorMessage = error.localizedDescription
        record(error.localizedDescription)
    }

    func perform(_ title: String, action: @escaping @MainActor () async throws -> Void) {
        guard operation == nil else { return }
        busy = title
        progress = 0
        operation = Task {
            defer { busy = nil; operation = nil }
            do { try await action() } catch { report(error) }
        }
    }

    func cancel() { operation?.cancel() }

    var progressHandler: VideoProcessingService.ProgressHandler {
        { [weak self] value in await self?.setProgress(value) }
    }
    private func setProgress(_ value: Double) { progress = value }
    func url(for wallpaper: Wallpaper) -> URL? { access[wallpaper.id]?.url }
    func isActive(_ wallpaper: Wallpaper) -> Bool { preferences.displays.values.contains { $0.id == wallpaper.id } }

    private func resolve(_ wallpaper: Wallpaper) async throws {
        access[wallpaper.id] = try await library.resolve(id: wallpaper.id, ext: wallpaper.ext,
                                                        bookmark: wallpaper.bookmark, sample: wallpaper.sample)
    }

    private func refreshFiles() async {
        for wallpaper in wallpapers {
            do { try await resolve(wallpaper) }
            catch {
                access[wallpaper.id] = nil
                record(error.localizedDescription)
            }
        }
    }

    private func insert(_ item: LibraryItem) throws {
        guard let context else { throw LumaError(String(localized: "Library unavailable. Reopen Luma after checking disk space.")) }
        let wallpaper = Wallpaper(item)
        context.insert(wallpaper)
        do { try context.save() } catch { context.rollback(); throw error }
        wallpapers.insert(wallpaper, at: 0)
    }

    func save() {
        do { try context?.save() } catch { report(error) }
    }

    func chooseVideos(relink: Wallpaper? = nil) {
        guard busy == nil, context != nil else { return }
        if onboarding { welcome() }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie]
        panel.allowsMultipleSelection = relink == nil
        panel.begin { [weak self] response in
            guard response == .OK, let self else { return }
            if let relink, let url = panel.url {
                self.perform(String(localized: "Checking original…")) {
                    let item = try await self.library.ingest(url, known: [], reference: true)
                    guard item.digest == relink.digest else { throw LumaError(String(localized: "Choose the same video that was originally imported.")) }
                    relink.bookmark = item.bookmark
                    try await self.resolve(relink)
                    self.save()
                    await self.restoreDisplays()
                }
            } else { self.importVideos(panel.urls) }
        }
    }

    func importVideos(_ urls: [URL]) {
        let references = preferences.referenceFiles
        perform(String(localized: "Importing videos…")) {
            var failures: [String] = []
            for (index, url) in urls.enumerated() {
                try Task.checkCancellation()
                do { try await self.add(url, reference: references) }
                catch { failures.append(url.lastPathComponent + " — " + error.localizedDescription) }
                self.progress = Double(index + 1) / Double(urls.count)
            }
            if !failures.isEmpty { throw LumaError(failures.joined(separator: "\n")) }
        }
    }

    private func add(_ url: URL, reference: Bool) async throws {
        let item = try await library.ingest(url, known: Set(wallpapers.map(\.digest)), reference: reference)
        do { try insert(item) } catch {
            if !reference { try await library.removeCopy(item.id, ext: item.ext) }
            throw error
        }
        if let added = wallpapers.first {
            try await resolve(added)
            selection = added
            section = .library
            record(String(localized: "Video imported."))
        }
    }

    func choosePoster(_ wallpaper: Wallpaper, seconds: Double) {
        guard let url = url(for: wallpaper) else { return }
        perform(String(localized: "Extracting still frame…")) {
            let data = try await VideoProcessingService.shared.thumbnail(url, at: seconds)
            try Task.checkCancellation()
            wallpaper.thumbnail = data
            self.save()
            for surface in self.desktop.surfaces.values where surface.view.configuration?.id == wallpaper.id {
                surface.view.setPoster(data)
            }
        }
    }

    func trim(_ wallpaper: Wallpaper, range: Range<Double>) {
        guard let url = url(for: wallpaper) else { return }
        perform(String(localized: "Creating trimmed copy…")) {
            let output = self.storage.prepared.appending(path: UUID().uuidString + ".mov")
            defer { try? FileManager.default.removeItem(at: output) }
            _ = try await VideoProcessingService.shared.prepare(url, to: output, trim: range, progress: self.progressHandler)
            try await self.add(output, reference: false)
            self.selection?.title = String(localized: "\(wallpaper.title) (Trimmed)")
            self.save()
            self.detail = nil
        }
    }

    func remove(_ wallpaper: Wallpaper) {
        guard wallpaper.sample == nil, let context else { return }
        let id = wallpaper.id
        let managed = wallpaper.bookmark == nil
        let ext = wallpaper.ext
        let keep = preferences.displays.filter { $0.value.id != id }
        for list in playlists { list.members.removeAll { $0 == id } }
        context.delete(wallpaper)
        do { try context.save() } catch { context.rollback(); report(error); return }
        detail = nil
        wallpapers.removeAll { $0.id == id }
        selection = wallpapers.first
        preferences.displays = keep
        access[id] = nil
        reconcile()
        if managed {
            Task {
                do { try await library.removeCopy(id, ext: ext) } catch { report(error) }
            }
        }
    }

    func applyDesktop(_ wallpaper: Wallpaper, automatic: Bool = false) {
        let target = display
        perform(String(localized: "Preparing desktop…")) {
            try await self.apply(wallpaper, target: automatic ? "*" : target, manual: !automatic)
            if !automatic { self.stopRotation() }
        }
    }

    private func apply(_ wallpaper: Wallpaper, target: String, manual: Bool = true) async throws {
        guard let source = url(for: wallpaper) else { throw LumaError(String(localized: "Locate this video before applying it.")) }
        let video = try await library.optimized(source, id: wallpaper.id, metadata: wallpaper.metadata,
                                                mode: preferences.mode, progress: progressHandler)
        try Task.checkCancellation()
        let config = DisplayConfiguration(id: wallpaper.id, scaling: preferences.scaling, cropX: cropX, cropY: cropY)
        let targets = screens.filter { target == "*" || $0.displayKey == target }
        guard !targets.isEmpty else { throw LumaError(String(localized: "The selected display is disconnected.")) }
        if manual { monitor.userRequestedPlayback() }
        for screen in targets {
            desktop.show(video, metadata: wallpaper.metadata, thumbnail: wallpaper.thumbnail,
                         on: screen, configuration: config, fade: preferences.fade, reload: manual)
        }
        if target == "*" { preferences.displays = ["*": config] } else { preferences.displays[target] = config }
        wallpaper.lastUsed = .now
        selection = wallpaper
        save()
        record(String(localized: "Desktop selection updated."))
    }

    private func reconcile() {
        desktop.retainDisplays(Set(screens.map(\.displayKey)))
        if !screens.contains(where: { $0.displayKey == display }) { display = "*" }
        guard started else { return }
        Task {
            await refreshFiles()
            await restoreDisplays()
        }
    }

    private func restoreDisplays() async {
        var keep: Set<String> = []
        for screen in screens {
            let key = screen.displayKey
            guard let config = preferences.displays[key] ?? preferences.displays["*"],
                  let wallpaper = wallpapers.first(where: { $0.id == config.id }),
                  let source = url(for: wallpaper) else { continue }
            do {
                let mode = preferences.mode
                let video = try await library.optimized(source, id: wallpaper.id, metadata: wallpaper.metadata,
                                                        mode: mode, progress: { _ in })
                guard mode == preferences.mode, config == (preferences.displays[key] ?? preferences.displays["*"]),
                      screens.contains(where: { $0.displayKey == key }) else { return }
                desktop.show(video, metadata: wallpaper.metadata, thumbnail: wallpaper.thumbnail, on: screen,
                             configuration: config, fade: preferences.fade)
                keep.insert(key)
            } catch { report(error) }
        }
        desktop.retainDisplays(keep)
    }

    private var confirmationID: String? {
        guard let recovery else { return nil }
        return recovery.stagingID.uuidString + "." + recovery.phase.rawValue
    }

    private func loadLockProgress() {
        let confirmed = confirmationID.map { defaults.string(forKey: "confirmedLockTransaction") == $0 } ?? false
        let black = confirmationID.map { defaults.string(forKey: "blackAfterUnlockTransaction") == $0 } ?? false
        let blackLock = confirmationID.map { defaults.string(forKey: "blackLockTransaction") == $0 } ?? false
        lockProgress.load(recovery, confirmed: confirmed, blackAfterUnlock: black, blackOnLock: blackLock)
        if let stage = lockProgress.stage { lockStatus = stage.label }
    }

    func showPlaybackSettings() {
        reviewLock = true
        detail = nil
        section = .settings
    }

    private func runTransaction(_ work: (@escaping LockScreenEngine.Progress) async throws -> Void) async throws {
        let (events, continuation) = AsyncStream.makeStream(of: LockStage.self)
        let tracker = Task { @MainActor in
            for await stage in events {
                self.lockProgress.advance(stage)
                self.busy = stage.label
                self.record(stage.label)
            }
        }
        do {
            try await work { stage in continuation.yield(stage) }
            continuation.finish()
            await tracker.value
            recovery = try await lock.record()
        } catch {
            continuation.finish()
            await tracker.value
            lockStatus = error.localizedDescription
            do {
                recovery = try await lock.record()
                lockProgress.load(recovery)
                if recovery != nil && !(error is CancellationError) { lockProgress.advance(.recoveryRequired) }
            } catch {
                lockProgress.advance(.recoveryRequired)
                record(error.localizedDescription)
            }
            throw error
        }
    }

    func reviewInstalledVideo(_ notice: VerifiedMovie) {
        showPlaybackSettings()
        prepareRefresh(in: notice.folder, companion: notice.companion)
    }

    /// Validate the journal and both movies. Inspection never authorizes a restart.
    private func prepareRefresh(in folder: FileAccess, companion: FileAccess? = nil) {
        guard let saved = recovery else { return }
        perform(String(localized: "Checking the backup and installed movie…")) {
            defer { withExtendedLifetime(folder) {} }
            try await self.openPlayerReview(saved, companion: companion)
        }
    }

    private func openPlayerReview(_ saved: WallpaperBackup, companion: FileAccess?) async throws {
        let request: RefreshRequest
        do {
            request = try await self.lock.refreshRequest(for: saved)
            try Task.checkCancellation()
        } catch {
            if !(error is CancellationError) {
                self.lockStatus = error.localizedDescription
                self.lockProgress.advance(.recoveryRequired)
            }
            throw error
        }

        // Restoring the original must work regardless of its codec or
        // sample layout. Only diagnose movies previously installed by Luma.
        let previous = self.lockProgress
        if saved.phase == .installed {
            let movie = try self.lock.store.movie(saved.id)
            let layers = try await TemporalLayers.read(movie)
            try Task.checkCancellation()
            self.record("Installed video · \(layers.summary)")
            guard layers.hasHierarchy else {
                self.lockProgress.beginRefresh(request, needsPreparation: true)
                self.lockStatus = String(localized: "The installed video lacks HEVC temporal layers. The backup is verified. Nothing was changed.")
                self.record(self.lockStatus)
                return
            }
        }
        self.lockProgress.beginRefresh(request)
        self.lockStatus = String(localized: "In Luma Player, choose Restart Wallpaper Player Once if offered. Keep your Mac unlocked until the check finishes.")
        self.record("Checking player for \(request.asset.uuidString), inode \(request.identity.inode), SHA-256 \(request.digest)")
        do {
            try await PlayerCompanion.open(request, using: companion)
        } catch {
            // A missing companion is not a damaged backup or failed install.
            self.lockProgress = previous
            self.lockStatus = error is CancellationError
                ? String(localized: "Player check cancelled. No changes made.") : error.localizedDescription
            throw error
        }
    }

    func recordBlackLock() {
        guard let confirmationID, busy == nil, lockProgress.canReport else { return }
        lockProgress.recordBlackLock()
        defaults.set(confirmationID, forKey: "blackLockTransaction")
        defaults.removeObject(forKey: "blackAfterUnlockTransaction")
        lockStatus = LockStage.blackOnLock.label
        record(lockStatus)
    }

    func recordLockPlayback(_ played: Bool, blackAfterUnlock: Bool = false) {
        guard let confirmationID, busy == nil, lockProgress.canReport else { return }
        defaults.removeObject(forKey: "blackLockTransaction")
        lockProgress.recordObservation(played: played, blackAfterUnlock: blackAfterUnlock)
        if lockProgress.stage == .confirmed {
            defaults.set(confirmationID, forKey: "confirmedLockTransaction")
        } else {
            defaults.removeObject(forKey: "confirmedLockTransaction")
        }
        if lockProgress.blackAfterUnlock {
            defaults.set(confirmationID, forKey: "blackAfterUnlockTransaction")
            lockStatus = String(localized: "Lock screen animation confirmed. Desktop went black after unlock.")
        } else {
            defaults.removeObject(forKey: "blackAfterUnlockTransaction")
            lockStatus = lockProgress.stage?.label ?? ""
        }
        record(lockStatus)
    }

    // Re-present saved windows only. Never change the native movie, display
    // assignments, manual pause, rotation schedule or sleep and battery rules.
    func showSavedDesktop() {
        guard !preferences.displays.isEmpty, busy == nil else { return }
        perform(String(localized: "Showing saved desktop…")) {
            await self.restoreDisplays()
            if self.desktop.surfaces.isEmpty {
                throw LumaError(String(localized: "No saved desktop is available on this display. Choose Set Desktop in your library."))
            }
        }
    }

    private func observeRefresh() {
        refreshObserver = DistributedNotificationCenter.default().addObserver(
            forName: RefreshRequest.notification, object: nil, queue: .main
        ) { [weak self] note in
            guard let value = note.object as? String else { return }
            let restarted = !value.hasPrefix("current.")
            guard let token = UUID(uuidString: restarted ? value : String(value.dropFirst(8))) else { return }
            MainActor.assumeIsolated {
                guard let self, self.lockProgress.request?.challenge == token else { return }
                self.lockProgress.observedOpen(token, restarted: restarted)
                self.record(restarted ? LockStage.refreshCompleted.label : LockStage.alreadyOpen.label)
                self.lockStatus = String(localized: "macOS has the verified movie open. Press Control–Command–Q, unlock normally and report what played.")
            }
        }
    }

    var setupWallpaper: Wallpaper? {
        wallpapers.first { $0.id == requestedWallpaperID }
    }

    func endLockSetup() {
        setupFolder = nil
        requestedWallpaperID = nil
        requestedBoth = false
    }

    func refreshLockCheck() {
        guard let setupFolder, busy == nil, pending == nil, !choosingFolder else { return }
        verifyAerial(in: setupFolder)
    }

    private func showLockSetup(_ wallpaper: Wallpaper, both: Bool) {
        requestedWallpaperID = wallpaper.id
        requestedBoth = both
        if section != .settings || detail != nil {
            reviewLock = true
            detail = nil
            section = .settings
        }
    }

    func checkLock(_ wallpaper: Wallpaper? = nil, both: Bool = false, restoring: Bool = false,
                   refreshOnly: Bool = false) {
        guard busy == nil, pending == nil, !choosingFolder else { return }
        if let wallpaper, !preferences.experiment {
            showLockSetup(wallpaper, both: both)
            return
        }
        guard !isolated else {
            report(LumaError(String(localized: "System wallpaper access is unavailable in test mode.")))
            return
        }
        if refreshOnly, let setupFolder {
            prepareRefresh(in: setupFolder)
            return
        }
        if !restoring, let setupFolder, aerialDiagnostics?.canWriteVideos == true {
            verifyAerial(in: setupFolder, wallpaper: wallpaper, both: both)
            return
        }
        let restoreID = recovery?.id
        guard !restoring || restoreID != nil else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.directoryURL = AerialStore.userFolder
        panel.prompt = String(localized: "Allow Folder Access")
        panel.message = restoring
            ? String(localized: "Choose com.apple.wallpaper to verify the backup and restore the recorded aerial.")
            : String(localized: "Choose com.apple.wallpaper in your Library’s Application Support folder. This check only reads files. Replacement requires separate approval.")
        choosingFolder = true
        panel.begin { [weak self] response in
            guard let self else { return }
            self.choosingFolder = false
            guard response == .OK, let url = panel.url else { return }
            guard url.standardizedFileURL.path == AerialStore.userFolder.standardizedFileURL.path else {
                self.setupFolder = nil
                self.aerialDiagnostics = nil
                self.lockStatus = String(localized: "Select ~/Library/Application Support/com.apple.wallpaper, not a subfolder.")
                self.report(LumaError(self.lockStatus))
                return
            }
            let access = FileAccess(url)
            if refreshOnly {
                self.prepareRefresh(in: access)
            } else if restoring, let restoreID {
                self.perform(String(localized: "Restoring original…")) {
                    defer { withExtendedLifetime(access) {} }
                    self.aerialDiagnostics = nil
                    self.lockProgress = LockProgress()
                    try await self.runTransaction { progress in
                        try await self.lock.restore(confirmedID: restoreID, progress: progress)
                    }
                    self.lockStatus = String(localized: "Original file restored and verified. Choose Check Wallpaper Player to see if macOS still has the previous video open.")
                    self.clearDesktopAssignments()
                    self.installedNotice = VerifiedMovie(message: self.lockStatus, folder: access, companion: nil)
                }
            } else {
                if self.section == .settings && self.detail == nil { self.setupFolder = access }
                self.verifyAerial(in: access, wallpaper: wallpaper, both: both)
            }
        }
    }

    private func verifyAerial(in folder: FileAccess, wallpaper: Wallpaper? = nil, both: Bool = false) {
        perform(String(localized: "Verifying aerial…")) {
            defer { withExtendedLifetime(folder) {} }
            self.aerialDiagnostics = nil
            self.lockStatus = String(localized: "Reading the current wallpaper selection…")
            do {
                var result = try await self.lock.inspect()
                if let target = result.selection {
                    do {
                        _ = try await VideoProcessingService.shared.inspect(target.movie)
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        result.selection = nil
                        result.failure = String(localized: "AVFoundation could not validate \(target.movie.lastPathComponent). \(error.localizedDescription)")
                    }
                }
                try Task.checkCancellation()
                self.aerialDiagnostics = result
                self.record(result.summary)
                guard let target = result.selection else {
                    self.lockStatus = result.failure ?? String(localized: "No verified aerial.")
                    if let wallpaper { self.showLockSetup(wallpaper, both: both) }
                    return
                }
                let name = result.name ?? target.movie.lastPathComponent
                guard result.canWriteVideos else {
                    self.lockStatus = String(localized: "\(name) is selected. Grant access to com.apple.wallpaper again before replacing its movie.")
                    if let wallpaper { self.showLockSetup(wallpaper, both: both) }
                    return
                }
                self.lockStatus = String(localized: "\(name) verified. No files changed.")
                if let wallpaper, self.preferences.experiment {
                    // Verify the companion before offering a replacement. A known
                    // input goes directly to a fresh, read-only player review.
                    let companion = self.lock.store.majorVersion == 27 ? try await PlayerCompanion.locate() : nil
                    try Task.checkCancellation()
                    guard self.preferences.experiment else { return }
                    guard let url = self.url(for: wallpaper) else {
                        throw LumaError(String(localized: "Locate the original video in My Library first."))
                    }
                    let minimum = self.preferences.lockMinimumDuration
                    let source = try await self.lock.sourceIdentity(url, minimumDuration: minimum)
                    let existing = try await self.lock.installedMovie(for: source, selected: target)
                    try Task.checkCancellation()
                    guard self.preferences.experiment else { return }
                    if let existing {
                        self.recovery = existing
                        self.endLockSetup()
                        self.record(String(localized: "The same video is installed. Checking the player without replacing it."))
                        try await self.finishInstallation(wallpaper, both: both, target: self.display,
                                                          folder: folder, companion: companion)
                        return
                    }
                    self.pending = Installation(wallpaper: wallpaper, selection: target, source: source,
                                                name: name, both: both, folder: folder, companion: companion)
                }
            } catch {
                self.lockStatus = error is CancellationError
                    ? String(localized: "Check cancelled. No files changed.") : error.localizedDescription
                throw error
            }
        }
    }

    func confirm(_ request: Installation) {
        guard preferences.experiment, let url = url(for: request.wallpaper) else { return }
        let target = display
        perform(String(localized: "Preparing lock screen…")) {
            defer { withExtendedLifetime(request.folder) {} }
            let output = self.storage.prepared.appending(path: UUID().uuidString + ".mov")
            defer { try? FileManager.default.removeItem(at: output) }
            _ = try await VideoProcessingService.shared.prepare(url, to: output, lock: true,
                    minimumDuration: request.source.minimumDuration, progress: self.progressHandler)
            guard try await self.lock.sourceIdentity(url, minimumDuration: request.source.minimumDuration) == request.source else {
                throw LumaError(String(localized: "The source video changed during preparation. Select it again. Your wallpaper is unchanged."))
            }
            if let companion = request.companion { try await PlayerCompanion.verify(companion) }
            try Task.checkCancellation()
            guard self.preferences.experiment else { throw CancellationError() }
            self.busy = String(localized: "Verifying backup and replacing aerial…")
            self.aerialDiagnostics = nil
            self.lockProgress = LockProgress()
            self.lockProgress.advance(.prepared)
            self.record(LockStage.prepared.label)
            try await self.runTransaction { progress in
                try await self.lock.install(prepared: output, approved: request.selection, source: request.source, progress: progress)
            }
            self.endLockSetup()
            request.wallpaper.lastUsed = .now
            self.save()
            try await self.finishInstallation(request.wallpaper, both: request.both, target: target,
                                              folder: request.folder, companion: request.companion)
        }
    }

    /// Check the native reader before an optional desktop transcode. Opening
    /// the review only inspects the movie. Approval stays in the foreground helper.
    private func finishInstallation(_ wallpaper: Wallpaper, both: Bool, target: String,
                                    folder: FileAccess, companion: FileAccess?) async throws {
        defer { withExtendedLifetime(folder) {} }
        guard let saved = recovery else { throw LumaError(LockStage.recoveryRequired.label) }
        busy = String(localized: "Checking the installed lock screen video…")
        progress = 0
        if lock.store.majorVersion == 27 {
            do {
                try Task.checkCancellation()
                try await openPlayerReview(saved, companion: companion)
            } catch is CancellationError {
                lockStatus = String(localized: "Video installed. Choose Check Wallpaper Player to finish.")
                throw CancellationError()
            } catch {
                record(error.localizedDescription)
                lockStatus = error.localizedDescription
                if !both { throw error }
                // A player handoff error should not prevent desktop playback.
                showPlaybackSettings()
            }
        } else {
            lockStatus = String(localized: "Video installed. Lock screen playback still needs a physical check.")
            installedNotice = VerifiedMovie(message: lockStatus, folder: folder, companion: companion)
        }
        if both {
            try Task.checkCancellation()
            busy = String(localized: "Preparing desktop…")
            progress = 0
            stopRotation()
            try await apply(wallpaper, target: target)
        }
    }

    func restoreOriginal() {
        guard busy == nil else { return }
        if let recovery, recovery.phase != .restored {
            // A cancelled picker or failed restoration must leave playback intact.
            checkLock(restoring: true)
        } else {
            clearDesktopAssignments()
        }
    }

    private func clearDesktopAssignments() {
        stopRotation()
        desktop.stop()
        preferences.displays = [:]
    }

    func changeLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginEnabled = SMAppService.mainApp.status == .enabled
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { report(error) }
    }

    func createPlaylist(_ title: String) {
        let list = Playlist(title: title)
        context?.insert(list)
        playlists.append(list)
        save()
    }

    func deletePlaylist(_ list: Playlist) {
        if preferences.rotation == list.id { stopRotation() }
        playlists.removeAll { $0.id == list.id }
        context?.delete(list)
        save()
    }

    func advance(_ step: Int = 1, shuffle: Bool = false) {
        let available = rotationCandidates()
        guard !available.isEmpty, busy == nil else { return }
        let index = available.firstIndex { $0.id == current?.id } ?? (step > 0 ? -1 : 0)
        let next = available[(index + step + available.count) % available.count]
        let chosen = shuffle ? available.filter { $0.id != current?.id }.randomElement() ?? next : next
        applyDesktop(chosen, automatic: true)
    }

    private func rotationCandidates() -> [Wallpaper] {
        let all = wallpapers.filter { url(for: $0) != nil }
        guard let list = activePlaylist else { return all }
        return list.members.compactMap { id in all.first { $0.id == id } }
    }

    func beginRotation(_ list: Playlist) {
        preferences.rotation = list.id
        preferences.nextChange = nil
        scheduleRotation()
    }

    func stopRotation() {
        schedule?.cancel()
        schedule = nil
        preferences.rotation = nil
        preferences.nextChange = nil
    }

    private func scheduleRotation() {
        schedule?.cancel()
        guard let list = activePlaylist else { return }
        schedule = Task { [weak self] in
            while !Task.isCancelled, let self, self.activePlaylist?.id == list.id {
                let items = self.rotationCandidates()
                if items.isEmpty { self.stopRotation(); return }
                let now = Date.now
                if self.busy != nil || self.power.sleeping || self.power.locked {
                    do { try await Task.sleep(for: .seconds(30)) } catch { return }
                    continue
                }
                if list.dayNight {
                    let calendar = Calendar.current
                    let hour = calendar.component(.hour, from: now)
                    let day = (7..<19).contains(hour)
                    let chosen = items[day ? 0 : min(1, items.count - 1)]
                    if self.current?.id != chosen.id { self.applyDesktop(chosen, automatic: true) }
                    self.preferences.nextChange = calendar.nextDate(after: now, matching: DateComponents(hour: day ? 19 : 7, minute: 0), matchingPolicy: .nextTime)
                } else if (self.preferences.nextChange ?? now) <= now {
                    self.advance(shuffle: list.shuffle)
                    self.preferences.nextChange = now.addingTimeInterval(Double(list.minutes) * 60)
                }
                let delay = max(1, self.preferences.nextChange?.timeIntervalSinceNow ?? 60)
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            }
        }
    }

    func storageUsage(clear: Bool = false) async {
        do {
            if clear { try await library.clearCache(excluding: Set(desktop.surfaces.values.compactMap { $0.view.source })) }
            usage = try await library.usage()
        } catch { report(error) }
    }

    func exportLog() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Luma-diagnostics.txt"
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url, let self else { return }
            do {
                let lines = [ProcessInfo.processInfo.operatingSystemVersionString, self.lockStatus] + self.log
                try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            } catch { self.report(error) }
        }
    }
}
