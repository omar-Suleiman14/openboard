import AppKit
import SwiftUI

extension View {
    func appKitPopover(
        isPresented: Binding<Bool>, arrowEdge: Edge = .top, @ViewBuilder content: @escaping () -> some View
    ) -> some View {
        background(PopoverAnchor(isPresented: isPresented, edge: arrowEdge, content: content))
    }
}

private struct PopoverAnchor<Content: View>: NSViewRepresentable {
    @Binding var isPresented: Bool
    let edge: Edge
    let content: () -> Content

    func makeCoordinator() -> PopoverCoordinator { PopoverCoordinator() }

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        let coordinator = context.coordinator
        coordinator.close = { isPresented = false }
        if isPresented {
            if let hosting = coordinator.popover?.contentViewController as? NSHostingController<AnyView> {
                hosting.rootView = root
            } else {
                DispatchQueue.main.async { coordinator.show(root, from: view, edge: edge.rectEdge) }
            }
        } else {
            coordinator.popover?.close()
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: PopoverCoordinator) {
        coordinator.popover?.close()
    }

    private var root: AnyView {
        AnyView(content().modifier(Themed()).defaultAppStorage(Launch.defaults))
    }
}

private final class PopoverCoordinator: NSObject, NSPopoverDelegate {
    var popover: NSPopover?
    var close: () -> Void = {}

    func show(_ root: AnyView, from view: NSView, edge: NSRectEdge) {
        guard popover == nil, view.window != nil else { return }
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        let hosting = NSHostingController(rootView: root)
        hosting.sizingOptions = .preferredContentSize
        popover.contentViewController = hosting
        self.popover = popover
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: edge)
    }

    func popoverDidClose(_ notification: Notification) {
        popover?.contentViewController = nil
        popover?.delegate = nil
        popover = nil
        close()
    }
}

private extension Edge {
    var rectEdge: NSRectEdge {
        switch self {
        case .top: .maxY
        case .bottom: .minY
        case .leading: .minX
        case .trailing: .maxX
        }
    }
}
