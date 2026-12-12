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
7. One primary action per screen: baby blue `accentFill`, black `onAccent` text, 48pt tall,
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
| `accent` | #111111 | #F5F5F2 | Same as ink: links, progress, selected tab underline, app tint |
| `accentFill` | #89CFF0 baby blue | #89CFF0 baby blue | Action buttons only: the primary button |
| `onAccent` | #111111 | #121212 | Text on `accentFill` (11.0:1 / 10.9:1); never white (1.7:1) |
| `actionBorder` | #111111 | #89CFF0 | 1pt edge of an action button |
| `error` | #C2261F | #FF8A80 | Error text, invalid field outline |
| `success` | #1E7A3C | #6CCB8A | Saved / synced confirmations |

Color (owner, 2026-12-11): the app is black and white, and the card art is the
color. Baby blue appears in one place only, on buttons that do something:

- `accentFill` (baby blue, black text) is for action buttons only: the screen's
  primary button (Add cards, Add to page, New binder, Subscribe, Copy to my
  binder). Nothing else is blue.
- Buy, Retry, Refresh and Clear filters are solid ink with background-colored
  text (owner, 2026-12-12: the blue Buy didn't look good).
- Checkmarks, owned badges, selected chips and options, tabs, progress bars and
  links are ink. Selected = solid ink with background-colored text.
- One primary (blue) button per screen; the black Buy may repeat down a list.
- Errors are red (`error`) with words or an icon.
- At most one accent-filled element per row, and accent is never the only signal:
  owned cards also say "Owned" to VoiceOver; selected options say "Selected".

## Layout

- Every root tab (Discover, Search, Binders, Wishlist, Profile) starts with the
  same left-aligned `ScreenHeader`. One header per screen: no second big
  centered title under it.
- Text blocks are left-aligned, including sign-in. Empty states are the
  exception: centered, both ways, in the space under the header. Button labels
  and the title of a pushed screen's bar are centered too.
- Search shows a hint, not cards, until the user types or picks a set.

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
- **Tabs**: `UnderlineTabs`. Selected: ink SemiBold label, 2pt ink underline.
- **Options and filter chips**: `OptionBox`, square, 44pt, 1pt `fieldBorder`;
  selected = solid ink with background-colored text. Chips that open
  something show a trailing chevron.
- **List row**: 16pt vertical padding, 12pt gap, 44pt thumbnail, Body SemiBold
  title over Meta, hairline divider, chevron when it navigates.
- **Owned badge**: 18pt ink circle, background-colored check, 2pt background ring.
- **Missing card on a page**: the art 60% greyscale at 60% opacity, no tag or
  check, so the page still reads as a design.
- **Design view**: an eye in the header (page and binder) shows every card in
  full color with no owned or missing marks, and hides progress, cost,
  master set and the Missing list, leaving just the title and pages. The binder's eye is remembered
  per binder and carries into its pages.
- **Progress**: 4pt square bar, hairline track, ink fill,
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
