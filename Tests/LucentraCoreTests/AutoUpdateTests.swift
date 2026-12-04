import XCTest
@testable import LucentraCore

final class AutoUpdateTests: XCTestCase {
    func testSemanticVersionParsingAndComparison() {
        let v100 = SemanticVersion(parsing: "v1.0.0")!
        let v101 = SemanticVersion(parsing: "1.0.1")!
        let v110 = SemanticVersion(parsing: "v1.1.0")!
        let v200Beta = SemanticVersion(parsing: "v2.0.0-beta.1")!
        let v200 = SemanticVersion(parsing: "2.0.0")!

        XCTAssertTrue(v100 < v101)
        XCTAssertTrue(v101 < v110)
        XCTAssertTrue(v110 < v200Beta)
        XCTAssertTrue(v200Beta < v200)
        XCTAssertEqual(v110.tagString, "v1.1.0")
        XCTAssertNil(SemanticVersion(parsing: "not-a-version"))
    }

    func testAssetSelectionPrefersUniversalZipOverDmgAndSkipsWrongArch() {
        let assets = [
            GitHubReleaseAsset(name: "SHA256SUMS.txt", browserDownloadURL: URL(string: "https://example.com/SHA256SUMS.txt")!, size: 120),
            GitHubReleaseAsset(name: "Lucentra-v1.2.0-macos-x86_64.zip", browserDownloadURL: URL(string: "https://example.com/x86.zip")!, size: 1000),
            GitHubReleaseAsset(name: "Lucentra-v1.2.0-macos-universal.dmg", browserDownloadURL: URL(string: "https://example.com/uni.dmg")!, size: 2000),
            GitHubReleaseAsset(name: "Lucentra-v1.2.0-macos-universal.zip", browserDownloadURL: URL(string: "https://example.com/uni.zip")!, size: 1900)
        ]

        let picked = GitHubReleaseService.selectBestAsset(from: assets, archTag: "arm64")
        XCTAssertEqual(picked?.name, "Lucentra-v1.2.0-macos-universal.zip")

        // When only x86_64 exists and host is arm64, skip incompatible arch
        let onlyIntel = [assets[1]]
        XCTAssertNil(GitHubReleaseService.selectBestAsset(from: onlyIntel, archTag: "arm64"))
        XCTAssertEqual(GitHubReleaseService.selectBestAsset(from: onlyIntel, archTag: "x86_64")?.name, "Lucentra-v1.2.0-macos-x86_64.zip")
    }

    func testSHA256ManifestParsing() {
        let hash = String(repeating: "a", count: 64)
        let manifest = """
        \(hash)  Lucentra-v1.2.0-macos-universal.zip
        \(String(repeating: "b", count: 64))  Lucentra-v1.2.0-macos-universal.dmg
        """
        XCTAssertEqual(
            GitHubReleaseService.parseSHA256(from: manifest, assetName: "Lucentra-v1.2.0-macos-universal.zip"),
            hash
        )
        XCTAssertNil(GitHubReleaseService.parseSHA256(from: manifest, assetName: "missing.zip"))
    }

    func testStageDownloadedZipArchiveAndChecksumVerification() throws {
        let tmpRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LucentraUpdaterTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        // Create minimal valid fake Lucentra.app bundle
        let fakeApp = tmpRoot.appendingPathComponent("Lucentra.app", isDirectory: true)
        let macOSDir = fakeApp.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: macOSDir, withIntermediateDirectories: true)

        let execURL = macOSDir.appendingPathComponent("Lucentra")
        try "#!/bin/sh\necho ok\n".write(to: execURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: execURL.path)

