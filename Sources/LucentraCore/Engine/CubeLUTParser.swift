import Foundation

public enum CubeLUTError: LocalizedError, Sendable {
    case unreadableFile
    case missingDimension
    case unsupportedDimension(Int)
    case invalidEntryCount(expected: Int, actual: Int)
    case malformedLine(Int)

    public var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "Could not read the .cube LUT file as UTF-8 text."
        case .missingDimension:
            return "LUT file is missing a LUT_3D_SIZE header."
        case .unsupportedDimension(let n):
            return "Unsupported 3D LUT dimension \(n). Supported sizes are 2 through 65."
        case .invalidEntryCount(let expected, let actual):
            return "3D LUT data count mismatch: expected \(expected) RGB triplets, found \(actual)."
        case .malformedLine(let line):
            return "Malformed RGB data at line \(line) in .cube LUT file."
        }
    }
}

public struct CubeLUT: Sendable, Equatable {
    public let title: String
    public let dimension: Int
    /// Contiguous RGBA Float32 cube data (dimension^3 * 4 floats) ready for CIColorCubeWithColorSpace.
    public let rgbaData: Data

    public init(title: String, dimension: Int, rgbaData: Data) {
        self.title = title
        self.dimension = dimension
        self.rgbaData = rgbaData
    }
}

public final class CubeLUTParser: @unchecked Sendable {
    private let lock = NSLock()
    private var cache: [String: CubeLUT] = [:]

    public static let shared = CubeLUTParser()

    public init() {}

    public func loadCached(from url: URL) throws -> CubeLUT {
        let key = url.standardizedFileURL.path
        lock.lock()
        if let existing = cache[key] {
            lock.unlock()
            return existing
        }
        lock.unlock()

        let parsed = try parse(url: url)
        lock.lock()
        cache[key] = parsed
        lock.unlock()
        return parsed
    }

    public func parse(url: URL) throws -> CubeLUT {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw CubeLUTError.unreadableFile
        }
        return try parse(content: text, fallbackTitle: url.deletingPathExtension().lastPathComponent)
    }

    public func parse(content: String, fallbackTitle: String = "Custom LUT") throws -> CubeLUT {
        var title = fallbackTitle
        var dimension: Int?
        var domainMin: (Float, Float, Float) = (0, 0, 0)
        var domainMax: (Float, Float, Float) = (1, 1, 1)
        var floats: [Float] = []

        let lines = content.components(separatedBy: .newlines)
        for (idx, rawLine) in lines.enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }

            let upper = line.uppercased()
            if upper.hasPrefix("TITLE") {
                let rest = line.dropFirst(5).trimmingCharacters(in: .whitespacesAndNewlines)
                let cleaned = rest.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if !cleaned.isEmpty { title = cleaned }
                continue
            }
            if upper.hasPrefix("LUT_3D_SIZE") {
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 2, let dim = Int(parts[1]) {
                    guard (2...65).contains(dim) else {
                        throw CubeLUTError.unsupportedDimension(dim)
                    }
                    dimension = dim
                    floats.reserveCapacity(dim * dim * dim * 4)
                }
                continue
            }
            if upper.hasPrefix("DOMAIN_MIN") {
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 4,
                   let r = Float(parts[1]), let g = Float(parts[2]), let b = Float(parts[3]) {
                    domainMin = (r, g, b)
                }
                continue
            }
            if upper.hasPrefix("DOMAIN_MAX") {
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 4,
                   let r = Float(parts[1]), let g = Float(parts[2]), let b = Float(parts[3]) {
                    domainMax = (r, g, b)
                }
                continue
            }
            if upper.hasPrefix("LUT_1D_SIZE") || upper.hasPrefix("LUT_1D_INPUT_RANGE") || upper.hasPrefix("LUT_3D_INPUT_RANGE") {
                continue
            }

            let tokens = line.split(whereSeparator: { $0.isWhitespace })
            guard tokens.count >= 3,
                  let r = Float(tokens[0]),
                  let g = Float(tokens[1]),
                  let b = Float(tokens[2]) else {
                throw CubeLUTError.malformedLine(idx + 1)
            }

            let spanR = max(0.0001, domainMax.0 - domainMin.0)
            let spanG = max(0.0001, domainMax.1 - domainMin.1)
            let spanB = max(0.0001, domainMax.2 - domainMin.2)

            let nr = max(0, min(1, (r - domainMin.0) / spanR))
            let ng = max(0, min(1, (g - domainMin.1) / spanG))
            let nb = max(0, min(1, (b - domainMin.2) / spanB))

            floats.append(nr)
            floats.append(ng)
            floats.append(nb)
            floats.append(1.0)
        }

        guard let dim = dimension else {
            throw CubeLUTError.missingDimension
        }

        let expectedEntries = dim * dim * dim
        let actualEntries = floats.count / 4
        guard actualEntries == expectedEntries else {
            throw CubeLUTError.invalidEntryCount(expected: expectedEntries, actual: actualEntries)
        }

        let data = floats.withUnsafeBufferPointer { buffer in
            Data(buffer: buffer)
        }
        return CubeLUT(title: title, dimension: dim, rgbaData: data)
    }
}
