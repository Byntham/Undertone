import Desktop
import Foundation

@MainActor
struct Place {
    let data: URL
    let logs: URL
    let defaults: UserDefaults
    var surroundings = Surroundings.thisMac

    static func current() throws -> Place {
        let chosen = ProcessInfo.processInfo.environment["UNDERTONE_FOLDER"].map {
            URL(filePath: $0)
        }
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
            create: true)
        if Bundle.main.bundleIdentifier == "com.byntham.undertone.test" {
            let folder = chosen ?? support.appending(path: "Undertone Test")
            return Place(
                data: folder, logs: folder, defaults: .standard,
                surroundings: .standIns(in: folder))
        }
        if let chosen, let defaults = UserDefaults(suiteName: "com.byntham.undertone.opened") {
            return Place(data: chosen, logs: chosen, defaults: defaults)
        }
        return Place(
            data: support.appending(path: "Undertone"),
            logs: URL.libraryDirectory.appending(path: "Logs/Undertone"),
            defaults: .standard)
    }
}

@MainActor
struct Surroundings {
    let isTestCopy: Bool
    let tools: String?
    let microphone: SoundSource
    let destination: any Destination

    static var thisMac: Surroundings {
        Surroundings(
            isTestCopy: false, tools: nil, microphone: .device, destination: FrontmostApp())
    }

    static func standIns(in folder: URL) -> Surroundings {
        let tools = folder.appending(path: "tools").path(percentEncoded: false)
        return Surroundings(
            isTestCopy: true,
            tools: FileManager.default.fileExists(atPath: tools) ? tools : nil,
            microphone: .file(folder.appending(path: "microphone.wav")),
            destination: Page(file: folder.appending(path: "page.txt")))
    }
}
