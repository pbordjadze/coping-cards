import Foundation

/// Sounds to fall asleep to, made a sample at a time and never repeating.
enum Sound: String, CaseIterable, Identifiable {
    case white = "White noise", pink = "Soft noise", brown = "Deep noise", rain = "Rain", waves = "Waves"
    var id: String { rawValue }
}

/// Makes the samples, on the audio thread: it allocates nothing and waits for nothing. The screen sets only `want` and
/// `loud`, and every change is eased in.
final class NoiseMaker: @unchecked Sendable {
    /// Which of `Sound.allCases`.
    var want = 0
    /// 0 silent, 1 full.
    var loud: Float = 0
    /// How long a change of `loud` takes, in seconds.
    var ease: Float = 1.5

    private var volume: Float = 0, mix: (Float, Float, Float, Float, Float) = (0, 0, 0, 0, 0)
    private var left = Ear(seed: 0x9E37_79B9), right = Ear(seed: 0x7F4A_7C15)
    private var t: Double = 0

    /// One ear's noise; the two differ, so the sound is wide.
    private struct Ear {
        var seed: UInt32
        var a: Float = 0, b: Float = 0, c: Float = 0, brown: Float = 0, soft: Float = 0, low: Float = 0, hiss: Float = 0
        var drop: Float = 0, ring: Float = 0, turn: Float = 0, step: Float = 0
        init(seed: UInt32) { self.seed = seed }

        mutating func white() -> Float {
            seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
            return Float(Int32(bitPattern: seed)) / 2_147_483_648
        }

        /// The five sounds now. `swell` is where the wave is, 0 to 1.
        mutating func next(_ swell: Float, _ rate: Float) -> (Float, Float, Float, Float, Float) {
            let w = white()
            // pink: three leaks at different speeds (Paul Kellet's filter)
            a = 0.99765 * a + w * 0.0990460
            b = 0.96300 * b + w * 0.2965164
            c = 0.57000 * c + w * 1.0526913
            let pink = (a + b + c + w * 0.1848) * 0.11
            brown = (brown + 0.02 * w) / 1.02
            soft += 0.55 * (w - soft)
            // rain: a hiss without its low rumble, and single drops, each a short falling ring
            low += 0.06 * (pink - low)
            if white() > 1 - 60 / rate { drop = 0.05 + 0.13 * abs(white()); step = (1400 + 2600 * abs(white())) * 2 * .pi / rate; turn = 0 }
            drop *= 1 - 260 / rate
            turn += step
            // a wave: deep as it gathers, brighter as it breaks
            hiss += (0.03 + 0.35 * swell) * (w - hiss)
            return (soft * 0.24, pink * 0.95, brown * 2.3, (pink - low) * 0.85 + drop * sin(turn), brown * (0.5 + 1.1 * swell) + hiss * 0.34 * swell * swell)
        }
    }

    func next(_ rate: Float) -> (Float, Float) {
        // two swells of different lengths, so no two waves are alike
        t += 1 / Double(rate)
        let s = Float(0.5 - 0.5 * cos(t * 2 * .pi / 9.3)), u = Float(0.5 - 0.5 * cos(t * 2 * .pi / 14.9))
        let swell = s * s * (0.55 + 0.45 * u) + 0.04
        let slow = 1 / (0.8 * rate), step = 1 / (max(0.05, ease) * rate)
        volume += max(-step, min(step, loud - volume))
        func toward(_ x: inout Float, _ on: Bool) { x += max(-slow, min(slow, (on ? 1 : 0) - x)) }
        toward(&mix.0, want == 0); toward(&mix.1, want == 1); toward(&mix.2, want == 2); toward(&mix.3, want == 3); toward(&mix.4, want == 4)
        let l = left.next(swell, rate), r = right.next(swell, rate)
        func sum(_ e: (Float, Float, Float, Float, Float)) -> Float {
            max(-0.95, min(0.95, (e.0 * mix.0 + e.1 * mix.1 + e.2 * mix.2 + e.3 * mix.3 + e.4 * mix.4) * volume))
        }
        return (sum(l), sum(r))
    }
}
