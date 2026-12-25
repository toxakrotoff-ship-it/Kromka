import Carbon.HIToolbox
import CoreAudio
import SwiftUI

enum PanelAction: UInt32, CaseIterable {
    case panel = 1
    case pocket, paste, search

    var title: String {
        switch self {
        case .panel: return tr("Вызов панели")
        case .pocket: return tr("Карман")
        case .paste: return tr("Вставить в карман")
        case .search: return tr("Поиск")
        }
    }
    var keys: String {
        switch self {
        case .panel: return "⌥⌘K"
        case .pocket: return "⌃⌥⌘K"
        case .paste: return "⌃⌥⌘V"
        case .search: return "⌃⌥⌘F"
        }
    }
    var keyCode: UInt32 {
        switch self {
        case .panel, .pocket: return UInt32(kVK_ANSI_K)
        case .paste: return UInt32(kVK_ANSI_V)
        case .search: return UInt32(kVK_ANSI_F)
        }
    }
    var modifiers: UInt32 { UInt32(cmdKey | optionKey | (self == .panel ? 0 : controlKey)) }
    var preference: String { "shortcut.v1." + String(rawValue) }
}

@MainActor final class PanelShortcut {
    private var keys: [PanelAction: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    var action: (PanelAction) -> Void = { _ in }
    func configure(_ command: PanelAction, enabled: Bool) -> Bool {
        if let key = keys[command] {
            guard !enabled else { return true }
            guard UnregisterEventHotKey(key) == noErr else { return false }
            keys[command] = nil
            return true
        }
        guard enabled else { return true }
        if handler == nil {
            var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(
                GetApplicationEventTarget(),
                { _, event, context in
                    guard let context, let event else { return OSStatus(eventNotHandledErr) }
                    var id = EventHotKeyID()
                    guard
                        GetEventParameter(
                            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                            MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr, id.signature == 0x4B52_4D4B,
                        let command = PanelAction(rawValue: id.id)
                    else { return OSStatus(eventNotHandledErr) }
                    MainActor.assumeIsolated {
                        let owner = Unmanaged<PanelShortcut>.fromOpaque(context).takeUnretainedValue()
                        if owner.keys[command] != nil { owner.action(command) }
                    }
                    return noErr
                }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
            guard status == noErr else { return false }
        }
        var key: EventHotKeyRef?
        // A shared registration can succeed even when another app holds the exclusive shortcut.
        let options = command == .panel ? UInt32(kEventHotKeyNoOptions) : UInt32(kEventHotKeyExclusive)
        guard
            RegisterEventHotKey(
                command.keyCode, command.modifiers,
                EventHotKeyID(signature: 0x4B52_4D4B, id: command.rawValue),
                GetApplicationEventTarget(), options, &key) == noErr, let key
        else { return false }
        keys[command] = key
        return true
    }
    deinit {
        for key in keys.values { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}

extension Model {
    func installShortcuts(_ shortcuts: PanelShortcut) {
        updateHotkey = { [weak shortcuts] command, on in shortcuts?.configure(command, enabled: on) ?? false }
        for command in PanelAction.allCases {
            let on =
                command == .panel
                ? modes.hotkey
                : defaults.object(forKey: command.preference) as? Bool ?? (command != .search)
            if on { setShortcut(command, enabled: true, save: false) }
        }
    }

    func setShortcut(_ command: PanelAction, enabled: Bool, save: Bool = true) {
        guard updateHotkey(command, enabled) else {
            unavailableKeys.insert(command)
            return
        }
        unavailableKeys.remove(command)
        if enabled { activeKeys.insert(command) } else { activeKeys.remove(command) }
        guard save else { return }
        if command == .panel {
            modes.hotkey = enabled
        } else {
            defaults.set(enabled, forKey: command.preference)
        }
    }
}

extension NSScreen {
    var displayKey: String {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
            let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue()
        else { return localizedName }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
enum SoundIO {
    struct Device: Identifiable {
        let id: AudioDeviceID
        let name: String
        let current: Bool
    }
    static var system: AudioObjectID { AudioObjectID(kAudioObjectSystemObject) }
    static func property(
        _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    static func target(_ output: Bool) -> AudioObjectPropertyAddress {
        property(output ? kAudioHardwarePropertyDefaultOutputDevice : kAudioHardwarePropertyDefaultInputDevice)
    }
    static func devices(output: Bool) -> [Device] {
        var all = property(kAudioHardwarePropertyDevices)
        var selected = target(output)
        var size: UInt32 = 0
        var current: AudioDeviceID = 0
        var bytes = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyDataSize(system, &all, 0, nil, &size) == noErr, size > 0 else { return [] }
        AudioObjectGetPropertyData(system, &selected, 0, nil, &bytes, &current)
        var ids = [AudioDeviceID](repeating: 0, count: Int(size / bytes))
        guard AudioObjectGetPropertyData(system, &all, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var streams = property(
                kAudioDevicePropertyStreams, output ? kAudioDevicePropertyScopeOutput : kAudioDevicePropertyScopeInput)
            var name = property(kAudioObjectPropertyName)
            var raw: Unmanaged<CFString>?
            var count = UInt32(MemoryLayout.size(ofValue: raw))
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &size) == noErr, size > 0,
                AudioObjectGetPropertyData(id, &name, 0, nil, &count, &raw) == noErr, let raw
            else { return nil }
            return Device(id: id, name: raw.takeRetainedValue() as String, current: id == current)
        }
    }
    static func select(_ device: Device, output: Bool) -> Bool {
        var id = device.id
        var address = target(output)
        return AudioObjectSetPropertyData(system, &address, 0, nil, UInt32(MemoryLayout.size(ofValue: id)), &id)
            == noErr
    }
}
struct AudioView: View {
    @ObservedObject var m: Model
    @State private var revision = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach([true, false], id: \.self) { output in
                Text(output ? tr("Выход звука") : tr("Микрофон")).font(.headline)
                ForEach(SoundIO.devices(output: output)) { device in
                    Button {
                        if !SoundIO.select(device, output: output) { m.message = tr("Устройство недоступно") }
                        revision += 1
                    } label: {
                        Label(device.name, systemImage: device.current ? "checkmark.circle.fill" : "circle")
                    }
                }
            }
            Button(tr("Обновить")) { revision += 1 }
        }.id(revision)
    }
}
