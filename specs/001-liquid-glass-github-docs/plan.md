# Technical Plan: Apple Liquid Glass GitHub Pages Documentation Site

```yaml
# === AI MACHINE CONTRACT (LAYER 2 HEADER) ===
plan_id: "specs/001-liquid-glass-github-docs/plan.md"
spec_ref: "DESIGN.md"
status: "Draft"
date: "2026-12-04"
persona: "auto"
owners: ["architect"]
roles_assigned: ["frontend", "devops", "a11y-auditor"]
beads_epic: "Lucentra-4t6"
exit_gates:
  - "YAML validity of .github/workflows/pages.yml"
  - "Zero broken local asset paths in docs/index.html"
  - "Zero console errors in chrome-devtools-mcp live check"
  - "Responsive visual & WCAG 2.2 AA audit at 1440px, 1024px, 768px, 390px"
  - "Dark and Light Liquid Glass themes + prefers-reduced-motion verified"
```

---

## Layer 1: Human Rollout Summary

- **Architecture Approach:** Build a zero-dependency, static HTML5 + modern CSS + vanilla ES module documentation site directly in `docs/`, styled with Apple Liquid Glass optical materials (`backdrop-filter`, specular rim highlights, concentric radii, cursor-tracking refraction) and deployed via GitHub Pages (`.github/workflows/pages.yml`).
- **Why Zero-Build Static:** Lucentra is a pure SwiftPM macOS repository; avoiding Node/bundler toolchains keeps the repo lightweight, eliminates npm supply-chain risk, loads in `< 20 KB` of CSS/JS, and reuses existing high-res screenshots already in `docs/images/`.
- **Blast Radius:** Strictly additive inside `docs/`, `.github/workflows/pages.yml`, `DESIGN.md`, and a single docs link/badge in `README.md`. Zero Swift source files (`Sources/`, `Tests/`) are touched.
- **Rollout Sequence:**
  1. `Lucentra-4t6.1` (CSS Liquid Glass tokens & responsive layout) + `Lucentra-4t6.4` (GitHub Pages workflow & `docs/.nojekyll`) in parallel.
  2. `Lucentra-4t6.2` (Semantic HTML5 doc shell + 6 Lucentra documentation sections).
  3. `Lucentra-4t6.3` (Vanilla JS interactivity: `⌘K` `<dialog>` search, cursor specular sheen, tabs, copy buttons, live release badge, theme toggle, scrollspy).
  4. `Lucentra-4t6.5` (Live browser verification at 4 viewports + WCAG 2.2 AA & reduced-motion audit).
- **Primary Risks & Mitigations:**
  - *Glass contrast degradation over ambient orbs* → Enforce `>= 4.5:1` ink contrast over frosted surface tokens in both dark and light modes, plus a `@supports not (backdrop-filter: blur(1px))` solid-surface fallback.
  - *GitHub Releases API rate-limit/offline failure* → Static fallback badge (`v1.3.1` / `Latest Release`) renders immediately; live fetch enhances progressively without blocking render.
- **Verification Gate:** Local HTTP preview + `chrome-devtools-mcp` screenshots & accessibility snapshot across `1440px`, `1024px`, `768px`, and `390px`, zero console errors, valid workflow YAML.

```mermaid
flowchart LR
    A["docs/images/*<br/>Existing Studio Assets"] --> B["docs/index.html<br/>Semantic HTML5 Docs"]
    C["docs/styles/liquid-glass.css<br/>Apple Liquid Glass Tokens"] --> B
    D["docs/scripts/docs.js<br/>Cmd+K · Specular · Tabs · Theme"] --> B
    B --> E[".github/workflows/pages.yml<br/>GitHub Actions Pages Deploy"]
    E --> F["kobenguyent.github.io/Lucentra"]
```

---

## Layer 2: Technical Implementation Contract

### 1. Codebase Context & Blast Radius
- **Existing Assets to Reuse (`docs/images/`):**
  - `docs/images/app-icon.png` — Nav bar brand emblem, favicon, hero badge.
  - `docs/images/hero-studio.jpg` — Hero showcase inside specular Liquid Glass window frame.
  - `docs/images/color-grading-showcase.jpg` — Cinema Color Grading & Scopes interactive showcase.
  - `docs/images/timeline-and-export.svg` — Non-Linear Movie Timeline & Export Studio visual.
- **Content Source of Truth:** `README.md` (Studio Editing Suite, Supported Formats, Installation, Keyboard Shortcuts, Architecture, CI/CD & Auto-Update).
- **Files to Create:**
  - `DESIGN.md` — Apple Liquid Glass tokens, typography, concentric radii, and motion laws *(created)*.
  - `docs/.nojekyll` — Disables GitHub Pages Jekyll processing so assets/paths serve verbatim.
  - `docs/styles/liquid-glass.css` — Complete Liquid Glass material system, dark/light themes, Bento grid, sticky glass sidebar, keycaps, `<dialog>` modal, and reduced-motion rules.
  - `docs/index.html` — Semantic HTML5 documentation site with floating glass nav pill, hero showcase, 3-column docs layout (sidebar nav + reading canvas + on-this-page TOC), 6 structured documentation sections, and native `<dialog>` `⌘K` search palette.
  - `docs/scripts/docs.js` — Zero-dependency ES module for `⌘K` search indexing & keyboard navigation, cursor specular refraction (`--mx`/`--my`), tab panels, copy-to-clipboard with feedback, theme toggle (`localStorage` + `prefers-color-scheme`), IntersectionObserver scrollspy, mobile glass drawer, and graceful GitHub Releases version fetch.
  - `.github/workflows/pages.yml` — Official `actions/configure-pages@v5` + `actions/upload-pages-artifact@v3` + `actions/deploy-pages@v4` workflow triggered on pushes to `main` touching `docs/**` (plus `workflow_dispatch`).
