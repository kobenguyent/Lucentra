# Lucentra Studio

**Lucentra** is a native, Metal-accelerated macOS studio application built with SwiftUI, CoreImage, AVFoundation, and Apple Vision for non-destructive **photo & movie editing**.

## Highlights & Industry Tools

### Multi-Format Photo & Movie Support
- **Photo Import**: JPEG (`.jpg`, `.jpeg`), PNG, HEIC / HEIF, TIFF, WebP, GIF, BMP, OpenEXR, PDF, PSD, and Apple-supported Camera RAW formats (`.dng`, `.cr2`, `.cr3`, `.nef`, `.arw`, `.raf`, `.orf`, `.rw2`).
- **Photo Export**: JPEG, PNG, HEIC, TIFF (LZW lossless), BMP, GIF, and PDF — with Display P3 / sRGB / Adobe RGB color profile selection, Lanczos resolution scaling (Original, 4K, 2K, 1080p, Custom), compression quality, EXIF preservation, and optional GPS stripping.
- **Movie Import**: MOV, MP4, M4V, MPEG/MPG, 3GP, TS/MTS/M2TS, AVI.
- **Movie Export**: MP4 (H.264 / H.265 HEVC), MOV (Apple ProRes 422 / ProRes 422 HQ / H.264 / HEVC), M4V, looping **Animated GIF**, and Audio-Only extraction (**M4A AAC** / **WAV PCM**) — with resolution presets (Source, 4K UHD, 1080p, 720p, Vertical 9:16, Square 1:1), frame rate control (Source / 24 / 30 / 60 fps), and bitrate quality.
- **Non-Destructive Projects**: Save & reopen `.lucentra` JSON sidecar projects preserving your entire edit stack, timeline segments, and overlays.

### Studio Editing Suite
- **Light & Tone**: Smart Auto-Enhance, Exposure (EV), Contrast, Brightness, Highlights, Shadows, Whites, Blacks, Gamma, and an interactive **5-Point Spline Tone Curve**.
- **Color & Cinema Grading**: White Balance (Kelvin & Tint), Vibrance, Saturation, Hue Shift, **3-Way Lift / Gamma / Gain Cinema Color Wheels**, Split Toning, Monochrome, Sepia, Matte Film Fade.
- **Looks & 3D LUTs**: 16 built-in studio color grading presets (Cinema, Analog Film, Portrait, Monochrome, Stylized) plus native **`.cube` 3D LUT** file import with blend intensity slider.
- **Detail & Optics**: Sharpen Luminance, Clarity, Dehaze, Noise Reduction, Vignette (Intensity & Radius), Procedural Analog Film Grain, Cinema Halation/Bloom, Gaussian Blur.
- **Crop & Geometry**: Interactive canvas crop box with aspect presets (`1:1`, `4:3`, `3:2`, `16:9`, `9:16`, `4:5`, `2.39:1` CinemaScope), composition guides (Rule of Thirds, Golden Ratio, Crosshair, Diagonal), Straighten (`-45°..+45°`), 90° rotate, horizontal/vertical flip, and horizontal/vertical perspective keystone correction.
- **AI Subject Isolation & Overlays**: Apple Vision foreground masking for one-click **DSLR Portrait Bokeh**, **Transparent Cutout**, **Studio Solid Backdrop**, and **Color Pop (B&W Background)**; draggable **Text / Title / Watermark** layers; freehand **Pen, Highlighter, and Mosaic Censor** brush.
- **Non-Linear Movie Timeline**: Filmstrip scrubbing, live audio waveform visualization, Trim In/Out (`⌘I` / `⌥⌘O`), Split Clip (`⌘B`), multi-clip merge/reorder/delete, per-segment Speed Retime (`0.25×`–`4×`), Hard Cut / Dip-to-Black transitions, Master Volume, Mute, Audio Fade In/Out, background music mixing (`.mp3`/`.m4a`/`.wav`/`.aac`), J/K/L shuttle & frame stepping, and **Capture Current Frame as Photo**.
- **Scopes & History**: Real-time RGB + Luminance Histogram with shadow/highlight clipping alerts, EXIF/Codec metadata inspector, Before/After split-screen comparison wipe, Copy/Paste adjustments, and full named Undo/Redo history jump list.

---

## Install on Your MacBook Pro (No Apple Developer Account Required)

Lucentra packages cleanly into a signed native `Lucentra.app` using **ad-hoc code signing** (or an optional free local self-signed Keychain cert) — zero Apple Developer subscription needed:

```bash
# Build, package, ad-hoc sign, install to /Applications (or ~/Applications), and launch:
make install

# Or install explicitly into ~/Applications (no admin password ever needed):
make install-user
```

Optional: create a free local Keychain signing certificate (`Lucentra Local Dev`) once so macOS preserves folder permissions across local rebuilds:

```bash
make cert
make install
```

---

## Automated Release & GitHub Workflows

- **CI (`.github/workflows/ci.yml`)**: Automatically runs `swift test --parallel` and verifies release `.app` packaging & code signature integrity on every push/PR to `main`.
- **Auto Release (`.github/workflows/release.yml`)**:
  - **Automatic on push to `main`**: Reads Conventional Commits (`feat:` → minor, `fix:` → patch, `BREAKING CHANGE` / `!:` → major; add `[skip release]` to skip), tags `vX.Y.Z`, builds Universal (`arm64` + `x86_64`) `.zip` + `.dmg` + `SHA256SUMS.txt`, and publishes a GitHub Release automatically.
  - **Manual / Tag release**: Run `make release` locally (or `make release-dry-run` to preview), push any `vX.Y.Z` tag, or trigger **Actions → Auto Release macOS App → Run workflow**.
  - Works out of the box **without Apple Developer secrets** (ad-hoc signed), and seamlessly upgrades to Developer ID signing automatically if `MACOS_CERT_P12_BASE64` and `MACOS_CERT_PASSWORD` secrets are ever added.

## In-App Auto-Update (GitHub Releases)

Lucentra automatically checks `https://api.github.com/repos/<owner>/<repo>/releases/latest` on startup (and on demand via **Lucentra → Check for Updates…** or the version pill in the toolbar):

1. Compares semantic versions and displays release notes.
2. Downloads the Universal macOS `.zip` artifact with live progress.
3. Verifies the SHA-256 cryptographic digest against `SHA256SUMS.txt` using `CryptoKit`.
4. Extracts & validates the new `Lucentra.app` bundle and strips quarantine flags.
5. **Closes the currently running Lucentra app**, atomically swaps the new `.app` into place (with automatic rollback on failure), and relaunches the updated version automatically.
