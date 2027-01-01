import Foundation
import AppKit
import Carbon
import ServiceManagement

struct InputSourceItem: Identifiable, Hashable {
    let id: String
    let name: String
    let languages: [String]
}

@MainActor
final class InputSourceManager: ObservableObject {
    static let shared = InputSourceManager()

    private let enabledKey = "isLockEnabled"
    private let defaultSourceIDKey = "defaultInputSourceID"
    private let defaults = UserDefaults.standard

    @Published var isLockEnabled: Bool {
        didSet {
            defaults.set(isLockEnabled, forKey: enabledKey)
            if isLockEnabled {
                enforceDefaultIfNeeded(reason: "enabled")
            }
            onStateChanged?()
        }
    }

    @Published var defaultSourceID: String {
        didSet {
            defaults.set(defaultSourceID, forKey: defaultSourceIDKey)
            if isLockEnabled {
                enforceDefaultIfNeeded(reason: "defaultChanged")
            }
            onStateChanged?()
        }
    }

    @Published private(set) var availableSources: [InputSourceItem] = []
    @Published private(set) var currentSourceID: String = ""
    @Published private(set) var launchAtLogin: Bool = false
    @Published private(set) var lastEnforcedAt: Date? = nil

    var onStateChanged: (() -> Void)?

    private var isEnforcing = false
    private var lastAttemptTime: Date = .distantPast
    private var pendingWorkItem: DispatchWorkItem?

    private init() {
        let savedEnabled = defaults.bool(forKey: enabledKey)
        let savedID = defaults.string(forKey: defaultSourceIDKey) ?? ""
        self.isLockEnabled = savedEnabled
        self.defaultSourceID = savedID

        refreshSources()

        if self.defaultSourceID.isEmpty, !self.currentSourceID.isEmpty {
            self.defaultSourceID = self.currentSourceID
            defaults.set(self.defaultSourceID, forKey: defaultSourceIDKey)
        }

        refreshLaunchAtLoginState()
        startObserving()
    }

    var defaultSourceName: String {
        if let found = availableSources.first(where: { $0.id == defaultSourceID }) {
            return found.name
        }
        return defaultSourceID.isEmpty ? "未选择" : defaultSourceID
    }

    var currentSourceName: String {
        if let found = availableSources.first(where: { $0.id == currentSourceID }) {
            return found.name
        }
        return currentSourceID.isEmpty ? "未知" : currentSourceID
    }

    static func isSogouSource(_ id: String) -> Bool {
        id.localizedCaseInsensitiveContains("sogou")
    }

    func refreshSources() {
        availableSources = Self.fetchSelectableInputSources()
        currentSourceID = Self.fetchCurrentInputSourceID() ?? ""
    }

    func selectDefaultSource(_ sourceID: String) {
        defaultSourceID = sourceID
        switchToSource(id: sourceID)
    }

    func enforceDefaultNow() {
        guard !defaultSourceID.isEmpty else { return }
        switchToSource(id: defaultSourceID)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                NSLog("[InputLock] Launch at login update failed: %@", error.localizedDescription)
            }
            refreshLaunchAtLoginState()
        }
    }

    func refreshLaunchAtLoginState() {
        if #available(macOS 13.0, *) {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } else {
            launchAtLogin = false
        }
    }

    private func startObserving() {
        let distCenter = DistributedNotificationCenter.default()
        distCenter.addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleInputSourceChanged()
            }
        }

        distCenter.addObserver(
            forName: NSNotification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshSources()
            }
        }

        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.scheduleEnforce(delay: 0.08, reason: "appActivated")
            }
        }

        wsCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.scheduleEnforce(delay: 0.25, reason: "wake")
            }
        }
    }

    private func handleInputSourceChanged() {
        guard let current = Self.fetchCurrentInputSourceID() else { return }
        currentSourceID = current

        guard isLockEnabled, !defaultSourceID.isEmpty else { return }
        guard current != defaultSourceID else { return }
        guard !isEnforcing else { return }

        // Avoid fighting password fields (Secure Input) or rapid event loops.
        if Date().timeIntervalSince(lastAttemptTime) < 0.15 {
            return
        }

        scheduleEnforce(delay: 0.05, reason: "sourceChanged")
    }

    private func scheduleEnforce(delay: TimeInterval, reason: String) {
        guard isLockEnabled, !defaultSourceID.isEmpty else { return }
        pendingWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.enforceDefaultIfNeeded(reason: reason)
            }
        }
        pendingWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func enforceDefaultIfNeeded(reason: String) {
        guard isLockEnabled, !defaultSourceID.isEmpty else { return }
        guard let current = Self.fetchCurrentInputSourceID() else { return }
        currentSourceID = current

        if current == defaultSourceID {
            return
        }

        let now = Date()
        if now.timeIntervalSince(lastAttemptTime) < 0.15 {
            return
        }

        // Skip forcing while secure keyboard input (e.g. password field) is active.
        if IsSecureEventInputEnabled() {
            return
        }

        switchToSource(id: defaultSourceID)
    }

    private func switchToSource(id targetID: String) {
        guard let targetSource = Self.findTISInputSource(id: targetID) else {
            return
        }
        isEnforcing = true
        lastAttemptTime = Date()
        defer {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                self?.isEnforcing = false
            }
        }

        let status = TISSelectInputSource(targetSource)
        if status == noErr {
            currentSourceID = targetID
            lastEnforcedAt = Date()
        } else {
            NSLog("[InputLock] TISSelectInputSource(%@) failed with status %d", targetID, status)
        }
    }

    // MARK: - Carbon TIS Helpers

    private static func fetchCurrentInputSourceID() -> String? {
        guard let unmanaged = TISCopyCurrentKeyboardInputSource() else { return nil }
        let source = unmanaged.takeRetainedValue()
        return getStringProperty(source, key: kTISPropertyInputSourceID)
    }

    private static func fetchSelectableInputSources() -> [InputSourceItem] {
        let properties: [CFString: Any] = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as Any,
            kTISPropertyInputSourceIsSelectCapable: true,
            kTISPropertyInputSourceIsEnabled: true
        ]
        guard let unmanagedList = TISCreateInputSourceList(properties as CFDictionary, false) else {
            return []
        }
        let sources = unmanagedList.takeRetainedValue() as? [TISInputSource] ?? []

        var seen = Set<String>()
        var items: [InputSourceItem] = []

        for source in sources {
            guard let id = getStringProperty(source, key: kTISPropertyInputSourceID),
                  let name = getStringProperty(source, key: kTISPropertyLocalizedName),
                  !seen.contains(id) else {
                continue
            }
            seen.insert(id)
            let languages = getArrayProperty(source, key: kTISPropertyInputSourceLanguages)
            items.append(InputSourceItem(id: id, name: name, languages: languages))
        }

        return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func findTISInputSource(id: String) -> TISInputSource? {
        let properties: [CFString: Any] = [
            kTISPropertyInputSourceID: id
        ]
        guard let unmanagedList = TISCreateInputSourceList(properties as CFDictionary, false) else {
            return nil
        }
        let sources = unmanagedList.takeRetainedValue() as? [TISInputSource] ?? []
        return sources.first
    }

    private static func getStringProperty(_ source: TISInputSource, key: CFString) -> String? {
        guard let rawPtr = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(rawPtr).takeUnretainedValue() as String
    }

    private static func getArrayProperty(_ source: TISInputSource, key: CFString) -> [String] {
        guard let rawPtr = TISGetInputSourceProperty(source, key) else { return [] }
        return (Unmanaged<CFArray>.fromOpaque(rawPtr).takeUnretainedValue() as? [String]) ?? []
    }
}
