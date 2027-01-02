import SwiftUI
import WidgetKit

/// Affirmations to tap through, and the list they come from. The widget shows the same ones, in the same look.
struct AffirmationsView: View {
    @State private var all = Affirmations.read()
    @State private var place = Turn.at(Affirmations.key, restarts: false)
    @State private var new = ""
    @ScaledMetric(relativeTo: .title) private var size: CGFloat = 30
    @FocusState private var writing: Bool
    @Environment(\.scenePhase) private var phase

    private var look: PageLook? { all.look.flatMap(PageLook.init) }

    var body: some View {
        let words = all.words
        List {
            Section {
                Button(action: next) {
                    Group {
                        if words.isEmpty { Text("Write one below, or turn some on.").foregroundStyle(look?.words.color ?? Theme.quiet).frame(maxWidth: .infinity, maxHeight: .infinity) } else {
                            AffirmationFace(words: words[place % words.count], look: look, art: 0.34, size: min(size, 44))
                        }
                    }
                    .frame(height: 320)
                    .background(look?.ground.color ?? Theme.surface)
                    .clipShape(.rect(cornerRadius: Theme.corner, style: .continuous))
                    .shadow(color: .black.opacity(0.1), radius: 14, y: 7)
                }
                .buttonStyle(Pressable())
                .disabled(words.isEmpty)
                .accessibilityHint("Shows the next one")
            } footer: { if !words.isEmpty { Text("Tap for the next one").font(.app(.footnote)).frame(maxWidth: .infinity) } }
            .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            Section(named: "Look") {
                LookRow(look: Binding { look } set: { all.look = $0?.rawValue }) {}
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 0))
            }
            Section(named: "Yours") {
                ForEach(all.own) { Text($0.text) }.onDelete { all.own.remove(atOffsets: $0) }
                HStack {
                    TextField("Write your own", text: $new).focused($writing).submitLabel(.done).onSubmit(add)
                    if !new.isEmpty { Button("Add", action: add).fontWeight(.semibold).buttonStyle(.borderless) }
                }
            }
            Section(named: "Ready-made") {
                ForEach(Affirmations.ready.indices, id: \.self) { i in
                    Toggle(Affirmations.ready[i], isOn: Binding { !all.hidden.contains(i) } set: { if $0 { all.hidden.remove(i) } else { all.hidden.insert(i) } })
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .animation(.snappy(duration: 0.4), value: place)
        .onChange(of: all) { old, now in
            // the newest of one's own is shown at once; otherwise the one showing stays
            place = now.own.count > old.own.count ? 0 : now.place(after: old, place)
            Turn.start(Affirmations.key, at: place)
            now.write()
            tell()
        }
        // the widget may have been tapped meanwhile
        .onChange(of: phase) { _, now in if now == .active { place = Turn.at(Affirmations.key, restarts: false) } }
    }

    private func next() {
        Turn.next(Affirmations.key, of: all.words.count, restarts: false)
        place = Turn.at(Affirmations.key, restarts: false)
        tell()
    }

    private func add() {
        let plain = String(new.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        new = ""
        guard !plain.isEmpty else { return }
        // the newest is the first, and is shown
        all.own.insert(.init(text: plain), at: 0)
    }

    private func tell() { WidgetCenter.shared.reloadTimelines(ofKind: Affirmations.key) }
}
