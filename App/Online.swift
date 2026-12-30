import Foundation
import UIKit

/// Cards put online for their QR codes, at paulbordjadze.com/cards (code: cards/ in that site's repository).
enum Online {
    static let site = "https://paulbordjadze.com"

    struct Failure: LocalizedError {
        var status: Int
        var errorDescription: String?
    }

    private struct Answer: Decodable { var error: String?; var id: String?; var url: URL? }

    private static func send(_ what: String, _ fields: [String: String], _ pictures: [String: Data] = [:]) async throws -> Answer {
        let edge = "card-\(UUID().uuidString)"
        var r = URLRequest(url: URL(string: "\(site)/cards/\(what)")!), body = Data()
        for (name, value) in fields { body.append(Data("--\(edge)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8)) }
        for (name, jpeg) in pictures {
            body.append(Data("--\(edge)\r\nContent-Disposition: form-data; name=\"\(name)\"; filename=\"\(name).jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
            body.append(jpeg)
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(edge)--\r\n".utf8))
        r.httpMethod = "POST"
        r.setValue("multipart/form-data; boundary=\(edge)", forHTTPHeaderField: "Content-Type")
        r.setValue(site, forHTTPHeaderField: "Origin")  // the site takes forms only from its own pages and this app
        r.httpBody = body
        let data: Data, reply: URLResponse
        do { (data, reply) = try await URLSession.shared.data(for: r) } catch { throw Failure(status: 0, errorDescription: "No connection. Try again when you're online.") }
        let status = (reply as? HTTPURLResponse)?.statusCode ?? 0, answer = try? JSONDecoder().decode(Answer.self, from: data)
        guard status == 200, let answer else { throw Failure(status: status, errorDescription: answer?.error ?? "That didn't work. Try again.") }
        return answer
    }

    /// Signs in; the site's cookie then lasts about six months.
    static func enter(password: String) async throws { _ = try await send("enter", ["password": password]) }

    static func newKey() -> String { (0..<16).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined() }

    /// Puts it online, or updates it in place: the same key is always the same page, so printed codes keep working.
    static func put(_ card: SavedCard, key: String) async throws -> SavedCard.Online {
        var fields = ["key": key, "name": String(card.name.prefix(60)).replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")]
        if let id = card.online?.id { fields["id"] = id }
        var pictures = ["front": try jpeg(card.id, .front)]
        if card.back != nil { pictures["back"] = try jpeg(card.id, .back) }
        let a = try await send("add", fields, pictures)
        guard let id = a.id, let url = a.url else { throw Failure(status: 200, errorDescription: "That didn't work. Try again.") }
        return .init(id: id, url: url)
    }

    static func remove(key: String) async throws { _ = try await send("remove", ["key": key]) }

    private static func jpeg(_ id: UUID, _ side: Side) throws -> Data {
        if let image = UIImage(contentsOfFile: Shelf.clean(id, side).path) {
            for q in [0.9, 0.8, 0.65, 0.5] { if let d = image.jpegData(compressionQuality: q), d.count < 1_800_000 { return d } }
        }
        throw Failure(status: 0, errorDescription: "This card's picture couldn't be read.")
    }
}
