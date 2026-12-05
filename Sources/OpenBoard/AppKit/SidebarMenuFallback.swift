import AppKit
import SwiftUI

struct SidebarMenuFallback: NSViewRepresentable {
    let menu: () -> NSMenu?

    func makeNSView(context: Context) -> Watcher {
        let view = Watcher()
        view.makeMenu = menu
        return view
    }

    func updateNSView(_ view: Watcher, context: Context) {
        view.makeMenu = menu
    }

    static func dismantleNSView(_ view: Watcher, coordinator: ()) {
        view.stopWatching()
    }

    final class Watcher: NSView {
        var makeMenu: (() -> NSMenu?)?
        private var monitor: Any?
        private var menuObserver: NSObjectProtocol?
        private var menuOpened = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopWatching()
            guard window != nil else { return }
            menuObserver = NotificationCenter.default.addObserver(
                forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.menuOpened = true }
            }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      event.type == .rightMouseDown || event.modifierFlags.contains(.control),
                      self.bounds.contains(self.convert(event.locationInWindow, from: nil))
                else { return event }
                self.menuOpened = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                    guard let self, !self.menuOpened, self.window != nil, let menu = self.makeMenu?() else { return }
                    NSMenu.popUpContextMenu(menu, with: event, for: self)
                }
                return event
            }
        }

        func stopWatching() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            if let menuObserver { NotificationCenter.default.removeObserver(menuObserver) }
            monitor = nil
            menuObserver = nil
        }
    }
}

private final class MenuAction: NSObject {
    let run: () -> Void

    init(_ run: @escaping () -> Void) { self.run = run }

    @objc func fire() { run() }

    static func item(_ title: String, _ run: @escaping () -> Void) -> NSMenuItem {
        let action = MenuAction(run)
        let item = NSMenuItem(title: title, action: #selector(fire), keyEquivalent: "")
        item.target = action
        item.representedObject = action
        return item
    }
}

extension AppModel {
    func sidebarFallbackMenu() -> NSMenu? {
        guard projectDraft == nil, let project = spaceProject else { return nil }
        let menu = NSMenu()
        for item in ProjectMenu.items(model: self, project: project) + [nil, .init(title: "New Project…") { self.beginNewProject() }] {
            menu.addItem(item.map { MenuAction.item($0.title, $0.action) } ?? .separator())
        }
        return menu
    }
}
