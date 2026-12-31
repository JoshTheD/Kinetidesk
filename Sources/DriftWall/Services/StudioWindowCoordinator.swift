import Foundation
import AppKit

/// Tracks the KinetiDesk Studio window so closing with the red button cleanly orders it out
/// (instead of tearing down the SwiftUI WindowGroup scene) and clicking the Dock icon or
/// Menu Bar button always reopens it instantaneously — even while desktop wallpaper windows exist.
@MainActor
final class StudioWindowCoordinator: NSObject, NSWindowDelegate, ObservableObject {
    @Published private(set) var isStudioVisible: Bool = true
    weak var studioWindow: NSWindow?
    private weak var originalDelegate: NSWindowDelegate?
    var shouldKeepRunningInMenuBar: () -> Bool = { true }

    func attach(to window: NSWindow) {
        if studioWindow === window { return }
        if window.delegate !== self {
            originalDelegate = window.delegate
            window.delegate = self
        }
        window.isReleasedWhenClosed = false
        studioWindow = window
        isStudioVisible = window.isVisible
    }

    func showStudioWindow() {
        NSApp.setActivationPolicy(.regular)
        if let window = studioWindow {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
            isStudioVisible = true
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard shouldKeepRunningInMenuBar() else {
            return originalDelegate?.windowShouldClose?(sender) ?? true
        }
        // Order out cleanly instead of destroying the WindowGroup scene or deadlocking AppKit.
        // Release any attached sheet first so closing never leaves a dangling modal state.
        if let sheet = sender.attachedSheet {
            sender.endSheet(sheet)
        }
        sender.orderOut(nil)
        isStudioVisible = false
        return false
    }

    func windowDidMiniaturize(_ notification: Notification) {
        isStudioVisible = false
        originalDelegate?.windowDidMiniaturize?(notification)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        isStudioVisible = true
        originalDelegate?.windowDidDeminiaturize?(notification)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        isStudioVisible = true
        originalDelegate?.windowDidBecomeKey?(notification)
    }

    func windowDidResize(_ notification: Notification) {
        originalDelegate?.windowDidResize?(notification)
    }

    func windowWillClose(_ notification: Notification) {
        isStudioVisible = false
        originalDelegate?.windowWillClose?(notification)
    }
}
