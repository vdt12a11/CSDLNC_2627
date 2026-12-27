# DESIGN.md — FitLife Hub (Umami Zen Monochrome SaaS)

## Idea
FitLife Hub is a calm, razor-sharp, high-density operational web platform for a 12-branch athletic club chain, modeled after **Umami Analytics (Zen Design System)** and split into three real-world URL portals on one shared codebase: `/user` (FitLife Member), `/staff` (Front-Desk & PT Studio), and `/admin` (Backoffice & Executive HQ). Every screen looks and behaves like genuine commercial SaaS — zero academic report labels, zero slide-deck whitespace, zero AI slop.

## Palette (Umami Zen Monochrome Neutral + Data-Only Semantic Signals)
- main canvas (`--bg-canvas`): `#FFFFFF` (crisp white working area)
- quiet rail & subtle chrome (`--bg-rail`): `#FAFAFA` (whisper-light sidebar and secondary surfaces)
- hover / active pill surface (`--bg-subtle`): `#F2F2F2` / `#EBEBEB`
- primary ink (`--ink-primary`): `#171717` (crisp near-black text and solid primary action buttons)
- secondary ink (`--ink-secondary`): `#525252` (labels, metadata, descriptions)
- muted ink (`--ink-muted`): `#737373` (timestamps, placeholders, table headers)
- structural border (`--line-hairline`): `#E5E5E5` (clean `1px` dividers — zero heavy drop shadows)
- strong border (`--line-strong`): `#D4D4D4` (hover/input focus edges)
- data & status signals (strictly earned by real operational status — never decorative chrome):
  - positive / available / completed / Physical DB (`--signal-ok`): `#10B981` (tint `#ECFDF5`, ink `#047857`)
  - neutral-data bar (`--signal-data`): `#2563EB` (soft Umami row-bar tint `#EFF6FF`)
  - warning / low stock / BCNF Baseline (`--signal-warn`): `#D97706` (tint `#FFFBEB`, ink `#B45309`)
  - danger / critical stock / overbooking blocked / 403 (`--signal-danger`): `#EF4444` (tint `#FEF2F2`, ink `#B91C1C`)
- Rule: Stay strictly monochrome across navigation chrome, buttons, and cards. Color appears ONLY on live status indicators, Umami soft horizontal table bars, star ratings, and the collapsed bottom-right DB Telemetry pill. Zero purple-to-blue gradients, zero dark neon, zero cards-inside-cards.

## Material
- Primary material: Flat, high-precision crisp paper-white surfaces (`#FFFFFF` / `#FAFAFA`) separated by `1px #E5E5E5` borders and subtle `0 1px 2px rgba(0,0,0,0.03)` grounding.
- Surface rule: Zero glassmorphism blur cards, zero heavy drop-shadow boxes, zero nested card walls.

## Typography
- Display / Page Headings (`--font-display`): `Plus Jakarta Sans` (`600`, `700`, sentence case, single weight/color, `-0.02em` tracking).
- Body, Navigation & Tables (`--font-body`): `Be Vietnam Pro` (`400`, `500`, `600`, `13px–14px` operational clarity with crisp Vietnamese diacritics).
- Numerals: `font-variant-numeric: tabular-nums` on every KPI, price (`1.850.000 ₫`), stock quantity, time slot, and `ms` latency. `JetBrains Mono` strictly reserved for SKU/booking/document codes (`SP0014`, `#102304`) and the collapsible DB Telemetry pill.

## Layout Grammar (Umami 100vh Architecture)
- `/` (Workspace Switcher): Clean monochrome top bar + crisp 3-portal grid (`/user`, `/staff`, `/admin`) with real live DB counts and `"Mở ứng dụng"` + `"Mở tab mới ↗"` actions.
- `/user` (Member App): Crisp white sticky top bar (brand mark, 2 sliding tabs `Thẻ Check-in` / `Đặt lịch PT 1-1`, member balance pill) — zero admin sidebar.
- `/staff` (Staff Operations): Quiet `#FAFAFA` left rail (`232px`) with branch switcher (`CN01..CN12`), 6 natural staff items (or 2 PT studio items when toggled to `HLV` shift at bottom), top breadcrumb & filter bar, full-height data workspace.
- `/admin` (Backoffice & HQ): Quiet `#FAFAFA` left rail (`232px`) with crisp monochrome active pills, 8 executive/backoffice items, scope switch at bottom (`Ban Giám đốc` ⇄ `Quản lý CN`), top breadcrumb + Umami 4-KPI horizontal metric strip + full-height split-pane table & docked Cardex drawer.
- Floating DB Telemetry Dock: Tiny collapsed pill at bottom-right (`Physical DB · 1.4 ms`), expanding cleanly into a drawer to toggle `BCNF Gốc (Mức 1) ⇄ Vật lý Mới (Mức 3)` and inspect the last 8 SQL timings.

## Motion (`Jakubantalik/transitions.dev` 5-Dimension Token Scale)
- Shared motion tokens (`--duration-stagger: 40ms`, `--duration-micro: 80ms`, `--duration-quick: 150ms`, `--duration-fast: 250ms`, `--duration-medium: 350ms`, `--duration-slow: 400ms`, `--duration-very-slow: 500ms`, `--ease-smooth-out: cubic-bezier(0.22, 1, 0.36, 1)`).
- Recipes implemented verbatim with `prefers-reduced-motion` guard and zero `transition: all`:
  1. `16-tabs-sliding` (sliding indicator on tabs & DB mode switcher)
  2. `07-panel-reveal` (route/view cross-blur `8px` reveal)
  3. `44-drawer-sheet` (asymmetric `400ms` open / `300ms` close slide-over Cardex & Rating drawer)
  4. `39-button-press-and-hover` + `40-button-loading` + `10-success-check` (tactile dip, stable-width spinner, SVG stroke-draw checkmark)
  5. `12-error-state-shake` + `22-toast` (replayable shake on overbooking `409`, negative stock, or `403`)
  6. `52-rating-stars` (staggered 1–5 star pop on PT completion)
  7. `48-list-row-enter-and-exit` + `36-number-subtle-change` (new Cardex row flash highlight + subtle numeral transition)

## Never (Paired Guardrails)
- No academic/report labels (`KB01`, `Màn hình 1/8`, student names, Git branches) on user screens -> natural Vietnamese commercial gym copy.
- No global Role Switcher dropdown in main headers -> portal URL binding (`/user`, `/staff`, `/admin`).
- No purple/blue AI glows or pastel badge soup -> monochrome `#FFFFFF / #FAFAFA / #171717` + semantic data color only.
- No nested cards inside cards -> `1px #E5E5E5` borders and clean flat Umami tables with inline horizontal progress bars.
