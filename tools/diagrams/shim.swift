// Enough of SwiftUI's drawing to see App/Diagram.swift on Linux, as SVG. See look.sh.
import Foundation

struct Color {
    var hex: String, alpha = 1.0
    static let white = Color(hex: "#fff")
    func opacity(_ a: Double) -> Color { Color(hex: hex, alpha: alpha * a) }
}

struct Path {
    var d = ""
    init(_ build: (inout Path) -> Void) { build(&self) }
    init(_ r: CGRect) { d = "M\(r.minX) \(r.minY)H\(r.maxX)V\(r.maxY)H\(r.minX)Z" }
    init(ellipseIn r: CGRect) { d = "M\(r.minX) \(r.midY)a\(r.width / 2) \(r.height / 2) 0 1 0 \(r.width) 0a\(r.width / 2) \(r.height / 2) 0 1 0 \(-r.width) 0Z" }
    init(roundedRect r: CGRect, cornerRadius c: CGFloat) {
        let k = min(c, r.width / 2, r.height / 2), w = r.width - 2 * k, h = r.height - 2 * k
        d = "M\(r.minX + k) \(r.minY)h\(w)a\(k) \(k) 0 0 1 \(k) \(k)v\(h)a\(k) \(k) 0 0 1 \(-k) \(k)h\(-w)a\(k) \(k) 0 0 1 \(-k) \(-k)v\(-h)a\(k) \(k) 0 0 1 \(k) \(-k)Z"
    }
    mutating func move(to p: CGPoint) { d += "M\(p.x) \(p.y)" }
    mutating func addLine(to p: CGPoint) { d += "L\(p.x) \(p.y)" }
    mutating func closeSubpath() { d += "Z" }
}

struct GraphicsContext {
    enum Shading { case color(Color) }
    final class Out { var svg = ""; var clips = 0 }
    var out = Out(), clipped = ""
    func fill(_ p: Path, with s: Shading) { if case .color(let c) = s { out.svg += "<path d='\(p.d)' fill='\(c.hex)' fill-opacity='\(c.alpha)' \(clipped)/>" } }
    func stroke(_ p: Path, with s: Shading, lineWidth w: CGFloat) { if case .color(let c) = s { out.svg += "<path d='\(p.d)' fill='none' stroke='\(c.hex)' stroke-opacity='\(c.alpha)' stroke-width='\(w)' \(clipped)/>" } }
    mutating func clip(to p: Path) { out.clips += 1; let id = "c\(UUID().uuidString)"; out.svg += "<clipPath id='\(id)'><path d='\(p.d)'/></clipPath>"; clipped = "clip-path='url(#\(id))'" }
}

// its looks are drawn in tools/looks; here every diagram is plain
enum PageLook { case ink, poster, cut }
struct Dyes { struct Dye { var color: Color }; var ink: Dye; func turn(_ i: Int) -> Dye { ink } }
extension PageLook? {
    func ink(_ c: GraphicsContext, _ p: Path, _ color: Color, _ ink: Color, on paper: Color, _ edge: CGFloat) { c.stroke(p, with: .color(color), lineWidth: edge) }
}

@main struct Look {
    static func main() {
        let wide: CGFloat = 342, sample = "I can notice the thought and let it go by"
        var html = "<body style='margin:16px;display:flex;flex-wrap:wrap;gap:24px;font-family:Georgia,serif'>"
        for d in Diagram.allCases {
            for n in Set([d.start, d.parts?.upperBound ?? d.start]).sorted() {
                let c = GraphicsContext(), tall = d.height(n) * wide
                d.draw(c, CGSize(width: wide, height: tall), n, Color(hex: "#123890"))
                html += "<div><small>\(d.rawValue) \(n)</small><div style='position:relative;width:\(wide)px;height:\(tall)px;outline:1px dotted #ccc'><svg width='\(wide)' height='\(tall)' style='position:absolute'>\(c.out.svg)</svg>"
                for (i, s) in d.slots(n).enumerated() {
                    let b = CGRect(x: s.box.minX * wide, y: s.box.minY * wide, width: s.box.width * wide, height: s.box.height * wide)
                    let words = i % 2 == 1 ? sample : s.hint.isEmpty ? "words" : s.hint, size = Diagram.size(words, in: b.size, base: s.bold ? 17 : 15.3)
                    html += "<div style='position:absolute;box-sizing:border-box;outline:1px dashed #f008;left:\(b.minX)px;top:\(b.minY)px;width:\(b.width)px;height:\(b.height)px;display:flex;align-items:\(s.leading && !s.bold && d != .gauge ? "flex-start" : "center");justify-content:\(s.leading ? "flex-start" : "center");text-align:\(s.leading ? "left" : "center");font-size:\(size)px;line-height:1.2;font-weight:\(s.bold ? 600 : 400)'>\(words)</div>"
                }
                html += "</div></div>"
            }
        }
        print(html + "</body>")
    }
}
