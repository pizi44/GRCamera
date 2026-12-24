import Foundation

struct CubeLUT {
    let title: String
    let dimension: Int
    let rgbaData: Data
}

enum CubeLUTError: LocalizedError {
    case unreadableFile
    case unsupported1D
    case invalidSize(Int)
    case incompleteData(expected: Int, actual: Int)

    var errorDescription: String? {
        switch self {
        case .unreadableFile: return "無法讀取 .cube 檔案。"
        case .unsupported1D: return "僅支援 3D LUT（LUT_3D_SIZE）。"
        case .invalidSize(let s): return "無效的 LUT_3D_SIZE：\(s)。"
        case .incompleteData(let e, let a): return "LUT 色彩資料不完整（預期 \(e)，實際 \(a)）。"
        }
    }
}

enum CubeLUTParser {
    static func parse(url: URL) throws -> CubeLUT {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            throw CubeLUTError.unreadableFile
        }
        return try parse(string: content, fallbackName: url.deletingPathExtension().lastPathComponent)
    }

    static func parse(string: String, fallbackName: String = "Custom LUT") throws -> CubeLUT {
        var title = fallbackName
        var size = 0
        var floats: [Float] = []
        floats.reserveCapacity(33 * 33 * 33 * 4)

        for rawLine in string.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let upper = line.uppercased()

            if upper.hasPrefix("TITLE") {
                if let firstQuote = line.firstIndex(of: "\""),
                   let lastQuote = line.lastIndex(of: "\""),
                   firstQuote < lastQuote {
                    let start = line.index(after: firstQuote)
                    title = String(line[start..<lastQuote])
                }
                continue
            }
            if upper.hasPrefix("LUT_1D_SIZE") {
                throw CubeLUTError.unsupported1D
            }
            if upper.hasPrefix("LUT_3D_SIZE") {
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 2, let n = Int(parts[1]) {
                    size = n
                }
                continue
            }
            if upper.hasPrefix("DOMAIN_MIN") || upper.hasPrefix("DOMAIN_MAX") {
                continue
            }

            let parts = line.split(whereSeparator: { $0.isWhitespace })
            if parts.count >= 3,
               let r = Float(parts[0]),
               let g = Float(parts[1]),
               let b = Float(parts[2]) {
                floats.append(min(max(r, 0), 1))
                floats.append(min(max(g, 0), 1))
                floats.append(min(max(b, 0), 1))
                floats.append(1.0)
            }
        }

        guard size >= 2 && size <= 64 else {
            throw CubeLUTError.invalidSize(size)
        }
        let expected = size * size * size
        let actual = floats.count / 4
        guard actual >= expected else {
            throw CubeLUTError.incompleteData(expected: expected, actual: actual)
        }

        let trimmed = floats.prefix(expected * 4)
        let data = trimmed.withUnsafeBufferPointer { Data(buffer: $0) }
        return CubeLUT(title: title, dimension: size, rgbaData: data)
    }
}
