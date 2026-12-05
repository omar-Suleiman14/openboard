import AppKit
import SwiftUI

@Observable
final class SpacePager {
    private(set) var offset: CGFloat = 0
    private(set) var neighborID: String?
    private(set) var neighborSide: CGFloat = 1
    private(set) var leadingID: String?
    private(set) var anchorID: String?
    @ObservationIgnored var width: CGFloat = 250
    static let draftID = "new-project"

    func currentID(model: AppModel) -> String? {
        anchorID ?? (model.projectDraft != nil ? Self.draftID : model.spaceID)
    }

    var progress: Double {
        guard neighborID != nil, width > 0 else { return 0 }
        return Double(min(1, abs(offset) / width))
    }

    static let follow = Animation.interactiveSpring(response: 0.24, dampingFraction: 0.92)
    static func slideDuration(remaining fraction: CGFloat) -> Double {
        0.32 + 0.25 * Double(fraction.clamped(to: 0...1))
    }

    static let clickDuration = 0.42

    static func slide(duration: Double) -> Animation {
        .timingCurve(0.3, 0.55, 0.25, 1, duration: duration)
    }

    private enum Phase { case idle, undecided, horizontal, vertical }
    @ObservationIgnored private var phase = Phase.idle
    @ObservationIgnored private var travel = CGSize.zero
    @ObservationIgnored private var fingers: CGFloat = 0
    @ObservationIgnored private var velocity: CGFloat = 0
    @ObservationIgnored private var swallowsMomentum = false
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var pendingTarget: String?


    func show(_ targetID: String, model: AppModel) {
        finishPending(model: model)
        guard let currentID = currentID(model: model), targetID != currentID else {
            model.landPager(on: targetID)
            return
        }
        let ids = model.projects.map(\.id) + [Self.draftID]
        let forward = (ids.firstIndex(of: targetID) ?? 0) > (ids.firstIndex(of: currentID) ?? 0)
        withoutAnimation {
            setNeighbor(targetID, side: forward ? 1 : -1)
            offset = 0
        }
        slide(to: targetID, model: model)
    }

    func showAdjacent(_ step: Int, model: AppModel) {
        guard let id = adjacentID(step, model: model) else { return }
        show(id, model: model)
    }

    func adjacentID(_ step: Int, model: AppModel, allowsNew: Bool = false) -> String? {
        let ids = model.projects.map(\.id) + (model.projectDraft != nil || allowsNew ? [Self.draftID] : [])
        guard let currentID = pendingTarget ?? currentID(model: model), let index = ids.firstIndex(of: currentID) else { return nil }
        let next = index + step
        return ids.indices.contains(next) ? ids[next] : nil
    }

    func hold(_ id: String?) {
        withoutAnimation { anchorID = id }
    }

    func pose(neighbor: String?, side: CGFloat, offset: CGFloat) {
        withoutAnimation {
            setNeighbor(neighbor, side: side)
            self.offset = offset
            updateLeading()
        }
    }


