import CardKit
import Foundation
import UIKit

/// Cards put online for their QR codes, at cards.beauregardhotel.org. The first ones went to paulbordjadze.com/cards and
/// stay there, since a printed code can't change its address. (Code for both: cards/ in that site's repository.)
enum Online {
    /// Where pages are kept; each page is at `base` and its id.
    enum Site: String, CaseIterable {
        case cards = "https://cards.beauregardhotel.org/", first = "https://paulbordjadze.com/cards/"

        /// Where a card's page is: its own address says, and a card not online yet goes to the new one.
        init(of online: SavedCard.Online?) {
            self = online.flatMap { on in Site.allCases.first { on.url.absoluteString.hasPrefix($0.rawValue) } } ?? .cards
        }

        var origin: String { self == .cards ? "https://cards.beauregardhotel.org" : "https://paulbordjadze.com" }
    }

    /// One page: where it is, and its id there.
    struct Page: Equatable { var site: Site; var id: String }

    struct Failure: LocalizedError {
        var status: Int
        var errorDescription: String?
    }

    private struct Answer: Decodable { var error: String?; var id: String?; var url: URL? }

    private static func send(_ what: String, to site: Site, _ fields: [String: String], _ pictures: [String: Data] = [:]) async throws -> Answer {
        let edge = "card-\(UUID().uuidString)"
        var r = URLRequest(url: URL(string: "\(site.rawValue)\(what)")!), body = Data()
        for (name, value) in fields { body.append(Data("--\(edge)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8)) }
        for (name, jpeg) in pictures {
            body.append(Data("--\(edge)\r\nContent-Disposition: form-data; name=\"\(name)\"; filename=\"\(name).jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
            body.append(jpeg)
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(edge)--\r\n".utf8))
        r.httpMethod = "POST"
        r.setValue("multipart/form-data; boundary=\(edge)", forHTTPHeaderField: "Content-Type")
        r.setValue(site.origin, forHTTPHeaderField: "Origin")  // the site takes forms only from its own pages and this app
        r.httpBody = body
        let data: Data, reply: URLResponse
        do { (data, reply) = try await URLSession.shared.data(for: r) } catch { throw Failure(status: 0, errorDescription: "No connection. Try again when you're online.") }
        let status = (reply as? HTTPURLResponse)?.statusCode ?? 0, answer = try? JSONDecoder().decode(Answer.self, from: data)
        guard status == 200, let answer else { throw Failure(status: status, errorDescription: answer?.error ?? "That didn't work. Try again.") }
        return answer
    }

    static func newKey() -> String { (0..<16).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined() }

    /// Puts it online, or updates it in place: the same key is always the same page, so printed codes keep working.
    static func put(_ card: SavedCard, key: String) async throws -> SavedCard.Online {
        var fields = ["key": key, "name": String(card.name.prefix(60)).replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")]
        if let id = card.online?.id { fields["id"] = id }
        var pictures = ["front": try jpeg(card.id, .front)]
        if card.back != nil { pictures["back"] = try jpeg(card.id, .back) }
        let a = try await send("add", to: Site(of: card.online), fields, pictures)
        guard let id = a.id, let url = a.url else { throw Failure(status: 200, errorDescription: "That didn't work. Try again.") }
        return .init(id: id, url: url)
    }

    /// The card a QR code opens, if it is one of ours.
    static func card(in code: String) -> Page? {
        for site in Site.allCases where code.hasPrefix(site.rawValue) {
            if let id = code.dropFirst(site.rawValue.count).wholeMatch(of: #/([a-z2-9]{10})/?/#) { return .init(site: site, id: String(id.1)) }
        }
        return nil
    }

    /// A card from its page, for anyone who has its code.
    static func fetch(_ card: Page) async throws -> Parcel.Card {
        let at = card.site.rawValue + card.id, page = String(decoding: try await get(at), as: UTF8.self), front = try await get(at + "/front.jpg")
        guard let image = UIImage(data: front) else { throw Failure(status: 200, errorDescription: "This card's picture couldn't be read.") }
        let back = page.contains("/back.jpg") ? try await get(at + "/back.jpg") : nil
        let g = shape(image)
        return .init(id: UUID(), name: name(in: page), size: g.size, upright: g.upright, style: Style(), front: front, back: back,
                     backUpright: back.flatMap(UIImage.init(data:)).map { shape($0).upright })
    }

    /// The page's title, or nothing when it is the site's own word for a card with no name.
    static func name(in page: String) -> String {
        guard let t = page.firstMatch(of: #/<title>([^<]*)</title>/#).map({ String($0.1) }), t != "Card" else { return "" }
        return [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")].reduce(t) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    private static func shape(_ i: UIImage) -> (size: CardSize, upright: Bool) {
        let g = Scan.guessSize(Art.whole, width: Int(i.size.width), height: Int(i.size.height))
        return (g.size, g.upright)
    }

    private static func get(_ address: String) async throws -> Data {
        let data: Data, reply: URLResponse
        do { (data, reply) = try await URLSession.shared.data(from: URL(string: address)!) } catch { throw Failure(status: 0, errorDescription: "No connection. Try again when you're online.") }
        let status = (reply as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Failure(status: status, errorDescription: status == 404 ? "That card isn't online any more." : "That didn't work. Try again.") }
        return data
    }

    /// Takes a card's page down, if it has one. A card whose answer was lost could be at either place.
    static func remove(_ card: SavedCard) async throws {
        guard let key = card.key else { return }
        for site in card.online == nil ? Site.allCases : [Site(of: card.online)] {
            do { _ = try await send("remove", to: site, ["key": key]) } catch let e as Failure where e.status == 404 {}
        }
    }

    private static func jpeg(_ id: UUID, _ side: Side) throws -> Data {
        if let image = UIImage(contentsOfFile: Shelf.clean(id, side).path) {
            for q in [0.9, 0.8, 0.65, 0.5] { if let d = image.jpegData(compressionQuality: q), d.count < 1_800_000 { return d } }
        }
        throw Failure(status: 0, errorDescription: "This card's picture couldn't be read.")
    }
}