        let plistContent = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
            <key>CFBundleExecutable</key><string>Lucentra</string>
            <key>CFBundleIdentifier</key><string>com.kobenguyent.Lucentra</string>
            <key>CFBundleShortVersionString</key><string>2.0.0</string>
        </dict></plist>
        """
        try plistContent.write(to: fakeApp.appendingPathComponent("Contents/Info.plist"), atomically: true, encoding: .utf8)

        let zipURL = tmpRoot.appendingPathComponent("Lucentra-v2.0.0-macos-universal.zip")
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        proc.arguments = ["-c", "-k", "--keepParent", fakeApp.path, zipURL.path]
        try proc.run()
        proc.waitUntilExit()
        XCTAssertEqual(proc.terminationStatus, 0)

        let realHash = try SelfUpdateInstaller.sha256Hex(of: zipURL)
        let candidate = ReleaseUpdateCandidate(
            version: SemanticVersion(major: 2, minor: 0, patch: 0),
            title: "v2.0.0",
            releaseNotes: "Test release",
            releasePageURL: URL(string: "https://github.com/kobenguyent/Lucentra/releases/tag/v2.0.0")!,
            publishedAt: Date(),
            isPrerelease: false,
            asset: GitHubReleaseAsset(name: zipURL.lastPathComponent, browserDownloadURL: zipURL, size: 1024),
            checksumAsset: nil
        )

        // Matching checksum succeeds & extracts valid bundle
        let prepared = try SelfUpdateInstaller.stageDownloadedArchive(
            archiveURL: zipURL,
            candidate: candidate,
            expectedSHA256: realHash
        )
        defer { try? FileManager.default.removeItem(at: prepared.stagingDirectoryURL) }

        XCTAssertTrue(prepared.checksumMatchedManifest)
        XCTAssertEqual(prepared.verifiedSHA256, realHash)
        XCTAssertTrue(FileManager.default.fileExists(atPath: prepared.stagedAppURL.appendingPathComponent("Contents/MacOS/Lucentra").path))

        // Mismatched checksum MUST throw
        XCTAssertThrowsError(
            try SelfUpdateInstaller.stageDownloadedArchive(
                archiveURL: zipURL,
                candidate: candidate,
                expectedSHA256: String(repeating: "0", count: 64)
            )
        )

        // Verify updater script includes PID wait, rollback safety, quarantine clear, and relaunch
        let script = SelfUpdateInstaller.buildUpdaterScript(
            pid: 99999,
            stagedAppPath: prepared.stagedAppURL.path,
            targetAppPath: "/Applications/Lucentra.app",
            stagingDirPath: prepared.stagingDirectoryURL.path
        )
        XCTAssertTrue(script.contains("OLD_PID=99999"))
        XCTAssertTrue(script.contains("kill -0 \"$OLD_PID\""))
        XCTAssertTrue(script.contains("xattr -cr \"$TARGET_APP\""))
        XCTAssertTrue(script.contains("open -n \"$TARGET_APP\""))
    }

    func testReleaseNotesFormatterCleansGitHubReleaseMarkdown() {
        let raw = """
        # Lucentra Studio v1.3.0

        ## What's Changed

        ### ✨ New Features
        - feat: enhance UI of Studio slider and update center view (11bc566)
        - feat(export): add **ProRes 4444** preset with `alpha` support (a1b2c3d)

        ### 🐛 Bug Fixes
        - fix(ui): resolve [inspector](https://example.com) flicker on dark mode (9f8e7d6)

        ## Downloads (macOS 14+ Universal — Apple Silicon & Intel)

        - **`Lucentra-v1.3.0-macos-universal.dmg`** — Drag-and-drop installer.

        ### SHA-256 Checksums
        ```text
        deadbeef  Lucentra-v1.3.0-macos-universal.zip
        ```
        """

        let sections = ReleaseNotesFormatter.parse(raw)
        XCTAssertEqual(sections, [
            ReleaseNoteSection(
                title: "New Features",
                items: [
                    "Enhance UI of Studio slider and update center view",
                    "Add ProRes 4444 preset with alpha support"
                ]
            ),
            ReleaseNoteSection(
                title: "Bug Fixes",
                items: [
                    "Resolve inspector flicker on dark mode"
                ]
            )
        ])

        let plain = ReleaseNotesFormatter.formatPlainText(raw)
        XCTAssertFalse(plain.contains("#"))
        XCTAssertFalse(plain.contains("11bc566"))
        XCTAssertFalse(plain.contains("Downloads"))
        XCTAssertTrue(plain.contains("New Features\n• Enhance UI of Studio slider and update center view"))
    }

    func testReleaseNotesFormatterFallbackWhenEmpty() {
        let sections = ReleaseNotesFormatter.parse("   \n## Downloads\n- file.zip")
        XCTAssertEqual(sections, [
            ReleaseNoteSection(title: nil, items: ["Bug fixes and performance improvements."])
        ])
    }
}
