import Foundation
import AppKit

public enum UpdateStatus: Equatable {
    case idle
    case checking
    case upToDate(SemanticVersion)
    case available(ReleaseUpdateCandidate)
    case downloading(ReleaseUpdateCandidate, progress: Double, writtenBytes: Int64, totalBytes: Int64)
    case verifying(ReleaseUpdateCandidate)
    case readyToInstall(PreparedUpdate)
    case installing(PreparedUpdate)
    case error(String)

    public var hasUpdateBadge: Bool {
        switch self {
        case .available, .downloading, .verifying, .readyToInstall:
            return true
        default:
            return false
        }
    }
}

@MainActor
public final class AppUpdateManager: NSObject, ObservableObject {
    @Published public var status: UpdateStatus = .idle
    @Published public var githubRepo: String {
        didSet { UserDefaults.standard.set(githubRepo, forKey: Keys.githubRepo) }
    }
    @Published public var autoCheckOnLaunch: Bool {
        didSet { UserDefaults.standard.set(autoCheckOnLaunch, forKey: Keys.autoCheckOnLaunch) }
    }
    @Published public var autoInstallAfterDownload: Bool {
        didSet { UserDefaults.standard.set(autoInstallAfterDownload, forKey: Keys.autoInstallAfterDownload) }
    }
    @Published public var includePrereleases: Bool {
        didSet { UserDefaults.standard.set(includePrereleases, forKey: Keys.includePrereleases) }
    }
    @Published public var lastCheckedAt: Date?

    public let currentVersion: SemanticVersion
    private let releaseService: GitHubReleaseService
    private var downloadSession: URLSession?
    private var activeDownloadTask: URLSessionDownloadTask?
    private var activeCandidate: ReleaseUpdateCandidate?
    private var downloadedFileTempURL: URL?

    private enum Keys {
        static let githubRepo = "Lucentra.Updates.GitHubRepo"
        static let autoCheckOnLaunch = "Lucentra.Updates.AutoCheckOnLaunch"
        static let autoInstallAfterDownload = "Lucentra.Updates.AutoInstallAfterDownload"
        static let includePrereleases = "Lucentra.Updates.IncludePrereleases"
    }

    public init(releaseService: GitHubReleaseService = GitHubReleaseService()) {
        self.releaseService = releaseService

        let infoVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        self.currentVersion = SemanticVersion(parsing: infoVersion) ?? SemanticVersion(major: 1, minor: 0, patch: 0)

        let defaultRepo = Bundle.main.infoDictionary?["LucentraGitHubRepo"] as? String ?? "kobenguyent/Lucentra"
        self.githubRepo = UserDefaults.standard.string(forKey: Keys.githubRepo) ?? defaultRepo
        self.autoCheckOnLaunch = UserDefaults.standard.object(forKey: Keys.autoCheckOnLaunch) as? Bool ?? true
        self.autoInstallAfterDownload = UserDefaults.standard.object(forKey: Keys.autoInstallAfterDownload) as? Bool ?? true
        self.includePrereleases = UserDefaults.standard.object(forKey: Keys.includePrereleases) as? Bool ?? false

        super.init()
    }

    public var isRunningPackagedApp: Bool {
        SelfUpdateInstaller.resolveInstallTarget() != nil
    }

    public func checkForUpdates(silentIfUpToDate: Bool = false) async {
        if case .downloading = status { return }
        if case .installing = status { return }

        status = .checking
        do {
            let candidate = try await releaseService.fetchLatestCandidate(
                repo: githubRepo,
                includePrereleases: includePrereleases
            )
            lastCheckedAt = Date()
            if candidate.version > currentVersion {
                status = .available(candidate)
            } else {
                status = silentIfUpToDate ? .idle : .upToDate(currentVersion)
            }
        } catch {
            lastCheckedAt = Date()
            if silentIfUpToDate {
                status = .idle
            } else {
                status = .error(error.localizedDescription)
            }
        }
    }

