import Foundation

/// Read the verified Sony ARW and Canon CR3 layouts that Image I/O does not expose.
enum CameraShutterCount {
    private static let metadataLimit = 512 * 1024

    static func read(from url: URL, make: String?, model: String?) -> UInt32? {
        // MakerNote offsets are model-specific. Other models can use the same
        // tag number and size for unrelated fields.
        let sony: (offset: Int, size: Int)?
        let canonOffset: Int?
        switch (make?.uppercased(), model?.uppercased(), url.pathExtension.lowercased()) {
        case ("SONY", "ILCE-7M3", "arw"): (sony, canonOffset) = ((0x3a, 944), nil)
        case ("SONY", "ILCE-7M4", "arw"): (sony, canonOffset) = ((0x3a, 256), nil)
        case ("SONY", "ILCE-6700", "arw"): (sony, canonOffset) = ((0x0a, 256), nil)
        case ("CANON", "CANON EOS R5", "cr3"), ("CANON", "CANON EOS R6", "cr3"):
            (sony, canonOffset) = (nil, 0x0af1)
        case ("CANON", "CANON EOS R7", "cr3"), ("CANON", "CANON EOS R10", "cr3"):
            (sony, canonOffset) = (nil, 0x0c93)
        default: return nil
        }
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        guard let length = try? file.seekToEnd(), let fileSize = Int(exactly: length) else { return nil }
        func read(_ offset: Int, _ count: Int) -> Data? {
            guard offset >= 0, count > 0, count <= metadataLimit, offset <= fileSize - count else { return nil }
            do {
                try file.seek(toOffset: UInt64(offset))
                guard let data = try file.read(upToCount: count), data.count == count else { return nil }
                return data
            } catch { return nil }
        }
        if let sony, let prefix = read(0, min(fileSize, metadataLimit)) {
            return sonyCount(in: prefix, model: model, offset: sony.offset, size: sony.size)
        }
        if let canonOffset {
            return canonCount(fileSize: fileSize, read: read, model: model, offset: canonOffset)
        }
        return nil
    }

    private static func sonyCount(in data: Data, model: String?, offset: Int, size: Int) -> UInt32? {
        guard let tiff = TIFF(data: data, bounds: 0..<data.count), tiff.littleEndian,
              let rawModel = tiff.model, rawModel.uppercased() == model?.uppercased(),
              let exif = tiff.directoryPointer(0x8769, in: tiff.root),
              let note = tiff.block(0x927c, in: exif),
              let settings = tiff.block(0x9050, in: note.lowerBound, directoryBounds: note),
              settings.count == size, settings.lowerBound >= note.lowerBound,
              settings.upperBound <= note.upperBound else { return nil }
        // These three layouts store the count in the low 24 bits.
        let field = settings.lowerBound + offset
        let low = UInt32(sonyDecodedByte[Int(data[field])])
        let middle = UInt32(sonyDecodedByte[Int(data[field + 1])])
        let high = UInt32(sonyDecodedByte[Int(data[field + 2])])
        return low | (middle << 8) | (high << 16)
    }

    // The Sony substitution maps byte b to b³ mod 249, with reserved
    // bytes 0, 1 and 248...255 passed through. Preserve the first inverse
    // where the mapping has more than one preimage.
    private static let sonyDecodedByte: [UInt8] = {
        var inverse = Array(UInt8.min...UInt8.max)
        var assigned = Set<Int>()
        for byte in 2...247 {
            let encoded = (byte * byte * byte) % 249
            if assigned.insert(encoded).inserted {
                inverse[encoded] = UInt8(byte)
            }
        }
        return inverse
    }()

    private static func canonCount(fileSize: Int, read: (Int, Int) -> Data?, model: String?, offset: Int) -> UInt32? {
        guard let top = boxes(in: 0..<fileSize, read: read),
              let brand = top.first, brand.type == "ftyp", brand.payload.count >= 4,
              read(brand.payload.lowerBound, 4) == Data("crx ".utf8),
              let movieRange = top.first(where: { $0.type == "moov" })?.payload,
              let media = top.first(where: { $0.type == "mdat" })?.payload,
              let movie = read(movieRange.lowerBound, movieRange.count),
              let tracks = childBoxes(in: movie, range: 0..<movie.count),
              let canon = tracks.first(where: {
                  $0.type == "uuid" && $0.payload.count >= canonMetadataID.count
                      && movie.bytes(at: $0.payload.lowerBound, count: canonMetadataID.count) == canonMetadataID
              })?.payload,
              let ifd = child("CMT1", in: movie, range: (canon.lowerBound + canonMetadataID.count)..<canon.upperBound),
              let rawModel = TIFF(data: movie, bounds: ifd)?.model,
              rawModel.uppercased() == model?.uppercased() else { return nil }
        for track in tracks where track.type == "trak" {
            guard let trackMedia = child("mdia", in: movie, range: track.payload),
                  let info = child("minf", in: movie, range: trackMedia),
                  let table = child("stbl", in: movie, range: info),
                  let sample = timedMetadataSample(in: movie, table: table, media: media),
                  let data = read(sample.lowerBound, sample.count) else { continue }
            if let count = cameraInfoCount(in: data, offset: offset) { return count }
        }
        return nil
    }

