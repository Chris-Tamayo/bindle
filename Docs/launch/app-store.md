# TestFlight and App Store launch kit

Everything needed to submit MyBinder, in the order you'll need it. Items marked
**Owner** need Chris; the rest is in the repo already.

## 1. App Store Connect setup (Owner)

- [ ] App record: rename to "MyBinder: TCG Binder Pages" (was "Bindle: TCG Binder Pages"), bundle ID `com.tamagostudio.bindle`.
- [ ] Subscription group "MyBinder Pro" with two auto-renewable subscriptions, both at level 1, no introductory offers, Family Sharing off:
  - Monthly: reference name "MyBinder Pro Monthly", product ID `com.tamagostudio.bindle.pro.monthly`, 1 month, USD 4.99, display name "MyBinder Pro Monthly"
  - Yearly: reference name "MyBinder Pro Yearly", product ID `com.tamagostudio.bindle.pro.yearly`, 1 year, USD 29.99, display name "MyBinder Pro Yearly"
  - The product IDs must match exactly, and can't be changed or reused later
  - Description for both: "Unlimited pages and master sets."
  - Review screenshot: the paywall sheet (see section 4)
- [ ] Paid Applications agreement, tax and banking signed (subscriptions don't load without it).
- [ ] Pricing and Availability: only the US, Canada, UK, Australia and New Zealand (Chris, 2026-12-24). Set the same five on the subscription's own availability.
- [ ] EU trader status (Business > Agreements > Compliance): "I'm not a trader under the DSA or I don't plan to distribute in the EU", because the launch leaves out the 27 EU countries. Before adding any EU country, revisit it: a trader's address, phone and email show on the EU product page.
- [ ] Privacy policy URL https://mybinder.tamago.studio/privacy/, terms URL https://mybinder.tamago.studio/terms/, support URL https://mybinder.tamago.studio/support/, marketing URL https://mybinder.tamago.studio/ (see `Docs/launch/website.md`; the app's own links are in `Config/Base.xcconfig`).
- [ ] TestFlight: add internal testers, then an external group (needs Beta App Review).

## 2. Metadata

**Name:** MyBinder: TCG Binder Pages (26)

**Subtitle:** Discover & fill master sets (27)

**Promotional text:** Browse binder pages from other collectors, save the ones you love, and fill them in card by card.

**Keywords:** binder,tcg,cards,collection,tracker,wishlist,master set,pocket,page,planner,collector,japanese (100 max, no trademarks)

**Description:**

> MyBinder is a binder-page planner for trading card collectors.
>
> PLAN PAGES
> Lay out 4, 9, 12 or 16-pocket pages with real card art. Mark each pocket owned or wanted, and watch the page fill in.
>
> DISCOVER
> Swipe through pages other collectors have published. Search by a card to see every page that uses it. Save a page to your binder and every card starts as wanted.
>
> TRACK WHAT'S MISSING
> Your wishlist is built from every wanted pocket. See market prices, the cost to finish a page, and links to buy a single card.
>
> MASTER SETS
> Generate a binder for a whole set in set order, English or Japanese.
>
> FREE AND PRO
> Make 20 pages in as many binders as you like, plus one master set of any size, free, forever. MyBinder Pro ($4.99/month or $29.99/year) unlocks unlimited pages and master sets. Discover, search, likes and saves are always free.
>
> MyBinder is an unofficial fan app. It is not affiliated with, endorsed by, or sponsored by Nintendo, Creatures Inc., GAME FREAK inc., or The Pokémon Company.

**Category:** Reference (primary), Lifestyle (secondary). Age rating: 4+ with "Infrequent/Mild" none; user-generated content is moderated (report, block, auto-hold, admin queue).

## 3. App Privacy (nutrition labels)

These match what the app actually sends, and `Resources/PrivacyInfo.xcprivacy` lists the same types, so change both together (see `Backend/supabase/migrations/*analytics*` and `Core/Analytics`). No tracking: no ad SDKs, no data shared with data brokers, so **"Data used to track you": none** and no App Tracking Transparency prompt.

| Data type | Collected | Linked to user | Purpose |
|---|---|---|---|
| Contact Info › Email address | Yes, only if the user signs in (Apple may relay a private address) | Yes | App functionality (account) |
| Identifiers › User ID | Yes, when signed in | Yes | App functionality, Analytics |
| User Content › Other user content (binders, pages, titles, tags, reports) | Yes, when signed in and syncing or publishing | Yes | App functionality |
| Search History (card search text) | Yes, unless turned off in Profile › Share usage data | Yes when signed in, otherwise a random install ID | Analytics |
| Purchases › Purchase history (only that Pro was started or restored) | Yes, unless turned off | Yes when signed in | Analytics |
| Usage Data › Product interaction | Yes, unless turned off in Profile › Share usage data | Yes when signed in, otherwise a random install ID | Analytics |
| Diagnostics › Crash data, Performance data | Yes (MetricKit crash and hang reports), unless turned off | Yes when signed in | App functionality |

Not collected: name, phone, address, location, contacts, photos, browsing history, payment info (Apple handles purchases), device ID / IDFA.

Deletion: Profile › Settings › Delete account removes the account and every row tied to it (binders, pages, likes, saves, reports filed, analytics events, crash reports). The app then starts a new install ID.

## 4. Screenshots

6.9" (1320×2868) and 6.5" sets, 3–6 each. Use real card art from TCGdex only inside binder pages; **no official logos, the Poké Ball, the Pokémon wordmark, or character art outside a card**.

1. Discover feed on a full 9-pocket page — "Find binder pages worth copying"
2. Builder with a half-filled page (owned and wanted) — "Plan every pocket"
3. Card search → pages with this card — "Search by the card you want"
4. Wishlist with prices and cost to complete — "Know what's missing and what it costs"
5. Master set binder header — "Build a master set, in order"
6. (Optional) Japanese set — "English and Japanese"

Capture from the simulator with sample data after signing in to a seeded account; set the status bar with `xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100`.

## 5. App Review notes

> MyBinder is a planner for physical trading card binders. Accounts are optional; everything except publishing, likes, saves and sync works signed out.
>
> Sign in: use Sign in with Apple with any Apple ID, or the demo account below (Owner: create one and fill in).
>
> Subscription: MyBinder Pro ($4.99/month or $29.99/year) is offered when the user adds a 21st page (Collection › Binders › + for a binder, then + to add pages) or starts a second master set. It can also be opened any time from Profile › Settings › Get MyBinder Pro. The paywall shows price, renewal terms, Restore and Close, and links to Terms and Privacy.
>
> User-generated content: published pages can be reported (… menu on any page or profile), users can be blocked, pages with 3 reports are hidden automatically, and moderators review a queue within 24 hours. Community rules are in Profile › Community rules. Publishing rejects profanity in titles, descriptions and tags.
>
> Card images and data come from TCGdex (an open card database). MyBinder is an unofficial fan app with a disclaimer on the Profile screen and in the description.
>
> Account deletion: Profile › Settings › Delete account.

## 6. Turn the paused tests back on

The UI tests and GitHub's Mac jobs were paused in Dec 2026 to save time before
launch (CLAUDE.md, "Bringing the paused tests back"). Before the first external
TestFlight build:

- [ ] Set the repository variables `RUN_MAC_CI` and `RUN_UI_TESTS` to `true` (Settings > Secrets and variables > Actions > Variables).
- [ ] Change the `RUN_UI_TESTS` default in `scripts/test.sh` to 1, and put the UI test lines back in CLAUDE.md's change flow.
- [ ] Run the full `scripts/test.sh` and fix the UI tests that fail (BinderDashboard, BinderCardBank, PriceSparkline and Export were already failing when they were paused).

## 7. Each TestFlight build

`scripts/testflight.sh`, on the Mac, from a clean checkout of `origin/main`. It
archives with the Release configuration, checks the archive really points at
AWS, and uploads it. The build number is the commit count, so it goes up by
itself; change `CFBundleShortVersionString` in `project.yml` for a new version.

- [ ] CI green on `main` and `scripts/test.sh` passes
- [ ] The latest `main` deploy to AWS finished (Actions > AWS)
- [ ] Run `scripts/testflight.sh --check` (archive only, though it may create signing files with Apple), then `scripts/testflight.sh`
- [ ] What to Test: the discover → save → mark owned → publish loop (PRD Phase 8 acceptance)

## 8. Beta checklist (PRD Phase 8 acceptance)

A tester with no help from us can:

1. Find a page in Discover or by searching a card.
2. Save it to a binder (signing in when asked).
3. Mark cards they own in the saved copy.
4. Build and publish a page of their own.

Track it with `select public.product_metrics();` as an admin: `saveRate` is the 90-day gate metric (PRD Q5).

## 9. After launch: saved ideas

Ideas Chris wants to keep for after launch, not built yet.

- [ ] **Favorite card as profile picture** (Chris, Dec 2026). Let people pick a card they like, cropped to its artwork, as their profile picture. No photo uploads: that means storing pictures and moderating them, and photos aren't the point of the app. Card images are already in the catalog, so there is nothing to moderate, and it makes creators easier to recognize in Discover.

## 10. Possible: not required for launch

On hold. Don't build these until Chris says so.

- [ ] **Switch that hides card images** (Chris, 2026-12-24: hold off for now). A setting we control on the server that makes the app show each card's name, set and number instead of its picture, without an app update, so we could comply quickly with a takedown request. The app already shows a card that way when its picture is missing.
