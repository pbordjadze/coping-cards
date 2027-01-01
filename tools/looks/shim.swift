// What App/Looks.swift needs to be seen on Linux, as SVG. See look.sh.
import Foundation

struct Tint {
    var r: Float, g: Float, b: Float
    init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
    var light: Float { 0.299 * r + 0.587 * g + 0.114 * b }
    var css: String { "rgb(\(Int(r * 255)),\(Int(g * 255)),\(Int(b * 255)))" }
}

@main struct Show {
    static func main() {
        var html = "<body style='margin:16px;background:#888;display:flex;flex-wrap:wrap;gap:24px'>"
        for l in PageLook.allCases {
            let w: CGFloat = 390, high = l.height(0.34)
            var svg = ""
            for s in l.art(high) {
                let d = "M" + s.points.map { String(format: "%.2f %.2f", $0.x * w, $0.y * w) }.joined(separator: "L")
                svg += s.line.map { "<path d='\(d)' fill='none' stroke='\(s.tint.css)' stroke-opacity='\(s.alpha)' stroke-width='\($0 * w)' stroke-linecap='round' stroke-linejoin='round'/>" } ?? "<path d='\(d)Z' fill='\(s.tint.css)' fill-opacity='\(s.alpha)'/>"
            }
            let dot = "<svg width=12 height=12 viewBox='0 0 1 1'><path fill='\(l.accent.css)' d='M\(l.bullet.map { "\($0.x) \($0.y)" }.joined(separator: "L"))Z'/></svg>", mid = l.centered ? "center" : "left"
            html += "<div style='width:\(w)px;background:\(l.ground.css);color:\(l.words.css);font:17px \"\(l.face)\",Lato,sans-serif'><svg width=\(w) height=\(w * high) style='display:block'>\(svg)</svg><div style='padding:16px 24px 30px'><div style='font-size:34px;font-weight:700;color:\(l.accent.css);text-align:\(mid)'>Box breathing</div><p>Four even counts, like the four sides of a box.</p><p>\(dot) Breathe in for 4</p><p>\(dot) Hold for 4</p><p>\(dot) Breathe out for 4</p><small>\(l.rawValue), \(l.art(high).count) strokes</small></div></div>"
        }
        print(html + "</body>")
    }
}
