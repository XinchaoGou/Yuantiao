import Foundation
import CryptoKit

struct UpdateFailure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct Release: Decodable {
    static let repository = "XinchaoGou/Yuantiao"
    static let archive = "Yuantiao-macos.zip"
    static let publicKey = "y1EweklH8OxvkK5GRRA0Df8pUPSQc2vMwxZUhg01ORM="
    let tag_name: String
    let body: String?
    let assets: [Asset]
    struct Asset: Decodable { let name: String; let browser_download_url: URL }
    var version: String { String(tag_name.dropFirst()) }

    func isNewer(than current: String) -> Bool {
        guard tag_name.range(of: #"^v[0-9]+\.[0-9]+(\.[0-9]+)?$"#, options: .regularExpression) != nil else { return false }
        func parts(_ v: String) -> [Int] {
            Array((v.split(separator: ".").compactMap { Int($0) } + [0,0,0]).prefix(3))
        }
        return parts(current).lexicographicallyPrecedes(parts(version))
    }

    static func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
        request.setValue("Yuantiao-macOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https" else {
            throw UpdateFailure("GitHub 请求失败（HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)）。请稍后重试。")
        }
        return data
    }

    static func latest() async throws -> Release {
        let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        return try JSONDecoder().decode(Release.self, from: await fetch(url))
    }

    func asset(_ name: String) throws -> URL {
        let expected = "https://github.com/\(Self.repository)/releases/download/\(tag_name)/\(name)"
        guard let item = assets.first(where: { $0.name == name && $0.browser_download_url.absoluteString == expected })
        else { throw UpdateFailure("此版本缺少有效的 \(name)。") }
        return item.browser_download_url
    }

    static func verify(_ data: Data, signature: Data) throws {
        let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: publicKey)!)
        guard key.isValidSignature(signature, for: data) else { throw UpdateFailure("更新包签名无效，已取消安装。") }
    }

    func download() async throws -> URL {
        let signature = try await Self.fetch(asset(Self.archive + ".sig"))
        let data = try await Self.fetch(asset(Self.archive))
        return try unpack(data, signature: signature)
    }

    func unpack(_ data: Data, signature: Data) throws -> URL {
        try Self.verify(data, signature: signature)
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            let zip = dir.appendingPathComponent("update.zip")
            try data.write(to: zip)
            let app = dir.appendingPathComponent("远眺.app")
            try Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, dir.path])
            try Self.run("/usr/bin/codesign", ["--verify", "--strict", app.path])
            guard let bundle = Bundle(url: app), bundle.bundleIdentifier == "local.personal.fargaze",
                  bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version,
                  bundle.executableURL?.lastPathComponent == "Gaze" else { throw UpdateFailure("应用标识或版本不匹配。") }
            if let min = bundle.object(forInfoDictionaryKey: "LSMinimumSystemVersion") as? String,
               min.compare(ProcessInfo.processInfo.operatingSystemVersionStringForUpdate, options: .numeric) == .orderedDescending {
                throw UpdateFailure("新版需要 macOS \(min) 或更高版本。")
            }
            return app
        } catch {
            try? fm.removeItem(at: dir)
            throw error
        }
    }

    static func run(_ path: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw UpdateFailure("解压或校验应用失败，已保留原版本。") }
    }
}

private extension ProcessInfo {
    var operatingSystemVersionStringForUpdate: String {
        let v = operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }
}