    func handle(_ event: NSEvent, inside: Bool, model: AppModel) -> Bool {
        guard event.hasPreciseScrollingDeltas else { return false }
        if !event.momentumPhase.isEmpty {
            let swallows = swallowsMomentum
            if event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled) {
                swallowsMomentum = false
            }
            return swallows
        }
        let dx = event.isDirectionInvertedFromDevice ? event.scrollingDeltaX : -event.scrollingDeltaX
        if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
            phase = inside && model.defaults.bool(forKey: SettingKey.swipeBetweenProjects) ? .undecided : .idle
            travel = .zero
            swallowsMomentum = false
            return false
        }
        if event.phase.contains(.changed) {
            switch phase {
            case .undecided:
                travel.width += dx
                travel.height += event.scrollingDeltaY
                guard abs(travel.width) + abs(travel.height) >= 6 else { return false }
                if abs(travel.width) > abs(travel.height) * 1.5 {
                    phase = .horizontal
                    begin(model: model)
                    drag(to: travel.width, model: model)
                    return true
                }
                phase = .vertical
                return false
            case .horizontal:
                velocity = velocity * 0.5 + dx * 0.5
                drag(to: fingers + dx, model: model)
                return true
            case .idle, .vertical:
                return false
            }
        }
        if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
            let wasHorizontal = phase == .horizontal
            phase = .idle
            guard wasHorizontal else { return false }
            swallowsMomentum = true
            finish(cancelled: event.phase.contains(.cancelled), model: model)
            return true
        }
        return false
    }

    private func begin(model: AppModel) {
        finishPending(model: model)
        generation += 1
        withoutAnimation {
            offset = 0
            setNeighbor(nil, side: neighborSide)
            updateLeading()
        }
        fingers = 0
        velocity = 0
    }

    private func drag(to newFingers: CGFloat, model: AppModel) {
        fingers = newFingers
        let side: CGFloat = fingers < 0 ? 1 : -1
        let neighbor = fingers == 0 ? nil : adjacentID(Int(side), model: model, allowsNew: true)
        let target = neighbor == nil
            ? (fingers < 0 ? -rubberBand(-fingers) : rubberBand(fingers))
            : (fingers < 0 ? -resisted(-fingers) : resisted(fingers))
        withoutAnimation {
            setNeighbor(neighbor, side: side)
        }
        withAnimation(Self.follow) {
            offset = target
            updateLeading()
        }
    }

    private func resisted(_ distance: CGFloat) -> CGFloat {
        let free = width * 0.45
        let distance = min(distance, width)
        return distance <= free ? distance : free + (distance - free) * 0.4
    }

    private func rubberBand(_ distance: CGFloat) -> CGFloat {
        let limit = width * 0.12
        return limit * (1 - 1 / (distance / limit * 0.55 + 1))
    }

    private func finish(cancelled: Bool, model: AppModel) {
        let flicked = abs(velocity) > 4 && (velocity < 0) == (offset < 0)
        let passed = abs(offset) > width * 0.3
        if !cancelled, let target = neighborID, passed || flicked {
            slide(to: target, model: model, duration: Self.slideDuration(remaining: 1 - abs(offset) / max(1, width)))
        } else {
            snapBack()
        }
    }

    private func slide(to target: String, model: AppModel, duration: Double = SpacePager.clickDuration) {
        if anchorID == nil {
            let current = currentID(model: model)
            withoutAnimation { anchorID = current }
        }
        pendingTarget = target
        generation += 1
        let sliding = generation
        withAnimation(Self.slide(duration: duration)) {
            offset = -neighborSide * width
            leadingID = target
        }
        after(duration * 0.78, generation: sliding) {
            guard self.pendingTarget == target, target != Self.draftID else { return }
            self.withoutAnimation { model.destination = .project(target) }
        }
        after(duration + 0.02, generation: sliding) {
            self.finishPending(model: model)
        }
    }

    private func snapBack() {
        generation += 1
        let settling = generation
        let duration = Self.slideDuration(remaining: abs(offset) / max(1, width))
        withAnimation(Self.slide(duration: duration)) {
            offset = 0
            leadingID = nil
        }
        after(duration + 0.02, generation: settling) {
            self.withoutAnimation { self.setNeighbor(nil, side: self.neighborSide) }
        }
    }

    func finishPending(model: AppModel) {
        guard let target = pendingTarget else { return }
        pendingTarget = nil
        generation += 1
        withoutAnimation {
            model.landPager(on: target)
            anchorID = nil
            offset = 0
            setNeighbor(nil, side: neighborSide)
            leadingID = nil
        }
    }

    private func updateLeading() {
        let leading = progress > 0.5 ? neighborID : nil
        if leading != leadingID { leadingID = leading }
    }

    private func setNeighbor(_ id: String?, side: CGFloat) {
        if neighborID != id { neighborID = id }
        if neighborSide != side { neighborSide = side }
    }

    private func after(_ seconds: Double, generation expected: Int, _ action: @escaping () -> Void) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.generation == expected else { return }
            action()
        }
    }

    private func withoutAnimation(_ changes: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, changes)
    }
}

struct SwipeCatcher: NSViewRepresentable {
    let handle: (NSEvent, Bool) -> Bool

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.handle = handle
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.handle = handle
    }

    static func dismantleNSView(_ view: CatcherView, coordinator: ()) {
        view.stopMonitoring()
    }

    final class CatcherView: NSView {
        var handle: ((NSEvent, Bool) -> Bool)?
        private var monitor: Any?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, let window = self.window, event.window === window else { return event }
                let inside = self.bounds.contains(self.convert(event.locationInWindow, from: nil))
                return self.handle?(event, inside) == true ? nil : event
            }
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
