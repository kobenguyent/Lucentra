import SwiftUI
import LucentraCore

public struct UpdateCenterView: View {
    @ObservedObject public var updater: AppUpdateManager
    @Environment(\.dismiss) private var dismiss

    public init(updater: AppUpdateManager) {
        self.updater = updater
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(
                            LinearGradient(
                                colors: [Color.orange, Color.pink, Color.cyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 44, height: 44)
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Lucentra Software Updates")
                        .font(.title3.weight(.bold))
                    Text("Installed version v\(updater.currentVersion.description) · GitHub Releases")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Divider()

            // Dynamic Status Body
            statusBody

            Divider()

            // Repository & Auto-Update Preferences
            VStack(alignment: .leading, spacing: 8) {
                Text("Update Source & Behavior")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)

                HStack {
                    Text("GitHub Repo")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("owner/repo", text: $updater.githubRepo)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                }

                Toggle("Check GitHub Releases automatically on launch", isOn: $updater.autoCheckOnLaunch)
                    .font(.caption)
                    .tint(.orange)

                Toggle("Automatically close Lucentra & install once download finishes", isOn: $updater.autoInstallAfterDownload)
                    .font(.caption)
                    .tint(.orange)

                Toggle("Include pre-release builds", isOn: $updater.includePrereleases)
                    .font(.caption)
                    .tint(.orange)
            }
            .padding(12)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))

            HStack {
                if let checked = updater.lastCheckedAt {
                    Text("Last checked: \(checked.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    Task { await updater.checkForUpdates(silentIfUpToDate: false) }
                } label: {
                    Label("Check Now", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(isBusy)
            }
        }
        .padding(20)
        .frame(width: 520)
        .background(Color(red: 0.11, green: 0.12, blue: 0.145))
    }

    private var isBusy: Bool {
        switch updater.status {
        case .checking, .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }

    @ViewBuilder
    private var statusBody: some View {
        switch updater.status {
        case .idle:
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(.orange)
                Text("Click Check Now to query GitHub Releases for newer builds of Lucentra.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))

        case .checking:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Checking https://api.github.com/repos/\(updater.githubRepo)/releases…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))

        case .upToDate(let current):
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title3)
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lucentra is up to date!")
                        .font(.callout.weight(.semibold))
                    Text("You are running the latest version (v\(current.description)).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

        case .available(let candidate):
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update Available: \(candidate.title)")
                            .font(.callout.weight(.bold))
                            .foregroundStyle(.orange)
                        Text("v\(updater.currentVersion.description) → \(candidate.version.tagString) · \(candidate.asset.name) (\(candidate.formattedSize))")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Link("View on GitHub", destination: candidate.releasePageURL)
                        .font(.caption)
                }

                ScrollView {
                    Text(candidate.releaseNotes)
                        .font(.caption)
                        .foregroundStyle(.primary.opacity(0.9))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(height: 110)
                .padding(8)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))

                HStack {
                    Button {
                        updater.startDownload(candidate: candidate, closeAndInstallImmediately: true)
                    } label: {
                        Label("Download & Close App to Update", systemImage: "arrow.down.circle.fill")
                            .fontWeight(.semibold)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)

                    Button("Download Only") {
                        updater.startDownload(candidate: candidate, closeAndInstallImmediately: false)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(12)
            .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))

        case .downloading(let candidate, let progress, let written, let total):
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Downloading \(candidate.asset.name)…")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text("\(Int(progress * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.orange)
                }
                ProgressView(value: progress)
                    .tint(.orange)
                HStack {
                    Text("\(ByteCountFormatter.string(fromByteCount: written, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel", role: .destructive) {
                        updater.cancelDownload()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))

        case .verifying(let candidate):
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Verifying SHA-256 checksum & unpacking \(candidate.asset.name)…")
                    .font(.caption)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))

        case .readyToInstall(let prepared):
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "checkmark.shield.fill")
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Lucentra \(prepared.candidate.version.tagString) Ready to Install")
                            .font(.callout.weight(.bold))
                        Text(prepared.checksumMatchedManifest
                             ? "SHA-256 verified against SHA256SUMS.txt (\(prepared.verifiedSHA256.prefix(12))…)"
                             : "Bundle verified (\(prepared.verifiedSHA256.prefix(12))…)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }

                if updater.isRunningPackagedApp {
                    Text("Lucentra will close, swap in the new version atomically, and relaunch automatically.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    Button {
                        updater.quitAndInstallUpdate(prepared)
                    } label: {
                        Label("Close App & Apply Update Now", systemImage: "power.circle.fill")
                            .fontWeight(.semibold)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                } else {
                    Text("You are running from SwiftPM (`swift run`). Install Lucentra.app via `make install` for one-click in-place self-replacement, or reveal the unpacked update below.")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                    Button("Reveal Staged Lucentra.app in Finder") {
                        updater.revealStagedUpdateInFinder(prepared)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(12)
            .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

        case .installing(let prepared):
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Closing Lucentra to install \(prepared.candidate.version.tagString) and relaunch…")
                    .font(.caption.weight(.semibold))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))

        case .error(let msg):
            VStack(alignment: .leading, spacing: 6) {
                Label("Update Check Error", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.red)
                Text(msg)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}
