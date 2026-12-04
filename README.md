<div align="center">

<img src="docs/images/app-icon.png" alt="Lucentra Studio App Icon" width="112" height="112" />

# Lucentra Studio

**Native, Metal-accelerated macOS darkroom for non-destructive photo & movie editing.**

Built with **SwiftUI**, **CoreImage**, **AVFoundation**, and **Apple Vision** — zero Electron, zero subscriptions, pure Apple Silicon & Intel performance.

[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-0F1116?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/kobenguyent/Lucentra/releases/latest)
[![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?style=for-the-badge&logo=swift&logoColor=white)](https://swift.org)
[![Metal GPU](https://img.shields.io/badge/Metal-Accelerated-F59E0B?style=for-the-badge&logo=apple&logoColor=111318)](#architecture)
[![CI](https://github.com/kobenguyent/Lucentra/actions/workflows/ci.yml/badge.svg?style=for-the-badge)](https://github.com/kobenguyent/Lucentra/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/kobenguyent/Lucentra?style=for-the-badge&color=F59E0B)](https://github.com/kobenguyent/Lucentra/releases/latest)
[![Docs](https://img.shields.io/badge/Docs-Liquid_Glass-38BDF8?style=for-the-badge&logo=githubpages&logoColor=0B0D12)](https://kobenguyent.github.io/Lucentra/)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E?style=for-the-badge)](LICENSE)

[Documentation](https://kobenguyent.github.io/Lucentra/) · [Features](#studio-editing-suite) · [Showcase](#visual-showcase) · [Formats](#supported-formats) · [Installation](#installation) · [Shortcuts](#keyboard-shortcuts) · [Architecture](#architecture) · [Auto-Update](#in-app-auto-update)

<br />

<img src="docs/images/hero-studio.jpg" alt="Lucentra Studio Darkroom Workspace" width="100%" />

</div>

---

## Why Lucentra Studio?

- **True Native Speed** — GPU-backed Metal & CoreImage rendering pipeline with instant scrubbing, live RGB + Luminance histograms, and real-time split-screen before/after comparison.
- **Photo & Movie in One Darkroom** — Grade Camera RAW photos, apply `.cube` 3D LUTs, isolate subjects with Apple Vision AI, or cut and retime multi-clip 4K ProRes timelines without leaving the app.
- **Non-Destructive `.lucentra` Projects** — Save and reopen lightweight JSON sidecar projects preserving your entire edit stack, timeline segments, brush strokes, and text overlays.
- **Zero-Friction Distribution** — Universal macOS (`arm64` + `x86_64`) builds, ad-hoc or local Keychain signing (no Apple Developer account required), and built-in SHA-256 verified auto-updates.

---

## Visual Showcase

### Cinema Color Grading, 3D LUTs & Live Scopes

Grade with **3-Way Lift / Gamma / Gain Cinema Color Wheels**, an interactive **5-Point Catmull-Rom Spline Tone Curve**, 16 curated studio looks, native **`.cube` 3D LUT** import, and a real-time **RGB + Luminance Histogram** with shadow/highlight clipping alerts.

<p align="center">
  <img src="docs/images/color-grading-showcase.jpg" alt="Cinema Color Grading, 3D LUTs and Live Scopes" width="100%" />
</p>

### Non-Linear Movie Timeline & Darkroom Export Studio

Cut, trim, split, reorder, and retime (`0.25×`–`4×`) multi-segment video timelines with live audio waveforms and background music mixing — then deliver masters in **Apple ProRes 422 / 422 HQ**, **H.264 / H.265 HEVC**, **Animated GIF**, **Display P3 JPEG/HEIC/TIFF**, or **Audio-Only M4A / WAV**.

<p align="center">
  <img src="docs/images/timeline-and-export.svg" alt="Non-Linear Movie Timeline and Darkroom Export Studio" width="100%" />
</p>

---

## Studio Editing Suite

| Module | Capabilities |
| :--- | :--- |
| **Light & Tone** | Smart Auto-Enhance, Exposure (EV), Contrast, Brightness, Highlights, Shadows, Whites, Blacks, Gamma, and an interactive **5-Point Spline Tone Curve**. |
| **Color & Cinema Grading** | White Balance (Kelvin & Tint), Vibrance, Saturation, Hue Shift, **3-Way Lift / Gamma / Gain Color Wheels**, Split Toning, Monochrome, Sepia, and Matte Film Fade. |
| **Looks & 3D LUTs** | 16 built-in studio presets (*Cinema*, *Analog Film*, *Portrait*, *Monochrome*, *Stylized*) plus native **`.cube` 3D LUT** import (DaVinci Resolve / Premiere / Adobe standard) with blend intensity control. |
| **Detail & Optics** | Sharpen Luminance, Clarity, Dehaze, Noise Reduction, Vignette (Intensity & Radius), Procedural Analog Film Grain, Cinema Halation / Bloom, and Gaussian Blur. |
| **Crop & Geometry** | Interactive crop box with aspect presets (`Free`, `Original`, `1:1`, `4:3`, `3:2`, `16:9`, `9:16`, `4:5`, `2.39:1` CinemaScope), composition guides (*Rule of Thirds*, *Golden Ratio*, *Crosshair*, *Diagonal*), Straighten (`-45°..+45°`), 90° rotate, H/V flip, and keystone perspective correction. |
| **AI Subject Isolation & Overlays** | Apple Vision foreground masking for one-click **DSLR Portrait Bokeh**, **Transparent Cutout**, **Studio Solid Backdrop**, and **Color Pop (B&W Background)**; draggable **Text / Title / Watermark** layers; freehand **Pen, Highlighter, and Mosaic Censor** brush. |
| **Non-Linear Movie Timeline** | Filmstrip scrubbing, live audio waveform visualization, Trim In/Out, Split Clip, multi-clip merge/reorder/delete, per-segment Speed Retime (`0.25×`–`4×`), Hard Cut / Dip-to-Black transitions, Master Volume, Mute, Audio Fade In/Out, BGM mixing, J/K/L shuttle, and **Capture Current Frame as Photo**. |
| **Scopes & History** | Real-time RGB + Luminance Histogram with clipping indicators, EXIF/Codec metadata inspector, Split-Screen Before/After wipe, Copy/Paste adjustments, and full named Undo/Redo history jump list. |

---

## Supported Formats

| Workflow | Formats & Options |
| :--- | :--- |
| **Photo Import** | `JPEG`, `PNG`, `HEIC / HEIF`, `TIFF`, `WebP`, `GIF`, `BMP`, `OpenEXR`, `PDF`, `PSD`, and Apple Camera RAW (`.dng`, `.cr2`, `.cr3`, `.nef`, `.arw`, `.raf`, `.orf`, `.rw2`) |
| **Photo Export** | `JPEG`, `PNG`, `HEIC`, `TIFF` (LZW lossless), `BMP`, `GIF`, `PDF` — with **Display P3 / sRGB / Adobe RGB** color profiles, Lanczos scaling (`Original`, `4K`, `2K`, `1080p`, `Custom`), quality control, EXIF preservation, and optional GPS stripping |
| **Movie Import** | `MOV`, `MP4`, `M4V`, `MPEG / MPG`, `3GP`, `TS / MTS / M2TS`, `AVI` |
| **Movie & Audio Export** | `MP4` (H.264 / H.265 HEVC), `MOV` (**Apple ProRes 422 / 422 HQ** / H.264 / HEVC), `M4V`, looping **Animated GIF**, and Audio-Only (`M4A AAC` / `WAV PCM`) — with `Source / 4K UHD / 1080p / 720p / 9:16 / 1:1` presets and `Source / 24 / 30 / 60 fps` frame rates |
| **Project Files** | Non-destructive `.lucentra` JSON sidecar projects |

---

## Installation

### Option 1: Download Prebuilt App (Recommended)

Grab the latest Universal macOS `.dmg` or `.zip` from **[GitHub Releases](https://github.com/kobenguyent/Lucentra/releases/latest)**, drag `Lucentra.app` to `/Applications`, and launch.

### Option 2: Build & Install Locally (No Apple Developer Account Needed)

Requires **macOS 14.0+** and **Xcode / Swift 5.9+**. Lucentra packages cleanly into a signed native `Lucentra.app` using ad-hoc code signing:

```bash
git clone https://github.com/kobenguyent/Lucentra.git
cd Lucentra

# Build, package, ad-hoc sign, install to /Applications (or ~/Applications), and launch:
make install

# Or install directly into ~/Applications (zero admin password required):
make install-user
```

<details>
<summary><strong>Optional: Preserve macOS folder permissions across local rebuilds</strong></summary>

Create a free local self-signed Keychain certificate (`Lucentra Local Dev`) once so macOS recognizes your local rebuilds as the same app identity:

```bash
make cert
make install
```

</details>

---

## Keyboard Shortcuts

| Action | Shortcut |
| :--- | :--- |
| **Open Media** | `⌘O` |
| **Export Master** | `⇧⌘E` |
| **Undo / Redo** | `⌘Z` / `⇧⌘Z` |
| **Copy / Paste Adjustments** | `⌥⌘C` / `⌥⌘V` |
| **Play / Pause** | `Space` |
| **Shuttle Reverse / Pause / Forward** | `J` / `K` / `L` |
| **Set Trim In / Out** | `⌘I` / `⌥⌘O` |
| **Split Clip at Playhead** | `⌘B` |
| **Before / After Compare** | `\` |

---

## Architecture

Lucentra separates its pure rendering, timeline, and update engine (`LucentraCore`) from the native SwiftUI darkroom shell (`Lucentra`) for fast, deterministic unit testing:

```mermaid
flowchart LR
    A["Media Input<br/>RAW · Photo · Movie · .cube LUT"] --> B["LucentraCore Engine<br/>CoreImage · Metal · Vision · AVFoundation"]
    B --> C["StudioViewModel<br/>Reactive State · Undo/Redo · .lucentra"]
    C --> D["SwiftUI Darkroom UI<br/>Canvas · Inspector · Timeline · Scopes"]
    B --> E["Master Exporter<br/>P3/sRGB · ProRes · HEVC · GIF · Audio"]
    F["GitHub Releases"] --> G["CryptoKit Auto-Updater<br/>SHA-256 Verify · Atomic Swap"]
```

### Project Layout

```text
Lucentra/
├── Sources/
│   ├── Lucentra/           # SwiftUI darkroom views, custom controls, & StudioViewModel
│   └── LucentraCore/       # Metal/CoreImage pipeline, .cube LUT parser, AVFoundation & Auto-Updater
├── Tests/
│   └── LucentraCoreTests/  # Unit tests for rendering, LUTs, history, timeline, and auto-updates
├── scripts/                # App icon generator, .app/.dmg packager, local cert, & release scripts
└── .github/workflows/      # CI testing & automated Universal macOS release pipeline
```

---

## Development & Testing

```bash
# Run the full Swift test suite in parallel
swift test --parallel

# Run the app directly via SwiftPM
swift run Lucentra

# Preview the next Semantic Version release without pushing
make release-dry-run
```

---

## Automated CI/CD & In-App Auto-Update

### GitHub Workflows
- **CI (`.github/workflows/ci.yml`)** — Runs `swift test --parallel` and verifies release `.app` packaging and code signature integrity on every push and pull request to `main`.
- **Auto Release (`.github/workflows/release.yml`)** — Parses Conventional Commits on `main` (`feat:` → minor, `fix:` → patch, `BREAKING CHANGE` / `!:` → major; include `[skip release]` to skip), tags `vX.Y.Z`, builds Universal (`arm64` + `x86_64`) `.zip`, `.dmg`, and `SHA256SUMS.txt`, and publishes a GitHub Release automatically. Works out of the box with ad-hoc signing and automatically upgrades to Developer ID signing when `MACOS_CERT_P12_BASE64` and `MACOS_CERT_PASSWORD` secrets are configured.

### In-App Auto-Update
Lucentra checks GitHub Releases on launch (and on demand via **Lucentra → Check for Updates…** or the toolbar version pill):

1. Compares semantic versions and previews release notes in-app.
2. Downloads the Universal macOS `.zip` artifact with live progress.
3. Verifies the cryptographic **SHA-256** digest against `SHA256SUMS.txt` via `CryptoKit`.
4. Extracts and validates `Lucentra.app`, strips quarantine attributes, and atomically swaps the bundle in place (with automatic rollback on failure) before relaunching.

---

## License

Released under the **[MIT License](LICENSE)** — Copyright © 2026 Lucentra Studio Contributors.