- **Files to Modify:**
  - `README.md` — Add a clean **Documentation** badge and header link pointing to `https://kobenguyent.github.io/Lucentra/`.

### 2. Information Architecture & Interactive Contracts
| Section ID | Navigation Label | Key Content & Interactive Surface |
| :--- | :--- | :--- |
| `#overview` | Overview | Floating Apple Liquid Glass hero, live/fallback release pill, Download `.dmg` & GitHub CTAs, specular glass frame around `hero-studio.jpg`, 4-pillar capability strip. |
| `#getting-started` | Getting Started | System requirements (`macOS 14.0+`, Universal `arm64`/`x86_64`), Prebuilt `.dmg` vs `make install` / `make install-user` tabs, Keychain cert collapsible `<details>`, one-click copy buttons. |
| `#editing-suite` | Studio Suite | Interactive glass Bento showcase with category filter pills (*All*, *Color & LUTs*, *Optics & AI*, *Movie Timeline*) + `color-grading-showcase.jpg` and `timeline-and-export.svg` showcases. |
| `#formats` | Supported Formats | Segmented Liquid Glass tabs (*Photo Import*, *Photo Export*, *Movie & Audio*, *Projects*) with clean spec tables (`tabular-nums`). |
| `#shortcuts` | Keyboard Shortcuts | Searchable/filterable macOS keycap grid (`⌘O`, `⇧⌘E`, `⌘Z`, `J/K/L`, `⌘B`, `\`, etc.) with sculpted glass `<kbd>` caps. |
| `#architecture` | Architecture & Updates | Layered glass pipeline cards (`LucentraCore` → `StudioViewModel` → `SwiftUI Darkroom` → `Exporter`), project tree, and SHA-256 `CryptoKit` auto-update step flow. |

### 3. Role Assignment & Write Ownership
> Strictly non-overlapping write paths per role.

| Role | Assigned Scope | Write Paths | Beads |
| :--- | :--- | :--- | :--- |
| `frontend` | Liquid Glass CSS, semantic HTML5 docs, vanilla ES module JS | `docs/index.html`, `docs/styles/**`, `docs/scripts/**` | `Lucentra-4t6.1`, `Lucentra-4t6.2`, `Lucentra-4t6.3` |
| `devops` | GitHub Pages Actions workflow, `.nojekyll`, README docs link | `.github/workflows/pages.yml`, `docs/.nojekyll`, `README.md` | `Lucentra-4t6.4` |
| `a11y-auditor` | Read-only live browser verification, responsive screenshots, WCAG 2.2 AA audit | *(read-only verification + report)* | `Lucentra-4t6.5` |

### 4. Verification Strategy
- **Static & Structural Checks:**
  - Validate `.github/workflows/pages.yml` with Ruby `YAML.safe_load`.
  - Verify every `src=` / `href=` local asset in `docs/index.html` exists on disk.
  - Confirm `swift build` / `swift test` remain unaffected (no Swift changes).
- **Live Browser & Accessibility Gates (`chrome-devtools-mcp`):**
  - Serve `docs/` locally via `python3 -m http.server` on a local port.
  - Capture screenshots and inspect equal edges, glass legibility, and zero horizontal overflow at `1440px`, `1024px`, `768px`, and `390px`.
  - Test Dark Glass + Light Glass theme toggle, `⌘K` `<dialog>` search (open, type query, keyboard select, `Escape` close), segmented tabs, copy-to-clipboard state, and mobile sidebar drawer.
  - Verify accessibility tree (`take_snapshot`) and zero console errors (`list_console_messages`).

### 5. Beads Task Graph (`.beads/`)
> Task state is tracked exclusively in `.beads/` via `bd`.

- **Root Epic:** `Lucentra-4t6` — *Epic: Apple Liquid Glass GitHub Pages Docs Site [spec:001]*
- **Tasks & Dependencies:**
  - `Lucentra-4t6.1` *(P1, ready)* — Frontend: Build Liquid Glass CSS design tokens, specular surfaces, light/dark themes, and responsive layout `[role:frontend]`
  - `Lucentra-4t6.2` *(P1, depends on `Lucentra-4t6.1`)* — Frontend: Author semantic HTML5 docs shell, floating glass nav, hero showcase, and 6 Lucentra doc sections `[role:frontend]`
  - `Lucentra-4t6.3` *(P2, depends on `Lucentra-4t6.2`)* — Frontend: Implement vanilla JS interactivity (`Cmd+K` dialog search, specular refraction, tabs, copy buttons, theme toggle, scrollspy) `[role:frontend]`
  - `Lucentra-4t6.4` *(P2, ready)* — DevOps: Add GitHub Pages workflow (`.github/workflows/pages.yml`), `docs/.nojekyll`, and README docs badge/link `[role:devops]`
  - `Lucentra-4t6.5` *(P2, depends on `Lucentra-4t6.3`, `Lucentra-4t6.4`)* — A11y & QA: Verify responsive layout (`1440/1024/768/390px`), WCAG 2.2 AA, keyboard nav, reduced motion, and zero console errors `[role:a11y-auditor]`
