import ImageIO
import SwiftUI
import UniformTypeIdentifiers

func lengthBytes(_ value: Int) -> Data {
    var bigEndian = UInt32(value).bigEndian
    return withUnsafeBytes(of: &bigEndian) { Data($0) }
}

@MainActor
func renderIcon(at file: URL) throws {
    let resolutions = [("icp4", 16), ("icp5", 32), ("icp6", 64), ("ic07", 128),
                       ("ic08", 256), ("ic09", 512), ("ic10", 1024)]
    var icons = Data()
    for (type, size) in resolutions {
        let dimension = CGFloat(size)
        let renderer = ImageRenderer(content:
            ZStack {
                RoundedRectangle(cornerRadius: dimension * 0.21)
                    .fill(.linearGradient(colors: [Color(red: 0.15, green: 0.56, blue: 1), .indigo],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                    .padding(dimension * 0.07)
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: dimension * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: dimension, height: dimension)
        )
        let png = NSMutableData()
        guard let image = renderer.cgImage,
              let writer = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(writer, image, nil)
        guard CGImageDestinationFinalize(writer) else { throw CocoaError(.fileWriteUnknown) }
        icons.append(contentsOf: type.utf8)
        icons.append(lengthBytes(png.length + 8))
        icons.append(png as Data)
    }
    let header = Data("icns".utf8) + lengthBytes(icons.count + 8)
    try (header + icons).write(to: file, options: .atomic)
}

try MainActor.assumeIsolated {
    try renderIcon(at: URL(filePath: CommandLine.arguments[1], directoryHint: .notDirectory))
}
