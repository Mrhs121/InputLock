import Foundation
import AppKit
import Carbon
import ApplicationServices

@MainActor
final class ShiftCapsLockManager: ObservableObject {
    static let shared = ShiftCapsLockManager()

    private let enabledKey = "sogouShiftToggleCapsLockEnabled"
    private let defaults = UserDefaults.standard
    private let tapMaxDuration: TimeInterval = 0.35

    @Published var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: enabledKey)
            if !isEnabled {
                setSoftwareCapsLock(false, showHUD: false)
            }
            syncState()
        }
    }

    @Published private(set) var isAccessibilityGranted: Bool = false
    @Published private(set) var isTapRunning: Bool = false
    @Published private(set) var isSoftwareCapsLockOn: Bool = false

    /// Called by the event tap to confirm whether the active input source should trigger Shift-to-CapsLock.
    var isTargetInputSourceActive: (() -> Bool)?
    /// Called when the software Caps Lock indicator state changes so the menu bar icon can update.
    var onCapsLockStateChanged: (() -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var permissionPollTimer: Timer?
    private var hudWindow: NSPanel?
    private var hudDismissWorkItem: DispatchWorkItem?

    private var pendingShiftKeyCode: Int64?
    private var pendingShiftTime: TimeInterval = 0

    private static let leftShiftKeyCode: Int64 = 56
    private static let rightShiftKeyCode: Int64 = 60

    private static let nonShiftShortcutModifiers: CGEventFlags = [
        .maskCommand,
        .maskControl,
        .maskAlternate,
        .maskSecondaryFn
    ]

    /// Fallback key code -> lowercase letter map for US ANSI layout.
    private static let letterKeyMap: [Int64: String] = [
        0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c", 9: "v",
        11: "b", 12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t",
        31: "o", 32: "u", 34: "i", 35: "p",
        37: "l", 38: "j", 40: "k",
        45: "n", 46: "m"
    ]

    private init() {
        self.isEnabled = defaults.bool(forKey: enabledKey)
        self.isAccessibilityGranted = AXIsProcessTrusted()
        syncState()
    }

    func refreshAccessibilityStatus() {
        let trusted = AXIsProcessTrusted()
        if trusted != isAccessibilityGranted {
            isAccessibilityGranted = trusted
        }
        syncState()
    }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        isAccessibilityGranted = trusted
        if !trusted {
            openAccessibilitySettings()
        }
        syncState()
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func resetIfNotTargetSource() {
        if isSoftwareCapsLockOn, !(isTargetInputSourceActive?() ?? false) {
            setSoftwareCapsLock(false, showHUD: false)
        }
    }

    private func setSoftwareCapsLock(_ newValue: Bool, showHUD: Bool) {
        guard newValue != isSoftwareCapsLockOn else { return }
        isSoftwareCapsLockOn = newValue
        onCapsLockStateChanged?()
        if showHUD {
            showCapsLockHUD(isOn: newValue)
        }
    }

    private func syncState() {
        isAccessibilityGranted = AXIsProcessTrusted()

        if isEnabled {
            if isAccessibilityGranted {
                stopPermissionPolling()
                startEventTapIfNeeded()
            } else {
                stopEventTap()
                startPermissionPolling()
            }
        } else {
            stopPermissionPolling()
            stopEventTap()
        }
    }

    private func startPermissionPolling() {
        guard permissionPollTimer == nil else { return }
        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAccessibilityStatus()
            }
        }
    }

    private func stopPermissionPolling() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
    }

    private func startEventTapIfNeeded() {
        guard eventTap == nil else { return }

        let eventsOfInterest: [CGEventType] = [
            .flagsChanged,
            .keyDown,
            .keyUp,
            .leftMouseDown,
            .rightMouseDown,
            .otherMouseDown,
            .scrollWheel
        ]

        var mask: CGEventMask = 0
        for type in eventsOfInterest {
            mask |= (1 << type.rawValue)
        }

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, refcon -> Unmanaged<CGEvent>? in
            guard let refcon else {
                return Unmanaged.passUnretained(event)
            }
            let manager = Unmanaged<ShiftCapsLockManager>.fromOpaque(refcon).takeUnretainedValue()
            return manager.handleEvent(type: type, event: event)
        }

        // Prefer .cghidEventTap so flag/unicode mutations happen BEFORE WindowServer / IMKit (Sogou).
        let createdTap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: selfPtr
        ) ?? CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: selfPtr
        )

        guard let tap = createdTap else {
            NSLog("[InputLock] Failed to create CGEvent tap for Shift-to-CapsLock.")
            isTapRunning = false
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.eventTap = tap
        self.runLoopSource = source
        self.isTapRunning = true
    }

    private func stopEventTap() {
        pendingShiftKeyCode = nil
        pendingShiftTime = 0

        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        isTapRunning = false
    }

    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        // Skip while Secure Input (e.g. password field) is active because keyDown won't be delivered.
        if IsSecureEventInputEnabled() {
            pendingShiftKeyCode = nil
            return Unmanaged.passUnretained(event)
        }

        if type == .keyDown || type == .keyUp {
            pendingShiftKeyCode = nil

            // Apply software Caps Lock to A-Z without flipping system kIOHIDCapsLockState
            // (flipping hardware Caps Lock would trigger Sogou's Caps Lock Chinese/English switch).
            if isEnabled,
               isSoftwareCapsLockOn,
               (isTargetInputSourceActive?() ?? false) {
                let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
                let flags = event.flags
                if let baseLetter = Self.letterKeyMap[keyCode],
                   flags.intersection(Self.nonShiftShortcutModifiers).isEmpty {
                    let wantUppercase = !flags.contains(.maskShift)

                    var updatedFlags = flags
                    if wantUppercase {
                        updatedFlags.insert(.maskShift)
                    } else {
                        updatedFlags.remove(.maskShift)
                    }
                    event.flags = updatedFlags

                    // Also rewrite the attached Unicode character string because apps and IMEs
                    // (including Sogou) often read characters instead of just modifier flags.
                    let existing = Self.readUnicodeString(from: event)
                    let targetStr: String
                    if existing.count == 1, existing.first?.isASCII == true, existing.first?.isLetter == true {
                        targetStr = wantUppercase ? existing.uppercased() : existing.lowercased()
                    } else {
                        targetStr = wantUppercase ? baseLetter.uppercased() : baseLetter
                    }
                    let utf16 = Array(targetStr.utf16)
                    event.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
                }
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .flagsChanged else {
            // Any mouse click or scroll cancels a pending standalone Shift tap.
            pendingShiftKeyCode = nil
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags

        if !flags.intersection(Self.nonShiftShortcutModifiers).isEmpty {
            pendingShiftKeyCode = nil
            return Unmanaged.passUnretained(event)
        }

        let isShiftKey = (keyCode == Self.leftShiftKeyCode || keyCode == Self.rightShiftKeyCode)
        guard isShiftKey else {
            pendingShiftKeyCode = nil
            return Unmanaged.passUnretained(event)
        }

        let now = ProcessInfo.processInfo.systemUptime
        let shiftDown = flags.contains(.maskShift)

        if shiftDown {
            if pendingShiftKeyCode != nil && pendingShiftKeyCode != keyCode {
                // Both shifts pressed together: cancel.
                pendingShiftKeyCode = nil
            } else if pendingShiftKeyCode == nil {
                pendingShiftKeyCode = keyCode
                pendingShiftTime = now
            }
        } else {
            guard let startedKey = pendingShiftKeyCode, startedKey == keyCode else {
                pendingShiftKeyCode = nil
                return Unmanaged.passUnretained(event)
            }
            let elapsed = now - pendingShiftTime
            pendingShiftKeyCode = nil

            guard elapsed <= tapMaxDuration else {
                return Unmanaged.passUnretained(event)
            }
            guard isEnabled, (isTargetInputSourceActive?() ?? false) else {
                return Unmanaged.passUnretained(event)
            }

            setSoftwareCapsLock(!isSoftwareCapsLockOn, showHUD: true)
            NSLog("[InputLock] Software Caps Lock toggled: %@", isSoftwareCapsLockOn ? "ON" : "OFF")
        }

        return Unmanaged.passUnretained(event)
    }

    private static func readUnicodeString(from event: CGEvent) -> String {
        var buffer = [UniChar](repeating: 0, count: 8)
        var length = 0
        event.keyboardGetUnicodeString(maxStringLength: buffer.count, actualStringLength: &length, unicodeString: &buffer)
        guard length > 0 else { return "" }
        return String(utf16CodeUnits: Array(buffer.prefix(length)), count: length)
    }

    // MARK: - Subtle HUD Feedback

    private func showCapsLockHUD(isOn: Bool) {
        hudDismissWorkItem?.cancel()

        let panel: NSPanel
        if let existing = hudWindow {
            panel = existing
        } else {
            panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 120, height: 34),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isFloatingPanel = true
            panel.level = .statusBar
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = true
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary]
            hudWindow = panel
        }

        let effectView = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 120, height: 34))
        effectView.material = .hudWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 17
        effectView.layer?.masksToBounds = true

        let label = NSTextField(labelWithString: isOn ? "⇪ 大写已开启" : "⇪ 大写已关闭")
        label.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        label.textColor = isOn ? .systemBlue : .labelColor
        label.alignment = .center
        label.sizeToFit()

        let width = max(116, ceil(label.frame.width) + 28)
        let height: CGFloat = 34
        effectView.frame = NSRect(x: 0, y: 0, width: width, height: height)
        label.frame = NSRect(
            x: 0,
            y: (height - label.frame.height) / 2,
            width: width,
            height: label.frame.height
        )
        effectView.addSubview(label)
        panel.contentView = effectView

        if let screen = NSScreen.main ?? NSScreen.screens.first {
            let visible = screen.visibleFrame
            let origin = NSPoint(
                x: visible.midX - width / 2,
                y: visible.minY + 80
            )
            panel.setFrame(NSRect(origin: origin, size: NSSize(width: width, height: height)), display: true)
        }

        panel.alphaValue = 1.0
        panel.orderFrontRegardless()

        let workItem = DispatchWorkItem { [weak self] in
            guard let self, let win = self.hudWindow else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.2
                win.animator().alphaValue = 0.0
            }, completionHandler: {
                win.orderOut(nil)
            })
        }
        hudDismissWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75, execute: workItem)
    }
}
