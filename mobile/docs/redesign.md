# DOTS Daily mobile — UI/UX redesign

This change covers UI, motion and data visualization only. No provider, service, model or API code changed (`git diff lib/providers lib/services lib/models` is empty). The palette is still the app's own greens from `AppPalette`. The new tokens are tints of those greens and add no new hues.

## 1. Audit: problems and fixes

| Problem (before) | Fix |
|---|---|
| Each tab had its own header style (full-bleed green hero, gradient card, plain text). | One `PageHeader`: circle icon buttons, then an editorial title ("Daily **Reminder**") with an icon chip. |
| Stock Material `NavigationBar` with a flat top border. | Floating glass pill nav; the active item is an elevated green circle that slides between items on a spring. |
| Numbers were plain text, apart from a single progress bar. | Count-ups, a course ring, sparklines, a 14-day activity meter, donuts and a 24h timeline. |
| Home stacked six similar white cards. | Hero ring with floating glass cards, a green summary panel (user chip, 2×2 metric tiles, today's-dose CTA), then detail cards. |
| Reminder, Calendar and Profile used the light-only `AppColors` constants. | Moved to `context.palette` (ready for dark mode). |
| Buttons had 12px corners; spinners swapped in abruptly. | `PillButton` morphs pill → spinner → check → pill. |
| No responsive limit: content stretched on tablets. | `PageScroll` centers a 640px column and measures its real width (works in split-screen). |
| Calendar breakdown was three static tiles. | Tappable donut and rows that filter the grid. |
| Symptom history showed no breakdown or error state. | Severity donut that filters the list, a skeleton while loading, and an error state with "Try again". |

## 2. Navigation (unchanged destinations)

```
Sign in ─┬─ Activate account (email → code → password)
         └─ Reset password  (same 3 steps)

Tab shell (floating nav)
├── Home ── Profile (avatar morph) · Test alarm
│     ├── Course / Streak / Adherence / Follow-up details (tile morphs)
│     └── Alarm preview · VOT recording flow
├── Reminder ── Alarm demo
├── Calendar ── Day sheet → VOT recording
├── Chat
└── Symptoms
```

## 3. Tokens (`lib/theme/app_theme.dart`)

- **Color:** the existing `AppPalette`, plus `glassFill`, `glassBorder`, `glassHighlight`, `backdrop` (page wash), `chartMuted` and `floatingShadow`, in both light and dark.
- **Radius:** `AppRadius.input` 16, `card` 28, `pill` 999 (the older radii are kept).
- **Spacing:** `AppSpace` on an 8pt grid, with a 20px gutter.
- **Type:** `AppType.displayLight` / `displayBold` (34), `eyebrow`, `metric` (tabular figures).
- **Elevation:** `flat`, `raised` (card) and `floating` (glass, nav).
- **Motion:** in `widgets/motion.dart`.

## 4. Components

| Folder | Contents |
|---|---|
| `widgets/ui/` | `SurfaceCard`, `GlassCard`, `PrimaryPanel`, `IconCircle`, `StatusChip`, `SectionHeader`, `PageBackdrop`, `PillButton`, `CircleIconButton`, `EditorialTitle`, `AvatarCircle`, `AvatarChip`, `Eyebrow`, `MetricTile`, `MorphHero` + `morphRoute` |
| `widgets/charts/` | `ProgressRing`, `Sparkline` (scrub tooltip), `ActivityBars`, `DonutChart`, `DayTimeline`, `ChartCard` (title, unit, text summary, loading/empty), `Skeleton` |
| `widgets/layout/` | `FloatingNavBar`, `PageHeader`, `PageScroll` / `pagePadding`, `AuthBackdrop`, `EcgLine`, `AuthEmblem`, `pillInput` |
| `utils/adherence_series.dart` | Read-only chart series built from existing provider queries |

Charts are hand-drawn with `CustomPainter`, so the redesign adds no new packages.

## 5. Data → infographic

| Data | Visual |
|---|---|
| `progressPercentage` | Hero course ring with a count-up, plus a detail screen |
| `currentStreak` | Metric tile, plus a detail screen with a 30-day meter |
| `adherenceRate` | Tile, ring and an 8-week sparkline (scrubbable) |
| Last 14 days of dose status | Activity meter (today highlighted, flag/× markers) with a week-over-week trend arrow |
| Month taken / needs attention / missed | Donut that filters the calendar grid |
| Reminder time vs now | Countdown ring and a 24h timeline with a moving "now" line |
| Symptom severities | Donut that filters the history list |

## 6. Animation spec

| Interaction | Trigger | Property | Duration | Easing |
|---|---|---|---|---|
| Tab change | nav tap | opacity + 12px x-slide toward travel | 320ms | easeOutCubic |
| Nav active circle | nav tap | left position, icon scale/fade | 560ms / 160ms | spring (k300, c30) |
| Editorial title | first build | per-word fade + 12px rise | 520ms, 55ms stagger | easeOutCubic |
| Hero glass cards | first build | fade, 96→100% scale, rise | 520ms, 120ms stagger | easeOutCubic |
| Hero parallax | scroll | translateY ×0.04–0.24 | live | linear |
| Count-ups, ring, donut, sparkline | scrolled into view (once) | value, sweep, path draw, fill fade | 850ms | easeOutCubic |
| Bars | scrolled into view (once) | height from baseline | 650ms + 40ms/bar | easeOutBack |
| Data refresh | provider update | old → new value | 650–850ms | easeOutCubic |
| Tile → detail | tile tap | shared-element size, radius, color | 420ms | easeInOutCubic |
| Avatar → profile | avatar tap | Hero size/position | route default | — |
| Pill button | async action | width pill→circle, spinner, check | 420ms morph, 1.1s check | spring |
| Status chip / trend | value change | scale 1 → 1.12 → 1 (once) | 420ms | easeOut |
| Press | pointer down | scale 0.97 (0.9 on icon buttons) | 160ms | easeOut |
| Calendar filter | segment/row tap | other days to 22% opacity, matches to 1.06 scale | 320ms | spring |
| Auth ECG / emblem | first build | path draw-on / ring grow | 1600ms / 900ms | easeInOut / easeOut |
| Failed sign-in | error | horizontal shake | 420ms | damped sine |

With reduced motion on (`MediaQuery.disableAnimations`), durations become 0, morphs fall back to a plain fade, and charts show their final values immediately.

## 7. Feature checklist (all kept)

| Area | Features |
|---|---|
| Sign-in | Email and password fields, show/hide, loading state, shake on failure plus snackbar, needs-activation redirect, "Forgot password?", "Activate your account" |
| Account setup | 3 steps, code that submits itself, resend countdown, "Change email", back-stepping, password checks, expired-code restart |
| Shell | 5 tabs, re-sync on resume, backend pull on login, Home after logout, pushed Profile and Test-alarm, alarm notification routing |
| Home | Avatar → profile, settings, course %, days taken, streak, adherence, follow-up with status and medication plan, today's-dose action (VOT and non-VOT) and all 6 done-states, next-dose alarm preview, VOT review card with "Record again", mini calendar with month navigation and legend, today list with "Details", pull to refresh |
| Reminder | Countdown, time picker, lock-screen permission check/allow, the always-on explanation, save, alarm demo, medicines list |
| Calendar | Month navigation, sync notice with retry, taken/missed/adherence, day grid with markers, legend, day sheet with log tiles, VOT proof recording, the past-day logging rule |
| Chat | Intro, popular questions, chat bubbles, related-question chips, clear, input |
| Symptoms | Grouped symptoms, severity, notes, submit, urgent-care dialog, history with loading and empty states |
| Profile | All the info sections, the no-profile state, account status, logout with confirmation |

## Not changed, on purpose

- **"Remember last tab":** the app deliberately lands on Home after sign-in (`_currentIndex = 0` on logout), so the last tab is not persisted.
- **Confirmation dialogs:** log out and the urgent-symptom dialog keep their confirmations. Neither action can be undone, so "undo instead of confirm" doesn't apply.
- **Restyled through the theme only:** the alarm ringing, VOT camera/review/instructions, test-alarm, alarm-demo and app-lock screens. They pick up the new pill buttons, sheets and dialogs from the theme, but their layouts are unchanged.
