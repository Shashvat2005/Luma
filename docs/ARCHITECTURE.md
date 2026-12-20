# Architecture

## Ownership

LumaApp owns one main-actor observable WallpaperCoordinator. Window, commands and MenuBarExtra share it. AppDelegate keeps the app alive after the last window closes and tears playback down on quit. SwiftUI views bind to the coordinator and SwiftData objects. A retained ModelContainer owns the main context. SwiftData stores wallpapers, original metadata, external thumbnails and ordered playlist member UUIDs. UserDefaults stores a versioned preferences document, including display choices and the rotation deadline.

The coordinator owns a cancellable foreground job, a separate rotation task and a URL access lifetime per resolved item. Actor-based file and media services keep scans, hashing and exports off the UI thread. Store URLs and version inputs are injectable for fixtures. Errors surface in the window and in a bounded, local diagnostic log. Export is explicit.

## Media path

LibraryService validates and hashes a source before insertion. Managed copies use generated UUIDs with validated extensions and a post-copy SHA-256 check. References use read-only security-scoped bookmarks. The removal path derives a managed path from the UUID and extension. It never removes a resolved reference URL. A missing file can be relinked by content digest. LocalCatalog locates bundled original movies. A future catalogue can return local files through the same ingestion path, with provenance and licensing checked before adding any network component.

VideoProcessingService inspects the first video track asynchronously and respects preferred transforms. It extracts JPEG posters and uses video-only AVMutableComposition tracks. Desktop conversion uses the HEVC export preset. Lock conversion uses the same render size, affine transform and cadence with TemporalEncoder, an AVAssetReader and AVAssetWriter pipeline. It requests a half-rate HEVC base layer and preserves AVFoundation backpressure. TemporalLayers reads compressed sample attachments before reusing an HEVC source and checks every final lock video. An unlayered movie is rejected before the backup or exchange starts. Repetition uses a second passthrough export. AVFoundation chooses encoders and decoders. A VideoToolbox capability check does not prove the path used for a particular clip.

## Desktop

One non-key borderless WallpaperWindow and LoopView per attached display. A Core Graphics display UUID is preferred over transient display numbers. A wildcard assignment applies to new screens unless a display override exists. Windows use desktop level plus one, ignore clicks, skip normal cycling, join Spaces and have no title or shadow. LoopView owns AVQueuePlayer, AVPlayerLooper, AVPlayerLayer and a static image layer. Switching detaches the old player. Fit and crop are layer geometry. No per-frame SwiftUI state is published.

PowerMonitor combines IOKit power source callbacks with workspace, thermal, power mode, occlusion and distributed lock notifications. User pause, sleep, suspended session, thermal and battery conditions are independent. Unlock never clears manual pause. Eco, Balanced and Quality use different cached output limits. The gallery has one featured playback surface or a delayed hover surface. The detail view replaces the gallery.

## Lock screen

AerialStore + LinkedAerialAdapter read system-owned files. LockScreenEngine owns an immutable original per UUID, one current journal, a cross-process writer lock and atomic same-directory exchange. An approved AerialSelection binds the target and checksum. The recovery CLI compiles against the same source. Authentication and every system process remain under macOS control. See [Lock Screen](LOCK_SCREEN.md).

RecoveryAudit verifies the original against the journal inside Luma's sandbox. LockProgress records file and refresh milestones separately. A physical confirmation is user-reported and scoped to the journal staging ID and phase in preferences. A read-only refresh request revalidates selection, file identity, digest and journal. On macOS 27, the coordinator checks the companion before confirmation and again after export. It keeps the selected folder and companion grants through the result alert. Only the explicit Check Wallpaper Player action launches a review with NSWorkspace. Team builds require the correct identifier and Apple-issued signature from the host team. An ad hoc host under the dedicated local identifier must have a valid signature and a matching companion CodeDirectory hash in its sealed Info.plist. A missing companion can never block restoration. The short-lived URL contains a challenge, transaction ID, time and a fingerprint bound to the installed movie. It cannot provide a file path, process ID or authorization. The companion reads the active selection independently. Only a matching displaced reader can offer a foreground confirmation. Both the native window and developer CLI use Tools/Player.swift to recheck the selected file, foreground session and exact Apple processes immediately before any approved restart. A single-use advisory notification can advance the UI to awaiting physical testing. A check that finds the file already open records no restart. The journal remains dedicated to recovery.

## Data layout

Inside the sandbox, Application Support/Luma contains Database/Luma.store, Library/Originals, LockScreen/Prepared, Recovery and Backups/OriginalAerials. Thumbnails are managed by SwiftData. Library/Caches/Luma/Processed contains derived desktop videos only. Cache cleanup skips current players, originals, recovery material and backups. The three bundled originals live in the application resources. Diagnostics report file sizes for the media directories separately from database storage.
