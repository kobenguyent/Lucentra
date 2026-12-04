# Design System: Lucentra Studio Documentation (Apple Liquid Glass)

> Compatible with Google Labs `design.md`, `kb-ui`, and `modern-web-guidance`.
> Applies to the GitHub Pages documentation site under `docs/`.

## 1. Aesthetic Direction & Mood
- **Archetype:** Apple Liquid Glass Darkroom (macOS Tahoe / visionOS translucent craft paired with Lucentra's warm studio amber & calibrated cyan accents).
- **Mode Default:** `dark-first` (obsidian darkroom canvas with optical frosted glass layers) with full `light` glass parity (`prefers-color-scheme` + user toggle).
- **Density:** Airy, editorial Apple rhythm (`4px` sub-grid, `8px` primary spatial rhythm, `64px–96px` vertical section breathing room).
- **Anti-Slop Rules:** Zero generic neon purple-blue gradients, zero 3-equal-icon filler cards, zero placeholder copy, zero bouncing utility springs.

## 2. Typography Scale
- **Display & Heading Font:** `-apple-system, BlinkMacSystemFont, "SF Pro Display", "Inter", system-ui, sans-serif`
- **Body Font:** `-apple-system, BlinkMacSystemFont, "SF Pro Text", "Inter", system-ui, sans-serif` (`15px`–`16px`, line-height `1.6`, max-measure `68ch`)
- **Monospace Font:** `"SF Mono", ui-monospace, "JetBrains Mono", Menlo, monospace` (`font-variant-numeric: tabular-nums` on version pills, specs, and shortcut tables)
- **Scale:**
  - Hero Display: `clamp(2.5rem, 5vw, 4rem)` / `1.06` (`-0.035em`, semibold/bold)
  - H2 Section: `clamp(1.65rem, 2.6vw, 2.25rem)` / `1.18` (`-0.025em`)
  - H3 Card/Sub: `1.125rem` / `1.35` (`-0.015em`)
  - Body: `0.975rem` / `1.6`
  - Eyebrow / Meta: `0.75rem` / `1.4` (`+0.06em`, uppercase)

## 3. Semantic Color & Liquid Glass Tokens
### Darkroom Glass (Default)
- **Surface Canvas:** `#080A0F` (deep calibrated slate-obsidian — never raw `#000000`)
- **Ambient Light Mesh:** Subtle, low-opacity radial studio glows (`rgba(245, 158, 11, 0.10)` warm amber + `rgba(56, 189, 248, 0.08)` studio cyan) behind glass panels so backdrop refraction is genuinely visible.
- **Glass Surface Primary:** `rgba(22, 26, 36, 0.56)` with `backdrop-filter: blur(28px) saturate(180%)`
- **Glass Surface Elevated (Floating Nav / Modal):** `rgba(28, 33, 46, 0.72)` with `backdrop-filter: blur(36px) saturate(200%)`
- **Glass Specular Rim:** `1px solid rgba(255, 255, 255, 0.14)` + top specular inner highlight `inset 0 1px 0 rgba(255, 255, 255, 0.22)`
- **Ink Primary / Secondary / Muted:** `#F5F7FA` / `#B4BCCB` / `#7C8598`
- **Accent Primary (Studio Amber):** `#F59E0B` (hover `#FBBF24`, soft tint `rgba(245, 158, 11, 0.14)`)
- **Accent Secondary (Calibrated Cyan):** `#38BDF8` (soft tint `rgba(56, 189, 248, 0.14)`)
- **Status Semantic:** Success `#22C55E` | Warning `#F59E0B` | Danger `#EF4444`

### Light Glass Parity (`[data-theme="light"]`)
- **Surface Canvas:** `#F2F4F8`
- **Glass Surface Primary:** `rgba(255, 255, 255, 0.64)` with `backdrop-filter: blur(28px) saturate(180%)`
- **Glass Surface Elevated:** `rgba(255, 255, 255, 0.82)` with `backdrop-filter: blur(36px) saturate(200%)`
- **Glass Specular Rim:** `1px solid rgba(15, 23, 42, 0.10)` + `inset 0 1px 0 rgba(255, 255, 255, 0.85)`
- **Ink Primary / Secondary / Muted:** `#0F172A` / `#475569` / `#64748B`
- **Accent Primary:** `#D97706` | **Accent Secondary:** `#0284C7`

## 4. Optical Geometry & Elevation
- **Concentric Radii Law:** `R_outer = R_inner + padding`
  - Example: `24px` glass card with `12px` inset → `12px` inner media/button radius.
  - Floating pill nav: `9999px` outer pill with `6px` padding → `9999px` inner active pill.
- **Base Radii:** Keycap `6px` | Control/Button `12px` | Glass Card `22px` | Showcase Frame `26px` | Modal `<dialog>` `24px` | Pill `9999px`
- **Elevation Tiers (Max 2):**
  - Tier 1 (Card): `0 12px 32px -12px rgba(0, 0, 0, 0.45), inset 0 1px 0 rgba(255, 255, 255, 0.22)`
  - Tier 2 (Floating Nav / Dialog): `0 24px 60px -16px rgba(0, 0, 0, 0.60), inset 0 1px 0 rgba(255, 255, 255, 0.28)`

## 5. Motion & Interaction Rules
- **Micro-Transitions:** `180ms` `cubic-bezier(0.16, 1, 0.3, 1)` on `transform`, `opacity`, and `border-color` only.
- **Cursor Specular Refraction:** Subtle radial highlight tracking pointer coordinates (`--mx`, `--my`) on primary interactive glass cards via lightweight CSS custom properties.
- **Press Feedback:** `transform: scale(0.98)` on `:active` for buttons and interactive cards.
- **Zero Utility Bounce:** No overshoot springs on dropdowns, nav links, tabs, or table rows.
- **Accessibility:**
  - Full `@media (prefers-reduced-motion: reduce)` disabling transforms, ambient drift, and hover lift.
  - High-contrast `:focus-visible` `2px` solid accent outline with `3px` offset on every interactive control.
  - Native `<dialog>` for `⌘K` Quick Search with Escape close and backdrop click dismissal.
  - Minimum WCAG 2.2 AA contrast (`>= 4.5:1` body text, `>= 3:1` UI controls) in both dark and light glass themes.
