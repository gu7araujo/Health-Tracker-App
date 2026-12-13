import AppKit
import AVFoundation

// Writes the frame at each given second of a video to "<output prefix><second>.png".
// Usage: swift frames.swift <video> <output prefix> <second>...
let args = CommandLine.arguments
guard args.count > 3 else {
    fputs("Usage: swift frames.swift <video> <output prefix> <second>...\n", stderr)
    exit(2)
}

let generator = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: args[1])))
generator.appliesPreferredTrackTransform = true
generator.requestedTimeToleranceBefore = .zero
generator.requestedTimeToleranceAfter = .zero

for second in args[3...] {
    guard let seconds = Double(second) else {
        fputs("Not a number of seconds: \(second)\n", stderr)
        exit(2)
    }
    let time = CMTime(seconds: seconds, preferredTimescale: 600)
    let image = try await generator.image(at: time).image
    let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    try png?.write(to: URL(fileURLWithPath: "\(args[2])\(second).png"))
}
