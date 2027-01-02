import AVFoundation
import MediaPlayer
import SwiftUI

/// Sounds for sleeping. They keep on with the screen locked, until stopped or until the time set runs out.
@MainActor @Observable
final class Sounds {
    static let shared = Sounds()
    private(set) var playing = false
    /// When it goes quiet by itself.
    private(set) var ends: Date?
    var sound = Sound(rawValue: UserDefaults.standard.string(forKey: "sound") ?? "") ?? .white {
        didSet { UserDefaults.standard.set(sound.rawValue, forKey: "sound"); maker.want = place; if playing { show() } }
    }
    /// How many minutes it plays for; 0 is until it is stopped.
    var minutes = UserDefaults.standard.object(forKey: "sound.minutes") as? Int ?? 30 {
        didSet { UserDefaults.standard.set(minutes, forKey: "sound.minutes"); if playing { count() } }
    }

    private let maker = NoiseMaker()
    private var player: Player?
    private var clock: Task<Void, Never>?
    private var closing: Task<Void, Never>?
    private var place: Int { Sound.allCases.firstIndex(of: sound)! }

    private init() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { _ in Task { @MainActor in Sounds.shared.play() }; return .success }
        c.pauseCommand.addTarget { _ in Task { @MainActor in Sounds.shared.stop() }; return .success }
        c.togglePlayPauseCommand.addTarget { _ in Task { @MainActor in Sounds.shared.playing ? Sounds.shared.stop() : Sounds.shared.play() }; return .success }
    }

    func play() {
        closing?.cancel()
        closing = nil
        maker.want = place
        maker.ease = 1.5
        maker.loud = 1
        if player?.playing == false { player?.stop(); player = nil }
        if player == nil {
            let maker = maker
            player = Player(.playback) { out, n, rate in for i in 0..<n { (out.0[i], out.1[i]) = maker.next(Float(rate)) } }
        }
        playing = player?.playing == true
        guard playing else { player?.stop(); player = nil; clock?.cancel(); ends = nil; return }
        count()
        show()
    }

    /// Fades out, then lets other apps' sound back.
    func stop() {
        clock?.cancel()
        clock = nil
        ends = nil
        playing = false
        maker.ease = 0.8
        maker.loud = 0
        show()
        closing = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            player?.stop()
            player = nil
        }
    }

    private func count() {
        clock?.cancel()
        ends = nil
        // the time may be changed while the last half minute fades
        maker.ease = 1.5
        maker.loud = 1
        guard minutes > 0 else { return }
        let end = Date.now.addingTimeInterval(Double(minutes) * 60)
        ends = end
        clock = Task {
            // the last half minute fades
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow - 30))
            if Task.isCancelled { return }
            maker.ease = 30
            maker.loud = 0
            try? await Task.sleep(for: .seconds(30))
            if !Task.isCancelled { stop() }
        }
    }

    /// What the Lock Screen says.
    private func show() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: sound.rawValue, MPMediaItemPropertyArtist: Tool.sounds.title, MPNowPlayingInfoPropertyIsLiveStream: true, MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0]
    }
}

struct SoundsView: View {
    @State private var sounds = Sounds.shared
    private let ink = PageLook.glow.words.color, glow = PageLook.glow.accent.color

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                GeometryReader { g in LookArt(look: .glow, wide: g.size.width, about: 0.6) }.aspectRatio(1 / PageLook.glow.height(0.6), contentMode: .fit)
                VStack(spacing: 10) {
                    ForEach(Sound.allCases) { s in
                        Button { sounds.sound = s } label: {
                            HStack { Text(s.rawValue).font(.display(.headline, weight: .semibold)); Spacer(); if sounds.sound == s { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(glow) } }
                                .padding(.horizontal, 18).padding(.vertical, 14)
                                .background(ink.opacity(sounds.sound == s ? 0.14 : 0.06), in: .rect(cornerRadius: 14))
                                .contentShape(.rect)
                        }
                        .buttonStyle(Pressable())
                        .accessibilityAddTraits(sounds.sound == s ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 14) {
                Menu {
                    Picker("Stop after", selection: $sounds.minutes) { ForEach([15, 30, 60, 120, 0], id: \.self) { Text(long($0)).tag($0) } }
                } label: {
                    Label { if let e = sounds.ends { Text("Stops at \(e.formatted(date: .omitted, time: .shortened))") } else { Text(sounds.minutes == 0 ? "Plays until you stop it" : "Stops after \(long(sounds.minutes))") } } icon: { Image(systemName: "moon.zzz") }.font(.app(.callout))
                }
                .tint(ink)
                Button { sounds.playing ? sounds.stop() : sounds.play() } label: { Label(sounds.playing ? "Stop" : "Play", systemImage: sounds.playing ? "stop.fill" : "play.fill").font(.app(.headline)).frame(minWidth: 180).padding(.vertical, 4) }
                    .buttonStyle(.glassProminent).tint(Theme.signature).controlSize(.large)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 14)
        }
        .foregroundStyle(ink)
        .background(PageLook.glow.ground.color)
        .toolbarColorScheme(.dark, for: .navigationBar)
        // a bar with its own scheme forgets the app's lettering
        .toolbar { ToolbarItem(placement: .principal) { Text(Tool.sounds.title).font(.display(.headline, weight: .semibold)).foregroundStyle(ink) } }
        .environment(\.colorScheme, .dark)
    }

    private func long(_ m: Int) -> String { switch m { case 0: "Until I stop it"; case 60: "1 hour"; case 120: "2 hours"; default: "\(m) minutes" } }
}
