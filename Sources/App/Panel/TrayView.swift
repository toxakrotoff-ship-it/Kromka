import SwiftUI
import UniformTypeIdentifiers

extension Model {
    @discardableResult
    func put(_ parcel: Parcel) -> Bool {
        guard !privacy else { return false }
        if waitingForFile { waitingForFile = false }
        guard tray.add(parcel) else {
            message = tr("Карман заполнен или объект слишком большой")
            return false
        }
        if drawer != .tray { drawer = .tray }
        return true
    }
    func receive(_ providers: [NSItemProvider]) -> Bool {
        guard allowsPocketDrop else { return false }
        var accepted = false
        if providers.count > Tray.capacity {
            message = tr("Карман заполнен или объект слишком большой")
            return false
        }
        for provider in providers {
            guard
                let type = [UTType.fileURL, .url, .plainText, .image].first(where: {
                    provider.hasItemConformingToTypeIdentifier($0.identifier)
                })
            else { continue }
            accepted = true
            if type == .plainText && provider.canLoadObject(ofClass: NSString.self) {
                provider.loadObject(ofClass: NSString.self) { [weak self] object, _ in
                    guard let text = object as? String, !text.hasPrefix("kromka-widget:"),
                        !text.hasPrefix("kromka-task:")
                    else { return }
                    Task { @MainActor in if self?.privacy == false { self?.put(.text(text)) } }
                }
                continue
            }
            provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { [weak self] data, _ in
                Task { @MainActor in
                    guard let self, !self.privacy else { return }
                    guard let data else {
                        self.message = tr("Не удалось прочитать объект")
                        return
                    }
                    if type == .fileURL || type == .url {
                        if let url = URL(dataRepresentation: data, relativeTo: nil) {
                            self.put(url.isFileURL ? .file(url) : .text(url.absoluteString))
                        }
                    } else if type == .image {
                        self.put(.image(data))
                    } else if let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16),
                        !text.hasPrefix("kromka-widget:"), !text.hasPrefix("kromka-task:")
                    {
                        self.put(.text(text))
                    }
                }
            }
        }
        if accepted && waitingForFile { waitingForFile = false }
        return accepted
    }
    func saveAs(_ name: String, type: UTType) -> URL? {
        modal = true
        defer { modal = false }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [type]
        return panel.runModal() == .OK ? panel.url : nil
    }
    func process(_ work: @escaping @Sendable () throws -> Parcel?) {
        guard !processing else { return }
        processing = true
        Task {
            defer { processing = false }
            do {
                if let parcel = try await Task.detached(priority: .userInitiated, operation: work).value {
                    if case .text("") = parcel {
                        message = tr("Текст не найден")
                        return
                    }
                    if !privacy { put(parcel) }
                }
            } catch { if !privacy { message = error.localizedDescription } }
        }
    }
    func move(_ url: URL, to path: String) {
        modal = true
        defer { modal = false }
        let alert = NSAlert()
        alert.messageText = tr("Переместить в проект?")
        alert.informativeText = url.path + " → " + path
        alert.addButton(withTitle: tr("Переместить"))
        alert.addButton(withTitle: tr("Отмена"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let target = URL(fileURLWithPath: path).appendingPathComponent(url.lastPathComponent)
        do {
            try FileManager.default.moveItem(at: url, to: target)
            tray.items.removeAll { $0 == .file(url) }
            put(.file(target))
        } catch { message = error.localizedDescription }
    }
    @discardableResult
    func addPocketNote() -> Bool {
        guard put(.text(pocketDraft)) else { return false }
        pocketDraft = ""
        return true
    }

    func pickPocketFiles() {
        modal = true
        defer { modal = false }
        let picker = NSOpenPanel()
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = true
        picker.prompt = tr("В карман")
        if picker.runModal() == .OK { for url in picker.urls { put(.file(url)) } }
    }

    func pastePocket(_ paste: NSPasteboard) {
        guard !privacy else { return }
        let files = paste.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        if let files, !files.isEmpty {
            for file in files { put(.file(file)) }
        } else if let data = paste.data(forType: .png) ?? paste.data(forType: .tiff) {
            put(.image(data))
        } else if let text = paste.string(forType: .string) ?? paste.string(forType: .URL) {
            put(.text(text))
        } else {
            message = tr("Скопируй файл, изображение или текст")
        }
    }
}

struct TrayView: View {
    @ObservedObject var m: Model
    @State private var files = [URL]()
    @State private var showing = false
    @State private var airDrop: NSSharingService?
    private var tint: Color { m.appearance.panel.accent.color }
    private var empty: Bool { m.tray.items.isEmpty }
    private var blank: Bool { m.pocketDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 7) {
                Image(systemName: empty ? "tray" : "tray.full.fill").foregroundStyle(tint)
                Text(tr("Карман")).foregroundStyle(.white).font(.system(size: 15, weight: .semibold))
                if !empty {
                    Text(String(m.tray.items.count)).font(.caption.bold()).foregroundStyle(tint)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(tint.opacity(0.14), in: Capsule())
                }
                Spacer()
                if m.processing { ProgressView().controlSize(.small) }
                if !empty {
                    Button {
                        m.pickPocketFiles()
                    } label: {
                        Image(systemName: "folder.badge.plus").frame(width: 24, height: 24)
                    }.help(tr("Добавить файлы")).accessibilityLabel(tr("Добавить файлы"))
                }
                Button {
                    m.pastePocket(.general)
                } label: {
                    Label(tr("Вставить"), systemImage: "doc.on.clipboard").font(.system(size: 12, weight: .medium))
                        .frame(height: 24)
                }
            }.foregroundStyle(tint)

            if empty {
                Button {
                    m.pickPocketFiles()
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "tray.and.arrow.down").font(.system(size: 25, weight: .medium))
                            .foregroundStyle(tint)
                        Text(tr("Перетащи сюда или выбери файл")).font(.system(size: 13, weight: .semibold))
                        Text(tr("Файлы, картинки, ссылки и текст")).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                    .background(tint.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12).strokeBorder(
                            tint.opacity(0.44), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "pencil").foregroundStyle(.secondary)
                TextField(tr("Заметка или ссылка"), text: $m.pocketDraft)
                    .textFieldStyle(.plain).onSubmit { if !blank { m.addPocketNote() } }
                Button {
                    m.addPocketNote()
                } label: {
                    Image(systemName: "plus.circle.fill").font(.system(size: 16)).foregroundStyle(tint)
                        .opacity(blank ? 0.45 : 1).frame(width: 24, height: 30)
                }.disabled(blank).accessibilityLabel(tr("Добавить"))
            }.padding(.leading, 11).padding(.trailing, 6).frame(height: 36)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
            if !empty {
                VStack(spacing: 0) {
                    ForEach(m.tray.items, id: \.self) { item in
                        PocketRow(m: m, item: item, tint: tint)
                        if item != m.tray.items.last { Divider().padding(.leading, 42) }
                    }
                }
            }
            let urls = m.tray.items.compactMap(\.url)
            if !urls.isEmpty {
                HStack(spacing: 10) {
                    Button {
                        guard let url = m.saveAs("Archive.zip", type: .zip) else { return }
                        m.process {
                            try Tray.archive(urls, to: url)
                            return .file(url)
                        }
                    } label: {
                        Label(tr("Собрать ZIP"), systemImage: "doc.zipper")
                    }.disabled(m.processing)
                    if let service = airDrop {
                        Button {
                            service.perform(withItems: urls)
                        } label: {
                            Label("AirDrop", systemImage: "airplayaudio")
                        }
                    }
                }.foregroundStyle(tint).font(.system(size: 12, weight: .medium))
                    .task(id: urls) {
                        // NSSharingService discovery can block AppKit. Do it once after the list is visible.
                        airDrop = nil
                        do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
                        if let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) {
                            airDrop = service
                        }
                    }
            }
            Divider()
            DisclosureGroup(tr("Недавние загрузки"), isExpanded: $showing) {
                if files.isEmpty { Text(tr("Нет доступных файлов")).font(.caption) }
                ForEach(files, id: \.self) { url in
                    Button {
                        m.put(.file(url))
                    } label: {
                        Label(url.lastPathComponent, systemImage: "plus.circle").lineLimit(1).truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
                    }
                }
            }.font(.system(size: 12, weight: .medium))
                .task(id: showing) { if showing { files = await Task.detached { Tray.downloads() }.value } }
            Text(tr("До выхода из Кромки. Файлы останутся на диске."))
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// Serialise thumbnail decoding for multi-file drops and keep file system queries off the UI thread.
private actor PocketPreviews {
    static let shared = PocketPreviews()

    func preview(for parcel: Parcel) -> NSImage? {
        guard !Task.isCancelled else { return nil }
        if parcel.isImage, let image = try? parcel.bitmap(size: 88) {
            return NSImage(cgImage: image, size: .zero)
        }
        guard let file = parcel.url, !Task.isCancelled else { return nil }
        return NSWorkspace.shared.icon(forFile: file.path)
    }
}

private struct PocketRow: View {
    @ObservedObject var m: Model
    let item: Parcel
    let tint: Color
    @State private var preview: NSImage?
    @State private var copied = false
    private var symbol: String {
        if item.url != nil { return "doc" }
        if case .image = item { return "photo" }
        if case .text(let text) = item, Project.link(text) != nil { return "link" }
        return "text.alignleft"
    }
    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 9) {
                Group {
                    if let preview {
                        Image(nsImage: preview).resizable().scaledToFill()
                    } else {
                        Image(systemName: symbol).foregroundStyle(tint)
                    }
                }.frame(width: 32, height: 32)
                    .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                Text(verbatim: item.name).lineLimit(item.url == nil ? 2 : 1)
                    .truncationMode(item.url == nil ? .tail : .middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.contentShape(Rectangle()).onDrag { dragProvider() }.help(item.url?.path ?? item.name)
            Button {
                copyItem()
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .foregroundStyle(copied ? tint : .white.opacity(0.78)).frame(width: 26, height: 30)
            }.accessibilityLabel(copied ? tr("Скопировано") : tr("Скопировать")).help(tr("Скопировать"))
                .task(id: copied) {
                    if copied {
                        try? await Task.sleep(for: .seconds(1.4))
                        copied = false
                    }
                }
            Menu {
                actions(item)
                Divider()
                Button(tr("Убрать из кармана"), systemImage: "xmark") { m.tray.items.removeAll { $0 == item } }
            } label: {
                Image(systemName: "ellipsis").frame(width: 24, height: 30)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(tr("Действия"))
        }.padding(.vertical, 7)
            .task(priority: .utility) {
                if case .text = item { return }
                let image = await PocketPreviews.shared.preview(for: item)
                if !Task.isCancelled { preview = image }
            }
    }
    private func dragProvider() -> NSItemProvider {
        switch item {
        case .file(let url): return NSItemProvider(object: url as NSURL)
        case .text(let text): return NSItemProvider(object: text as NSString)
        case .image(let bytes):
            let provider = NSItemProvider()
            provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { finish in
                do { finish(try Parcel.image(bytes).encode(.png, size: 4096), nil) } catch { finish(nil, error) }
                return nil
            }
            provider.suggestedName = "Image.png"
            return provider
        }
    }
    private func copyItem() {
        switch item {
        case .file(let url):
            let paste = NSPasteboard.general
            paste.clearContents()
            copied = paste.writeObjects([url as NSURL])
        case .text(let text):
            m.clips.copy(Clip(text: text), paste: false, model: m)
            copied = true
        case .image: copyImage()
        }
    }
    private func copyImage() {
        Task {
            do {
                let parcel = item
                let data = try await Task.detached { try parcel.encode(.png, size: 4096) }.value
                if !m.privacy {
                    m.clips.copy(Clip(png: data), paste: false, model: m)
                    copied = true
                }
            } catch { m.message = error.localizedDescription }
        }
    }

    @ViewBuilder func actions(_ item: Parcel) -> some View {
        if let url = item.url {
            Button(tr("Показать в Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            if let path = m.workspace.selected { Button(tr("Переместить в проект?")) { m.move(url, to: path) } }
        }
        if case .text(let text) = item {
            Button(tr("В задачи")) {
                if m.shelf.addTask(text, project: m.workspace.selected), let task = m.shelf.tasks.first {
                    m.revealTask(task.id)
                }
            }
            if let path = m.workspace.selected {
                Button(tr("Следующий шаг")) {
                    m.workspace.projects[path, default: Project()].note = text
                    m.drawer = nil
                }
                if let link = Project.link(text) {
                    Button(tr("Сохранить ссылку в проекте")) {
                        if m.workspace.projects[path]?.links.contains(link) != true {
                            m.workspace.projects[path, default: Project()].links.append(link)
                        }
                        m.drawer = .projects
                    }
                }
            }
        }
        if item.isImage {
            Button(tr("Распознать текст")) { m.process { .text(try item.recognize()) } }
            if item.url != nil { Button(tr("Скопировать изображение")) { copyImage() } }
            ForEach([UTType.png, .jpeg], id: \.identifier) { type in
                Button(type == UTType.png ? tr("Сохранить PNG · до 4096 px") : tr("Уменьшить в JPEG · до 1600 px")) {
                    guard let url = m.saveAs("Image." + (type.preferredFilenameExtension ?? "png"), type: type) else {
                        return
                    }
                    m.process {
                        let data = try item.encode(type, size: type == .png ? 4096 : 1600)
                        try data.write(to: url, options: .withoutOverwriting)
                        return .file(url)
                    }
                }
            }
        }
    }
}
