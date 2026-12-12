import Foundation
import Synchronization

/// Shared by the controller and host tests; inactive is still foreground on iOS.
enum IOSAudioScenePolicy {
    static func preservesEngagedAudio(isBackground: Bool, engaged: Bool) -> Bool {
        !isBackground && engaged
    }
}

/// One lease covers the audio objects made during one media-service lifetime.
/// Invalidation is immediate, including while an asynchronous fade or activation
/// is suspended. Already-begun system calls are allowed to finish; callers retain
/// their task as a fence before starting another session.
final class IOSAudioObjectLifetime: Sendable {
    private let valid = Atomic<Bool>(true)
    var isValid: Bool { valid.load(ordering: .acquiring) }
    func invalidate() { valid.store(false, ordering: .releasing) }

    /// A graph call can deliver a nested reset. Recheck before every subsequent
    /// call, including background session work that has not yet begun.
    @discardableResult
    func performIfValid<Value>(_ operation: () throws -> Value) rethrows -> Value? {
        guard isValid else { return nil }
        return try operation()
    }

    /// The production fade/cleanup sequence is also executable with host-test
    /// closures. The activation fence survives invalidation; orphaned graph and
    /// session operations do not. A dispatched deactivate must recheck this lease
    /// before beginning its system call, just as activation does.
    @MainActor
    func finishShutdown(wasActive: Bool,
                        isRunning: @MainActor () -> Bool,
                        isQuiet: @MainActor () -> Bool,
                        stop: @MainActor () -> Void,
                        awaitActivation: @MainActor () async -> Bool,
                        deactivate: @MainActor () async -> Void,
                        waitForFade: @MainActor () async -> Void = { try? await Task.sleep(for: .milliseconds(5)) }) async {
        let deadline = ContinuousClock.now + .milliseconds(250)
        while performIfValid({ isRunning() }) == true,
              performIfValid({ isQuiet() }) == false, ContinuousClock.now < deadline {
            await waitForFade()
        }
        performIfValid { stop() }
        // An already-begun system call cannot be cancelled. Always fence it.
        let didActivate = await awaitActivation()
        if isValid, wasActive || didActivate { await deactivate() }
    }
}

/// One set of main-queue observers per start. A callback already in delivery
/// keeps its original generation even if the observer is removed and replaced.
@MainActor
final class IOSAudioSessionEvents {
    enum StopReason { case interruption, route, configuration }

    private let lifecycle: AudioLifecycle
    private let token: Int
    private let objects: IOSAudioObjectLifetime
    private let stop: (StopReason) -> Void
    private var changingGraph = false
    private var pendingStop: (reason: StopReason, generation: Int)?
    private var readingRoute = false

    init(lifecycle: AudioLifecycle, objects: IOSAudioObjectLifetime, stop: @escaping (StopReason) -> Void) {
        self.lifecycle = lifecycle
        token = lifecycle.generation
        self.objects = objects
        self.stop = stop
    }

    var isCurrent: Bool { token == lifecycle.generation && objects.isValid }

    // The engine can post synchronously inside installTap, removeTap or start.
    // Cancel further graph operations now, but unwind the current call before
    // removing the tap or stopping the engine. A media reset owns its own cleanup.
    func beginGraphChange() { changingGraph = true }
    func endGraphChange() {
        changingGraph = false
        guard let pending = pendingStop else { return }
        pendingStop = nil
        if pending.generation == lifecycle.generation && objects.isValid {
            stop(pending.reason)
        }
    }

    private func requestStop(_ reason: StopReason) {
        guard isCurrent else { return }
        if changingGraph {
            lifecycle.cancelStart()
            pendingStop = (reason, lifecycle.generation)
        } else {
            stop(reason)
        }
    }

    func interruptionBegan() { requestStop(.interruption) }

    func configurationChanged(engineStopped: () -> Bool) {
        // Startup and deliberate tap replacement both use a stopped engine.
        guard isCurrent, !changingGraph else { return }
        beginGraphChange()
        defer { endGraphChange() }
        if engineStopped() { requestStop(.configuration) }
    }

    func routeChanged(_ event: AudioRouteEvent, previous: AudioRouteState?, current: () -> AudioRouteState?) {
        guard isCurrent else { return }
        if event == .lostDevice || event == .noSuitableRoute {
            requestStop(.route)
            return
        }
        // Category changes are expected until startup establishes a route.
        guard let previous, !readingRoute else { return }
        readingRoute = true
        defer { readingRoute = false }
        if let state = current(), AudioRoutePolicy.shouldStop(previous: previous, current: state, event: event) {
            requestStop(.route)
        }
    }
}
