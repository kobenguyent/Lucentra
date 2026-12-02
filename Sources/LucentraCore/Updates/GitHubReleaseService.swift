import Foundation

public struct GitHubReleaseAsset: Codable, Equatable, Sendable {
    public let name: String
    public let browserDownloadURL: URL
    public let size: Int64
    public let contentType: String?

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
        case contentType = "content_type"
    }

    public init(name: String, browserDownloadURL: URL, size: Int64, contentType: String? = nil) {
        self.name = name
        self.browserDownloadURL = browserDownloadURL
        self.size = size
        self.contentType = contentType
    }
}

public struct GitHubReleasePayload: Codable, Equatable, Sendable {
    public let tagName: String
    public let name: String?
    public let body: String?
    public let htmlURL: URL
    public let publishedAt: Date?
    public let draft: Bool
    public let prerelease: Bool
    public let assets: [GitHubReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case draft
        case prerelease
        case assets
    }

    public init(
        tagName: String,
        name: String?,
        body: String?,
        htmlURL: URL,
        publishedAt: Date?,
        draft: Bool,
        prerelease: Bool,
        assets: [GitHubReleaseAsset]
    ) {
        self.tagName = tagName
        self.name = name
        self.body = body
        self.htmlURL = htmlURL
        self.publishedAt = publishedAt
        self.draft = draft
        self.prerelease = prerelease
        self.assets = assets
    }
}

public struct ReleaseUpdateCandidate: Equatable, Sendable {
    public let version: SemanticVersion
    public let title: String
    public let releaseNotes: String
    public let releasePageURL: URL
    public let publishedAt: Date?
    public let isPrerelease: Bool
    public let asset: GitHubReleaseAsset
    public let checksumAsset: GitHubReleaseAsset?

    public init(
        version: SemanticVersion,
        title: String,
        releaseNotes: String,
        releasePageURL: URL,
        publishedAt: Date?,
        isPrerelease: Bool,
        asset: GitHubReleaseAsset,
        checksumAsset: GitHubReleaseAsset?
    ) {
        self.version = version
        self.title = title
        self.releaseNotes = releaseNotes
        self.releasePageURL = releasePageURL
        self.publishedAt = publishedAt
        self.isPrerelease = isPrerelease
        self.asset = asset
        self.checksumAsset = checksumAsset
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: asset.size, countStyle: .file)
    }
}

public enum GitHubReleaseError: LocalizedError, Sendable {
    case invalidRepository(String)
    case httpError(Int, String)
    case noCompatibleRelease
    case noCompatibleAsset(String)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .invalidRepository(let repo):
            return "Invalid GitHub repository format '\(repo)'. Expected 'owner/repo'."
        case .httpError(let code, let detail):
            return "GitHub API returned HTTP \(code): \(detail)"
        case .noCompatibleRelease:
            return "No published GitHub Releases were found for this repository yet."
        case .noCompatibleAsset(let tag):
            return "Release \(tag) has no downloadable macOS .zip or .dmg artifact."
        case .invalidResponse:
            return "Received an unexpected response from GitHub Releases API."
        }
    }
}