    private static let canonMetadataID = Data([
        0x85, 0xc0, 0xb6, 0x87, 0x82, 0x0f, 0x11, 0xe0, 0x81, 0x11, 0xf4, 0xce, 0x46, 0x2b, 0x6a, 0x48
    ])

    /// A still image in the supported CR3 layout has one CTMD sample in one chunk.
    private static func timedMetadataSample(in movie: Data, table: Range<Int>, media: Range<Int>) -> Range<Int>? {
        guard let description = child("stsd", in: movie, range: table), description.count >= 16,
              movie.integer(at: description.lowerBound + 4) == 1,
              movie.bytes(at: description.lowerBound + 12, count: 4) == Data("CTMD".utf8),
              let mapping = child("stsc", in: movie, range: table), mapping.count == 20,
              [4, 8, 12, 16].allSatisfy({ movie.integer(at: mapping.lowerBound + $0) == 1 }),
              let sizes = child("stsz", in: movie, range: table), sizes.count >= 12,
              movie.integer(at: sizes.lowerBound + 8) == 1,
              let fixedSize = movie.integer(at: sizes.lowerBound + 4) else { return nil }
        let size = fixedSize == 0 && sizes.count == 16 ? movie.integer(at: sizes.lowerBound + 12) : fixedSize
        let offsets64 = child("co64", in: movie, range: table)
        let offsets32 = child("stco", in: movie, range: table)
        guard offsets64 == nil || offsets32 == nil,
              let chunks = offsets64 ?? offsets32,
              chunks.count == (offsets64 == nil ? 12 : 16),
              movie.integer(at: chunks.lowerBound + 4) == 1,
              let start = movie.integer(at: chunks.lowerBound + 8, count: offsets64 == nil ? 4 : 8),
              let size, size > 0, size <= metadataLimit,
              start >= media.lowerBound, start <= media.upperBound - size else { return nil }
        return start..<(start + size)
    }

    private static func cameraInfoCount(in data: Data, offset: Int) -> UInt32? {
        var foundCount: UInt32?
        var position = 0
        while position <= data.count - 12 {
            guard let length = data.integer(at: position, littleEndian: true),
                  length >= 12, length <= data.count - position,
                  let type = data.integer(at: position + 4, count: 2, littleEndian: true) else { return nil }
            let end = position + length
            if type == 8 {
                var record = position + 12
                while record <= end - 8 {
                    guard let size = data.integer(at: record, littleEndian: true),
                          size >= 8, size <= end - record else { return nil }
                    if data.integer(at: record + 4, littleEndian: true) == 0x927c,
                       let tiff = TIFF(data: data, bounds: (record + 8)..<(record + size)),
                       tiff.littleEndian,
                       let settings = tiff.block(0x000d, in: tiff.root),
                       settings.count == 4_608,
                       isKnownCanonLayout(data, settings: settings, offset: offset),
                       let count = data.integer(at: settings.lowerBound + offset, littleEndian: true),
                       count > 0, count < UInt32.max,
                       offset != 0x0c93 || count < 65_535 {
                        guard foundCount == nil else { return nil }
                        foundCount = UInt32(count)
                    }
                    record += size
                }
                guard record == end else { return nil }
            }
            position = end
        }
        return position == data.count ? foundCount : nil
    }

    private static func isKnownCanonLayout(_ data: Data, settings: Range<Int>, offset: Int) -> Bool {
        let prefix: [UInt8] = offset == 0x0af1 ? [0xbb, 0xcc, 1, 4, 1, 4] : [0xbb, 0xcc, 0, 0]
        return data.bytes(at: settings.lowerBound, count: prefix.count) == Data(prefix)
    }

    private struct Box {
        let type: String
        let payload: Range<Int>
    }

