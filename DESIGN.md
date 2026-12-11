# MyBinder design rules

The style guide every screen follows. Feed this file to any AI coding assistant
before it writes UI. The look is minimalist black and white (Squarespace-inspired,
see `Docs/design/SPEC.md`), with card art as the loudest color and one accent for
state. WCAG 2.2 AA wins over any rule here.

Tokens live in `Core/DesignSystem/` (`ColorTokens.swift`, `Typography.swift`,
`Layout.swift`). Contrast is unit tested in `DesignTokenTests`.

## Hard rules

1. Never hard-code a color, font, size, radius, spacing or opacity in a feature
   view. Use `BindleColor`, `BindleFont`, `BindleSpacing`, `BindleRadius`,
   `BindleMetrics`. If a token is missing, add it to the design system first.
2. Fonts are Inter through `BindleFont` only. No `.font(.title3)`, `.font(.body…)`,
   `.font(.system(…))`. SF Symbols take `BindleFont.icon` / `BindleFont.headerIcon`.
3. Every control is square (radius 0). Only card art (`CardThumbnail`, which owns its
   corner) and binder pockets (`BindleRadius.slot`, 8) are rounded.
4. No shadows, no blur, no glass. Separation comes from hairlines and fills.
5. Spacing is on the 4pt grid: 4, 8, 12, 16, 24, 32, 48 (`xxs`, `xs`, `row`, `sm`,
   `md`, `lg`, `xl`). The only off-grid value is 2 (`tight`) between a title and
   its meta line. Page margin is 24. Card grid gap is 8.
6. Borders are 1pt. Selected or focused borders are 2pt. `hairline` is only for
   dividers between rows; anything you tap or type in uses `fieldBorder`.
7. One primary action per screen: ink fill, background-colored text, 48pt tall,
   `PillButtonStyle()`. Everything else is secondary (1pt ink outline), a small
   outline button (`PillButtonStyle(kind: .secondary, compact: true)`), or a text link.
8. Toolbar and header buttons are plain: 20pt ink icon or Body Medium ink text,
   44×44pt target, never a glass circle or capsule. Hide the system shared
   background on iOS 26 toolbars (`.sharedBackgroundVisibility(.hidden)`).

## Color

| Token | Light | Dark | Use |
|---|---|---|---|
| `background` | #FAFAF8 | #121212 | Every screen |
| `surface` | #FFFFFF | #1C1C1E | Fields, sheets, bars, secondary buttons |
| `well` | #F0EFEB | #1A1A1A | Quiet band behind hero art |
| `ink` | #111111 | #F5F5F2 | Text, icons, primary button |
| `secondaryInk` | #575E6B | #9CA3AF | Meta text, unselected tabs |
| `hairline` | #E5E5E0 | #262626 | Row dividers only |
| `fieldBorder` | #858585 | #747474 | Outlines of controls (3:1) |
| `accentFill` | #89CFF0 baby blue | #89CFF0 baby blue | Owned badge, selected option or chip; always with `onAccent` text |
| `onAccent` | #1E2A5A midnight | #121212 | Text and glyphs on `accentFill` (8.0:1 / 10.9:1) |
| `accent` | #1E2A5A midnight | #89CFF0 baby blue | Links, progress fill, selected tab underline, selection rings, app tint |
| `error` | #C2261F | #FF8A80 | Error text, invalid field outline |
| `success` | #1E7A3C | #6CCB8A | Saved / synced confirmations |

Accent: midnight blue + baby blue (owner, 2026-12-11). Accent rules:

- Accent marks **state** (owned, selected, progress, links). It is never the
  primary button, a large background, or body text.
- `accentFill` is never text, an icon or a thin line on `background` or `surface`
  in light mode (1.6:1). Put `onAccent` text on it, or give it a 1pt ink border.
- At most one accent-filled element per row, and accent is never the only signal:
  owned cards also say "Owned" to VoiceOver; selected options say "Selected".

## Type (Inter, every style scales with Dynamic Type)

| Token | Size / weight | Use |
|---|---|---|
| `display` | 34 Regular, tabular | Big figures |
| `screenTitle` | 34 Medium, tracking -1 | Every screen title, root and detail |
| `headline` | 28 Bold | Centered sheet headings |
| `title` | 20 Bold | Empty state titles |
| `sectionTitle` | 15 SemiBold | Section headings with arrow or count |
| `body` | 15 Regular (Medium/SemiBold via `body(_:)`) | Copy, row titles |
| `meta` | 13 Regular | Secondary lines; `price` for prices |
| `eyebrow` | 12 Medium UPPERCASE | List and field labels (`EyebrowLabel`) |
| `badge` | 11 SemiBold | Need / count tags |

Text color is only `ink`, `secondaryInk`, `accent` (links), `error` or `success`.

## Components

- **Screen header**: `ScreenHeader` on root tabs, title left, plain actions right.
  Pushed screens: inline title, plain back chevron.
- **Search field**: `BindleSearchField`, 48pt, surface fill, 1pt `fieldBorder`.
- **Tabs**: `UnderlineTabs`. Selected: ink SemiBold label, 2pt `accent` underline.
- **Options and filter chips**: `OptionBox`, square, 44pt, 1pt `fieldBorder`;
  selected = `accentFill` + `onAccent` text + 1pt ink border. Chips that open
  something show a trailing chevron.
- **List row**: 16pt vertical padding, 12pt gap, 44pt thumbnail, Body SemiBold
  title over Meta, hairline divider, chevron when it navigates.
- **Owned badge**: 18pt `accentFill` circle, `onAccent` check, 2pt background ring.
- **Need tag**: `badge` font, surface fill, 1pt `fieldBorder`.
- **Progress**: `BindleProgressBar`, 4pt square, hairline track, `accent` fill,
  always beside a text value.
- **Empty pocket**: 8pt corner, 1pt dashed (4, 3) `fieldBorder`, 17pt plus.
- **Sheets**: inline title, Cancel leading, confirm trailing (Body SemiBold).
  Bottom bars: surface + top hairline + one primary button.
- **Errors**: inline `meta` in `error` with an SF Symbol; post a VoiceOver
  announcement.
- **Empty states**: `EmptyStateView` (title, one line, one primary action).

## Accessibility (WCAG 2.2 AA)

- Text 4.5:1; large text (24pt+, or 19pt bold) and control outlines 3:1. Add any new
  color pair to `DesignTokenTests` for light and dark.
- Every tap target is at least 44×44pt.
- Every icon-only button has an `accessibilityLabel`.
- State is never color only: selected, owned and liked are spoken.
- Everything scales with Dynamic Type; headers wrap at accessibility sizes.
- Reduce Motion turns off shimmer and animated transitions.
- Check every new screen in dark mode.
