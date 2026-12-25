import CryptoKit
import Security
import SwiftUI

struct Clip: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String?
    var png: Data?
    var pinned = false
    var bytes: Int { png?.count ?? text?.utf8.count ?? 0 }
    var symbol: String {
        guard let text else { return "photo" }
        if text.hasPrefix("https://") || text.hasPrefix("http://") { return "link" }
        let code =
            text.prefix(512).range(
                of: #"(?m)^\s*(let|var|func|const|import|class|struct|def|return|SELECT|function)\s|[{}]|=>|</\w+>"#,
                options: .regularExpression) != nil
        return code ? "chevron.left.forwardslash.chevron.right" : "text.alignleft"
    }
    static func safe(_ value: String) -> Bool {
        guard !value.isEmpty, value.utf8.count <= 300_000 else { return false }
        let pattern =
            #"(?i)(password|passwd|пароль|secret|api[_-]?key|authorization|access[_-]?token|токен|token|client[_-]?secret|refresh[_-]?token)["']?\s*[:= ]|\bbearer\s+|-----BEGIN [^-]*PRIVATE KEY|\b(sk-|ghp_|github_pat_|glpat-|AKIA|xox[baprs]-)[a-z0-9_-]{8,}|[?&](token|key|code|auth|signature)=|https?://[^\s/]+:[^\s/]+@|^\d{4,8}$|^(?:\d[ -]?){13,19}$"#
        if value.range(of: pattern, options: .regularExpression) != nil { return false }
        if value.count >= 8 && !value.contains(where: \.isWhitespace) && !value.hasPrefix("https://")
            && !value.hasPrefix("http://")
        {
            let mixed =
                value.contains(where: \.isUppercase) && value.contains(where: \.isLowercase)
                && value.contains(where: \.isNumber)
            if mixed || value.range(of: #"^[A-Za-z0-9_+/=-]{28,}$"#, options: .regularExpression) != nil {
                return false
            }
        }
        return true
    }
}

private enum FavoritesFile {
    static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("local.krotov.Kromka").appendingPathComponent("pins.enc")
    }
    static func key(create: Bool) throws -> SymmetricKey {
        let match: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.krotov.Kromka.clipboard",
            kSecAttrAccount as String: "pins.v1",
        ]
        var result: CFTypeRef?
        var query = match
        query[kSecReturnData as String] = true
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 { return SymmetricKey(data: data) }
        guard create && status == errSecItemNotFound else { throw CocoaError(.fileReadNoPermission) }
        let key = SymmetricKey(size: .bits256)
        var insert = match
        insert[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else { throw CocoaError(.fileWriteNoPermission) }
        return key
    }
    static func read() throws -> [Clip] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let box = try AES.GCM.SealedBox(combined: Data(contentsOf: file))
        let bytes = try AES.GCM.open(box, using: key(create: false))
        return try JSONDecoder().decode([Clip].self, from: bytes)
    }
    static func save(_ values: [Clip]) throws {
        let bytes = try JSONEncoder().encode(values)
        let box = try AES.GCM.seal(bytes, using: key(create: true))
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try box.combined!.write(to: file, options: .atomic)
    }
}

