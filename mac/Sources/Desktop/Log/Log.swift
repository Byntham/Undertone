import Foundation

public enum Log {
    private static let largest = 1_000_000

    public static func open() {
        let folder = URL.libraryDirectory.appending(path: "Logs/Undertone")
        let file = folder.appending(path: "undertone.log").path(percentEncoded: false)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let size = try? FileManager.default.attributesOfItem(atPath: file)[.size] as? Int
        freopen(file, (size ?? 0) > largest ? "w" : "a", stderr)
        note("started")
    }

    public static func note(_ message: String) {
        let time = Date.now.formatted(
            .iso8601.year().month().day().time(includingFractionalSeconds: true))
        try? FileHandle.standardError.write(contentsOf: Data("\(time) \(message)\n".utf8))
    }
}
