import Foundation

@MainActor private final class LifetimeLatch {
    private var continuation: CheckedContinuation<Void, Never>?
    private(set) var entered = false
    func wait() async {
        entered = true
        await withCheckedContinuation { continuation = $0 }
    }
    func release() { continuation?.resume(); continuation = nil }
}

@main
struct IOSAudioLifetimeSmoke {
    @MainActor
    static func main() async {
        await sceneTransitions()
        startupAndRestartNotifications()
        reentrantNotifications()
        await cancelledActivation()
        await ordinaryShutdown()
        await resetBeforeQueuedCleanup()
        await resetDuringFade()
        await resetDuringActivationStillFencesRestart()
        print("PASS: iOS startup loss, stale and nested notifications, inactivity, shutdown, media reset and activation ordering")
    }

    @MainActor
    private static func waitUntilEntered(_ latch: LifetimeLatch) async {
        for _ in 0..<10_000 where !latch.entered { await Task.yield() }
        precondition(latch.entered, "Shutdown never reached its controlled suspension")
    }

    @MainActor
    private static func sceneTransitions() async {
        let lifecycle = AudioLifecycle()
        let token = lifecycle.beginStart()
        // This is the production iOS policy applied to the unchanged shared
        // lifecycle: an engaged foreground session survives ordinary inactivity.
        let preserve = IOSAudioScenePolicy.preservesEngagedAudio(isBackground: false, engaged: true)
        precondition(!lifecycle.updateActivity(.inactive, runningCapture: preserve))
        precondition(lifecycle.generation == token)
        let waiting = Task { await lifecycle.waitForForeground(token: token) }
        for _ in 0..<10_000 where lifecycle.foregroundWaiterCount == 0 { await Task.yield() }
        precondition(lifecycle.foregroundWaiterCount == 1, "An inactive pending start must wait")
        _ = lifecycle.updateActivity(.active, runningCapture: preserve)
        let resumed = await waiting.value
        precondition(resumed)
        precondition(!lifecycle.updateActivity(.inactive, runningCapture: preserve))
        let backgroundPreserve = IOSAudioScenePolicy.preservesEngagedAudio(isBackground: true, engaged: true)
        precondition(lifecycle.updateActivity(.background, runningCapture: backgroundPreserve))
        _ = lifecycle.updateActivity(.active)
        let oldStart = await lifecycle.waitForForeground(token: token)
        precondition(!oldStart, "Background must cancel the old Start")
        precondition(!IOSAudioScenePolicy.preservesEngagedAudio(isBackground: false, engaged: false))
    }

    @MainActor
    private static func startupAndRestartNotifications() {
        let lifecycle = AudioLifecycle()
        let objects = IOSAudioObjectLifetime()
        let route = AudioRouteState(inputIDs: [], outputIDs: ["speaker"], sampleRate: 48000)
        let other = AudioRouteState(inputIDs: [], outputIDs: ["headphones"], sampleRate: 48000)
        var reasons: [IOSAudioSessionEvents.StopReason] = []
        func start() -> IOSAudioSessionEvents {
            _ = lifecycle.beginStart()
            return IOSAudioSessionEvents(lifecycle: lifecycle, objects: objects) { reason in
                lifecycle.cancelStart()
                reasons.append(reason)
            }
        }
        for loss in [AudioRouteEvent.lostDevice, .noSuitableRoute] {
            let pending = start()
            let token = lifecycle.generation
            lifecycle.beginPrompt(token: token)
            pending.routeChanged(.changed, previous: nil) { preconditionFailure("Read route during category change") }
            precondition(pending.isCurrent)
            pending.routeChanged(loss, previous: nil) { preconditionFailure("Missing route must cancel directly") }
            precondition(!pending.isCurrent && reasons == [.route])
            precondition(lifecycle.finishPermission(token: token, granted: true) == .cancelled)
            reasons.removeAll()

            let fresh = start()
            pending.routeChanged(loss, previous: route) { preconditionFailure("Stale route read") }
            pending.configurationChanged { preconditionFailure("Stale engine read") }
            pending.interruptionBegan()
            fresh.routeChanged(.changed, previous: route) { route }
            fresh.configurationChanged { false }
            precondition(fresh.isCurrent && reasons.isEmpty)
            fresh.routeChanged(.changed, previous: route) { other }
            precondition(reasons == [.route])
            reasons.removeAll()
        }
        start().configurationChanged { true }
        start().interruptionBegan()
        precondition(reasons == [.configuration, .interruption])
    }

    @MainActor
    private static func reentrantNotifications() {
        let lifecycle = AudioLifecycle()
        let objects = IOSAudioObjectLifetime()
        var stops = 0
        let events = IOSAudioSessionEvents(lifecycle: lifecycle, objects: objects) { _ in
            stops += 1
            lifecycle.cancelStart()
        }
        events.beginGraphChange()
        events.configurationChanged { preconditionFailure("Queried deliberately stopped engine") }
        precondition(events.isCurrent)
        events.routeChanged(.lostDevice, previous: nil) { nil }
        events.interruptionBegan()
        precondition(!events.isCurrent && stops == 0, "Teardown reentered a graph operation")
        events.endGraphChange()
        precondition(stops == 1)

        let superseded = IOSAudioSessionEvents(lifecycle: lifecycle, objects: objects) { _ in
            preconditionFailure("Deferred stop cancelled a newer session")
        }
        superseded.beginGraphChange()
        superseded.interruptionBegan()
        _ = lifecycle.beginStart()
        superseded.endGraphChange()

        let nested = IOSAudioSessionEvents(lifecycle: lifecycle, objects: objects) { reason in
            precondition(reason == .interruption)
            stops += 1
            lifecycle.cancelStart()
        }
        nested.configurationChanged {
            nested.interruptionBegan()
            precondition(stops == 1, "Stopped while querying the engine")
            return true
        }
        precondition(stops == 2, "Nested events must cause exactly one stop")

        let reset = IOSAudioSessionEvents(lifecycle: lifecycle, objects: objects) { _ in
            preconditionFailure("Media reset supersedes deferred graph cleanup")
        }
        reset.beginGraphChange()
        reset.interruptionBegan()
        objects.invalidate()
        reset.endGraphChange()
        reset.configurationChanged { preconditionFailure("Queried orphaned engine") }
        precondition(!reset.isCurrent)
    }

