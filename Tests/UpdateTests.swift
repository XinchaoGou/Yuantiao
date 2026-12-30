import Foundation

@main
enum UpdateTests {
    static func main() async throws {
        func release(_ tag: String) -> Release { Release(tag_name: tag, body: nil, assets: []) }
        precondition(release("v1.10.0").isNewer(than: "1.9.9"))
        precondition(!release("v1.7.0").isNewer(than: "1.7"))
        precondition(!release("v1.6").isNewer(than: "1.7"))
        precondition(!release("v1.8-beta").isNewer(than: "1.7"))
        let fm = FileManager.default
        let file = URL(fileURLWithPath: "build/" + Release.archive)
        let data = try Data(contentsOf: file)
        let signature = try Data(contentsOf: file.appendingPathExtension("sig"))
        do { try Release.verify(data + Data([1]), signature: signature); fatalError("tampered file") }
        catch is UpdateFailure {}
        let local = release("v" + CommandLine.arguments[1])
        let app = try local.unpack(data, signature: signature)
        defer { try? fm.removeItem(at: app.deletingLastPathComponent()) }
        let old = app.deletingLastPathComponent().appendingPathComponent("old.app")
        try fm.createDirectory(at: old, withIntermediateDirectories: false)
        try Installer.swap(old, app)
        precondition(fm.fileExists(atPath: old.appendingPathComponent("Contents/MacOS/Gaze").path))
        try Installer.swap(old, app)
        print("PASS: versions, tamper rejection, unpack, signature, bundle, swap and rollback")
        if CommandLine.arguments.contains("--live") {
            let latest = try await Release.latest()
            precondition(latest.tag_name == local.tag_name)
            let live = try await latest.download()
            defer { try? fm.removeItem(at: live.deletingLastPathComponent()) }
            precondition(fm.contentsEqual(atPath: live.appendingPathComponent("Contents/MacOS/Gaze").path,
                                          andPath: app.appendingPathComponent("Contents/MacOS/Gaze").path))
            print("PASS: GitHub latest, download, verify and compare")
        }
    }
}
