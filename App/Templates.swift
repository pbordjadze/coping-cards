import Foundation

/// Starting points, written for this app and meant to be changed. No safety plan: the standard one's authors
/// ask for written permission before it goes in an app, or its wording changes. Add none that resembles it.
enum Template: String, CaseIterable, Identifiable {
    case copingCard, senses, week, session, breathing, thoughts, control, checkIn, loop, circles, both, gauge, sleepTips, windDown, sleepWeek, awake
    var id: String { rawValue }

    /// The pack these make up, by name.
    static let pack = "Template"
    /// Each one made once, so its picture is drawn once.
    static let pages: [Handout] = allCases.map { t in
        var h = t.handout
        h.material = t.material
        h.id = t.steady(nil)
        return h
    }

    /// The same ones in each look.
    static let dressed: [PageLook: [Handout]] = Dictionary(uniqueKeysWithValues: PageLook.allCases.map { l in
        (l, allCases.map { t in
            var h = pages[allCases.firstIndex(of: t)!].wearing(l)
            h.id = t.steady(l)
            return h
        })
    })
    static func pages(in look: PageLook?) -> [Handout] { look.flatMap { dressed[$0] } ?? pages }
    static func find(_ id: UUID) -> Handout? { pages.first { $0.id == id } ?? dressed.values.joined().first { $0.id == id } }

    func page(in look: PageLook?) -> Handout { Self.pages(in: look)[Self.allCases.firstIndex(of: self)!] }

    /// One of these to keep, as Create makes it.
    @MainActor var page: Handout { Self.pages[Self.allCases.firstIndex(of: self)!].copied() }

    /// The same id on every phone and at every launch, so a template can be a favorite. The numbers never change;
    /// a new template takes the next one.
    private func steady(_ look: PageLook?) -> UUID {
        let n: UInt8 = switch self { case .copingCard: 1; case .senses: 2; case .week: 3; case .session: 4; case .breathing: 5; case .thoughts: 6; case .control: 7; case .checkIn: 8; case .loop: 9; case .circles: 10; case .both: 11; case .gauge: 12; case .sleepTips: 13; case .windDown: 14; case .sleepWeek: 15; case .awake: 16 }
        return UUID(uuid: (0x7E, 0x3A, 0x11, 0x5C, 0x20, 0x4B, 0x4D, 0x90, 0x8F, 0x61, 0, 0, 0, 0, look?.number ?? 0, n))
    }

    private var material: Genre {
        switch self {
        case .copingCard, .awake: .cards
        case .thoughts, .control, .loop, .circles, .both: .worksheets
        case .week, .checkIn, .gauge, .sleepWeek: .checkIns
        case .windDown: .worksheets
        case .senses, .breathing, .session, .sleepTips: .reading
        }
    }

