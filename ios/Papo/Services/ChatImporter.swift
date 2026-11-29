import Compression
import Foundation

/// Reads a WhatsApp chat export: either the plain `_chat.txt` or the `.zip` WhatsApp creates
/// on iPhone (Export chat › Without media). The zip reader is minimal on purpose — it only
/// needs to find one text file and inflate it with the system Compression library.
enum ChatImporter {
    enum ImportError: LocalizedError {
        case emptyFile, noTextInZip, unsupportedZip

        var errorDescription: String? {
            switch self {
            case .emptyFile:
                return "That file is empty."
            case .noTextInZip:
                return "No chat text (.txt) was found inside that zip. Try exporting the chat again, or paste the messages."
            case .unsupportedZip:
                return "Couldn't unpack that zip. Try pasting the messages instead."
            }
        }
    }

    static func readChat(from url: URL) throws -> String {
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing { url.stopAccessingSecurityScopedResource() }
        }
        let bytes = [UInt8](try Data(contentsOf: url))
        guard !bytes.isEmpty else { throw ImportError.emptyFile }
        if bytes.starts(with: [0x50, 0x4B, 0x03, 0x04]) {
            return decodeText(try extractChatText(fromZip: bytes))
        }
        return decodeText(bytes)
    }

    static func decodeText(_ bytes: [UInt8]) -> String {
        String(bytes: bytes, encoding: .utf8) ?? String(decoding: bytes, as: UTF8.self)
    }

    private struct ZipEntry {
        let name: String
        let method: Int
        let compressedSize: Int
        let size: Int
        let localHeaderOffset: Int
    }

    static func extractChatText(fromZip bytes: [UInt8]) throws -> [UInt8] {
        guard let end = findEndOfCentralDirectory(bytes) else { throw ImportError.unsupportedZip }
        let entryCount = readUInt16(bytes, end + 10)
        var offset = readUInt32(bytes, end + 16)
        var chosen: ZipEntry?

        for _ in 0..<entryCount {
            guard offset + 46 <= bytes.count, readUInt32(bytes, offset) == 0x0201_4B50 else { break }
            let nameLength = readUInt16(bytes, offset + 28)
            let extraLength = readUInt16(bytes, offset + 30)
            let commentLength = readUInt16(bytes, offset + 32)
            guard offset + 46 + nameLength <= bytes.count else { break }
            let name = String(decoding: bytes[(offset + 46)..<(offset + 46 + nameLength)], as: UTF8.self)
            let entry = ZipEntry(
                name: name,
                method: readUInt16(bytes, offset + 10),
                compressedSize: readUInt32(bytes, offset + 20),
                size: readUInt32(bytes, offset + 24),
                localHeaderOffset: readUInt32(bytes, offset + 42)
            )
            let lower = name.lowercased()
            let fileName = lower.split(separator: "/").last.map(String.init) ?? lower
            if lower.hasSuffix(".txt") && !lower.hasPrefix("__macosx") && !fileName.hasPrefix("._") {
                if chosen == nil || fileName == "_chat.txt" {
                    chosen = entry
                }
            }
            offset += 46 + nameLength + extraLength + commentLength
        }

        guard let entry = chosen else { throw ImportError.noTextInZip }
        let local = entry.localHeaderOffset
        guard local + 30 <= bytes.count, readUInt32(bytes, local) == 0x0403_4B50 else {
            throw ImportError.unsupportedZip
        }
        let start = local + 30 + readUInt16(bytes, local + 26) + readUInt16(bytes, local + 28)
        guard start + entry.compressedSize <= bytes.count else { throw ImportError.unsupportedZip }
        let payload = Array(bytes[start..<(start + entry.compressedSize)])

        switch entry.method {
        case 0:
            return payload
        case 8:
            return try inflate(payload, expectedSize: entry.size)
        default:
            throw ImportError.unsupportedZip
        }
    }

    /// Raw DEFLATE (what zip uses) — Compression's COMPRESSION_ZLIB is exactly that.
    private static func inflate(_ input: [UInt8], expectedSize: Int) throws -> [UInt8] {
        guard !input.isEmpty, expectedSize > 0 else { return [] }
        var output = [UInt8](repeating: 0, count: expectedSize)
        let written: Int = output.withUnsafeMutableBufferPointer { destination in
            input.withUnsafeBufferPointer { source in
                compression_decode_buffer(
                    destination.baseAddress!, expectedSize,
                    source.baseAddress!, input.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written > 0 else { throw ImportError.unsupportedZip }
        return Array(output.prefix(written))
    }

    private static func findEndOfCentralDirectory(_ bytes: [UInt8]) -> Int? {
        guard bytes.count >= 22 else { return nil }
        let lowest = max(0, bytes.count - 22 - 65_535)
        var position = bytes.count - 22
        while position >= lowest {
            if readUInt32(bytes, position) == 0x0605_4B50 { return position }
            position -= 1
        }
        return nil
    }

    private static func readUInt16(_ bytes: [UInt8], _ offset: Int) -> Int {
        Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8)
    }

    private static func readUInt32(_ bytes: [UInt8], _ offset: Int) -> Int {
        let b0 = Int(bytes[offset])
        let b1 = Int(bytes[offset + 1]) << 8
        let b2 = Int(bytes[offset + 2]) << 16
        let b3 = Int(bytes[offset + 3]) << 24
        return b0 | b1 | b2 | b3
    }
}
