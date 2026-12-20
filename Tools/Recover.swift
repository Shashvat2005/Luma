import Foundation
import Darwin

@main
struct Recover {
    static func main() async {
        do {
            try await run()
        } catch {
            FileHandle.standardError.write(Data(("Recovery stopped. " + error.localizedDescription + "\n").utf8))
            exit(EXIT_FAILURE)
        }
    }

    static func run() async throws {
        let args = CommandLine.arguments
        if args.count == 2 && args[1] == "--help" {
            print("Usage: luma-recover <Luma support directory> <confirmed aerial UUID>")
            return
        }
        guard args.count == 3, let id = UUID(uuidString: args[2]) else {
            throw LumaError("Usage: luma-recover <Luma support directory> <confirmed aerial UUID>")
        }
        let store = AerialStore(root: AerialStore.userFolder, majorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
        let engine = LockScreenEngine(store: store, support: URL(filePath: args[1]).standardizedFileURL)
        guard let entry = try await engine.record(), entry.id == id else {
            throw LumaError("The transaction does not match this UUID.")
        }
        guard entry.phase != .restored else {
            print("The journal records a completed restoration. No change made.")
            return
        }
        print("Target \(try store.movie(id).path)")
        print("Backup SHA-256 \(entry.original)")
        print("Type RESTORE to restore this movie from Luma’s verified backup.")
        guard readLine() == "RESTORE" else { return }
        try await engine.restore(confirmedID: id)
        print("Recovery complete.")
    }
}
