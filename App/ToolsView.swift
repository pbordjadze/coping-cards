import SwiftUI

/// Things to do in the moment, with the phone in hand. It asks for nothing of the rest of the app, so it can sit anywhere.
struct ToolsView: View {
    @Environment(Library.self) private var library
    @Namespace private var zoom
    @State private var path: [Exercise] = []
    @State private var adding = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18, alignment: .top)], spacing: 26) {
                        ForEach(Exercise.allCases) { e in
                            NavigationLink(value: e) { Tile(title: e.title, note: e.note) { picture(e) } }
                                .buttonStyle(Pressable())
                                .matchedTransitionSource(id: e, in: zoom)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
            .background(Theme.paper)
            .navigationTitle("Tools")
            .navigationDestination(for: Exercise.self) { e in
                Group { switch e { case .box: BreatheView(); case .senses: SensesView() } }
                    .navigationTitle(e.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.hidden, for: .tabBar)
                    .toolbar { ToolbarItem(placement: .primaryAction) { Button("Add as a widget", systemImage: "square.grid.2x2") { adding = true } } }
                    .sheet(isPresented: $adding) { StepsView(title: "Add the widget", steps: StepsView.widget("Exercise", "“\(e.title)”"), note: "Each tap on it shows the next step.") }
                    .navigationTransition(.zoom(sourceID: e, in: zoom))
            }
        }
        #if DEBUG
        .onChange(of: library.filled, initial: true) { if library.filled, let e = UserDefaults.standard.string(forKey: "show").flatMap(Exercise.init) { path = [e] } }
        #endif
    }

    @ViewBuilder private func picture(_ e: Exercise) -> some View {
        switch e {
        case .box:
            BreathBox(tape: 15).padding(34)
                .overlay { GeometryReader { g in Gem().frame(width: 28, height: 28).position(BreathBox.corner(1, in: g.size, inset: 34)) } }
        case .senses:
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                ForEach([5, 4, 3, 2, 1], id: \.self) { n in Text("\(n)").font(.system(size: 20 + CGFloat(n) * 6, weight: .bold, design: .serif)).foregroundStyle(Theme.accent) }
            }
        }
    }
}

/// Breathing around a box: a gem goes along each side in the same time.
struct BreatheView: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase
    @AppStorage("breath.side") private var side = 4
    @State private var began: Date?

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            TimelineView(.animation(minimumInterval: still ? 0.25 : nil, paused: began == nil)) { t in
                box(began.map { Breath(after: t.date.timeIntervalSince($0), side: side) })
            }
            .aspectRatio(1, contentMode: .fit)
            .padding(.horizontal, 34)
            Spacer(minLength: 0)
            VStack(spacing: 18) {
                Picker("Seconds a side", selection: $side) { ForEach(3...6, id: \.self) { Text("\($0) seconds").tag($0) } }
                    .pickerStyle(.segmented).opacity(began == nil ? 1 : 0).disabled(began != nil)
                Text("If you feel dizzy, stop and breathe as you normally do.").font(.footnote).foregroundStyle(Theme.quiet).multilineTextAlignment(.center)
                Button { began = began == nil ? .now : nil } label: { MainLabel(began == nil ? "Start" : "Stop") }.mainButton()
            }
            .padding(.horizontal, 24).padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
        .animation(.snappy, value: began)
        .onChange(of: began) { UIApplication.shared.isIdleTimerDisabled = began != nil }
        .onChange(of: phase) { if phase == .background { began = nil } }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "show") == "box" { began = .now } }
        #endif
    }

    private func box(_ b: Breath?) -> some View {
        ZStack {
            Circle().fill(Theme.accent.opacity(0.13)).padding(44).scaleEffect(still ? 1 : 0.55 + 0.45 * (b?.full ?? 0))
            BreathBox(tape: 26)
            VStack(spacing: 4) {
                Text(b.map { Exercise.box.steps[$0.side].words } ?? "Ready when you are").font(.display(.title2))
                if let b { Text("\(b.left)").font(.system(size: 64, weight: .bold, design: .serif)).monospacedDigit() }
            }
            .multilineTextAlignment(.center)
            .padding(50)
            .accessibilityElement(children: .combine)
            GeometryReader { g in
                let a = BreathBox.corner(b?.side ?? 0, in: g.size), z = BreathBox.corner((b?.side ?? 0) + 1, in: g.size), k = still ? 0 : b?.along ?? 0
                Gem().frame(width: 46, height: 46).shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                    .position(x: a.x + (z.x - a.x) * k, y: a.y + (z.y - a.y) * k)
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: b?.side) { _, now in now != nil }
        .onChange(of: b?.side) { _, now in if let now { AccessibilityNotification.Announcement(Exercise.box.steps[now].words).post() } }
    }
}

/// Five things to see, four to feel, and on: a gem lights for each one found.
struct SensesView: View {
    @State private var place = 0
    @State private var found = 0
    private let steps = Exercise.senses.steps
    private var over: Bool { place == steps.count }

    var body: some View {
        VStack(spacing: 26) {
            Spacer()
            if over {
                HStack(spacing: 10) { ForEach(0..<5, id: \.self) { _ in Gem().frame(width: 34, height: 34) } }
                Text("You're here").font(.display(.largeTitle))
                Text("Take a slow breath before you go on.").foregroundStyle(Theme.quiet)
            } else {
                let step = steps[place]
                VStack(spacing: 6) {
                    Text("\(step.count)").font(.system(size: 130, weight: .bold, design: .serif)).foregroundStyle(Theme.accent).contentTransition(.numericText(countsDown: true))
                    Text(step.words).font(.display(.title)).id(place).transition(.push(from: .trailing))
                }
                .accessibilityElement(children: .combine)
                HStack(spacing: 14) { ForEach(0..<step.count, id: \.self) { i in Gem(lit: i < found).frame(width: 40, height: 40).scaleEffect(i < found ? 1 : 0.8) } }
                    .accessibilityElement().accessibilityLabel("\(found) found")
            }
            Spacer()
            Button(action: tap) { MainLabel(over ? "Start again" : "Found one") }.mainButton()
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
        .animation(.snappy, value: place)
        .animation(.bouncy, value: found)
        .sensoryFeedback(.impact(weight: .light), trigger: found) { _, now in now > 0 }
        .sensoryFeedback(.success, trigger: over) { _, now in now }
    }

    private func tap() {
        if over { place = 0; found = 0; return }
        found += 1
        guard found == steps[place].count else { return }
        let was = place
        Task {
            // the last gem is seen lit before the page turns
            try? await Task.sleep(for: .milliseconds(450))
            if place == was, found >= steps[was].count { place += 1; found = 0 }
        }
    }
}

extension Exercise {
    var note: String { switch self { case .box: "Slow your breath"; case .senses: "Notice where you are" } }
}
