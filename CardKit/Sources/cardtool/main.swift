// cardtool save <in.ppm> <out.pam>        the picture the app would save from a photo, all its detail, nothing chosen
// cardtool scan <in.ppm> <out prefix>     find, straighten and clean a card in every look, as <prefix>-<look>.ppm
import CardKit
import Foundation

func read(_ path: String) -> Pixels {
    let d = [UInt8](FileManager.default.contents(atPath: path)!)
    var i = 0, f: [Int] = []
    i = 2  // P6
    while f.count < 3 {
        while d[i] <= 32 { i += 1 }
        var v = 0
        while d[i] > 32 { v = v * 10 + Int(d[i] - 48); i += 1 }
        f.append(v)
    }
    i += 1
    var out = [UInt8](repeating: 255, count: f[0] * f[1] * 4)
    for k in 0..<(f[0] * f[1]) { for j in 0..<3 { out[k * 4 + j] = d[i + k * 3 + j] } }
    return Pixels(data: out, width: f[0], height: f[1])
}

func write(_ p: Pixels, _ path: String) {  // PAM keeps the alpha
    var d = Data("P7\nWIDTH \(p.width)\nHEIGHT \(p.height)\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n".utf8)
    d.append(contentsOf: p.data)
    try! d.write(to: URL(fileURLWithPath: path))
}

func timed<T>(_ name: String, _ f: () -> T) -> T {
    let t = Date(), r = f()
    print(name, Int(Date().timeIntervalSince(t) * 1000), "ms", terminator: "  ")
    return r
}

let a = CommandLine.arguments
let img = read(a[2])
switch a[1] {
case "scan":
    guard let d = timed("detect", { Scan.detect(img) }) else { print("NO CARD FOUND"); exit(1) }
    let g = Scan.guessSize(d.quad, width: img.width, height: img.height)
    let s = timed("straighten") { Scan.straighten(img, d.quad, size: g.size, long: 1800, upright: g.upright) }
    write(s, a[3] + "-raw.pam")
    let paper = Scan.suggestedPaper(s)
    print("paper", paper, terminator: "  ")
    for look in Look.allCases {
        let c = timed(look.rawValue) { Scan.clean(s, look: look, paper: paper) }
        write(c.image, a[3] + "-\(look.rawValue).pam")
        if look == .clean { print("blank", c.blank, terminator: "  ") }
    }
    print("\n\(g.size.rawValue) upright \(g.upright) ratio \(g.ratio) sure \(d.sure)")
    print(d.quad.map { "\($0.x),\($0.y)" }.joined(separator: " "))
case "save":
    guard let d = Scan.detect(img) else { print("NO CARD FOUND"); exit(1) }
    let g = Scan.guessSize(d.quad, width: img.width, height: img.height)
    let paper = Scan.suggestedPaper(Scan.straighten(img, d.quad, size: g.size, long: 1800, upright: g.upright))
    let full = Scan.straighten(img, d.quad, size: g.size, long: Scan.fullLong(d.quad, width: img.width, height: img.height), upright: g.upright)
    write(Scan.clean(full, look: .photo, paper: paper).image, a[3])
    print(g.size.rawValue, "upright", g.upright, "sure", d.sure, "paper", paper, full.width, "×", full.height)
case "art":  // <a.ppm> <out.pam> <blank.ppm or -> [more shots]: straightened pictures of one size
    var s = timed("shine") { Scan.withoutShine([img] + a.dropFirst(5).map(read)) }
    if a[4] != "-" { s = timed("even") { Scan.evened(s, by: read(a[4])) } }
    write(s, a[3])
    print()
case "lift":  // a cleaned card in, its pieces out
    write(Scan.unruled(img), a[3] + "-unruled.pam")
    let p = timed("lift") { Lift.pieces(img) }
    print("\ncolours", p.colours)
    for (i, q) in p.all.enumerated() {
        print(i, q.kind.rawValue, q.image.width, "×", q.image.height, "at", (q.x * 100).rounded(), (q.y * 100).rounded())
        write(q.image, "\(a[3])-\(i)-\(q.kind.rawValue).pam")
    }
case "dress":  // a cleaned card in; screens and widgets out
    let k = timed("kit") { Kit(card: img) }
    for l in Style.Layout.allCases {
        let s = Style(layout: l)
        write(timed("lock") { k.lockScreen(s, width: 603, height: 1311) }, "\(a[3])-\(l.rawValue)-lock.pam")
        write(k.homeScreen(s, width: 603, height: 1311), "\(a[3])-\(l.rawValue)-home.pam")
    }
    write(k.lockScreen(Style(back: k.backs.last!), width: 603, height: 1311), "\(a[3])-dark-lock.pam")
    write(timed("full size") { k.lockScreen(Style(), width: 1206, height: 2622) }, "\(a[3])-full.pam")
    for f in k.faces { for w in WidgetShape.allCases { write(k.widget(f, w, Style()), "\(a[3])-\(f.rawValue)-w\(w.rawValue).pam") } }
    if let l = k.lockWidget() { write(l, a[3] + "-lockwidget.pam") }
    print()
default: print("cardtool save|scan|art|lift|dress <in.ppm> <out prefix>")
}
