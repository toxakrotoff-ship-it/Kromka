import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

enum Parcel: Equatable, Hashable {
    case file(URL)
    case text(String)
    case image(Data)
    var url: URL? {
        if case .file(let u) = self { return u }
        return nil
    }
    var name: String {
        switch self {
        case .file(let url): return url.lastPathComponent
        case .text(let text): return String(text.prefix(140))
        case .image: return tr("Изображение")
        }
    }
    var isImage: Bool {
        if case .image = self { return true }
        if let url { return UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true }
        return false
    }
    func bitmap(size: Int) throws -> CGImage {
        let source: CGImageSource?
        switch self {
        case .file(let url): source = CGImageSourceCreateWithURL(url as CFURL, nil)
        case .image(let data): source = CGImageSourceCreateWithData(data as CFData, nil)
        default: source = nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: size,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let source, let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return image
    }
    func encode(_ type: UTType, size: Int) throws -> Data {
        let image = try bitmap(size: size)
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }
    func recognize() throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["ru-RU", "en-US"]
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: bitmap(size: 4096)).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}

struct Tray {
    static let capacity = 32
    var items: [Parcel] = []
    mutating func add(_ item: Parcel) -> Bool {
        if let index = items.firstIndex(of: item) {
            items.insert(items.remove(at: index), at: 0)
            return true
        }
        guard items.count < Self.capacity else { return false }
        switch item {
        case .file(let u): guard u.isFileURL else { return false }
        case .text(let text):
            guard text.utf8.count <= 300000, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return false
            }
        case .image(let data):
            let bytes = items.reduce(0) { total, p in
                if case .image(let d) = p { return total + d.count }
                return total
            }
            guard !data.isEmpty, data.count + bytes <= 40_000_000 else { return false }
        }
        items.insert(item, at: 0)
        return true
    }
    static func archive(_ files: [URL], to output: URL) throws {
        let fm = FileManager.default
        guard !files.isEmpty, files.allSatisfy(\.isFileURL),
            Set(files.map { $0.lastPathComponent.lowercased() }).count == files.count
        else { throw CocoaError(.fileWriteFileExists) }
        let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: tmp) }
        let zip = tmp.appendingPathComponent("Archive.zip")
        // Flat archives accept regular files only. Avoid following links into unrelated directories.
        for url in files {
            let v = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard v.isRegularFile == true, v.isSymbolicLink != true else {
                throw CocoaError(.fileReadUnsupportedScheme)
            }
        }
        guard CommandRunner.run("/usr/bin/zip", ["-q", "-j", zip.path, "--"] + files.map(\.path), timeout: 180) != nil
        else { throw CocoaError(.fileWriteUnknown) }
        try fm.copyItem(at: zip, to: output)
    }
    static func downloads() -> [URL] {
        let fm = FileManager.default
        guard let dir = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first,
            let list = try? fm.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles)
        else { return [] }
        return list.filter { !["download", "part", "crdownload"].contains($0.pathExtension) }
            .map {
                (
                    $0,
                    (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                        ?? .distantPast
                )
            }
            .sorted { $0.1 > $1.1 }.prefix(6).map { $0.0 }
    }
}
