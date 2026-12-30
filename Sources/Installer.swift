import Foundation

enum Installer {
    // Stage on the destination volume. A single swap keeps a complete app at the original path.
    static func swap(_ a: URL, _ b: URL) throws {
        guard renamex_np(a.path, b.path, UInt32(RENAME_SWAP)) == 0 else {
            throw UpdateFailure("无法替换应用。请确认远眺所在文件夹可写。")
        }
    }

    static func install(_ app: URL, over target: URL) throws {
        let fm = FileManager.default
        let dir = target.deletingLastPathComponent().appendingPathComponent(".yuantiao-" + UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let backup = dir.appendingPathComponent("previous.app")
        do {
            try fm.copyItem(at: app, to: backup)
            try Release.run("/usr/bin/codesign", ["--verify", "--strict", backup.path])
            try swap(backup, target)
        } catch {
            try? fm.removeItem(at: dir)
            throw error
        }
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = ["-c", #"""
        while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.2; done
        if /usr/bin/open -g "$2"; then
            /bin/rm -rf "$3"
        else
            /bin/mv "$2" "$3/failed.app" && /bin/mv "$3/previous.app" "$2" && /usr/bin/open -g "$2"
        fi
        """#, "yuantiao-relaunch", String(ProcessInfo.processInfo.processIdentifier), target.path, dir.path]
        do { try helper.run() }
        catch {
            try swap(backup, target)
            try? fm.removeItem(at: dir)
            throw error
        }
    }
}
