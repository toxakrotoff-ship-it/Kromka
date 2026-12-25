import CoreGraphics
import Foundation
import ImageIO

struct MediaInfo: Equatable {
    let bundle: String
    let title: String
    let artist: String
    let playing: Bool
    let position: Double?
    let duration: Double?
    let rate: Double
    let timestamp: Date
    let art: Artwork?
    let canSeek: Bool
    var identity: String { [bundle, title, artist, String(duration ?? -1)].joined(separator: "\u{1f}") }
    func agrees(with other: Self) -> Bool { canSeek && other.canSeek && other.identity == identity }
    func target(fraction: Double) -> Double? {
        guard canSeek, fraction.isFinite, let duration, position != nil else { return nil }
        return min(1, max(0, fraction)) * duration
    }

    static func decode(_ line: String, received: Date = Date()) -> Self? {
        guard let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
            let row = json["payload"] as? [String: Any]
        else { return nil }
        func text(_ key: String) -> String {
            (row[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func number(_ key: String) -> Double? {
            guard let value = (row[key] as? NSNumber)?.doubleValue, value.isFinite else { return nil }
            return value
        }
        func seconds(_ key: String) -> Double? {
            guard let value = number(key), value >= 0 else { return nil }
            return value / 1_000_000
        }
        let parent = text("parentApplicationBundleIdentifier")
        let bundle = parent.isEmpty ? text("bundleIdentifier") : parent
        let title = text("title")
        let duration = seconds("durationMicros").flatMap { $0 > 0 && $0 < 31_536_000 ? $0 : nil }
        let position = seconds("elapsedTimeMicros")
        guard !bundle.isEmpty, !title.isEmpty || position != nil else { return nil }
        let rate = number("playbackRate")
        let active = row["playing"] as? Bool ?? ((rate ?? 0) > 0)
        let time = seconds("timestampEpochMicros").flatMap { $0 > 0 ? Date(timeIntervalSince1970: $0) : nil }
        let commands = row["supportedCommands"] as? [[String: Any]] ?? []
        let seek = commands.contains { cmd in
            (cmd["id"] as? Int == 24 || cmd["name"] as? String == "SeekToPlaybackPosition")
                && cmd["enabled"] as? Bool == true
        }
        return Self(
            bundle: bundle, title: title, artist: text("artist"), playing: active,
            position: position, duration: duration, rate: active ? max(0, rate ?? 1) : 0,
            timestamp: time ?? received, art: (row["artworkData"] as? String).flatMap(Artwork.init), canSeek: seek)
    }

    func elapsed(at now: Date) -> Double? {
        guard let position else { return nil }
        let delta = max(0, now.timeIntervalSince(timestamp))
        return min(duration ?? Double.greatestFiniteMagnitude, position + delta * rate)
    }

    static func clock(_ value: Double) -> String {
        guard value.isFinite, value >= 0, value < 1e10 else { return "–:––" }
        let t = Int(value)
        if t >= 3600 { return String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) }
        return String(format: "%d:%02d", t / 60, t % 60)
    }
}

struct Artwork: Equatable, @unchecked Sendable {
    let key: Int
    let image: CGImage
    let backdrop: CGImage
    let rgb: [Double]

    static func == (a: Self, b: Self) -> Bool { a.key == b.key }

    init?(_ encoded: String) {
        guard !encoded.isEmpty, encoded.utf8.count < 12_000_000,
            let data = Data(base64Encoded: encoded),
            let src = CGImageSourceCreateWithData(data as CFData, nil),
            let thumb = CGImageSourceCreateThumbnailAtIndex(
                src, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 256,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                ] as CFDictionary)
        else { return nil }
        image = thumb
        key = data.hashValue
        let space = CGColorSpaceCreateDeviceRGB()
        var bytes = [UInt8](repeating: 0, count: 8 * 8 * 4)
        let tiny = bytes.withUnsafeMutableBytes { buffer -> CGImage? in
            let ctx = CGContext(
                data: buffer.baseAddress, width: 8, height: 8, bitsPerComponent: 8,
                bytesPerRow: 32, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.interpolationQuality = .high
            ctx?.draw(thumb, in: CGRect(x: 0, y: 0, width: 8, height: 8))
            guard let ctx else { return nil }
            let data = Data(buffer)
            guard let provider = CGDataProvider(data: data as CFData) else { return nil }
            return CGImage(
                width: 8, height: 8, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 32,
                space: space, bitmapInfo: ctx.bitmapInfo, provider: provider, decode: nil,
                shouldInterpolate: true, intent: .defaultIntent)
        }
        guard let tiny else { return nil }
        backdrop = tiny
        var best = -1.0
        var sample = [0.5, 0.5, 0.5]
        for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i + 3] > 128 {
            let pixel = bytes[i..<i + 3].map { Double($0) / 255 }
            let value = pixel.max() ?? 0
            let score = value - (pixel.min() ?? 0) + value * 0.2
            if score > best {
                sample = pixel
                best = score
            }
        }
        rgb = sample
    }
}
