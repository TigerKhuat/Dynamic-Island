import Foundation
import Darwin

enum MediaPipeReader {
    static func readChunk(from handle: FileHandle) throws -> Data? {
        var bytes = [UInt8](repeating: 0, count: 64 * 1_024)
        // FileHandle.read(upToCount:) can wait to fill its requested buffer on a
        // pipe. A POSIX read returns as soon as any bytes are available.
        while true {
            let count = bytes.withUnsafeMutableBytes { Darwin.read(handle.fileDescriptor, $0.baseAddress, $0.count) }
            if count > 0 { return Data(bytes.prefix(count)) }
            if count == 0 { return nil }
            if errno == EINTR { continue }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}

/// Frame pipe chunks directly as UTF-8 data instead of awaiting every byte and
/// allocating an intermediate String for snapshots containing large cover art.
struct MediaEventFramer {
    let limit: Int
    private var buffer = Data()
    private var discarding = false

    init(limit: Int = 12 * 1_024 * 1_024) { self.limit = limit }

    mutating func append(_ chunk: Data) -> [Data] {
        var lines: [Data] = []
        var start = chunk.startIndex
        while start < chunk.endIndex {
            let newline = chunk[start...].firstIndex(of: 10)
            let end = newline ?? chunk.endIndex
            if !discarding {
                if buffer.count + chunk.distance(from: start, to: end) <= limit {
                    buffer.append(contentsOf: chunk[start..<end])
                } else {
                    buffer.removeAll(keepingCapacity: false)
                    discarding = true
                }
            }
            guard let newline else { break }
            if !discarding, !buffer.isEmpty { lines.append(buffer) }
            buffer = Data()
            discarding = false
            start = chunk.index(after: newline)
        }
        return lines
    }
}
