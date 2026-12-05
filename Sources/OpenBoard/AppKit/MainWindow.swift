import AppKit
import SwiftUI


struct WindowControls: NSViewRepresentable {
    let isHidden: Bool

    func makeNSView(context: Context) -> NSView {
        NSView()
    }

    func updateNSView(_ view: NSView, context: Context) {
        let hidden = isHidden
        DispatchQueue.main.async {
            for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                view.window?.standardWindowButton(kind)?.isHidden = hidden
            }
        }
    }
}

struct MainWindowSetup: NSViewRepresentable {
    final class Probe: NSView {
        private var lights: TrafficLights?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, lights == nil else { return }
            window.isRestorable = false
            lights = TrafficLights(window: window)
            if !Launch.isTest {
                window.setFrameUsingName("Main")
                window.setFrameAutosaveName("Main")
            }
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {}
}

@MainActor
final class TrafficLights {
    static let center = CGPoint(x: 22, y: 24)
    static let spacing = 22.0

    private weak var window: NSWindow?
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []
    private var isPlacing = false
    private var appearance: NSKeyValueObservation?

    init(window: NSWindow) {
        self.window = window
        let center = NotificationCenter.default
        for name in [NSWindow.didResizeNotification, NSWindow.didExitFullScreenNotification,
                     NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                     NSWindow.didBecomeMainNotification, NSWindow.didChangeScreenNotification] {
            observers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.place() }
            })
        }
        let close = window.standardWindowButton(.closeButton)
        let views = Self.kinds.compactMap { window.standardWindowButton($0) } + [close?.superview, close?.superview?.superview].compactMap { $0 }
        for view in views {
            view.postsFrameChangedNotifications = true
            observers.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: view, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.place() }
            })
        }
        appearance = window.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.place() } }
        }
        place()
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    private static let kinds: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]

    func place() {
        guard !isPlacing, let window, !window.styleMask.contains(.fullScreen),
              let close = window.standardWindowButton(.closeButton),
              let bar = close.superview, let container = bar.superview
        else { return }
        isPlacing = true
        defer { isPlacing = false }
        let height = Self.center.y * 2
        var frame = container.frame
        if frame.height != height {
            frame.size.height = height
            frame.origin.y = window.frame.height - height
            container.frame = frame
        }
        for (index, kind) in Self.kinds.enumerated() {
            guard let button = window.standardWindowButton(kind) else { continue }
            let size = button.frame.size
            let origin = CGPoint(
                x: Self.center.x + Self.spacing * Double(index) - size.width / 2,
                y: bar.isFlipped ? Self.center.y - size.height / 2 : bar.bounds.height - Self.center.y - size.height / 2
            )
            if button.frame.origin != origin { button.setFrameOrigin(origin) }
        }
    }
}
