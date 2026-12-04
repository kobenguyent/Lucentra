import Foundation

public struct ReleaseNoteSection: Equatable, Sendable {
    public let title: String?
    public let items: [String]

    public init(title: String?, items: [String]) {
        self.title = title
        self.items = items
    }
}

public enum ReleaseNotesFormatter {
    private static let stopHeadingPrefixes: [String] = [
        "downloads",
        "sha-256",
        "sha256",
        "checksum",
        "unsigned",
        "gatekeeper",
        "installation",
        "install "
    ]

    private static let ignoredHeadings: Set<String> = [
        "what's changed",
        "whats changed",
        "changelog",
        "release notes"
    ]

    private static let conventionalPrefixRegex = try? NSRegularExpression(
        pattern: #"^(feat|fix|chore|refactor|perf|docs|style|test|build|ci)(\([^)]+\))?!?:\s*"#,
        options: [.caseInsensitive]
    )

    private static let trailingCommitHashRegex = try? NSRegularExpression(
        pattern: #"\s*\([0-9a-fA-F]{7,40}\)\s*$"#,
        options: []
    )

    private static let markdownLinkRegex = try? NSRegularExpression(
        pattern: #"\[([^\]]+)\]\([^)]+\)"#,
        options: []
    )

    /// Parses raw GitHub Release Markdown into clean, user-readable plain-text sections.
    public static func parse(_ rawMarkdown: String) -> [ReleaseNoteSection] {
        let normalized = rawMarkdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var sections: [ReleaseNoteSection] = []
        var currentTitle: String? = nil
        var currentItems: [String] = []
        var inCodeFence = false

        func flushSection() {
            if !currentItems.isEmpty {
                sections.append(ReleaseNoteSection(title: currentTitle, items: currentItems))
                currentItems = []
            }
        }

        for rawLine in normalized.components(separatedBy: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("```") {
                inCodeFence.toggle()
                continue
            }
            if inCodeFence || trimmed.isEmpty {
                continue
            }
            if isHorizontalRule(trimmed) {
                continue
            }
            if trimmed.lowercased().contains("full changelog") {
                continue
            }

            if let heading = parseHeading(trimmed) {
                let lower = heading.text.lowercased()
                if stopHeadingPrefixes.contains(where: { lower.hasPrefix($0) }) {
                    break
                }
                // Skip top-level release title (already shown in the card header)
                // and generic wrapper headers like "What's Changed".
                if heading.level == 1 || ignoredHeadings.contains(lower) {
                    continue
                }
                flushSection()
                currentTitle = heading.text.isEmpty ? nil : heading.text
                continue
            }

            let cleaned = cleanLine(trimmed)
            if !cleaned.isEmpty {
                currentItems.append(cleaned)
            }
        }

        flushSection()

        if sections.isEmpty {
            return [ReleaseNoteSection(title: nil, items: ["Bug fixes and performance improvements."])]
        }
        return sections
    }

    /// Formats raw GitHub Release Markdown into a single clean plain-text string.
    public static func formatPlainText(_ rawMarkdown: String) -> String {
        parse(rawMarkdown).map { section in
            var lines: [String] = []
            if let title = section.title {
                lines.append(title)
            }
            lines.append(contentsOf: section.items.map { "• \($0)" })
            return lines.joined(separator: "\n")
        }
        .joined(separator: "\n\n")
    }

    // MARK: - Helpers

    private static func parseHeading(_ line: String) -> (level: Int, text: String)? {
        guard line.hasPrefix("#") else { return nil }
        let hashes = line.prefix { $0 == "#" }
        let level = hashes.count
        let rest = line.dropFirst(level)
        guard rest.isEmpty || rest.first == " " else { return nil }

        let stripped = stripLeadingSymbols(
            stripInlineMarkdown(String(rest).trimmingCharacters(in: .whitespaces))
        )
        return (level, stripped)
    }

    private static func isHorizontalRule(_ line: String) -> Bool {
        let compact = line.replacingOccurrences(of: " ", with: "")
        guard compact.count >= 3 else { return false }
        return compact.allSatisfy { $0 == "-" }
            || compact.allSatisfy { $0 == "*" }
            || compact.allSatisfy { $0 == "_" }
    }

    private static func cleanLine(_ line: String) -> String {
        var text = line

        // Strip leading bullet markers (- , * , + , • )
        for prefix in ["- ", "* ", "+ ", "• "] {
            if text.hasPrefix(prefix) {
                text = String(text.dropFirst(prefix.count))
                break
            }
        }

        text = stripInlineMarkdown(text)

        if let regex = conventionalPrefixRegex {
            let range = NSRange(text.startIndex..., in: text)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
        }

        if let regex = trailingCommitHashRegex {
            let range = NSRange(text.startIndex..., in: text)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
        }

        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return capitalizeFirstLetter(text)
    }

    private static func stripInlineMarkdown(_ input: String) -> String {
        var text = input
        if let regex = markdownLinkRegex {
            let range = NSRange(text.startIndex..., in: text)
            text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "$1")
        }
        text = text.replacingOccurrences(of: "**", with: "")
        text = text.replacingOccurrences(of: "__", with: "")
        text = text.replacingOccurrences(of: "`", with: "")
        return text.trimmingCharacters(in: .whitespaces)
    }

    private static func stripLeadingSymbols(_ input: String) -> String {
        var scalars = input.unicodeScalars[...]
        while let first = scalars.first {
            if CharacterSet.letters.contains(first) || CharacterSet.decimalDigits.contains(first) {
                break
            }
            scalars = scalars.dropFirst()
        }
        return String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespaces)
    }

    private static func capitalizeFirstLetter(_ input: String) -> String {
        guard let first = input.first else { return input }
        guard first.isLowercase else { return input }
        return String(first).uppercased() + input.dropFirst()
    }
}
