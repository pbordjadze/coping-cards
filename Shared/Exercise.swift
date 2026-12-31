import Foundation

/// A thing to do a step at a time. The app does it with you; its widget holds one step, and a tap brings the next.
enum Exercise: String, CaseIterable, Codable, Identifiable {
    case box, senses
    var id: String { rawValue }

    /// `count` is how many seconds, or how many things.
    struct Step: Equatable { var count: Int; var words: String }

    var title: String { switch self { case .box: "Box breathing"; case .senses: "Five senses" } }

    var steps: [Step] {
        switch self {
        case .box: [Step(count: 4, words: "Breathe in"), Step(count: 4, words: "Hold"), Step(count: 4, words: "Breathe out"), Step(count: 4, words: "Hold")]
        case .senses: [Step(count: 5, words: "things you can see"), Step(count: 4, words: "things you can feel"), Step(count: 3, words: "things you can hear"), Step(count: 2, words: "things you can smell"), Step(count: 1, words: "thing you can taste")]
        }
    }
}

/// Where paced breathing is, some time after it began.
struct Breath: Equatable {
    /// Which side of the box, 0 to 3, starting with the breath in.
    var side: Int
    /// How far along that side, 0 to 1.
    var along: Double
    /// What is left of it, in whole seconds, as someone would count it down.
    var left: Int
    var rounds: Int

    init(after seconds: Double, side long: Int) {
        let t = max(0, seconds), l = Double(max(1, long)), n = Int(t / l), into = t - Double(n) * l
        side = n % 4
        along = into / l
        left = max(1, Int((l - into).rounded(.up)))
        rounds = n / 4
    }

    /// How full the lungs are, 0 to 1, easing at both ends.
    var full: Double {
        let e = along * along * (3 - 2 * along)
        return switch side { case 0: e; case 1: 1; case 2: 1 - e; default: 0 }
    }
}
