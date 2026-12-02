import Foundation
import CryptoKit

public struct PreparedUpdate: Equatable, Sendable {
    public let candidate: ReleaseUpdateCandidate
    public let stagedAppURL: URL
    public let stagingDirectoryURL: URL
    public let verifiedSHA256: String
    public let checksumMatchedManifest: Bool

    public init(
        candidate: ReleaseUpdateCandidate,
        stagedAppURL: URL,
        stagingDirectoryURL: URL,
        verifiedSHA256: String,
        checksumMatchedManifest: Bool
    ) {
        self.candidate = candidate
        self.stagedAppURL = stagedAppURL
        self.stagingDirectoryURL = stagingDirectoryURL
        self.verifiedSHA256 = verifiedSHA256
        self.checksumMatchedManifest = checksumMatchedManifest
    }
}

public enum SelfUpdateError: LocalizedError, Sendable {
    case checksumMismatch(expected: String, actual: String)
    case extractionFailed(String)
    case appBundleNotFoundInArchive
    case invalidAppBundle(String)
    case notRunningFromAppBundle
    case failedToLaunchUpdater(String)

    public var errorDescription: String? {
        switch self {
        case .checksumMismatch(let expected, let actual):
            return "SHA-256 verification failed! Expected \(expected.prefix(16))…, got \(actual.prefix(16))…."
        case .extractionFailed(let detail):
            return "Failed to unpack downloaded update: \(detail)"
        case .appBundleNotFoundInArchive:
            return "The downloaded archive does not contain a Lucentra.app bundle."
        case .invalidAppBundle(let detail):
            return "Downloaded app bundle failed integrity validation: \(detail)"
        case .notRunningFromAppBundle:
            return "Self-update installation requires running Lucentra as a packaged .app bundle (e.g. via `make install`)."
        case .failedToLaunchUpdater(let detail):
            return "Could not launch the detached update installer: \(detail)"
        }
    }
}

