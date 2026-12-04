import SwiftUI
import LucentraCore

public struct UpdateCenterView: View {
    @ObservedObject public var updater: AppUpdateManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var hoveredID: String?
    @FocusState private var isRepoFieldFocused: Bool

    public init(updater: AppUpdateManager) {
        self.updater = updater
    }

    private var isBusy: Bool {
        switch updater.status {
        case .checking, .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerSection
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 16)

            hairlineDivider

            VStack(alignment: .leading, spacing: 14) {
                statusBody
                preferencesCard
            }
            .padding(20)

            hairlineDivider

            footerBar
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(Color(red: 0.082, green: 0.088, blue: 0.108))
        }
        .frame(width: 540)
        .background(Color(red: 0.098, green: 0.104, blue: 0.126))
        .preferredColorScheme(.dark)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 14) {
            headerEmblem

            VStack(alignment: .leading, spacing: 4) {
                Text("Lucentra Software Updates")
                    .font(.system(size: 16, weight: .bold))

                HStack(spacing: 6) {
                    statusPill("v\(updater.currentVersion.description)", tint: .orange)
                    Text("·")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    Text("GitHub Releases")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    if !updater.isRunningPackagedApp {
                        statusPill("SwiftPM Dev", tint: nil)
                    }
                }
            }

            Spacer(minLength: 8)

            closeButton
        }
    }

    private var headerEmblem: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return ZStack {
            shape.fill(Color(red: 0.145, green: 0.153, blue: 0.185))
            shape.fill(
                LinearGradient(
                    colors: [Color.orange.opacity(0.24), Color.orange.opacity(0.04)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.orange)
        }
        .frame(width: 44, height: 44)
        .overlay(shape.strokeBorder(Color.orange.opacity(0.32), lineWidth: 1))
    }

    private var closeButton: some View {
        let hovered = hoveredID == "headerClose"
        let fg: Color = hovered ? .primary : .secondary
        let bg: Color = Color.white.opacity(hovered ? 0.14 : 0.06)

        return Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 11.5, weight: .bold))
                .foregroundStyle(fg)
                .frame(width: 28, height: 28)
                .background(bg, in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(UpdateCenterPressButtonStyle(reduceMotion: reduceMotion))
        .keyboardShortcut(.cancelAction)
        .onHover { hovering in
            updateHover("headerClose", hovering: hovering)
        }
        .help("Close")
    }

    // MARK: - Dynamic Status Body

    @ViewBuilder
    private var statusBody: some View {
        switch updater.status {
        case .idle:
            idleStatusCard
        case .checking:
            checkingStatusCard
        case .upToDate(let current):
            upToDateCard(current: current)
        case .available(let candidate):
            availableCard(candidate)
        case .downloading(let candidate, let progress, let written, let total):
            downloadingCard(candidate: candidate, progress: progress, written: written, total: total)
        case .verifying(let candidate):
            verifyingCard(candidate)
        case .readyToInstall(let prepared):
            readyToInstallCard(prepared)
        case .installing(let prepared):
            installingCard(prepared)
        case .error(let msg):
            errorCard(msg)
        }
    }

    private var idleStatusCard: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 12) {
            statusIconBadge("sparkles", tint: .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Ready to Check for Updates")
                    .font(.system(size: 13, weight: .semibold))
                Text("Click Check Now to query GitHub Releases for newer builds of Lucentra.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.white.opacity(0.035), in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private var checkingStatusCard: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.orange.opacity(0.14))
                ProgressView().controlSize(.small)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text("Checking GitHub Releases…")
                    .font(.system(size: 13, weight: .semibold))
                Text("api.github.com/repos/\(updater.githubRepo)/releases")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.white.opacity(0.035), in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func upToDateCard(current: SemanticVersion) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 12) {
            statusIconBadge("checkmark.seal.fill", tint: .green)
            VStack(alignment: .leading, spacing: 2) {
                Text("Lucentra is Up to Date")
                    .font(.system(size: 13.5, weight: .semibold))
                Text("You are running the latest release (v\(current.description)).")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.green.opacity(0.08), in: shape)
        .overlay(shape.strokeBorder(Color.green.opacity(0.26), lineWidth: 1))
    }

    private func availableCard(_ candidate: ReleaseUpdateCandidate) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                statusIconBadge("arrow.down.circle.fill", tint: .orange)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Update Available: \(candidate.title)")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.primary)

                    HStack(spacing: 6) {
                        statusPill("v\(updater.currentVersion.description) → \(candidate.version.tagString)", tint: .orange)
                        statusPill(candidate.formattedSize, tint: nil)
                    }
                }

                Spacer(minLength: 8)

                Link(destination: candidate.releasePageURL) {
                    HStack(spacing: 4) {
                        Text("GitHub")
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.orange.opacity(0.12), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.orange.opacity(0.28), lineWidth: 1))
                }
            }

            releaseNotesBox(candidate.releaseNotes)

            HStack(spacing: 10) {
                prominentActionButton(
                    id: "downloadAndInstall",
                    title: "Download & Close App to Update",
                    systemImage: "arrow.down.circle.fill",
                    tint: .orange
                ) {
                    updater.startDownload(candidate: candidate, closeAndInstallImmediately: true)
                }

                secondaryActionButton(
                    id: "downloadOnly",
                    title: "Download Only",
                    systemImage: nil,
                    tint: nil
                ) {
                    updater.startDownload(candidate: candidate, closeAndInstallImmediately: false)
                }
            }
        }
        .padding(14)
        .background(Color.orange.opacity(0.08), in: shape)
        .overlay(shape.strokeBorder(Color.orange.opacity(0.28), lineWidth: 1))
    }

    private func releaseNotesBox(_ rawNotes: String) -> some View {
        let sections = ReleaseNotesFormatter.parse(rawNotes)
        let notesShape = RoundedRectangle(cornerRadius: 9, style: .continuous)

        return VStack(alignment: .leading, spacing: 8) {
            Text("WHAT'S CHANGED")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Color.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                        releaseNoteSectionView(section)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            }
            .frame(height: 92)
        }
        .padding(11)
        .background(Color.black.opacity(0.32), in: notesShape)
        .overlay(notesShape.strokeBorder(Color.white.opacity(0.07), lineWidth: 1))
    }

    private func releaseNoteSectionView(_ section: ReleaseNoteSection) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if let title = section.title {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.primary.opacity(0.95))
            }

            ForEach(Array(section.items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text("•")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.orange.opacity(0.85))
                    Text(item)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.primary.opacity(0.86))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func downloadingCard(
        candidate: ReleaseUpdateCandidate,
        progress: Double,
        written: Int64,
        total: Int64
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let bytesText = "\(ByteCountFormatter.string(fromByteCount: written, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))"

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.mini)
                    Text("Downloading \(candidate.asset.name)…")
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Text("\(Int(progress * 100))%")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.orange)
            }

            ProgressView(value: progress)
                .tint(.orange)

            HStack {
                Text(bytesText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                secondaryActionButton(
                    id: "cancelDownload",
                    title: "Cancel",
                    systemImage: nil,
                    tint: .red,
                    height: 26
                ) {
                    updater.cancelDownload()
                }
            }
        }
        .padding(14)
        .background(Color.orange.opacity(0.07), in: shape)
        .overlay(shape.strokeBorder(Color.orange.opacity(0.24), lineWidth: 1))
    }

    private func verifyingCard(_ candidate: ReleaseUpdateCandidate) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.orange.opacity(0.14))
                ProgressView().controlSize(.small)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text("Verifying Package Integrity…")
                    .font(.system(size: 13, weight: .semibold))
                Text("Checking SHA-256 checksum & unpacking \(candidate.asset.name)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.white.opacity(0.04), in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.09), lineWidth: 1))
    }

    private func readyToInstallCard(_ prepared: PreparedUpdate) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let calloutShape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let shaPrefix = String(prepared.verifiedSHA256.prefix(12))
        let verificationLabel = prepared.checksumMatchedManifest
            ? "SHA-256 verified against SHA256SUMS.txt"
            : "Bundle integrity verified"

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                statusIconBadge("checkmark.shield.fill", tint: .green)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Lucentra \(prepared.candidate.version.tagString) Ready to Install")
                        .font(.system(size: 14, weight: .bold))

                    HStack(spacing: 6) {
                        Text(verificationLabel)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        statusPill("\(shaPrefix)…", tint: .green)
                    }
                }
                Spacer(minLength: 0)
            }

            if updater.isRunningPackagedApp {
                Text("Lucentra will close, swap in the new bundle atomically, and relaunch automatically.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                prominentActionButton(
                    id: "applyUpdate",
                    title: "Close App & Apply Update Now",
                    systemImage: "power.circle.fill",
                    tint: .green
                ) {
                    updater.quitAndInstallUpdate(prepared)
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .padding(.top, 1)

                    Text("Running from SwiftPM (`swift run`). Install Lucentra.app via `make install` for one-click in-place self-replacement, or reveal the staged bundle below.")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.orange.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.08), in: calloutShape)
                .overlay(calloutShape.strokeBorder(Color.orange.opacity(0.22), lineWidth: 1))

                secondaryActionButton(
                    id: "revealStaged",
                    title: "Reveal Staged Lucentra.app in Finder",
                    systemImage: "folder.fill",
                    tint: nil,
                    height: 32
                ) {
                    updater.revealStagedUpdateInFinder(prepared)
                }
            }
        }
        .padding(14)
        .background(Color.green.opacity(0.08), in: shape)
        .overlay(shape.strokeBorder(Color.green.opacity(0.28), lineWidth: 1))
    }

    private func installingCard(_ prepared: PreparedUpdate) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.orange.opacity(0.16))
                ProgressView().controlSize(.small)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text("Installing Lucentra \(prepared.candidate.version.tagString)…")
                    .font(.system(size: 13, weight: .semibold))
                Text("Closing Lucentra to apply the update and relaunch.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.orange.opacity(0.10), in: shape)
        .overlay(shape.strokeBorder(Color.orange.opacity(0.28), lineWidth: 1))
    }

    private func errorCard(_ msg: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(alignment: .top, spacing: 12) {
            statusIconBadge("exclamationmark.triangle.fill", tint: .red)
            VStack(alignment: .leading, spacing: 4) {
                Text("Update Check Error")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.red)
                Text(msg)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.red.opacity(0.09), in: shape)
        .overlay(shape.strokeBorder(Color.red.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Preferences Card

    private var preferencesCard: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        return VStack(alignment: .leading, spacing: 12) {
            Text("UPDATE SOURCE & BEHAVIOR")
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)

            repoInputRow

            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 1)

            VStack(spacing: 10) {
                preferenceToggleRow(
                    title: "Check GitHub Releases automatically on launch",
                    isOn: $updater.autoCheckOnLaunch
                )
                preferenceToggleRow(
                    title: "Automatically close Lucentra & install after download",
                    isOn: $updater.autoInstallAfterDownload
                )
                preferenceToggleRow(
                    title: "Include pre-release builds",
                    isOn: $updater.includePrereleases
                )
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.035), in: shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private var repoInputRow: some View {
        let inputShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let borderColor: Color = isRepoFieldFocused
            ? Color.orange.opacity(0.65)
            : Color.white.opacity(0.11)
        let iconColor: Color = isRepoFieldFocused ? Color.orange : Color.secondary

        return HStack(spacing: 10) {
            Text("GitHub Repo")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 82, alignment: .leading)

            HStack(spacing: 6) {
                Image(systemName: "link")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(iconColor)

                TextField("owner/repo", text: $updater.githubRepo)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                    .focused($isRepoFieldFocused)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.black.opacity(0.28), in: inputShape)
            .overlay(inputShape.strokeBorder(borderColor, lineWidth: 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isRepoFieldFocused)
        }
    }

    private func preferenceToggleRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.9))
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(.orange)
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                if let checked = updater.lastCheckedAt {
                    Text("Last checked \(checked.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Not checked yet")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            secondaryActionButton(
                id: "closeFooter",
                title: "Done",
                systemImage: nil,
                tint: nil,
                height: 32
            ) {
                dismiss()
            }

            prominentActionButton(
                id: "checkNow",
                title: isBusy ? "Checking…" : "Check Now",
                systemImage: "arrow.clockwise",
                tint: .orange,
                height: 32,
                disabled: isBusy
            ) {
                Task { await updater.checkForUpdates(silentIfUpToDate: false) }
            }
        }
    }

    // MARK: - Reusable Darkroom Primitives

    private func statusIconBadge(_ systemImage: String, tint: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return ZStack {
            shape.fill(tint.opacity(0.15))
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
        }
        .frame(width: 34, height: 34)
        .overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    private func statusPill(_ text: String, tint: Color?) -> some View {
        let fg: Color = tint ?? .secondary
        let bg: Color = (tint ?? Color.white).opacity(tint == nil ? 0.07 : 0.14)
        return Text(text)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(bg, in: Capsule())
            .fixedSize()
    }

    private func prominentActionButton(
        id: String,
        title: String,
        systemImage: String?,
        tint: Color,
        height: CGFloat = 34,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let hovered = hoveredID == id && !disabled
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let bgOpacity: Double = disabled ? 0.42 : (hovered ? 1.0 : 0.90)
        let strokeOpacity: Double = hovered ? 0.28 : 0.16

        return Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 12, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: height)
            .background(tint.opacity(bgOpacity), in: shape)
            .overlay(shape.strokeBorder(Color.white.opacity(strokeOpacity), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(UpdateCenterPressButtonStyle(reduceMotion: reduceMotion))
        .disabled(disabled)
        .onHover { hovering in
            updateHover(id, hovering: hovering)
        }
    }

    private func secondaryActionButton(
        id: String,
        title: String,
        systemImage: String?,
        tint: Color?,
        height: CGFloat = 34,
        action: @escaping () -> Void
    ) -> some View {
        let hovered = hoveredID == id
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let fg: Color
        if let tint {
            fg = hovered ? tint : tint.opacity(0.9)
        } else {
            fg = hovered ? Color.primary : Color.primary.opacity(0.86)
        }
        let bg: Color = (tint ?? Color.white).opacity(
            hovered ? (tint == nil ? 0.13 : 0.20) : (tint == nil ? 0.065 : 0.12)
        )
        let border: Color = (tint ?? Color.white).opacity(hovered ? 0.26 : 0.13)

        return Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11.5, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 13)
            .frame(height: height)
            .background(bg, in: shape)
            .overlay(shape.strokeBorder(border, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(UpdateCenterPressButtonStyle(reduceMotion: reduceMotion))
        .onHover { hovering in
            updateHover(id, hovering: hovering)
        }
    }

    private func updateHover(_ id: String, hovering: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
            hoveredID = hovering ? id : (hoveredID == id ? nil : hoveredID)
        }
    }
}

private struct UpdateCenterPressButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
