import AVFoundation
import SwiftUI

extension Meditation {
    /// Every one the app comes with, in order.
    static let all: [Meditation] = (Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
        .compactMap { try? JSONDecoder().decode(Meditation.self, from: Data(contentsOf: $0)) }.sorted { $0.order < $1.order }
}

/// Leads a meditation a line at a time: says it, lets its hand move the toy, and leaves the quiet after it.
@MainActor @Observable final class Guide {
    enum State { case ready, leading, free }
    var state = State.ready
    private(set) var place = 0
    private(set) var line: Meditation.Line?
    var paused = false { didSet { if paused != oldValue { turned() } } }
    /// Said as well as shown. It stays as it was left.
    var aloud = UserDefaults.standard.object(forKey: "guide.aloud") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(aloud, forKey: "guide.aloud")
            if !aloud { speaker.stopSpeaking(at: .immediate) }
            Player.speaks = aloud && state == .leading && !paused
        }
    }

    /// The one place the voice comes from, for now the iPhone's own: a recorded one would replace `say`.
    @ObservationIgnored private let speaker = AVSpeechSynthesizer()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private weak var play: ToyScreen.Play?

    func begin(_ m: Meditation, at first: Int = 0, with play: ToyScreen.Play) {
        stop()
        self.play = play
        paused = false
        state = .leading
        play.view?.quiet = true
        Player.speaks = aloud
        UIApplication.shared.isIdleTimerDisabled = true
        task = Task { [weak self] in
            for i in m.lines.indices.dropFirst(first) {
                guard await self?.lead(m.lines[i], i) == true else { return }
            }
            self?.stop()
            self?.state = .free
        }
    }

    /// One line from first word to last of its quiet. False when it was stopped.
    private func lead(_ l: Meditation.Line, _ i: Int) async -> Bool {
        line = l
        place = i
        if UIAccessibility.isVoiceOverRunning {
            // VoiceOver's voice alone, once it has said what the button did
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return false }
            var words = AttributedString(l.say)
            words.accessibilitySpeechAnnouncementPriority = .high
            AccessibilityNotification.Announcement(words).post()
        } else if aloud { say(l.say) }
        if let h = l.hand { play?.view?.guide(h) }
        let clock = ContinuousClock()
        var last = clock.now, t = 0.0, said = 0.0
        while true {
            try? await Task.sleep(for: .milliseconds(80))
            if Task.isCancelled { return false }
            let now = clock.now, d = last.duration(to: now) / .seconds(1)
            last = now
            if paused { continue }
            t += d
            // a voice that never says it is done doesn't hold the rest up
            if speaker.isSpeaking, t < l.reading * 3 + 5 { said = t; continue }
            let heard = aloud && said > 0 ? said : max(said, l.reading)
            if t >= max(heard + l.rest, l.lasts ?? 0) { return true }
        }
    }

    private func say(_ words: String) {
        let u = AVSpeechUtterance(string: words)
        u.voice = Self.voice
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.84
        u.pitchMultiplier = 0.96
        speaker.speak(u)
    }

    /// The best English voice on this iPhone, in the person's own accent where there is one.
    /// Looking through them takes a moment the first time, so it is done away from the screen, before it is needed.
    nonisolated static let voice: AVSpeechSynthesisVoice? = {
        let like = Locale.preferredLanguages.first { $0.hasPrefix("en") }.map { AVSpeechSynthesisVoice(language: $0)?.language ?? "en-US" } ?? "en-US"
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == like && $0.quality != .default && $0.voiceTraits.isDisjoint(with: [.isNoveltyVoice, .isPersonalVoice]) }
        return all.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: like)
    }()

    private func turned() {
        play?.view?.wait(paused)
        if paused { speaker.pauseSpeaking(at: .word) }
        // other apps' sound can come back meanwhile
        Player.speaks = aloud && state == .leading && !paused
        if !paused { speaker.continueSpeaking() }
        UIApplication.shared.isIdleTimerDisabled = state == .leading && !paused
    }

    func stop() {
        task?.cancel()
        task = nil
        speaker.stopSpeaking(at: .immediate)
        play?.view?.letGo()
        play?.view?.quiet = false
        Player.speaks = false
        UIApplication.shared.isIdleTimerDisabled = false
    }
}