    @MainActor
    private static func cancelledActivation() async {
        let lifecycle = AudioLifecycle(), objects = IOSAudioObjectLifetime()
        let latch = LifetimeLatch()
        var order: [String] = []
        let events = IOSAudioSessionEvents(lifecycle: lifecycle, objects: objects) { _ in
            lifecycle.cancelStart()
            lifecycle.enqueueShutdown {
                await objects.finishShutdown(wasActive: false, isRunning: { false }, isQuiet: { true },
                    stop: {}, awaitActivation: {
                        await latch.wait()
                        order.append("late activation")
                        return true
                    }, deactivate: { order.append("deactivate") })
            }
        }
        events.routeChanged(.noSuitableRoute, previous: nil) { nil }
        await waitUntilEntered(latch)
        let next = lifecycle.beginStart()
        let restart = Task { @MainActor in
            await lifecycle.waitForShutdown()
            precondition(next == lifecycle.generation)
            order.append("explicit restart")
        }
        events.interruptionBegan()
        latch.release()
        await restart.value
        precondition(order == ["late activation", "deactivate", "explicit restart"])
    }

    @MainActor
    private static func ordinaryShutdown() async {
        let objects = IOSAudioObjectLifetime()
        var events: [String] = []
        await objects.finishShutdown(wasActive: true,
            isRunning: { events.append("running"); return true },
            isQuiet: { events.append("quiet"); return true },
            stop: { events.append("stop") },
            awaitActivation: { events.append("activation fence"); return false },
            deactivate: { events.append("deactivate") })
        precondition(events == ["running", "quiet", "stop", "activation fence", "deactivate"])
    }

    @MainActor
    private static func resetBeforeQueuedCleanup() async {
        let objects = IOSAudioObjectLifetime()
        objects.invalidate()
        var fenced = false
        // Real shutdown orchestration must not even query an invalid graph.
        await objects.finishShutdown(wasActive: true,
            isRunning: { preconditionFailure("Queried orphaned engine") },
            isQuiet: { preconditionFailure("Queried orphaned renderer") },
            stop: { preconditionFailure("Stopped orphaned engine") },
            awaitActivation: { fenced = true; return true },
            deactivate: { preconditionFailure("Deactivated reset session") })
        precondition(fenced, "Invalidation must not discard the in-flight activation fence")
    }

    @MainActor
    private static func resetDuringFade() async {
        let objects = IOSAudioObjectLifetime(), fade = LifetimeLatch()
        var graphInvalid = false
        var events: [String] = []
        let shutdown = Task { @MainActor in
            await objects.finishShutdown(wasActive: true,
                isRunning: { precondition(!graphInvalid); events.append("running"); return true },
                isQuiet: { precondition(!graphInvalid); events.append("quiet"); return false },
                stop: { precondition(!graphInvalid); events.append("stop") },
                awaitActivation: { events.append("activation fence"); return false },
                deactivate: { preconditionFailure("Deactivated after reset during fade") },
                waitForFade: { await fade.wait() })
        }
        await waitUntilEntered(fade)
        objects.invalidate()
        graphInvalid = true
        fade.release()
        await shutdown.value
        precondition(events == ["running", "quiet", "activation fence"], "Old fade touched invalid objects")
    }

    @MainActor
    private static func resetDuringActivationStillFencesRestart() async {
        let lifecycle = AudioLifecycle()
        let oldObjects = IOSAudioObjectLifetime(), activation = LifetimeLatch()
        var events: [String] = []
        lifecycle.enqueueShutdown {
            await oldObjects.finishShutdown(wasActive: false,
                isRunning: { false }, isQuiet: { true },
                stop: { events.append("old stop") },
                awaitActivation: {
                    events.append("old activation began")
                    await activation.wait()
                    events.append("old activation completed")
                    return true
                },
                deactivate: { preconditionFailure("Old cleanup deactivated the new service lifetime") })
        }
        await waitUntilEntered(activation)
        oldObjects.invalidate()
        let freshObjects = IOSAudioObjectLifetime()
        let restart = Task { @MainActor in
            await lifecycle.waitForShutdown()
            freshObjects.performIfValid { events.append("fresh activation") }
        }
        await Task.yield()
        precondition(!events.contains("fresh activation"), "Restart bypassed old in-flight system call")
        activation.release()
        await restart.value
        precondition(events == ["old stop", "old activation began", "old activation completed", "fresh activation"])
        precondition(!oldObjects.isValid && freshObjects.isValid, "Reset revived the old object lifetime")
    }
}
