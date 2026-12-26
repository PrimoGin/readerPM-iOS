import Foundation

/// Gói đầu tiên của một kết nối HTTPS. Nhà mạng chặn vài trang bằng cách đọc tên trang trong gói này;
/// gửi nó thành nhiều mảnh, cắt giữa tên trang, thì bộ lọc đọc từng gói không thấy tên. Chuyển từ `WebFrag`.
enum ClientHello {
    enum Cut: String, CaseIterable, Identifiable, Sendable {
        case both, tcp, tls, many, slow, slow2

        var id: String { rawValue }
        var name: String {
            switch self {
            case .both: return "Tách bản ghi TLS và gói TCP (nên thử trước)"
            case .tcp: return "Chỉ tách gói TCP"
            case .tls: return "Chỉ tách bản ghi TLS"
            case .many: return "Tách tên trang thành nhiều gói nhỏ"
            case .slow: return "Tách như cách đầu, nghỉ 0,3 giây giữa hai phần"
            case .slow2: return "Tách gói TCP thành ba phần, nghỉ 0,5 giây giữa mỗi phần"
            }
        }

        /// Nghỉ giữa hai mảnh. Nghỉ ngắn để hệ thống không gộp hai mảnh làm một gói; nghỉ dài vì có bộ lọc
        /// thôi chờ phần còn lại của lời chào (cùng con số với `WebFrag` của readerPM).
        var pause: TimeInterval {
            switch self {
            case .slow: return 0.3
            case .slow2: return 0.5
            default: return 0.002
            }
        }
    }

    /// Dài bao nhiêu byte cả phần đầu; `nil` khi chưa đủ 5 byte, 0 khi không phải TLS.
    static func length(_ d: [UInt8]) -> Int? {
        guard d.count >= 5 else { return nil }
        return d[0] == 0x16 ? 5 + (Int(d[3]) << 8 | Int(d[4])) : 0
    }

    /// Các mảnh để gửi lần lượt. `record` là đúng một bản ghi TLS.
    static func pieces(_ record: [UInt8], _ cut: Cut) -> [[UInt8]] {
        guard record.count > 7 else { return [record] }
        let name = serverName(record)
        var at = name.map { $0.lowerBound + max(1, $0.count / 2) } ?? 6
        if at <= 5 || at >= record.count { at = 6 }
        switch cut {
        case .tcp:
            return [Array(record[..<at]), Array(record[at...])]
        case .tls:
            return [split(record, at).flatMap { $0 }]
        case .both, .slow:
            return split(record, at)
        case .slow2:
            return [Array(record[..<5]), Array(record[5..<at]), Array(record[at...])]
        case .many:
            let span = name ?? 5..<min(record.count, 40)
            var out = [Array(record[..<span.lowerBound])]
            for i in stride(from: span.lowerBound, to: span.upperBound, by: 2) {
                out.append(Array(record[i..<min(i + 2, span.upperBound)]))
            }
            out.append(Array(record[span.upperBound...]))
            return out.filter { !$0.isEmpty }
        }
    }

    /// Một bản ghi TLS thành hai, cắt ở byte `at` (lớn hơn 5).
    private static func split(_ r: [UInt8], _ at: Int) -> [[UInt8]] {
        func record(_ body: ArraySlice<UInt8>) -> [UInt8] {
            [r[0], r[1], r[2], UInt8(body.count >> 8), UInt8(body.count & 255)] + body
        }
        return [record(r[5..<at]), record(r[at...])]
    }

    /// Chỗ ghi tên trang (SNI).
    static func serverName(_ r: [UInt8]) -> Range<Int>? {
        func u16(_ i: Int) -> Int? { i + 1 < r.count ? Int(r[i]) << 8 | Int(r[i + 1]) : nil }
        func u8(_ i: Int) -> Int? { i < r.count ? Int(r[i]) : nil }
        guard u8(5) == 1 else { return nil }
        var p = 5 + 4 + 2 + 32
        guard let session = u8(p) else { return nil }
        p += 1 + session
        guard let ciphers = u16(p) else { return nil }
        p += 2 + ciphers
        guard let methods = u8(p) else { return nil }
        p += 1 + methods
        guard let all = u16(p) else { return nil }
        p += 2
        let end = min(p + all, r.count)
        while p + 4 <= end {
            guard let type = u16(p), let length = u16(p + 2) else { return nil }
            p += 4
            if type == 0 {
                guard length >= 5, let size = u16(p + 3), size > 0, p + 5 + size <= r.count else { return nil }
                return (p + 5)..<(p + 5 + size)
            }
            p += length
        }
        return nil
    }
}
