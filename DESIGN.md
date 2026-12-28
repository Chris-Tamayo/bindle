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
7. One primary action per screen: solid ink `accentFill`, background-colored `onAccent` text, 48pt tall,
   `PillButtonStyle()`. Everything else is secondary (1pt ink outline), a small
   outline button (`PillButtonStyle(kind: .secondary, compact: true)`), or a text link.
8. Toolbar and header buttons are plain: 20pt ink icon or Body Medium ink text,
   44×44pt target, never a glass circle or capsule. Hide the system shared
   background on iOS 26 toolbars: every `ToolbarItem` gets `.plainToolbarItem()`.
9. Buttons that leave or finish a screen (Later, Cancel, Close, Done, Skip, Not now)
   are bare ink text, never outlined or filled: `HeaderTextButton` in a toolbar,
   `PlainTextButtonStyle()` under a primary button. The confirming action of a
   sheet (Save, Create) is the same in SemiBold.
10. No bordered buttons in a sheet, prompt or full-screen cover (owner, 2026-12-22).
   The one primary action is solid; every other action is
   `PillButtonStyle(kind: .plain)`; sign-in buttons sit on a `quietFill`. Text
   fields and option boxes (a choice you select) keep their outline. Every pushed
   screen uses `.plainBackButton()`.

## Color

| Token | Light | Dark | Use |
|---|---|---|---|
| `background` | #FAFAF8 | #121212 | Every screen |
| `surface` | #FFFFFF | #1C1C1E | Fields, sheets, bars, secondary buttons |
| `well` | #F0EFEB | #1A1A1A | Quiet band behind hero art |
| `quietFill` | #E2E1DC | #303032 | Sign-in buttons: a fill instead of an outline |
| `ink` | #111111 | #F5F5F2 | Text, icons, primary button |
| `secondaryInk` | #575E6B | #9CA3AF | Meta text, unselected tabs |
| `hairline` | #E5E5E0 | #262626 | Row dividers only |
| `fieldBorder` | #858585 | #747474 | Outlines of controls (3:1) |
| `accent` | #111111 | #F5F5F2 | Same as ink: links, progress, selected tab underline, app tint |
| `accentFill` | #111111 | #F5F5F2 | Action buttons: the primary button and Buy (= ink) |
| `onAccent` | #FAFAF8 | #121212 | Text on `accentFill` (= background) |
| `actionBorder` | #111111 | #F5F5F2 | 1pt edge of an action button (= ink) |
| `switchOn` | #111111 | #747474 | Track of a switch that is on (its knob is always white) |
| `error` | #C2261F | #FF8A80 | Error text, invalid field outline |
| `scrim` | #000000 80% | #000000 80% | Dims the page behind a card shown large |
| `missingCard` | #808080 | #808080 | Behind the faded art of a card you don't own |
| `success` | #1E7A3C | #6CCB8A | Saved / synced confirmations |

Color (owner, 2026-12-12): the app is all black and white, and the card art is
the color. There is no blue or other accent anywhere.

- Action buttons (Add cards, Add to page, New binder, Subscribe, Copy to my
  binder, Buy, Retry, Refresh, Clear filters) are solid ink with
  background-colored text.
- Checkmarks, owned badges, selected chips and options, tabs, progress bars and
  links are ink. Selected = solid ink with background-colored text.
- One primary button per screen; Buy may repeat down a list.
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
- **MyBinder's account**: `OfficialBadge`, a background-colored star on a solid ink
  circle, 18pt before "@mybinder" and 32pt in the creator row. Only for MyBinder's
  own pages and account; never a check mark, which would read as "verified".
- **Missing card on a page**: the art 60% greyscale at 60% opacity over
  `missingCard`, so it looks the same on every page background, in Discover and
  in both modes (`missingCardFade`). No tag or check, so the page still reads
  as a design.
- **Selected card in a picker**: a 2pt ink outline around the art only, never
  around the text under it, plus its number.
- **Page screen**: the bar holds back and •••. The page's name is centered under
  it with a pencil (tap to rename), then its place in the binder, then the pockets.
  Changes save by themselves; in •••, "Undo last change" takes back the last one and
  "Undo all changes" puts the page back to how it was when opened. The card bank sits
  right under the pockets, so a card is a short drag away.
- **Design view**: the "Highlight owned" switch (`HighlightOwnedSwitch`), in a page's bottom bar and
  beside "Pages" on a binder. On, the default, greys out cards you don't own; off shows
  every card in full color with no owned or missing marks, and hides progress, cost,
  master set and the Missing list, leaving just the title and pages. The choice is remembered
  per binder and carries into its pages.
- **Edit binder**: one text "Edit" beside a binder's title opens a sheet with its name,
  pockets per page and page background. The page's ••• menu and a binder's
  touch-and-hold menu open the same sheet. Nothing changes until Done; Cancel keeps
  the binder as it was.
- **Page background**: black for new binders, white, or matching light or dark mode.
- **Discover**: search field, one row of chips (sort, Owned, EN, JP, Size), then
  pages in two columns. A chip with more than two choices opens a bottom sheet
  with a checkmark on the current one. A page opens large, one a screen, and
  swiping up moves through the same results.
- **Public pages** (Discover, profiles, saved): full color by default. "Owned" on
  Discover is one tap: only pages with a card the viewer owns, the most complete first. It greys out the
  cards they don't own and shows "You own 3 of 9" and the cost to complete. The check circle on an
  opened page opens a sheet that does the same greying for any public page. The creator's own owned marks are never shown.
- **Progress**: 4pt square bar, hairline track, ink fill,
  always beside a text value.
- **Pages**: only pages you designed; master set pages stay in their binders. Two
  across with the text of a public page tile, like Saved; one at accessibility sizes.
- **Wishlist**: the Sort menu also picks "Binders" (your own, the default), "Master sets" or "All" when
  there are both kinds. Its label names the choice, and a line under the cost counts what's hidden.
- **Binder list**: folders, then your own binders with no label, then "Master sets" under a section label.
  With only one kind there is no label.
- **Saved and Liked**: what you saved (pages and binders) is a segment of the
  Collection tab, apart from your own, under section labels with a count; pages you liked are on Profile, with a lock
  and "Only you can see your likes."
- **Empty pocket**: 8pt corner, 1pt dashed (4, 3) `fieldBorder`, 17pt plus.
- **Sheets**: inline title, Cancel leading, confirm trailing (Body SemiBold).
  Bottom bars: surface + top hairline + one primary button.
- **Prompts**: every pop-up slides up from the bottom edge, as tall as its content;
  never `.alert` or `.confirmationDialog` (owner, 2026-12-22). Title, one line,
  the solid button, other choices and Cancel as plain text.
  `.confirmSheet` asks a question; `style: .list` shows a longer set of options
  as text rows; `.notice` is a message with OK; `.nameSheet` has one text field.
- **Errors**: inline `meta` in `error` with an SF Symbol; post a VoiceOver
  announcement.
- **Welcome tour**: a piece of the real app, then a `screenTitle` and one line just above
  the button, so the words don't move between screens. Dots show progress only.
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
