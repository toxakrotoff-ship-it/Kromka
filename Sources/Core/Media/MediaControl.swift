import Foundation

enum MediaControl {
    static func executable(isExecutable: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)) -> String? {
        ["/opt/homebrew/bin/media-control", "/usr/local/bin/media-control"].first(where: isExecutable)
    }
}
