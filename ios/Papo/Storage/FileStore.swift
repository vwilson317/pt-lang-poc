import Foundation
import PapoCore

/// Plain files in the app's Documents folder — no database. With UIFileSharingEnabled the
/// folder shows up in the Files app (On My iPhone › Papo), so vocabulary.json can be opened,
/// edited, backed up or replaced by hand.
enum FileStore {
    static var directory: URL { URL.documentsDirectory }

    static func url(_ name: String) -> URL {
        directory.appendingPathComponent(name)
    }

    static func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: url(name).path(percentEncoded: false))
    }

    /// nil when the file doesn't exist yet; throws when it exists but can't be decoded.
    static func load<T: Decodable>(_ type: T.Type, from name: String) throws -> T? {
        guard exists(name) else { return nil }
        let data = try Data(contentsOf: url(name))
        return try PapoJSON.decoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, to name: String) throws {
        let data = try PapoJSON.encoder().encode(value)
        try data.write(to: url(name), options: .atomic)
    }

    static func readText(_ name: String) -> String? {
        try? String(contentsOf: url(name), encoding: .utf8)
    }

    static func writeText(_ text: String, to name: String) {
        try? text.write(to: url(name), atomically: true, encoding: .utf8)
    }

    static func modificationDate(_ name: String) -> Date? {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url(name).path(percentEncoded: false))
        return attributes?[.modificationDate] as? Date
    }

    /// Renames a broken file to e.g. vocabulary-broken-1732900000.json so nothing is lost.
    static func moveAside(_ name: String) {
        guard exists(name) else { return }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        let target = url("\(base)-broken-\(Int(Date().timeIntervalSince1970)).\(ext)")
        try? FileManager.default.moveItem(at: url(name), to: target)
    }
}
