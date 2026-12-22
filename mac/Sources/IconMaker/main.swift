import AppKit
import Design
import SwiftUI

let folder = URL(filePath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let renderer = ImageRenderer(content: AppIcon())
        renderer.scale = CGFloat(points * scale) / 1_024
        guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
        let suffix = scale == 2 ? "@2x" : ""
        let file = folder.appending(path: "icon_\(points)x\(points)\(suffix).png")
        let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        try png?.write(to: file)
    }
}