public struct GitHubReleaseService: Sendable {
    public let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public static var currentArchitectureTag: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }

    public func fetchLatestCandidate(
        repo: String,
        includePrereleases: Bool = false,
        archTag: String = GitHubReleaseService.currentArchitectureTag
    ) async throws -> ReleaseUpdateCandidate {
        let trimmed = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        let components = trimmed.split(separator: "/")
        guard components.count == 2, !components[0].isEmpty, !components[1].isEmpty else {
            throw GitHubReleaseError.invalidRepository(repo)
        }

        let endpoint: String
        if includePrereleases {
            endpoint = "https://api.github.com/repos/\(trimmed)/releases?per_page=10"
        } else {
            endpoint = "https://api.github.com/repos/\(trimmed)/releases/latest"
        }

        guard let url = URL(string: endpoint) else {
            throw GitHubReleaseError.invalidRepository(repo)
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Lucentra-macOS-Updater/1.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubReleaseError.invalidResponse
        }

        if http.statusCode == 404 {
            throw GitHubReleaseError.noCompatibleRelease
        }
        guard (200...299).contains(http.statusCode) else {
            let bodySnippet = String(data: data.prefix(240), encoding: .utf8) ?? ""
            throw GitHubReleaseError.httpError(http.statusCode, bodySnippet)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let release: GitHubReleasePayload
        if includePrereleases {
            let list = try decoder.decode([GitHubReleasePayload].self, from: data)
            guard let picked = list.first(where: { !$0.draft }) else {
                throw GitHubReleaseError.noCompatibleRelease
            }
            release = picked
        } else {
            release = try decoder.decode(GitHubReleasePayload.self, from: data)
        }

        return try Self.buildCandidate(from: release, archTag: archTag)
    }

    public func fetchExpectedSHA256(for assetName: String, from checksumAsset: GitHubReleaseAsset) async throws -> String? {
        var req = URLRequest(url: checksumAsset.browserDownloadURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("Lucentra-macOS-Updater/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        return Self.parseSHA256(from: text, assetName: assetName)
    }

    public static func buildCandidate(
        from release: GitHubReleasePayload,
        archTag: String = currentArchitectureTag
    ) throws -> ReleaseUpdateCandidate {
        guard let version = SemanticVersion(parsing: release.tagName) else {
            throw GitHubReleaseError.noCompatibleRelease
        }
        guard let asset = selectBestAsset(from: release.assets, archTag: archTag) else {
            throw GitHubReleaseError.noCompatibleAsset(release.tagName)
        }
        let checksumAsset = release.assets.first {
            let lower = $0.name.lowercased()
            return lower.contains("sha256") && (lower.hasSuffix(".txt") || lower.hasSuffix(".sha256") || !lower.contains("."))
        }
        return ReleaseUpdateCandidate(
            version: version,
            title: (release.name?.isEmpty == false ? release.name! : release.tagName),
            releaseNotes: release.body ?? "No release notes provided.",
            releasePageURL: release.htmlURL,
            publishedAt: release.publishedAt,
            isPrerelease: release.prerelease,
            asset: asset,
            checksumAsset: checksumAsset
        )
    }

    /// Selects the highest-priority downloadable macOS artifact:
    /// 1. universal .zip  2. matching arch .zip  3. any macos .zip
    /// 4. universal .dmg  5. matching arch .dmg  6. any macos .dmg
    public static func selectBestAsset(
        from assets: [GitHubReleaseAsset],
        archTag: String = currentArchitectureTag
    ) -> GitHubReleaseAsset? {
        let lowerArch = archTag.lowercased()
        let oppositeArch = lowerArch == "arm64" ? "x86_64" : "arm64"

        let scored: [(asset: GitHubReleaseAsset, score: Int)] = assets.compactMap { asset in
            let name = asset.name.lowercased()
            let isZip = name.hasSuffix(".zip")
            let isDmg = name.hasSuffix(".dmg")
            guard isZip || isDmg else { return nil }
            if name.contains(oppositeArch) && !name.contains("universal") {
                return nil
            }
            var score = isZip ? 200 : 100
            if name.contains("universal") {
                score += 50
            } else if name.contains(lowerArch) {
                score += 40
            }
            if name.contains("macos") || name.contains("darwin") || name.contains("lucentra") {
                score += 10
            }
            return (asset, score)
        }

        return scored.max(by: { $0.score < $1.score })?.asset
    }

    public static func parseSHA256(from checksumsText: String, assetName: String) -> String? {
        let target = assetName.lowercased()
        for rawLine in checksumsText.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            guard parts.count >= 2 else { continue }
            let hash = String(parts[0]).lowercased()
            let filePart = String(parts.last!).trimmingCharacters(in: CharacterSet(charactersIn: "*")).lowercased()
            let baseName = URL(fileURLWithPath: filePart).lastPathComponent.lowercased()
            if (filePart == target || baseName == target), hash.count == 64 {
                return hash
            }
        }
        return nil
    }
}