    private static func child(_ type: String, in data: Data, range: Range<Int>) -> Range<Int>? {
        childBoxes(in: data, range: range)?.first(where: { $0.type == type })?.payload
    }

    private static func childBoxes(in data: Data, range: Range<Int>) -> [Box]? {
        boxes(in: range) { data.bytes(at: $0, count: $1) }
    }

    private static func boxes(in range: Range<Int>, read: (Int, Int) -> Data?) -> [Box]? {
        var result: [Box] = []
        var start = range.lowerBound
        while start < range.upperBound {
            guard result.count < 128, start <= range.upperBound - 8,
                  let header = read(start, 8), let shortSize = header.integer(at: 0) else { return nil }
            let headerSize = shortSize == 1 ? 16 : 8
            guard start <= range.upperBound - headerSize else { return nil }
            let size: Int?
            switch shortSize {
            case 0: size = range.upperBound - start
            case 1: size = read(start + 8, 8)?.integer(at: 0, count: 8)
            default: size = shortSize
            }
            guard let size, size >= headerSize, size <= range.upperBound - start else { return nil }
            let type = String(decoding: header[4..<8], as: UTF8.self)
            result.append(Box(type: type, payload: (start + headerSize)..<(start + size)))
            start += size
        }
        return result
    }

    private struct TIFF {
        let data: Data
        let bounds: Range<Int>
        let littleEndian: Bool
        let root: Int

        init?(data: Data, bounds: Range<Int>) {
            guard bounds.count >= 8, let signature = data.bytes(at: bounds.lowerBound, count: 2),
                  signature == Data([0x49, 0x49]) || signature == Data([0x4d, 0x4d]) else { return nil }
            let littleEndian = signature[0] == 0x49
            guard data.integer(at: bounds.lowerBound + 2, count: 2, littleEndian: littleEndian) == 42,
                  let root = data.integer(at: bounds.lowerBound + 4, littleEndian: littleEndian),
                  root >= 8, root <= bounds.count - 2 else { return nil }
            self.data = data
            self.bounds = bounds
            self.littleEndian = littleEndian
            self.root = bounds.lowerBound + root
        }

        func directoryPointer(_ tag: Int, in start: Int) -> Int? {
            guard let entry = entry(tag, in: start, directoryBounds: bounds),
                  integer(at: entry + 2, count: 2) == 4, integer(at: entry + 4) == 1,
                  let offset = integer(at: entry + 8), offset >= 8, offset <= bounds.count - 2 else { return nil }
            return bounds.lowerBound + offset
        }

        var model: String? {
            guard let range = block(0x0110, in: root, type: 2), range.count <= 128,
                  let value = data.bytes(at: range.lowerBound, count: range.count) else { return nil }
            return String(bytes: value.prefix { $0 != 0 }, encoding: .ascii)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        func block(_ tag: Int, in start: Int, type: Int = 7, directoryBounds: Range<Int>? = nil) -> Range<Int>? {
            guard let entry = entry(tag, in: start, directoryBounds: directoryBounds ?? bounds),
                  integer(at: entry + 2, count: 2) == type,
                  let size = integer(at: entry + 4), size > 4,
                  let offset = integer(at: entry + 8), offset >= 8, offset <= bounds.count - size else { return nil }
            let firstByte = bounds.lowerBound + offset
            return firstByte..<(firstByte + size)
        }

        private func entry(_ tag: Int, in start: Int, directoryBounds: Range<Int>) -> Int? {
            guard start >= directoryBounds.lowerBound, start <= directoryBounds.upperBound - 2,
                  let count = integer(at: start, count: 2), count <= 512,
                  count * 12 <= directoryBounds.upperBound - start - 2 else { return nil }
            for index in 0..<count {
                let offset = start + 2 + index * 12
                if integer(at: offset, count: 2) == tag { return offset }
            }
            return nil
        }

        private func integer(at start: Int, count: Int = 4) -> Int? {
            data.integer(at: start, count: count, littleEndian: littleEndian)
        }
    }
}

private extension Data {
    func bytes(at start: Int, count: Int) -> Data? {
        guard count >= 0, start >= 0, start <= self.count - count else { return nil }
        return subdata(in: start..<(start + count))
    }

    func integer(at start: Int, count: Int = 4, littleEndian: Bool = false) -> Int? {
        guard (1...8).contains(count), start >= 0, start <= self.count - count else { return nil }
        var value: UInt64 = 0
        for position in 0..<count {
            let index = littleEndian ? count - position - 1 : position
            value = (value << 8) | UInt64(self[start + index])
        }
        return Int(exactly: value)
    }
}
