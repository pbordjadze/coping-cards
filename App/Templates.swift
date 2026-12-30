import Foundation

/// Starting points, written plainly and meant to be changed.
enum Template: String, CaseIterable, Identifiable {
    case session, senses, breathing, thoughts, control, hardDay, checkIn, week
    var id: String { rawValue }

    static let toRead: [Template] = [.session, .senses, .breathing]
    static let toWrite: [Template] = [.thoughts, .control, .hardDay, .checkIn, .week]

    var handout: Handout {
        switch self {
        case .session: Handout(title: "After today", blocks: [
            head("What we talked about"), words("Write a few sentences here."),
            head("To try before next time"), checks("", "", ""),
            head("Worth remembering"), words("One thing to hold on to."),
        ])
        case .senses: Handout(title: "Five senses", blocks: [
            words("When everything feels like too much, come back to where you are. Go slowly. There is no wrong answer."),
            head("Notice"),
            bullets("5 things you can see", "4 things you can feel", "3 things you can hear", "2 things you can smell", "1 thing you can taste"),
            words("Then take one slow breath, and look around again."),
        ])
        case .breathing: Handout(title: "Box breathing", blocks: [
            words("Four even counts, like the four sides of a box."),
            bullets("Breathe in for 4", "Hold for 4", "Breathe out for 4", "Hold for 4"),
            words("Go around four times. If holding is uncomfortable, leave the holds out and just breathe slowly."),
        ])
        case .thoughts: Handout(title: "Thought record", blocks: [
            words("Catch one thought, and look at it from a few sides."),
            lines("What happened?", 2), lines("What went through my mind?", 2),
            scale("How strongly did I believe it?", "Not at all", "Completely"),
            lines("What supports it?", 2), lines("What doesn't?", 2),
            lines("A more balanced way to see it", 3),
            scale("How strongly do I believe the first thought now?", "Not at all", "Completely"),
        ])
        case .control: Handout(title: "What I can control", blocks: [
            lines("What's worrying me", 2),
            table(["I can change", "I can't change"], 5),
            lines("One small thing I can do today", 2),
        ])
        case .hardDay: Handout(title: "My plan for hard days", blocks: [
            lines("Signs that it's getting hard", 3), lines("Things that help, on my own", 3),
            lines("Places and people that take my mind off it", 3),
            table(["Who I can call", "Their number"], 3), lines("In an emergency", 2),
        ])
        case .checkIn: Handout(title: "How am I doing?", blocks: [
            scale("My mood", "Very low", "Very good"), scale("My worry", "None", "The most ever"), scale("My energy", "Empty", "Full"),
            lines("Something that helped", 2), lines("Something that was hard", 2), lines("What I need next", 2),
        ])
        case .week: Handout(title: "Small steps this week", blocks: [
            words("Pick things small enough to do on a low day."),
            table(["Day", "One small thing", "How it felt"], 7),
        ])
        }
    }

    private func head(_ s: String) -> Block { Block(kind: .heading, text: s) }
    private func words(_ s: String) -> Block { Block(kind: .words, text: s) }
    private func bullets(_ s: String...) -> Block { Block(kind: .bullets, items: s) }
    private func checks(_ s: String...) -> Block { Block(kind: .checks, items: s) }
    private func lines(_ s: String, _ n: Int) -> Block { Block(kind: .lines, text: s, rows: n) }
    private func scale(_ s: String, _ a: String, _ b: String) -> Block { Block(kind: .scale, text: s, items: [a, b]) }
    private func table(_ s: [String], _ n: Int) -> Block { Block(kind: .table, items: s, rows: n) }
}