    var handout: Handout {
        switch self {
        case .session: Handout(title: "After today", blocks: [
            head("What we talked about"), ask("A few sentences"),
            head("To try before next time"), checks("", "", ""),
            head("Worth remembering"), ask("One thing to hold on to"),
        ])
        case .copingCard: Handout(title: "Coping card", blocks: [
            lines("When this happens", 2), lines("I can remind myself", 2),
            head("I can try"), checks("", "", ""),
            lines("I can reach out to", 1),
        ])
        case .senses: Handout(title: "Come back to right now", blocks: [
            bullets("5 things I can see", "4 things I can touch", "3 things I can hear", "2 things I can smell", "1 thing I can taste"),
            words("I am here, and this will pass."),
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
            lines("A more balanced way to see it", 2),
            scale("How strongly do I believe the first thought now?", "Not at all", "Completely"),
        ])
        case .control: Handout(title: "What I can control", blocks: [
            lines("What's worrying me", 2),
            table(["I can change", "I can't change"], 5),
            lines("One small thing I can do today", 2),
        ])
        case .checkIn: Handout(title: "How am I doing?", blocks: [
            scale("My mood", "Very low", "Very good"), scale("My worry", "None", "The most ever"), scale("My energy", "Empty", "Full"),
            lines("Something that helped", 2), lines("Something that was hard", 2), lines("What I need next", 2),
        ])
        case .loop: Handout(title: "How it goes around", blocks: [
            lines("What happened", 1),
            .diagram(.cycle, ["What I think", "What I feel", "What I do"]),
            words("Each one leads to the next. A small change in one changes the others."),
            lines("One small thing I could change", 2),
        ])
        case .circles: Handout(title: "Where my worry sits", blocks: [
            words("Write each worry in the circle where it belongs."),
            .diagram(.rings, ["Mine to change", "I can have a say", "Out of my hands"]),
            lines("Something in the middle I can do this week", 2),
        ])
        case .both: Handout(title: "Two things can be true", blocks: [
            words("Put one on each side. In the middle, write what holds for both."),
            .diagram(.venn, ["One thing", "Another thing"]),
            lines("What I notice when I look at both", 2),
        ])
        case .gauge: Handout(title: "How strong is it?", blocks: [
            lines("The feeling", 1),
            .diagram(.gauge, ["Too much", "Strong", "There", "Calm"]),
            lines("What helps when it's near the top", 2),
        ])
        // the habits health services commonly suggest (NHLBI's insomnia page; leaving the bed after about 20 minutes is AASM's), in our words
        case .sleepTips: Handout(title: "Sleeping better", blocks: [
            head("By day"), bullets("Get up at about the same time every day, weekends too", "Move your body, but not in the last hours before bed", "If you nap, keep it short and early"),
            head("In the evening"), bullets("Leave out caffeine, nicotine and alcohol near bedtime", "Eat earlier, and drink less as the evening goes on", "Dim the lights and put screens away"),
            head("In bed"), bullets("Keep the room dark, quiet and cool", "Keep the bed for sleep", "Still awake after about 20 minutes? Get up, do something calm in low light, and go back when you're sleepy"),
            words("Pick one to try this week. If sleep stays hard for weeks, talk with a doctor."),
        ])
        case .windDown: Handout(title: "My wind-down", blocks: [
            lines("I want to be in bed by", 1),
            head("An hour before"), checks("Lights low", "Phone away from the bed", ""),
            head("Half an hour before"), checks("Wash up", "Something quiet that I like", ""),
            head("In bed"), checks("Ten slow breaths", ""),
            lines("Something good from today", 2),
        ])
        case .sleepWeek: Handout(title: "My week of sleep", blocks: [
            Block(kind: .table, items: ["Day", "To bed", "Up", "Times awake", "Rested, 0 to 10"], names: Calendar.current.shortWeekdaySymbols, rows: 7),
            words("Fill it in each morning. A good guess is enough, so there's no need to watch the clock."),
            lines("What seemed to help", 2), lines("What got in the way", 2),
        ])
        case .awake: Handout(title: "Awake at night", blocks: [
            words("Nothing needs solving right now."),
            bullets("Let the clock be", "Breathe out slowly, ten times", "Still awake? Get up, keep the lights low, go back when sleepy"),
            lines("It can wait until morning", 1),
        ])
        case .week: Handout(title: "My week", blocks: [
            lines("This week I want more of", 1),
            Block(kind: .table, items: ["Day", "What I'll do, and when", "Mood before", "Mood after"], names: Calendar.current.shortWeekdaySymbols, rows: 7),
            words("Mood goes from 0, very low, to 10, very good."),
            lines("What I noticed", 2),
        ])
        }
    }

    private func head(_ s: String) -> Block { Block(kind: .heading, text: s) }
    private func words(_ s: String) -> Block { Block(kind: .words, text: s) }
    private func ask(_ s: String) -> Block { Block(kind: .words, hint: s) }
    private func bullets(_ s: String...) -> Block { Block(kind: .bullets, items: s) }
    private func checks(_ s: String...) -> Block { Block(kind: .checks, items: s) }
    private func lines(_ s: String, _ n: Int) -> Block { Block(kind: .lines, text: s, rows: n) }
    private func scale(_ s: String, _ a: String, _ b: String) -> Block { Block(kind: .scale, text: s, items: [a, b]) }
    private func table(_ s: [String], _ n: Int) -> Block { Block(kind: .table, items: s, rows: n) }
}
