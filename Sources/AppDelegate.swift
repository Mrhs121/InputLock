import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private let manager = InputSourceManager.shared
    private let shiftCapsManager = ShiftCapsLockManager.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.action = #selector(togglePopover(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        shiftCapsManager.isTargetInputSourceActive = { [weak manager] in
            guard let id = manager?.currentSourceID else { return false }
            return InputSourceManager.isSogouSource(id)
        }
        shiftCapsManager.onCapsLockStateChanged = { [weak self] in
            self?.updateStatusIcon()
        }

        let contentView = PopoverView(manager: manager, shiftCapsManager: shiftCapsManager) {
            NSApplication.shared.terminate(nil)
        }
        let hostingController = NSHostingController(rootView: contentView)
        popover.contentViewController = hostingController
        popover.behavior = .transient
        popover.animates = true

        manager.onStateChanged = { [weak self] in
            self?.shiftCapsManager.resetIfNotTargetSource()
            self?.updateStatusIcon()
        }
        updateStatusIcon()
    }

    private func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        let capsOn = shiftCapsManager.isEnabled && shiftCapsManager.isSoftwareCapsLockOn
        let symbolName: String
        let description: String
        if capsOn {
            symbolName = "capslock.fill"
            description = "输入法锁定：软大写已开启"
        } else if manager.isLockEnabled {
            symbolName = "lock.fill"
            description = "输入法锁定：已开启"
        } else {
            symbolName = "keyboard"
            description = "输入法锁定：已关闭"
        }
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: description)
        image?.isTemplate = true
        button.image = image
        button.toolTip = capsOn
            ? "大写锁定已开启（轻按 Shift 关闭）"
            : (manager.isLockEnabled
                ? "输入法锁定已开启（默认：\(manager.defaultSourceName)）"
                : "输入法锁定已关闭")
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            manager.refreshSources()
            manager.refreshLaunchAtLoginState()
            shiftCapsManager.refreshAccessibilityStatus()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
