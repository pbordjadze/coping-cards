import SwiftUI

extension Meditation {
    /// Every one the app comes with, in order.
    static let all: [Meditation] = (Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
        .compactMap { try? JSONDecoder().decode(Meditation.self, from: Data(contentsOf: $0)) }.sorted { $0.order < $1.order }
}

/// Leads a meditation a line at a time: shows it, lets its hand move the toy or fill the painting, and leaves the quiet after it.
@MainActor @Observable final class Guide {
    enum State { case ready, leading, free }
    var state = State.ready
    private(set) var place = 0
    private(set) var line: Meditation.Line?
    /// Under a line that paints: in, or out.
    private(set) var breath: String?
    var paused = false { didSet { if paused != oldValue { turned() } } }

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private weak var play: ToyScreen.Play?

    func begin(_ m: Meditation, at first: Int = 0, with play: ToyScreen.Play) {
        stop()
        self.play = play
        paused = false
        state = .leading
        play.painting?.begin(led: true)
        UIApplication.shared.isIdleTimerDisabled = true
        task = Task { [weak self] in
            for i in m.lines.indices.dropFirst(first) {
                // a person who has painted it all has no more numbers to hear about
                if m.lines[i].paint != nil, self?.play?.painting?.isComplete == true { continue }
                guard await self?.lead(m.lines[i], i) == true else { return }
            }
            self?.stop()
            self?.play?.painting?.finish()
            self?.state = .free
        }
    }

    /// One line from first word to last of its quiet. False when it was stopped.
    private func lead(_ l: Meditation.Line, _ i: Int) async -> Bool {
        line = l
        breath = l.paint?.breath(at: 0)
        place = i
        if UIAccessibility.isVoiceOverRunning {
            // VoiceOver reads it, once it has said what the button did
            try? await Task.sleep(for: .seconds(1))
            while paused, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(80)) }
            if Task.isCancelled { return false }
            var words = AttributedString(l.say)
            words.accessibilitySpeechAnnouncementPriority = .high
            AccessibilityNotification.Announcement(words).post()
        }
        if let h = l.hand { play?.view?.guide(h) }
        if let p = l.paint { play?.painting?.lead(p.number) }
        var moments = l.paint?.moments ?? []
        let clock = ContinuousClock()
        var last = clock.now, t = 0.0, end = l.about
        while true {
            try? await Task.sleep(for: .milliseconds(80))
            if Task.isCancelled { return false }
            let now = clock.now, d = last.duration(to: now) / .seconds(1)
            last = now
            if paused { continue }
            t += d
            let b = l.paint?.breath(at: t)
            if b != breath { breath = b }
            while let m = moments.first, t >= m { moments.removeFirst(); play?.painting?.leadOn() }
            if l.paint != nil, play?.painting?.isComplete == true { end = min(end, t + 4) }
            if t >= end { return true }
        }
    }

    private func turned() {
        play?.view?.wait(paused, leading: state == .leading)
        UIApplication.shared.isIdleTimerDisabled = state == .leading && !paused
    }

    func stop() {
        task?.cancel()
        task = nil
        play?.view?.letGo()
        UIApplication.shared.isIdleTimerDisabled = false
    }
}
