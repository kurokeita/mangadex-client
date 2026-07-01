import Compression
import Foundation

struct Page: Sendable {
    let name: String
    let data: Data
}

struct ZipEntry {
    let name: String
    let data: Data
    let compress: Bool
}

enum ZipArchive {
    static func build(_ entries: [ZipEntry]) -> Data {
        var output = Data()
        var central = Data()
        var offset: UInt32 = 0

        for entry in entries {
            let nameBytes = Array(entry.name.utf8)
            let crc = CRC32.checksum(entry.data)
            let uncompressed = UInt32(entry.data.count)
            var stored = entry.data
            var method: UInt16 = 0
            if entry.compress, let deflated = deflate(entry.data), deflated.count < entry.data.count {
                stored = deflated
                method = 8
            }
            let compressed = UInt32(stored.count)

            var local = Data()
            local.append(le32: 0x0403_4b50)
            local.append(le16: 20)
            local.append(le16: 0)
            local.append(le16: method)
            local.append(le16: 0)
            local.append(le16: 0x21)
            local.append(le32: crc)
            local.append(le32: compressed)
            local.append(le32: uncompressed)
            local.append(le16: UInt16(nameBytes.count))
            local.append(le16: 0)
            local.append(contentsOf: nameBytes)
            local.append(stored)
            output.append(local)

            central.append(le32: 0x0201_4b50)
            central.append(le16: 20)
            central.append(le16: 20)
            central.append(le16: 0)
            central.append(le16: method)
            central.append(le16: 0)
            central.append(le16: 0x21)
            central.append(le32: crc)
            central.append(le32: compressed)
            central.append(le32: uncompressed)
            central.append(le16: UInt16(nameBytes.count))
            central.append(le16: 0)
            central.append(le16: 0)
            central.append(le16: 0)
            central.append(le16: 0)
            central.append(le32: 0)
            central.append(le32: offset)
            central.append(contentsOf: nameBytes)

            offset += UInt32(local.count)
        }

        let centralSize = UInt32(central.count)
        let centralOffset = offset
        output.append(central)

        output.append(le32: 0x0605_4b50)
        output.append(le16: 0)
        output.append(le16: 0)
        output.append(le16: UInt16(entries.count))
        output.append(le16: UInt16(entries.count))
        output.append(le32: centralSize)
        output.append(le32: centralOffset)
        output.append(le16: 0)
        return output
    }

    private static func deflate(_ data: Data) -> Data? {
        if data.isEmpty { return nil }
        return data.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Data? in
            guard let srcPtr = src.bindMemory(to: UInt8.self).baseAddress else { return nil }
            let capacity = data.count + 64
            let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
            defer { dst.deallocate() }
            let written = compression_encode_buffer(dst, capacity, srcPtr, data.count, nil, COMPRESSION_ZLIB)
            return written == 0 ? nil : Data(bytes: dst, count: written)
        }
    }
}

enum CRC32 {
    private static let table: [UInt32] = {
        (0..<256).map { index -> UInt32 in
            var value = UInt32(index)
            for _ in 0..<8 {
                value = (value & 1) != 0 ? 0xedb8_8320 ^ (value >> 1) : value >> 1
            }
            return value
        }
    }()

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffff_ffff
        for byte in data {
            crc = table[Int((crc ^ UInt32(byte)) & 0xff)] ^ (crc >> 8)
        }
        return crc ^ 0xffff_ffff
    }
}

extension Data {
    mutating func append(le16 value: UInt16) {
        append(UInt8(value & 0xff))
        append(UInt8((value >> 8) & 0xff))
    }

    mutating func append(le32 value: UInt32) {
        append(UInt8(value & 0xff))
        append(UInt8((value >> 8) & 0xff))
        append(UInt8((value >> 16) & 0xff))
        append(UInt8((value >> 24) & 0xff))
    }
}
