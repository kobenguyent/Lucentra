import SwiftUI
import AppKit
import LucentraCore

@MainActor
final class LucentraAppDelegate: NSObject, NSApplicationDelegate {
    private var onOpenURLs: (([URL]) -> Void)?
    private var pendingURLs: [URL] = []

    func setOpenHandler(_ handler: @escaping ([URL]) -> Void) {
        self.onOpenURLs = handler
        if !pendingURLs.isEmpty {
            let urls = pendingURLs
            pendingURLs.removeAll()
            handler(urls)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if !pendingURLs.isEmpty, let handler = onOpenURLs {
            let urls = pendingURLs
            pendingURLs.removeAll()
            handler(urls)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        NSApp.activate(ignoringOtherApps: true)
        if let handler = onOpenURLs {
            handler(urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct LucentraApp: App {
    @NSApplicationDelegateAdaptor(LucentraAppDelegate.self) private var appDelegate
    @StateObject private var vm = StudioViewModel()
    @StateObject private var updater = AppUpdateManager()

    var body: some Scene {
        Window("Lucentra Studio", id: "studio") {
            StudioWorkspaceView(vm: vm, updater: updater)
                .frame(minWidth: 1120, minHeight: 720)
                .onAppear {
                    appDelegate.setOpenHandler { urls in
                        if let first = urls.first {
                            Task { await vm.openURL(first) }
                        }
                    }
                    // Check CLI file argument if launched from terminal (`Lucentra /path/to/file.jpg`)
                    let args = CommandLine.arguments.dropFirst()
                    if let firstArg = args.first, !firstArg.hasPrefix("-"), FileManager.default.fileExists(atPath: firstArg) {
                        Task { await vm.openURL(URL(fileURLWithPath: firstArg)) }
                    }
                    // Automatic GitHub Releases update check on startup
                    if updater.autoCheckOnLaunch {
                        Task {
                            try? await Task.sleep(nanoseconds: 1_500_000_000)
                            await updater.checkForUpdates(silentIfUpToDate: true)
                        }
                    }
                }
        }
        .defaultSize(width: 1360, height: 860)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    vm.showUpdateSheet = true
                    Task { await updater.checkForUpdates(silentIfUpToDate: false) }
                }
            }

            CommandGroup(replacing: .newItem) {
                Button("Open Photo or Movie…") {
                    vm.presentOpenPanel()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("Open Calibrated Sample Photo") {
                    vm.createAndOpenSamplePhoto()
                }

                Divider()

                Button("Save Project (.lucentra)…") {
                    vm.saveProjectPanel()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!vm.hasMediaLoaded)

                Button("Export Edited Media…") {
                    vm.showExportSheet = true
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!vm.hasMediaLoaded)
            }

            CommandGroup(replacing: .undoRedo) {
                Button(vm.history.undoLabel.map { "Undo \($0)" } ?? "Undo") {
                    vm.undo()
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!vm.history.canUndo)

                Button(vm.history.redoLabel.map { "Redo \($0)" } ?? "Redo") {
                    vm.redo()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!vm.history.canRedo)

                Divider()

                Button("Copy Adjustments") {
                    vm.copyAdjustments()
                }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(!vm.hasMediaLoaded)

                Button("Paste Adjustments") {
                    vm.pasteAdjustments()
                }
                .keyboardShortcut("v", modifiers: [.command, .option])
                .disabled(vm.clipboardSettings == nil || !vm.hasMediaLoaded)
            }

            CommandMenu("Studio") {
                Button("Smart Auto-Enhance") {
                    vm.autoEnhance()
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(!vm.hasMediaLoaded)

                Button("Import .cube 3D LUT…") {
                    vm.importCubeLUT()
                }
                .disabled(!vm.hasMediaLoaded)

                Button("Add Text / Watermark Layer") {
                    vm.addTextOverlay()
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(!vm.hasMediaLoaded)

                Divider()

                Button("Toggle Before / After Split") {
                    vm.showBeforeAfterSplit.toggle()
                }
                .keyboardShortcut("\\", modifiers: .command)
                .disabled(vm.mediaKind != .photo)

                Button("Toggle Live RGB Histogram HUD") {
                    vm.showHistogramOverlay.toggle()
                }
                .keyboardShortcut("h", modifiers: [.command, .option])
                .disabled(!vm.hasMediaLoaded)

                Divider()

                Button("Reset All Visual Adjustments") {
                    vm.resetAllEdits()
                }
                .disabled(!vm.hasMediaLoaded)
            }

            CommandMenu("Movie") {
                Button(vm.isPlaying ? "Pause" : "Play") {
                    vm.togglePlayPause()
                }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(vm.mediaKind != .movie)

                Button("Step Forward 1 Frame") {
                    vm.stepFrame(forward: true)
                }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .disabled(vm.mediaKind != .movie)

                Button("Step Backward 1 Frame") {
                    vm.stepFrame(forward: false)
                }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .disabled(vm.mediaKind != .movie)

                Divider()

                Button("Mark In at Playhead") {
                    vm.setMarkInAtPlayhead()
                }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(vm.mediaKind != .movie)

                Button("Split Clip at Playhead") {
                    vm.splitTimelineAtPlayhead()
                }
                .keyboardShortcut("b", modifiers: .command)
                .disabled(vm.mediaKind != .movie)

                Button("Mark Out at Playhead") {
                    vm.setMarkOutAtPlayhead()
                }
                .keyboardShortcut("o", modifiers: [.command, .option])
                .disabled(vm.mediaKind != .movie)

                Button("Append Another Clip…") {
                    vm.appendMovieClipPanel()
                }
                .disabled(vm.mediaKind != .movie)

                Button("Blur / Edit Region on This Frame Only") {
                    vm.addRegionEdit(effect: .gaussianBlur, singleFrameOnly: true)
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(vm.mediaKind != .movie)

                Button("Capture Current Frame as Photo") {
                    vm.extractCurrentVideoFrameToPhoto()
                }
                .disabled(vm.mediaKind != .movie)
            }
        }
    }
}
