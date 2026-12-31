import AppKit

let delegate: AppDelegate = MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let del = AppDelegate()
    app.delegate = del
    return del
}

withExtendedLifetime(delegate) {
    NSApplication.shared.run()
}
