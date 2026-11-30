import Foundation
import Observation

enum AnimationFrameRate: Int {
    case hz2 = 2
    case hz12 = 12
    case hz24 = 24
    case hz30 = 30

    static let telemetry = Self.hz24
    static let spinner = Self.hz30

    var interval: TimeInterval { 1.0 / Double(rawValue) }

    static func mascot(for mood: MascotMood, isActiveSurface: Bool) -> Self {
        switch mood {
        case .celebrating, .poked, .dizzy:
            return .hz30
        case .working, .error, .needsInput:
            return isActiveSurface ? .hz30 : .hz24
        case .waitingUnread:
            return isActiveSurface ? .hz24 : .hz12
        case .sleeping:
            return isActiveSurface ? .hz12 : .hz2
        }
    }
}

struct BoardAnimationCadence {
    let mascot: AnimationFrameRate
    let pulseBars: AnimationFrameRate?
    let spinner: AnimationFrameRate?

    init(mood: MascotMood, isExpanded: Bool, runningCount: Int, needsInputCount: Int) {
        mascot = .mascot(for: mood, isActiveSurface: isExpanded)
        // The collapsed reply badge replaces the pulse bars when input is pending.
        let showsPulseBars = isExpanded ? runningCount + needsInputCount > 0 : runningCount > 0 && needsInputCount == 0
        pulseBars = showsPulseBars ? .telemetry : nil
        spinner = isExpanded && runningCount > 0 ? .spinner : nil
    }

    var rates: Set<AnimationFrameRate> {
        Set([mascot, pulseBars, spinner].compactMap { $0 })
    }
}

struct NotchAnimationVisibility {
    var isShown = false
    var isUnoccluded = false
    var isScreenAwake = true
    var isSessionActive = true
    var isScreenLocked = false

    var allowsAnimation: Bool {
        isShown && isUnoccluded && isScreenAwake && isSessionActive && !isScreenLocked
    }
}

/// Rates share an epoch so coincident deadlines are delivered by the same timer firing.
struct AnimationFrameSchedule {
    private var frames: [(rate: AnimationFrameRate, nextIndex: Int)]

    init(rates: Set<AnimationFrameRate>) {
        frames = rates.map { ($0, 1) }
    }

    mutating func advance(to elapsed: TimeInterval, onFrame: (AnimationFrameRate) -> Void) -> TimeInterval {
        var nextDeadline = TimeInterval.infinity
        for index in frames.indices {
            let rate = frames[index].rate
            // Allow for rounding when converting between uptime and Foundation's fireDate.
            let lastDue = Int((elapsed + 0.000_1) * Double(rate.rawValue))
            if lastDue >= frames[index].nextIndex {
                frames[index].nextIndex = lastDue + 1
                onFrame(rate)
            }
            nextDeadline = min(nextDeadline, Double(frames[index].nextIndex) * rate.interval)
        }
        return nextDeadline
    }
}

/// A run-loop timer bypasses SwiftUI's display-link timeline scheduling.
/// Canvases on the same surface observe only the timestamp for their own rate.
@MainActor
@Observable
final class AnimationFrameClock {
    private var timeAt2Hz = Date.timeIntervalSinceReferenceDate
    private var timeAt12Hz = Date.timeIntervalSinceReferenceDate
    private var timeAt24Hz = Date.timeIntervalSinceReferenceDate
    private var timeAt30Hz = Date.timeIntervalSinceReferenceDate
    private(set) var isRunning = false

    @ObservationIgnored private(set) var timer: Timer?
    @ObservationIgnored private var activeRates: Set<AnimationFrameRate> = []
    @ObservationIgnored private var mixedSchedule: AnimationFrameSchedule?
    @ObservationIgnored private var startUptime: TimeInterval = 0

    deinit { timer?.invalidate() }

    func time(for rate: AnimationFrameRate) -> TimeInterval {
        switch rate {
        case .hz2: return timeAt2Hz
        case .hz12: return timeAt12Hz
        case .hz24: return timeAt24Hz
        case .hz30: return timeAt30Hz
        }
    }

    func update(rates: Set<AnimationFrameRate>) {
        guard rates != activeRates else { return }
        timer?.invalidate()
        timer = nil
        activeRates = rates

        let shouldRun = !rates.isEmpty
        if isRunning != shouldRun { isRunning = shouldRun }
        guard let interval = rates.map(\.interval).min() else {
            mixedSchedule = nil
            return
        }

        let now = Date.timeIntervalSinceReferenceDate
        for rate in rates { publish(now, for: rate) }

        mixedSchedule = rates.count > 1 ? AnimationFrameSchedule(rates: rates) : nil
        startUptime = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated { self?.tick(timer) }
        }
        timer.tolerance = mixedSchedule == nil ? interval * 0.10 : 0.001
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func tick(_ timer: Timer) {
        let now = Date.timeIntervalSinceReferenceDate
        if mixedSchedule == nil {
            if let rate = activeRates.first { publish(now, for: rate) }
            return
        }

        // Only mixed rates need a custom next fire date. A single rate uses the repeating timer directly.
        let elapsed = ProcessInfo.processInfo.systemUptime - startUptime
        if let nextDeadline = mixedSchedule?.advance(to: elapsed, onFrame: { publish(now, for: $0) }) {
            let remaining = startUptime + nextDeadline - ProcessInfo.processInfo.systemUptime
            timer.fireDate = Date(timeIntervalSinceNow: max(0, remaining))
        }
    }

    private func publish(_ time: TimeInterval, for rate: AnimationFrameRate) {
        switch rate {
        case .hz2: timeAt2Hz = time
        case .hz12: timeAt12Hz = time
        case .hz24: timeAt24Hz = time
        case .hz30: timeAt30Hz = time
        }
    }
}
