# Squarespace design references

For internal study only, while restyling MyBinder after Squarespace's design language. Not for shipping in the app.
Captured 2026-12-10.

## Website screenshots

Taken with headless Chrome: mobile is 390×844 at 2x (iPhone Safari user agent), desktop is 1440×900. All images are resized to at most 1200px; full-page shots are 800px wide.

| File | Source |
|---|---|
| web-home-mobile.png, web-home-desktop.png, web-home-mobile-full.png | https://www.squarespace.com |
| web-templates-mobile.png, web-templates-desktop.png, web-templates-mobile-full.png | https://www.squarespace.com/templates |
| web-pricing-mobile.png, web-pricing-desktop.png | https://www.squarespace.com/pricing |
| web-domains-mobile.png, web-domains-desktop.png | https://www.squarespace.com/domains (redirects to https://domains.squarespace.com) |
| web-login-mobile.png, web-login-desktop.png | https://account.squarespace.com (redirects to login.squarespace.com) |
| web-appstore-listing-desktop.png | https://apps.apple.com/us/app/squarespace-run-your-business/id1361797894 (the mobile shot failed to load) |

`/tour/mobile-app` returns a 404 and squarespace.com has no page about its iOS app, so I used the App Store listing instead.

## App Store screenshots

From the iTunes Search API (`https://itunes.apple.com/search?term=squarespace&entity=software&country=us`), every URL in `screenshotUrls` and `ipadScreenshotUrls`, converted to PNG. App id 1121520264 returns no results; the Squarespace app is 1361797894.

| Files | App |
|---|---|
| appstore-01…09.png, appstore-ipad-01…09.png | Squarespace: Run your business (id 1361797894) |
| acuity-01…08.png, acuity-ipad-01…08.png | Acuity: Appointment Scheduler (id 1179146771), by Squarespace |
| unfold-01…08.png | Unfold: Reels & Story Maker (id 1247275033), by Squarespace |

## CSS from squarespace.com

Computed styles from `page.evaluate` at 1440px wide (unless noted).

### Type

| Element | Page | Font | Size | Weight | Letter spacing | Line height | Other |
|---|---|---|---|---|---|---|---|
| h1 hero | home | Clarkson | 64px | 300 | -3.84px (-0.06em) | 66.6px (1.04) | |
| h1 | pricing | Clarkson | 56px | 300 | -2.24px (-0.04em) | 60.5px (1.08) | |
| h1 | domains | Clarkson Serif | 72px | 300 | -3.6px (-0.05em) | 67px (0.93) | |
| h2 section | home | Clarkson | 40px | 400 | -1.6px (-0.04em) | 43.2px (1.08) | |
| h2 / h3 card title | pricing, domains | Clarkson | 20px | 500 | -0.2px (-0.01em) | 24px (1.2) | |
| h3 tile | home | Clarkson Serif | 26px | 400 | -0.52px (-0.02em) | 28px | white over imagery |
| Body | pricing, domains | Clarkson | 15px | 400 | -0.015px | 21px (1.4) | #000 |
| Eyebrow / meta | home, pricing | Clarkson | 12px | 500 | 0 | 12px | UPPERCASE, #898989 |
| Nav link | home | Clarkson | 14–16px | 400–500 | 0 | | UPPERCASE (PRODUCTS, SOLUTIONS, LOG IN) |
| Login title h1 | login | Clarkson | 22px | 600 | 0 | 28px | #0E0E0E, centred |
| Login field label | login (390px) | Clarkson | 11px | 500 | 0.75px | | UPPERCASE, #666666 |

Clarkson is Squarespace's own typeface; the fallback chain is Helvetica Neue / Helvetica / Arial.

### Buttons

| Button | Background | Text | Border | Radius | Padding | Height | Type |
|---|---|---|---|---|---|---|---|
| Primary CTA (START WITH THIS TEMPLATE →) | #000 | #FFF | none | 4px | 23px 28px | 60px | 14px / 500, UPPERCASE, trailing → |
| CTA on dark hero (GET STARTED →) | #FFF | #000 | none | 4px | 23px 28px | 60px | 14px / 500, UPPERCASE |
| Secondary (VIEW FULL FEATURE LIST) | transparent | #000 | none | 4px | 23px 28px | 62px | 14px / 500, UPPERCASE |
| Login LOG IN (disabled state) | #F2F2F2 | #B7B7B7 | none | 0 | 0 16px | 44px | 12px / 500, +0.5px, UPPERCASE |
| Continue with Google / Apple / Facebook | transparent | #000 | 1px solid #000 | 0 | 0 22px | 55px | 14px / 500, sentence case, logo at leading edge |
| Pay annually / monthly toggle | transparent | #000 selected, #5A5A5A not | none | 0 | 16px | 53px | |
| Carousel arrow | | #FFF | none | 50% | | 32px | |

### Inputs

| Input | Background | Border | Radius | Height | Padding | Type |
|---|---|---|---|---|---|---|
| Domain search (light) | #F9F9F9 | none | 8px | 59–63px | 19px 64px 19px 44px (leading icon) | 15–18px |
| Domain search on dark hero | rgba(255,255,255,0.2) | none | 8px | 62px | | 16px, white |
| Login email / password | transparent | none on the input; an underline below the field (about 1px #E0E0E0 at rest, 2px #000 focused, from the screenshot) | 0 | 22px text, 50px row | 0 | 14px; uppercase 11px label above |

### Colour

| Use | Value |
|---|---|
| Page background | #FFFFFF |
| Ink | #000000 (login uses #0E0E0E) |
| Secondary text | #666666, #5A5A5A |
| Meta / eyebrow | #898989 |
| Disabled text | #B7B7B7 |
| Disabled fill / quiet fill | #F2F2F2, #F9F9F9 |
| Hairlines | about #E0E0E0 |

Accent colour is absent: everything is black, white and greys, with photography supplying the colour.