@MainActor final class ClipStore: ObservableObject {
    @Published var history = [Clip]() {
        didSet {
            for item in oldValue where item.png != nil && !history.contains(where: { $0.id == item.id }) {
                thumbnails.removeObject(forKey: item.id as NSUUID)
            }
        }
    }
    @Published var message = ""
    @Published var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: "clips.enabled")
            configure()
        }
    }
    private let defaults: UserDefaults
    private var timer: Timer?
    private var last = 0
    private var locked = false
    private var allowed = true
    var target: NSRunningApplication?
    init(defaults: UserDefaults) {
        self.defaults = defaults
        enabled = defaults.object(forKey: "clips.enabled") as? Bool ?? false
        #if !QA
            do { history = try FavoritesFile.read() } catch {
                locked = true
                message = "Нет доступа к закреплённым"
            }
        #endif
    }
    func start(_ visible: Bool) {
        allowed = visible
        configure()
    }
    private func configure() {
        #if !QA
            timer?.invalidate()
            timer = nil
            guard enabled && allowed else { return }
            last = NSPasteboard.general.changeCount
            let poll = Timer(timeInterval: 0.75, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.capture() }
            }
            poll.tolerance = 0.18
            RunLoop.main.add(poll, forMode: .common)
            timer = poll
        #endif
    }
    func capture(manual: Bool = false) {
        let paste = NSPasteboard.general
        guard enabled, manual || paste.changeCount != last else { return }
        last = paste.changeCount
        if #available(macOS 15.4, *), !manual && [.ask, .alwaysDeny].contains(paste.accessBehavior) {
            message = "Разреши доступ к вставке в macOS"
            return
        }
        let source = NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased() ?? ""
        guard
            ![
                "1password", "agilebits", "bitwarden", "keepass", "dashlane", "lastpass", "passwords", "protonpass",
                "keychainaccess",
            ].contains(where: { source.contains($0) })
        else { return }
        guard let types = paste.types else { return }
        let blocked = [
            "concealed", "transient", "autogenerated", "password", "sensitive", "privatekey", "1password", "bitwarden",
        ]
        guard !types.contains(where: { type in blocked.contains { type.rawValue.lowercased().contains($0) } }) else {
            return
        }
        let entry: Clip
        if let value = paste.string(forType: .string) ?? paste.string(forType: .URL) {
            guard value.utf8.count <= 300_000, Clip.safe(value.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                return
            }
            entry = Clip(text: value)
        } else if let bytes = paste.data(forType: .png) ?? paste.data(forType: .tiff), bytes.count < 20_000_000,
            let source = CGImageSourceCreateWithData(bytes as CFData, nil),
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
            let w = props[kCGImagePropertyPixelWidth as String] as? Int,
            let h = props[kCGImagePropertyPixelHeight as String] as? Int,
            w > 0, h > 0, w <= 12_000, h <= 12_000, w * h <= 16_000_000,
            let png = types.contains(.png)
                ? bytes : NSBitmapImageRep(data: bytes)?.representation(using: .png, properties: [:]),
            png.count <= 6_000_000
        {
            entry = Clip(png: png)
        } else {
            return
        }
        guard paste.changeCount == last else { return }
        if !locked { message = "" }
        ingest(entry)
    }
    private let thumbnails = NSCache<NSUUID, NSImage>()
    func thumbnail(_ id: UUID, _ data: Data) -> NSImage? {
        if let cached = thumbnails.object(forKey: id as NSUUID) { return cached }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 72,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let preview = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary)
        else { return nil }
        let image = NSImage(cgImage: preview, size: .zero)
        thumbnails.setObject(image, forKey: id as NSUUID)
        return image
    }
    func ingest(_ item: Clip) {
        if let i = history.firstIndex(where: { $0.text == item.text && $0.png == item.png }) {
            if history[i].pinned { return }
            history.remove(at: i)
        }
        history.insert(item, at: history.firstIndex { !$0.pinned } ?? history.count)
        while history.count > 30 || history.reduce(0, { $0 + $1.bytes }) > 40_000_000 {
            guard let i = history.lastIndex(where: { !$0.pinned }) else { break }
            history.remove(at: i)
        }
    }
    func change(_ item: Clip, delete: Bool) {
        var next = history
        guard let i = next.firstIndex(where: { $0.id == item.id }) else { return }
        if delete {
            next.remove(at: i)
        } else {
            next[i].pinned.toggle()
            next = next.filter(\.pinned) + next.filter { !$0.pinned }
        }
        if !delete || item.pinned {
            guard !locked else { return }
            #if !QA
                do { try FavoritesFile.save(next.filter(\.pinned)) } catch {
                    message = "Не удалось сохранить закреплённые"
                    return
                }
            #endif
        }
        history = next
    }
    func copy(_ item: Clip, paste: Bool, model: Model) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if let text = item.text {
            pb.setString(text, forType: .string)
        } else if let png = item.png {
            pb.setData(png, forType: .png)
        }
        last = pb.changeCount
        message = "Скопировано"
        guard paste else { return }
        guard let previous = target, !previous.isTerminated, CGPreflightPostEventAccess() else {
            message = "Скопировано · вставь через ⌘V"
            if !CGPreflightPostEventAccess() { model.accessNotice = true }
            return
        }
        let count = last
        model.hide()
        previous.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
            guard previous.isActive && NSPasteboard.general.changeCount == count else { return }
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: down)
                event?.flags = .maskCommand
                event?.postToPid(previous.processIdentifier)
            }
        }
    }
}

