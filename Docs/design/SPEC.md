# MyBinder visual spec (Squarespace-inspired)

Owner ask, 2026-12-10: copy the look of Squarespace's iOS app and website closely,
with our own branding (no Squarespace names, logos or typeface). Research
screenshots and computed CSS live in [`refs/`](refs/README.md); the app as it was
before this pass is in [`before/`](before/).

The rules below are what the app follows. Accessibility (WCAG 2.2 AA) wins over
any reference where the two disagree.

## What the references show

| Reference | What we take from it |
|---|---|
| [App home](refs/appstore-01.png) | Left-aligned screen title in a medium weight, not bold. Small square-ish quick-action chips under it. Sections split by quiet grey bands, each with a 15pt semibold heading and a trailing arrow. |
| [Finance list](refs/appstore-09.png) | Underline tabs (Payments / Payouts) instead of a segmented control. "All ⌄" text filter. Rows: bold figure, grey meta under it, full-width hairline between rows, no cards or rounded groups. |
| [Pay link](refs/appstore-02.png), [Quick pay](refs/appstore-05.png) | Inline, centred 15pt semibold title on pushed screens. Fields: quiet fill, square corners. Full-width black primary button. Big light figures for money. |
| [Acuity client](refs/acuity-02.png), [share links](refs/acuity-08.png) | Settings-style lists: tiny UPPERCASE grey section labels, plain rows, hairline dividers, chevrons. No inset grouped rounded cards. |
| [Acuity checkout](refs/acuity-05.png) | Option boxes: square, 1px border, selected one gets a heavier black border. |
| [Website login](refs/web-login-mobile.png) | Square corners everywhere. Outlined "Continue with" buttons. UPPERCASE 11pt field labels. |
| [Website home](refs/web-home-mobile.png), [templates](refs/web-templates-mobile.png) | Large display type in a light weight with tight negative tracking. Black, white and greys only; images carry colour. |

## Tokens

**Colour.** Unchanged ink/background/surface/secondary ink. New `fieldBorder`
(light `#858585`, dark `#747474`) for every control outline: search fields, text
fields, chips, option boxes, small outlined buttons. It meets 3:1 against both
background and surface in light and dark (WCAG 1.4.11). `hairline` is only for
dividers between rows, never for the edge of something you tap. `well` is the
quiet grey band between sections.

**Type** (Inter, all Dynamic Type):

| Token | Size / weight | Tracking | Use |
|---|---|---|---|
| `screenTitle` | 34 / Medium | -0.03em | Root tab titles: Binders, Wishlist, Profile |
| `display` | 34 / Regular | -0.03em | Big figures: wishlist cost to complete |
| `headline` | 28 / Bold | | Centred sheet headings ("Create your account") |
| `title` | 20 / Bold | | Empty state titles (kept; owner likes "No pages yet") |
| `sectionTitle` | 15 / SemiBold | | Section headings with a trailing arrow |
| `eyebrow` | 12 / Medium, UPPERCASE | +0.05em | List section labels, field labels |
| `body` | 15 / Regular | | Body copy |
| `meta` | 13 / Regular | | Secondary lines, prices |

**Shape.** Square corners on every control (radius 0). Card art keeps its
rounded card corners. No shadows: hairlines and black/white do the work.

## Components

- **Screen header.** Root tabs hide the system navigation bar and draw their own
  header: the title on the left and the screen's actions (plain 44pt icon or text
  buttons, no glass circles) on the right, on the same row. Actions never sit
  above the title.
- **Pushed screens** keep the system bar with an inline, centred title.
- **Search field.** Square, 48pt tall, surface fill, 1pt `fieldBorder` outline,
  magnifier at the leading edge, clear button at the trailing edge. A real
  UIKit search field underneath, so VoiceOver, the keyboard's Search key and UI
  tests treat it as a search field.
- **Tabs** that switch what a screen shows (Binders / Pages, Search / Owned /
  Wishlist / All, By set / By price): underline tabs. Equal width, 44pt tall,
  selected label ink SemiBold with a 2pt ink underline, others secondary ink,
  a hairline under the row. Selected state is spoken ("Selected"), not colour
  only.
- **Option pickers** (4 / 9 / 12 pockets, language, tier): square boxes with a
  1pt `fieldBorder` outline; the selected box is solid ink with background-coloured
  text. The system segmented control is restyled this way app-wide.
- **Lists.** Plain style. Section labels are `eyebrow`. Rows have a hairline
  between them and a chevron when they open something. No inset grouped
  rounded cards.
- **Buttons.** Primary: solid ink, square, 48pt. Secondary: 1pt ink outline.
  Small row buttons (Buy): 1pt `fieldBorder` outline, 44pt tap target.
- **Empty states.** Unchanged (owner likes them).

## Accessibility checklist (WCAG 2.2 AA)

- Text 4.5:1 (3:1 for 24pt+ or 19pt bold); control outlines 3:1. Unit tested in
  `DesignTokenTests` for light and dark.
- Every tap target at least 44×44pt.
- Every icon-only button has a spoken label.
- Selected tabs and options say "Selected"; state is never colour only.
- Everything scales with Dynamic Type; headers wrap rather than truncate at
  accessibility sizes.
- Reduce Motion turns off the skeleton shimmer and tab underline animation.
