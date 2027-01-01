// What App/Looks.swift and App/LookParts.swift need to be seen on Linux, as SVG. See look.sh.
import Foundation

struct Tint: Equatable {
    var r: Float, g: Float, b: Float
    init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
    var light: Float { 0.299 * r + 0.587 * g + 0.114 * b }
    var css: String { "rgb(\(Int(r * 255)),\(Int(g * 255)),\(Int(b * 255)))" }
}

/// One mock page or screen, laid out by hand at about the places the app puts things.
struct Sheet {
    var out = ""
    var y: CGFloat = 0
    let w: CGFloat = 390
    mutating func put(_ all: [Stroke], _ x: CGFloat, _ y: CGFloat, _ k: CGFloat = 1) {
        out += "<g transform='translate(\(x) \(y))'>"
        for s in all {
            let d = "M" + s.points.map { String(format: "%.2f %.2f", $0.x * k, $0.y * k) }.joined(separator: "L")
            out += s.line.map { "<path d='\(d)' fill='none' stroke='\(s.tint.css)' stroke-opacity='\(s.alpha)' stroke-width='\($0 * k)' stroke-linecap='round' stroke-linejoin='round'/>" } ?? "<path d='\(d)Z' fill='\(s.tint.css)' fill-opacity='\(s.alpha)'/>"
        }
        out += "</g>"
    }
    mutating func say(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ t: Tint, _ face: String, _ weight: Int = 400, mid: Bool = false, glow: Bool = false) {
        out += "<text x='\(x)' y='\(y)' font-size='\(size)' font-weight='\(weight)' fill='\(t.css)' text-anchor='\(mid ? "middle" : "start")' font-family='\(face), Lato, sans-serif' \(glow ? "style='text-shadow:0 0 9px \(t.css)'" : "")>\(s)</text>"
    }
    func svg(_ h: CGFloat, _ ground: Tint) -> String { "<svg width='\(w)' height='\(h)' style='background:\(ground.css)'>\(out)</svg>" }
}

@main struct Show {
    static func page(_ l: PageLook) -> String {
        let high: CGFloat = 1010, d = l.dyes(), s: CGFloat = 17, x: CGFloat = 24, wide: CGFloat = 342
        var p = Sheet()
        p.put(l.grain(CGSize(width: 390, height: high)), 0, 0)
        let art = l.height(0.34)
        p.put(l.art(art), 0, 0, 390)
        p.put(l.edge(CGSize(width: 390, height: high), from: art * 390, d), 0, 0)
        p.y = art * 390 + 22
        func long(_ t: String, _ size: CGFloat) -> CGFloat { CGFloat(t.count) * size * 0.52 }
        let th = l == .poster ? 68.0 : 58.0
        p.put(l.heading(CGSize(width: wide, height: th), title: true, long: long("Coping card", 34), 0, d), x, p.y)
        p.say("Coping card", l.centered ? 195 : l.solid ? x + 12 : x, p.y + th / 2 + 11, 34, l.solid ? d.on(l == .poster ? d.turn(2) : d.accent) : d.accent, l.titleFace, l == .glow ? 200 : l == .engraved || l == .ink ? 400 : 900, mid: l.centered, glow: l == .glow)
        p.y += th + 34
        for (k, q) in ["When this happens", "I can remind myself"].enumerated() {
            p.say(q, x, p.y, 17, d.ink, l.face, 600)
            for n in 1...2 { p.put(l.rule(wide, s, k * 2 + n, d), x, p.y + 6 + CGFloat(n) * 35.7) }
            p.y += 110
        }
        for (k, head) in ["I can try", "In the evening, before I go"].enumerated() {
            p.put(l.heading(CGSize(width: wide, height: 34), title: false, long: long(head, 22), k, d), x, p.y)
            p.say(head, l == .engraved ? 195 : l.solid ? x + 10 : x, p.y + 24, 22, l.solid ? d.on(d.turn(k)) : d.accent, l.titleFace, 600, mid: l == .engraved)
            p.y += 50
            for i in 0..<(k == 0 ? 3 : 0) { p.put(l.box(s, i, d), x, p.y); p.put(l.rule(wide - 29, s, i, d), x + 29, p.y + s + 3); p.y += 31 }
            p.y += 12
        }
        for n in 0...10 {
            p.put(l.notch(27, n, on: n == 7, d), x + CGFloat(n) * 31.5, p.y)
            p.say("\(n)", x + CGFloat(n) * 31.5 + 13.5, p.y + 18, 12.5, l.number(n, on: n == 7, d), l.face, 500, mid: true)
        }
        p.y += 48
        p.put(l.border(CGSize(width: wide, height: 92), d), x, p.y)
        p.put(l.rule(wide, s, 3, d), x, p.y + 32)
        p.put(l.foot(), 0, high - l.footing * 390, 390)
        return p.svg(high, l.ground)
    }

    static func create(_ l: PageLook) -> String {
        let d = l.dyes()
        var p = Sheet()
        p.put(l.grain(CGSize(width: 390, height: 360)), 0, 0)
        p.say("Create", 20, 40, 32, d.accent, l.titleFace, 700)
        for i in 0..<4 {
            let x = 20 + CGFloat(i % 2) * 181, y = 70 + CGFloat(i / 2) * 118
            p.put(l.tile(CGSize(width: 169, height: 106), i, d), x, y)
            p.say("◎", x + 84, y + 46, 24, l.onTile(i, d), "sans-serif", 400, mid: true)
            p.say(["Scan a card", "Scan from Photos", "Blank card", "Blank handout"][i], x + 84, y + 84, 15, l.onTile(i, d), l.face, 600, mid: true)
        }
        return p.svg(330, l.ground)
    }

    static func main() {
        print("<body style='margin:16px;background:#888;display:flex;flex-wrap:wrap;gap:16px;width:1230px'>" + PageLook.allCases.map(page).joined() + PageLook.allCases.map(create).joined() + "</body>")
    }
}