public enum SelfUpdateInstaller {
    public static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 1024 * 1024)
            if let data = chunk, !data.isEmpty {
                hasher.update(data: data)
            } else {
                break
            }
        }
        let digest = hasher.finalize()
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Verifies checksum (when manifest provided), extracts .zip or .dmg into a clean staging folder,
    /// validates the .app bundle structure, and strips quarantine attributes.
    public static func stageDownloadedArchive(
        archiveURL: URL,
        candidate: ReleaseUpdateCandidate,
        expectedSHA256: String?
    ) throws -> PreparedUpdate {
        let actualHash = try sha256Hex(of: archiveURL)
        var matchedManifest = false
        if let expected = expectedSHA256?.lowercased(), !expected.isEmpty {
            guard actualHash.lowercased() == expected else {
                throw SelfUpdateError.checksumMismatch(expected: expected, actual: actualHash)
            }
            matchedManifest = true
        }

        let stagingRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("LucentraUpdate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: stagingRoot, withIntermediateDirectories: true)

        let ext = candidate.asset.name.lowercased().hasSuffix(".dmg") ? "dmg" : "zip"
        let stagedApp: URL
        if ext == "zip" {
            stagedApp = try extractZip(archiveURL: archiveURL, to: stagingRoot)
        } else {
            stagedApp = try extractDMG(archiveURL: archiveURL, to: stagingRoot)
        }

        try validateAppBundle(at: stagedApp)

        // Strip quarantine xattr so macOS allows immediate relaunch
        _ = runProcess("/usr/bin/xattr", arguments: ["-cr", stagedApp.path])

        return PreparedUpdate(
            candidate: candidate,
            stagedAppURL: stagedApp,
            stagingDirectoryURL: stagingRoot,
            verifiedSHA256: actualHash,
            checksumMatchedManifest: matchedManifest
        )
    }

    /// Resolves where the updated .app should be installed (replaces current running .app if running as bundle).
    public static func resolveInstallTarget(
        currentBundleURL: URL = Bundle.main.bundleURL
    ) -> URL? {
        guard currentBundleURL.pathExtension.lowercased() == "app" else {
            return nil
        }
        return currentBundleURL.standardizedFileURL
    }

    /// Generates a detached bash script that waits for the current app PID to exit,
    /// safely backs up the old bundle, swaps in the staged .app (with rollback on error and optional admin auth),
    /// clears quarantine, refreshes LaunchServices, and relaunches the newly updated app!
    public static func buildUpdaterScript(
        pid: Int32,
        stagedAppPath: String,
        targetAppPath: String,
        stagingDirPath: String
    ) -> String {
        let qStaged = shellQuote(stagedAppPath)
        let qTarget = shellQuote(targetAppPath)
        let qStaging = shellQuote(stagingDirPath)
        let qParent = shellQuote(URL(fileURLWithPath: targetAppPath).deletingLastPathComponent().path)

        return """
        #!/bin/bash
        set -euo pipefail

        OLD_PID=\(pid)
        STAGED_APP=\(qStaged)
        TARGET_APP=\(qTarget)
        STAGING_DIR=\(qStaging)
        TARGET_DIR=\(qParent)
        BACKUP_APP="${STAGING_DIR}/Lucentra.backup.app"

        # 1. Wait for the running app process to terminate cleanly
        for _ in $(seq 1 120); do
          if ! kill -0 "$OLD_PID" 2>/dev/null; then
            break
          fi
          sleep 0.25
        done

        # Force exit if still hanging after 30s
        if kill -0 "$OLD_PID" 2>/dev/null; then
          kill -TERM "$OLD_PID" 2>/dev/null || true
          sleep 1
        fi

        install_direct() {
          if [[ -d "$TARGET_APP" ]]; then
            mv "$TARGET_APP" "$BACKUP_APP"
          fi
          if ditto "$STAGED_APP" "$TARGET_APP"; then
            xattr -cr "$TARGET_APP" 2>/dev/null || true
            rm -rf "$BACKUP_APP"
            return 0
          else
            rm -rf "$TARGET_APP" 2>/dev/null || true
            if [[ -d "$BACKUP_APP" ]]; then
              mv "$BACKUP_APP" "$TARGET_APP"
            fi
            return 1
          fi
        }

        # 2. Perform atomic swap (direct if writable, otherwise prompt via macOS admin dialog)
        if [[ -w "$TARGET_DIR" ]] && { [[ ! -e "$TARGET_APP" ]] || [[ -w "$TARGET_APP" ]]; }; then
          install_direct
        else
          ADMIN_CMD="rm -rf \\"$TARGET_APP\\" && ditto \\"$STAGED_APP\\" \\"$TARGET_APP\\" && xattr -cr \\"$TARGET_APP\\""
          /usr/bin/osascript -e "do shell script \\"$ADMIN_CMD\\" with administrator privileges"
        fi

        # 3. Refresh LaunchServices registration
        LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
        if [[ -x "$LSREG" ]]; then
          "$LSREG" -f "$TARGET_APP" >/dev/null 2>&1 || true
        fi

        # 4. Relaunch the updated Lucentra app
        open -n "$TARGET_APP"

        # 5. Cleanup temporary staging directory & this script
        rm -rf "$STAGING_DIR" 2>/dev/null || true
        rm -f "$0" 2>/dev/null || true
        """
    }

    /// Writes and spawns the detached updater helper script.
    /// The caller should immediately terminate the current app (`NSApplication.shared.terminate(nil)`).
    public static func launchDetachedUpdater(
        prepared: PreparedUpdate,
        targetAppURL: URL? = nil,
        currentPID: Int32 = ProcessInfo.processInfo.processIdentifier
    ) throws -> URL {
        guard let target = targetAppURL ?? resolveInstallTarget() else {
            throw SelfUpdateError.notRunningFromAppBundle
        }

        let scriptContent = buildUpdaterScript(
            pid: currentPID,
            stagedAppPath: prepared.stagedAppURL.path,
            targetAppPath: target.path,
            stagingDirPath: prepared.stagingDirectoryURL.path
        )

        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("lucentra-apply-update-\(UUID().uuidString).sh")
        try scriptContent.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = ["-c", "nohup \(shellQuote(scriptURL.path)) >/dev/null 2>&1 </dev/null &"]
        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            throw SelfUpdateError.failedToLaunchUpdater(error.localizedDescription)
        }
        return scriptURL
    }

    // MARK: - Helpers

    private static func extractZip(archiveURL: URL, to stagingRoot: URL) throws -> URL {
        let unpackDir = stagingRoot.appendingPathComponent("unpacked", isDirectory: true)
        try FileManager.default.createDirectory(at: unpackDir, withIntermediateDirectories: true)

        let result = runProcess("/usr/bin/ditto", arguments: ["-xk", archiveURL.path, unpackDir.path])
        guard result.exitCode == 0 else {
            throw SelfUpdateError.extractionFailed(result.stderr.isEmpty ? "ditto exited with \(result.exitCode)" : result.stderr)
        }

        guard let foundApp = findAppBundle(in: unpackDir) else {
            throw SelfUpdateError.appBundleNotFoundInArchive
        }
        return foundApp
    }

    private static func extractDMG(archiveURL: URL, to stagingRoot: URL) throws -> URL {
        let mountPoint = stagingRoot.appendingPathComponent("dmg-mount", isDirectory: true)
        let copiedDir = stagingRoot.appendingPathComponent("unpacked", isDirectory: true)
        try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: copiedDir, withIntermediateDirectories: true)

        let attach = runProcess("/usr/bin/hdiutil", arguments: [
            "attach", archiveURL.path,
            "-nobrowse", "-readonly", "-quiet",
            "-mountpoint", mountPoint.path
        ])
        guard attach.exitCode == 0 else {
            throw SelfUpdateError.extractionFailed(attach.stderr.isEmpty ? "hdiutil attach failed" : attach.stderr)
        }
        defer {
            _ = runProcess("/usr/bin/hdiutil", arguments: ["detach", mountPoint.path, "-quiet", "-force"])
        }

        guard let mountedApp = findAppBundle(in: mountPoint) else {
            throw SelfUpdateError.appBundleNotFoundInArchive
        }
        let destApp = copiedDir.appendingPathComponent(mountedApp.lastPathComponent, isDirectory: true)
        let copyRes = runProcess("/usr/bin/ditto", arguments: [mountedApp.path, destApp.path])
        guard copyRes.exitCode == 0 else {
            throw SelfUpdateError.extractionFailed("Failed to copy .app from mounted DMG.")
        }
        return destApp
    }

    private static func findAppBundle(in directory: URL) -> URL? {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        for case let url as URL in enumerator {
            if url.pathExtension.lowercased() == "app" {
                return url
            }
        }
        return nil
    }

    private static func validateAppBundle(at appURL: URL) throws {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard FileManager.default.fileExists(atPath: plistURL.path),
              let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let execName = plist["CFBundleExecutable"] as? String, !execName.isEmpty else {
            throw SelfUpdateError.invalidAppBundle("Missing valid Contents/Info.plist or CFBundleExecutable.")
        }

        let execURL = appURL.appendingPathComponent("Contents/MacOS/\(execName)")
        guard FileManager.default.isExecutableFile(atPath: execURL.path) else {
            throw SelfUpdateError.invalidAppBundle("Missing executable binary at Contents/MacOS/\(execName).")
        }
    }

    private static func runProcess(_ path: String, arguments: [String]) -> (exitCode: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            return (-1, "", error.localizedDescription)
        }
        let outStr = String(data: outPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let errStr = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        return (proc.terminationStatus, outStr, errStr)
    }

    public static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
