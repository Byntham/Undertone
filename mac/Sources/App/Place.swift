import Foundation

struct Place {
    let data: URL
    let logs: URL
    let defaults: UserDefaults

    static func current() throws -> Place {
        if let chosen = ProcessInfo.processInfo.environment["UNDERTONE_FOLDER"],
            let defaults = UserDefaults(suiteName: "com.byntham.undertone.test")
        {
            let folder = URL(filePath: chosen)
            return Place(data: folder, logs: folder, defaults: defaults)
        }
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
            create: true)
        return Place(
            data: support.appending(path: "Undertone"),
            logs: URL.libraryDirectory.appending(path: "Logs/Undertone"),
            defaults: .standard)
    }
}
