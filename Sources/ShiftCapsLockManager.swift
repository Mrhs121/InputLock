import Foundation
import AppKit
import Carbon
import ApplicationServices
import IOKit
import IOKit.hid

@MainActor
final class ShiftCapsLockManager: ObservableObject {
    static let shared = ShiftCapsLockManager()

    private let enabledKey = "sogouShiftToggleCapsLockEnabled"
    private let defaults = UserDefaults.standard
    private let tapMaxDuration: TimeInterval = 0.35

    @Published var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: enabledKey)
            syncState()
        }
    }

    @Published private(set) var isAccessibilityGranted: Bool = false
    @Published private(set) var isTapRunning: Bool = false

    /// Called by the event tap to confirm whether the active input source should trigger Caps Lock toggling.
    var isTargetInputSourceActive: (() -> Bool)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var permissionPollTimer: Timer?

    private var pendingShiftKeyCode: Int64?
    private var pendingShiftTime: TimeInterval = 0

    private static let leftShiftKeyCode: Int64 = 56
    private static let rightShiftKeyCode: Int64 = 60

    private static let disallowedModifiers: CGEventFlags = [
        .maskCommand,
        .maskControl,
        .maskAlternate,
        .maskSecondaryFn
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
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon else {
                    return Unmanaged.passUnretained(event)
                }
                let manager = Unmanaged<ShiftCapsLockManager>.fromOpaque(refcon).takeUnretainedValue()
                manager.handleEvent(type: type, event: event)
                return Unmanaged.passUnretained(event)
            },
            userInfo: selfPtr
        ) else {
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

    private func handleEvent(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return
        }

        guard type == .flagsChanged else {
            // Any key press, click, or scroll cancels a pending standalone Shift tap.
            pendingShiftKeyCode = nil
            return
        }

        // Skip while Secure Input (e.g. password field) is active because keyDown won't be delivered.
        if IsSecureEventInputEnabled() {
            pendingShiftKeyCode = nil
            return
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags

        if !flags.intersection(Self.disallowedModifiers).isEmpty {
            pendingShiftKeyCode = nil
            return
        }

        let isShiftKey = (keyCode == Self.leftShiftKeyCode || keyCode == Self.rightShiftKeyCode)
        guard isShiftKey else {
            pendingShiftKeyCode = nil
            return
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
                return
            }
            let elapsed = now - pendingShiftTime
            pendingShiftKeyCode = nil

            guard elapsed <= tapMaxDuration else { return }
            guard isEnabled, (isTargetInputSourceActive?() ?? false) else { return }

            Self.toggleCapsLockState()
        }
    }

    private static func toggleCapsLockState() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        guard service != IO_OBJECT_NULL else {
            NSLog("[InputLock] Could not find IOHIDSystem service.")
            return
        }
        defer { IOObjectRelease(service) }

        var connect: io_connect_t = IO_OBJECT_NULL
        let openStatus = IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connect)
        guard openStatus == KERN_SUCCESS, connect != IO_OBJECT_NULL else {
            NSLog("[InputLock] IOServiceOpen failed: %d", openStatus)
            return
        }
        defer { IOServiceClose(connect) }

        var currentState = false
        let getStatus = IOHIDGetModifierLockState(connect, Int32(kIOHIDCapsLockState), &currentState)
        guard getStatus == KERN_SUCCESS else {
            NSLog("[InputLock] IOHIDGetModifierLockState failed: %d", getStatus)
            return
        }

        let setStatus = IOHIDSetModifierLockState(connect, Int32(kIOHIDCapsLockState), !currentState)
        if setStatus != KERN_SUCCESS {
            NSLog("[InputLock] IOHIDSetModifierLockState failed: %d", setStatus)
        }
    }
}