struct ClipWidget: View {
    @ObservedObject var m: Model
    @ObservedObject var clips: ClipStore
    let size: WidgetSize
    let tint: Color
    @State private var search = ""
    @State private var all = false
    @FocusState private var focus: Bool
    var body: some View {
        let matches = clips.history.filter {
            search.isEmpty || ($0.text ?? tr("Изображение")).localizedCaseInsensitiveContains(search)
        }
        let count = size.pick(2, 4, 8)
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "doc.on.clipboard").foregroundStyle(tint)
                Text(tr("Буфер обмена")).fontWeight(.semibold)
                Text(String(clips.history.count)).foregroundStyle(.secondary)
                Spacer()
                Button {
                    clips.enabled.toggle()
                } label: {
                    Image(systemName: clips.enabled ? "pause.fill" : "play.fill").frame(width: 22, height: 22)
                }
                .help(clips.enabled ? tr("Приостановить запись") : tr("Возобновить"))
                Menu {
                    Button(tr("Добавить текущее")) { clips.capture(manual: true) }.disabled(!clips.enabled)
                    Button(tr("Очистить незакреплённые")) { clips.history.removeAll { !$0.pinned } }
                    Button(tr("Настройки вставки macOS")) {
                        NSWorkspace.shared.open(
                            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard")!)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }.menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 22)
            }
            if size != .small || !matches.isEmpty || !search.isEmpty {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(tr("Поиск по истории"), text: $search).textFieldStyle(.plain).focused($focus)
                        .onChange(of: focus) { _, active in m.typing = active }
                    if !search.isEmpty {
                        Button {
                            search = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                    }
                }.padding(.horizontal, 9).frame(height: 28).background(
                    .white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }
            if !clips.enabled || !clips.message.isEmpty {
                Text(clips.enabled ? tr(clips.message) : tr("История на паузе · нажми ▶ для записи")).font(.caption)
                    .foregroundStyle(tint)
            }
            if matches.isEmpty {
                Text(search.isEmpty ? tr("Здесь появятся новые копии · до 30") : tr("Ничего не найдено")).font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(matches.prefix(all ? matches.count : count)) { entry in
                HStack(spacing: 5) {
                    Button {
                        clips.copy(entry, paste: false, model: m)
                    } label: {
                        HStack(spacing: 6) {
                            if let data = entry.png, let image = clips.thumbnail(entry.id, data) {
                                Image(nsImage: image).resizable().scaledToFit().frame(width: 32, height: 26)
                            } else {
                                Image(systemName: entry.symbol).foregroundStyle(tint).frame(width: 18)
                            }
                            Text(verbatim: entry.text.map { String($0.prefix(360)) } ?? tr("Изображение")).lineLimit(
                                size == .large ? 3 : 1
                            ).truncationMode(.middle)
                            Spacer(minLength: 0)
                        }.frame(minHeight: 25)
                    }.help(tr("Скопировать без форматирования"))
                    Button {
                        clips.change(entry, delete: false)
                    } label: {
                        Image(systemName: entry.pinned ? "pin.fill" : "pin").foregroundStyle(
                            entry.pinned ? tint : .white.opacity(0.6)
                        ).frame(width: 21, height: 24)
                    }.help(entry.pinned ? tr("Открепить") : tr("Закрепить на этом Mac"))
                    Button {
                        clips.copy(entry, paste: true, model: m)
                    } label: {
                        Image(systemName: "arrow.turn.down.left").frame(width: 21, height: 24)
                    }
                    .help(tr("Вставить в предыдущее приложение"))
                }.font(.system(size: 12)).contextMenu {
                    if let text = entry.text {
                        Button(tr("В карман")) { m.put(.text(text)) }
                        Button(tr("Убрать лишние пробелы")) {
                            clips.copy(
                                Clip(text: text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")),
                                paste: false, model: m)
                        }
                        Button(tr("В верхний регистр")) {
                            clips.copy(Clip(text: text.uppercased()), paste: false, model: m)
                        }
                    } else if let data = entry.png {
                        Button(tr("В карман")) { m.put(.image(data)) }
                    }
                    Button(tr("Удалить из истории")) { clips.change(entry, delete: true) }
                }
            }
            if matches.count > count {
                Button(all ? tr("Свернуть список") : tr("Все записи · %@", String(matches.count))) { all.toggle() }
                    .foregroundStyle(tint)
                    .font(.caption)
            }
        }.padding(11).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            .onDisappear {
                if focus { m.typing = false }
                search = ""
                all = false
            }
    }
}
