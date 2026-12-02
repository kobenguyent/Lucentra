import Foundation

public struct SemanticVersion: Comparable, Hashable, Codable, CustomStringConvertible, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public init(major: Int, minor: Int, patch: Int, prerelease: String? = nil) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
        self.prerelease = prerelease?.isEmpty == true ? nil : prerelease
    }

    public init?(parsing raw: String) {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        if let plusIdx = s.firstIndex(of: "+") {
            s = String(s[..<plusIdx])
        }

        var pre: String?
        if let dashIdx = s.firstIndex(of: "-") {
            pre = String(s[s.index(after: dashIdx)...])
            s = String(s[..<dashIdx])
        }

        let parts = s.split(separator: ".")
        guard (1...3).contains(parts.count) else { return nil }
        guard let maj = Int(parts[0]) else { return nil }
        let minVal = parts.count > 1 ? Int(parts[1]) : 0
        let patVal = parts.count > 2 ? Int(parts[2]) : 0
        guard let min = minVal, let pat = patVal, maj >= 0, min >= 0, pat >= 0 else { return nil }

        self.major = maj
        self.minor = min
        self.patch = pat
        self.prerelease = (pre?.isEmpty == false) ? pre : nil
    }

    public var description: String {
        if let pre = prerelease {
            return "\(major).\(minor).\(patch)-\(pre)"
        }
        return "\(major).\(minor).\(patch)"
    }

    public var tagString: String {
        "v\(description)"
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil):
            return false
        case (_?, nil):
            // Prerelease is lower precedence than final release (1.0.0-rc.1 < 1.0.0)
            return true
        case (nil, _?):
            return false
        case let (l?, r?):
            return comparePrerelease(l, r)
        }
    }

    private static func comparePrerelease(_ lhs: String, _ rhs: String) -> Bool {
        let lParts = lhs.split(separator: ".")
        let rParts = rhs.split(separator: ".")
        for i in 0..<min(lParts.count, rParts.count) {
            let l = lParts[i]
            let r = rParts[i]
            if l == r { continue }
            if let li = Int(l), let ri = Int(r) {
                return li < ri
            }
            return l < r
        }
        return lParts.count < rParts.count
    }
}
