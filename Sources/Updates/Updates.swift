import AppKit
import Sparkle

@MainActor
final class UpdateMenu: NSObject, NSMenuItemValidation, @MainActor SPUStandardUserDriverDelegate {
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self
    )
    private var updater: SPUUpdater { controller.updater }
    private weak var statusButton: NSStatusBarButton?
    private let check = NSMenuItem(title: "Проверить обновления…",
                                   action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)),
                                   keyEquivalent: "")

    func install(in menu: NSMenu, statusButton: NSStatusBarButton?) {
        self.statusButton = statusButton
        menu.addItem(.separator())
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        menu.addItem(withTitle: "Кромка " + version, action: nil, keyEquivalent: "")
        check.target = controller
        menu.addItem(check)
        menu.addItem(withTitle: "Проверять автоматически", action: #selector(toggleChecks), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Устанавливать при выходе", action: #selector(toggleDownloads), keyEquivalent: "").target = self
        controller.startUpdater()
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(toggleChecks) {
            item.state = updater.automaticallyChecksForUpdates ? .on : .off
            return true
        }
        item.state = updater.automaticallyDownloadsUpdates ? .on : .off
        return updater.allowsAutomaticUpdates
    }

    @objc private func toggleChecks() {
        updater.automaticallyChecksForUpdates.toggle()
    }

    @objc private func toggleDownloads() {
        updater.automaticallyDownloadsUpdates.toggle()
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ show: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        guard !state.userInitiated else { return }
        check.title = "Доступна Кромка " + update.displayVersionString + "…"
        statusButton?.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: check.title)
    }

    func standardUserDriverWillFinishUpdateSession() {
        check.title = "Проверить обновления…"
        statusButton?.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: "Кромка")
    }
}