    public func startDownload(candidate: ReleaseUpdateCandidate, closeAndInstallImmediately: Bool? = nil) {
        if let explicit = closeAndInstallImmediately {
            autoInstallAfterDownload = explicit
        }
        cancelDownload()
        activeCandidate = candidate
        status = .downloading(candidate, progress: 0, writtenBytes: 0, totalBytes: candidate.asset.size)

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 600
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        downloadSession = session

        var request = URLRequest(url: candidate.asset.browserDownloadURL)
        request.setValue("Lucentra-macOS-Updater/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        let task = session.downloadTask(with: request)
        activeDownloadTask = task
        task.resume()
    }

    public func cancelDownload() {
        activeDownloadTask?.cancel()
        activeDownloadTask = nil
        downloadSession?.invalidateAndCancel()
        downloadSession = nil
        if let candidate = activeCandidate, case .downloading = status {
            status = .available(candidate)
        }
    }

    /// Launches the detached swap-and-relaunch installer and terminates the current running app immediately.
    public func quitAndInstallUpdate(_ prepared: PreparedUpdate) {
        status = .installing(prepared)
        do {
            _ = try SelfUpdateInstaller.launchDetachedUpdater(prepared: prepared)
            // Give the detached shell spawner a brief moment before terminating cleanly
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                NSApplication.shared.terminate(nil)
            }
        } catch {
            status = .error(error.localizedDescription)
        }
    }

    public func revealStagedUpdateInFinder(_ prepared: PreparedUpdate) {
        NSWorkspace.shared.activateFileViewerSelecting([prepared.stagedAppURL])
    }

    private func handleDownloadFinished(tempFileURL: URL, candidate: ReleaseUpdateCandidate) async {
        status = .verifying(candidate)
        do {
            var expectedHash: String?
            if let checksumAsset = candidate.checksumAsset {
                expectedHash = try? await releaseService.fetchExpectedSHA256(
                    for: candidate.asset.name,
                    from: checksumAsset
                )
            }

            let prepared = try await Task.detached(priority: .userInitiated) {
                try SelfUpdateInstaller.stageDownloadedArchive(
                    archiveURL: tempFileURL,
                    candidate: candidate,
                    expectedSHA256: expectedHash
                )
            }.value

            try? FileManager.default.removeItem(at: tempFileURL)
            status = .readyToInstall(prepared)

            // Automatically close current app to update once downloaded & verified (when packaged as .app)
            if autoInstallAfterDownload && isRunningPackagedApp {
                quitAndInstallUpdate(prepared)
            }
        } catch {
            try? FileManager.default.removeItem(at: tempFileURL)
            status = .error(error.localizedDescription)
        }
    }
}

extension AppUpdateManager: URLSessionDownloadDelegate {
    nonisolated public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        Task { @MainActor in
            guard let candidate = self.activeCandidate else { return }
            let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : max(1, candidate.asset.size)
            let progress = max(0.0, min(1.0, Double(totalBytesWritten) / Double(expected)))
            self.status = .downloading(
                candidate,
                progress: progress,
                writtenBytes: totalBytesWritten,
                totalBytes: expected
            )
        }
    }

    nonisolated public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        // Must synchronously copy the temp file out before URLSession deletes `location` upon return!
        let preserved = FileManager.default.temporaryDirectory
            .appendingPathComponent("lucentra-dl-\(UUID().uuidString)-\(downloadTask.originalRequest?.url?.lastPathComponent ?? "update.zip")")
        do {
            try FileManager.default.copyItem(at: location, to: preserved)
            Task { @MainActor in
                self.downloadedFileTempURL = preserved
                guard let candidate = self.activeCandidate else { return }
                self.downloadSession?.finishTasksAndInvalidate()
                self.downloadSession = nil
                self.activeDownloadTask = nil
                await self.handleDownloadFinished(tempFileURL: preserved, candidate: candidate)
            }
        } catch {
            Task { @MainActor in
                self.status = .error("Could not save downloaded update file: \(error.localizedDescription)")
            }
        }
    }

    nonisolated public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain && nsErr.code == NSURLErrorCancelled {
            return
        }
        Task { @MainActor in
            self.downloadSession?.invalidateAndCancel()
            self.downloadSession = nil
            self.activeDownloadTask = nil
            self.status = .error("Download failed: \(error.localizedDescription)")
        }
    }
}
