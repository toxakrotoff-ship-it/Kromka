import AppKit
import Sparkle

@MainActor
final class UpdateMenu: NSObject, NSMenuItemValidation, @MainActor SPUStandardUserDriverDelegate {
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self
    )
    private var updater: SPUUpdater { controller.updater }
    private weak var statusButton: NSStatusBarButton?
    private var availableVersion: String?
    private var started = false
    private let check = NSMenuItem(
        title: tr("Проверить обновления…"),
        action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)),
        keyEquivalent: "")

    func install(in menu: NSMenu, statusButton: NSStatusBarButton?) {
        self.statusButton = statusButton
        menu.addItem(.separator())
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        menu.addItem(withTitle: tr("Кромка ") + version, action: nil, keyEquivalent: "")
        check.menu?.removeItem(check)
        refreshTitle()
        check.target = controller
        menu.addItem(check)
        menu.addItem(withTitle: tr("Проверять автоматически"), action: #selector(toggleChecks), keyEquivalent: "")
            .target =
            self
        menu.addItem(withTitle: tr("Устанавливать при выходе"), action: #selector(toggleDownloads), keyEquivalent: "")
            .target = self
        if !started {
            started = true
            controller.startUpdater()
        }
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

    func standardUserDriverWillHandleShowingUpdate(
        _ show: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        guard !state.userInitiated else { return }
        availableVersion = update.displayVersionString
        refreshTitle()
    }

    func standardUserDriverWillFinishUpdateSession() {
        availableVersion = nil
        refreshTitle()
    }

    private func refreshTitle() {
        if let availableVersion {
            check.title = tr("Доступна Кромка ") + availableVersion + "…"
            statusButton?.image = NSImage(
                systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: check.title)
        } else {
            check.title = tr("Проверить обновления…")
            statusButton?.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: tr("Кромка"))
        }
    }
}
