# Pokemon Binder App — PRD and Implementation Specification

**Working title:** `{{APP_NAME}}` — replace before launch. Tentative candidate: Bindle (see "Naming and App Store ASO"). Do not use "Pokemon", "Poke Ball", set logos, or official artwork in the app name, icon, or logo.

**Platform:** Native iOS first  
**Document status:** Build specification for Claude Code  
**Version:** 1.3 — updated 2026-12-08: Grill-me Rounds 1-5 settled, shared understanding confirmed by owner. Bindle locked as working name; Supabase backend; TCGdex card data; no trial at launch; thin vertical slice first; 4/9/12 layouts first; 50 seed pages; feed 40/40/20; two-tier card images.

## How to use this document

Give this file to Claude Code and ask it to implement one phase at a time from "Phased implementation plan" near the end. Do not ask it to build the whole product in one pass.

For each phase, Claude Code should:

1. Read this entire document first.
2. State which phase it is implementing and list the files it will create or change.
3. Implement only that phase.
4. Run the relevant build and tests.
5. Report what was completed, what was stubbed, and any decision it had to make.
6. Stop and wait for review before starting the next phase.

Where this document says **must**, treat it as a requirement. Where it says **should**, treat it as the default unless there is a strong technical reason to differ. Where it says **later** or **v2**, do not build it in the MVP.

## Grill-me decisions — locked (Rounds 1-5, 2026-12-08)

These decisions were settled with the owner via Matt Pocock's grill-me / grilling interview and supersede earlier tentative wording where they conflict. Do not re-open them without owner approval. Treat Bindle as an independent project.

**Who / loop**
- Q1: General collector first. Japanese is a bonus, not the main selling point. Default English, Japanese as a toggle.
- Q2: Discover-and-save is the primary loop in the first 2 minutes.
- Q3: Community feed first. Owner will provide 50 seed pages (Q8).
- Q4: Start now with Claude Code (not after a validation gate).
- Q5: 90-day gate: 500 free users + 20% save rate. Money gate after. Park if nobody saves/copies after 30 days live.
- Q6: Backend is Supabase.
- Q7: Per-card Buy Now in MVP, per-page cart in v1.1.

**Seed / onboarding / slice / growth**
- Q8: 50 seed pages: 25 species, 15 master-set, 10 rainbow/theme/artist. English first, ~10 Japanese as bonus. Popular Pokemon first. Species list: Charizard, Pikachu, Umbreon, Espeon, Gengar, Mewtwo, Mew, Lugia, Entei, Rayquaza, Eevee, Snorlax, Dragonite, Blastoise, Venusaur, Gyarados, Sylveon, Vaporeon, Jolteon, Flareon, Lucario, Greninja, Mimikyu, Psyduck, Bulbasaur. Owner may swap 2-3.
- Q9: Default English, Japanese toggle, no separate onboarding for language.
- Q10: Treat Bindle as independent. Do not ask about the owner's other work.
- Q11: Thin vertical slice first: Phase 0 + local builder + TCGdex search + publish + Entei search + feed with seed pages end-to-end, then accounts/sync/likes/saves.
- Q12: First 500 from friends + people who already post binder pages on Reddit/TikTok, TestFlight, no paid ads.
- Q13: Free tier and Pro locked — see Monetization.
- Q14: Bindle locked as working name for code/TestFlight, with App Store/trademark/domain/handle checks in parallel.

**Round 3**
- Q15: Yes, seed species list above.
- Q16: Do 4-, 9- and 12-pocket layouts first. 16-pocket later, not in the thin slice.
- Q17: Feed mix 40% trending (last 7 days) / 40% personalized / 20% new. At launch trending/personalized will mostly be seed pages — do not change to pure random.
- Q18: Anyone in TestFlight can publish after Sign in with Apple + username. Report/block + moderation queue. No comments/DMs. Do not pre-approve every page.
- Q19: Master sets: main set only, variants/reverse holos as a separate toggle, clearly labeled.
- Q20: Prices USD default, EUR only as labeled fallback where no USD price, never mix currencies in one total, "No price data" never $0.
- Q21: No trial at launch. Free discovery/search forever. Pro is unlimited capacity. Paywall at the 4th binder, or the 41st page of a free binder (page cap added 2026-12-10). See Monetization for the full model and the reasoning (trial = blindsiding risk; capacity check is easy, trial state transitions are hard).

**Round 4**
- Q22: Onboarding: no account to build, sign-in only to publish/like/save/sync/restore Pro. No paywall before the first save.
- Q23: Creator reward: monthly leaderboard by saves, 1 month Pro + badge, no cash. Plus featuring on Discover for top pages.
- Q24: Buy Now placement: card detail + wanted slot only, opens Safari, disclosure visible. Not on owned slots, not on empty slots.
- Q25: Copy credit: "Inspired by @creator" stays, creator gets notified ("@user saved your page", aggregated if frequent). Saver can edit title/cards/layout, attribution stays while substantially derived.
- Q26: Wishlist fill-in: default to the selected slot only, ask before marking every matching slot owned.
- Q27: Analytics for the 20% gate: track feed_viewed, page_saved, slot_marked_owned, paywall_viewed, subscription_started. Likes alone do not count toward the gate.

**Round 5**
- Q28: Offline: local binders viewable/editable offline. Feed/search/publish/price refresh need online, with a clear offline state + retry. Do not cache the whole catalog offline for MVP.
- Q29: Empty states: never show a blank feed. Too few pages -> show seed pages. Search with no results -> explain active filters, offer to clear them. Empty binder -> show next action.
- Q30: Card images are two-tier (see Card picker / Prices): low.webp 245x337 for grid/feed/builder/search list, high.webp 600x825 on demand for card detail only. Lazy-load + cache, placeholder on failure, no download/share/print of full-res.
- Q31: Thin slice definition and acceptance test — see "Thin vertical slice (build first)" below.
- Q32: Design locked as written in Design requirements. No redesign mid-slice.
- Q33: Launch legal: Claude Code builds the in-app safeguards (report/block, moderation, account deletion, links). Owner provides a support email + privacy/terms URLs before TestFlight. Generator as a starting point, lawyer only if owner decides later. Do not block the slice on legal perfection.

## Thin vertical slice (build first)

Build this end-to-end before adding features on top of it:
Supabase setup + TCGdex ingestion, local builder for 4/9/12, card search (EN default, JP toggle), Sign in with Apple, publish, Entei search ranked by saves, feed 40/40/20 with the 50 seed pages, like/save/copy with credit, wishlist/master-set progress, cached prices + cost-to-complete, per-card Buy Now, free limit of 3 binders with 40 pages each, with "2 of 3 used" and "12 of 40 pages" visible.

Out of slice: 16-pocket, per-page Buy Now cart, weekly themes, leaderboard, price history/alerts, web links.

Acceptance: a new TestFlight user can search Entei, save a page, mark slots owned, see cost to complete, and publish — without developer help. If that loop does not work end-to-end, do not add features on top of it.

## Product summary

`{{APP_NAME}}` is a native iOS app for planning Pokemon card binder pages and discovering binder pages made by other collectors.

Existing binder planners are mostly web-only and focus on building a page in isolation. This app's differentiator is discovery:

- **Search by card:** Search "Entei" and see the most saved, copied, and liked public binder pages that include an Entei card.
- **Shuffle feed:** Scroll a full-screen feed of popular, personalized, and new binder pages, then like or save/copy a page into your own binder.
- **Fill-in loop:** A copied page starts with every card marked wanted/missing. As the user obtains cards, they mark slots owned, watch the page fill in, and can publish the finished page back to the feed.

The core loop is:

```text
Discover a page -> Save/copy it -> See cost to complete -> Buy Now (affiliate)
-> Mark slots owned -> Publish finished page -> Someone else discovers it
```

Japanese cards are supported, not the main selling point (Q1). Default is English, with a Japanese toggle. Card search, set browsing, master-set tracking, and page filters must distinguish English and Japanese printings where the underlying data allows it — Japanese sets are their own sets, not English translated.

## Positioning

This is not a generic collection tracker, price portfolio, scanner, marketplace, or game. It is a binder-page planner with a discovery feed.

Table-stakes features — builder, wishlist, owned/missing state, master sets, and prices — make the app complete. They do not differentiate it. Discovery by card, the shuffle feed, one-tap copy with creator credit, and Japanese support are the reasons to choose this app.

## Naming and App Store ASO

Status: recommendation, not a final decision. Keep `{{APP_NAME}}` in code
until the owner picks a name and checks App Store availability, trademark,
domain, and social handles. A web search on 2026-12-08 found no direct
trading-card app using the top pick below; that is not a clearance search.

### Naming rules

- Do not use "Pokemon", "Poke", a Pokeball, set logos, or official art in
  the brand, app name, or icon. Nominative use belongs only in subtitle,
  keywords, description, and in-app identification text, subject to review.
- Avoid the crowded clusters competitors already own: `*Bindr`
  (PkmnBindr, xBindr), `*Binder` as the whole brand (Digital Binder,
  Michi Binder, Binder Builders, Binder Forge, ChaseBinder), `9Pocket` /
  `Ninepocket` / `Ninth Pocket`, `PocketBind`, `Pagefoil`, `PageNine`,
  `Ninefold`, `Sleeved`/`Sleevd`, `TCGPages`, and `Collectr`-style
  dropped-vowel tracker names. A name in those clusters reads as a clone
  and is hard to search for uniquely.
- Brand first, keyword second: `Brand: TCG Binder Pages`. Apple indexes
  the name (30 characters), subtitle (30), and keyword field (100).
  Do not repeat words across those fields; Apple combines them.

### Recommended shortlist — v1.2

Owner feedback 2026-12-08: Foliobound is not memorable/shareable enough
(4 syllables, "folio" is obscure, hard to say once in a video and have
someone remember/spell it). Spread was demoted for the same reason in
reverse — it sounds like a money / sports-betting spread. The test for
every name below is: hear it once, spell it, say it to a friend, hashtag
it. Brand must be specific to binder-page design (the main vision), not
generic tracker — master sets are a binder in set order, so a page-level
name already covers master-set tracking. Generic tracker names put the
app head-to-head with Collectr/Dex, where tracking is table stakes.

| Rank | App Store name | Chars | Why |
|---|---|---:|---|
| 1 | Bindle: TCG Binder Pages | 24 | Tentative #1. Cute, 2 syllables, binder + bundle, easy to spell after hearing once, ownable, no crowded cluster. "I made this in Bindle" reads like a friend telling you. |
| 2 | Tuck: TCG Binder Pages | 22 | Shortest, most verb-able — you tuck cards into pockets. "Tuck it away." Very ownable and sayable. |
| 3 | Pocketful: TCG Binder Pages | 28 | "A pocketful of cards." Cute and memorable. Warning: Pocket* is crowded (PocketBind, PocketBinder, Pocket Pages) — check collisions harder than the others. |
| 4 | Flip: TCG Binder Pages | 22 | Flipping binder pages, 1 syllable, super shareable. But generic — Flipboard and many Flip apps — trademark / App Store search will be messy. |
| 5 | Leaf: TCG Binder Pages | 22 | Folio = leaf, same idea as Foliobound but 1 syllable and cute. Minimalist, fits the design. Less obvious it's a binder; subtitle has to work harder. |

Demoted to backups: Foliobound (not memorable/shareable), Spread
(money-spread association), Fillfolio, Pagebound, Gridfolio, Bindwise.

Avoid as primary names: PocketPages (too close to PocketBind /
Pocket TCG Binder), Ninefold (already a TCG binder app in development),
and any `Poke*` name (IP and App Store rejection risk).

### Recommended listing for the top pick

```text
Name:     Bindle: TCG Binder Pages            (24/30)
Subtitle: Discover & fill master sets         (27/30)
Keywords: pokemon,planner,wishlist,collection,card,japanese,
          organizer,tracker,shuffle,copy,checklist   (90/100, no spaces)
```

- Name carries the highest-intent terms: TCG, binder, pages.
- Subtitle carries the differentiator (discover, fill) plus master sets,
  instead of repeating binder/pages.
- Keyword field adds planner, wishlist, Japanese, shuffle, and copy
  without repeating name/subtitle words.
- `pokemon` in the keyword field is a deliberate ASO/IP decision for the
  owner to confirm before submission; if review or counsel objects,
  remove it and add `sets,album,layout,creator,community` within 100
  characters. Never move it into the name or icon.
- Screenshots must sell discovery, not generic tracking: (1) search a
  card, see ranked pages; (2) shuffle feed, save a page; (3) fill in
  owned slots; (4) cost to complete; (5) master-set progress.
  Caption each in search words a collector would type.

## Goals

### Product goals

- Let a user build a realistic binder page in under two minutes.
- Let a user search any card and immediately find good public pages containing it.
- Make saving/copying another collector's page easier than rebuilding it manually.
- Show what a page costs to complete, based on its missing cards.
- Give creators visible credit and a reason to publish pages publicly.
- Support English and Japanese collecting from the first public release.

### Business goals

- Validate whether discovery creates repeat use, not only one-off page building.
- Reach an initial target of roughly 20-25 Pro subscribers, consistent with about $100/month at a $5/month price before platform fees and taxes.
- Grow primarily through organic channels: short-form video, collector communities, search, and shareable pages. Paid acquisition is not assumed to work for the MVP because expected lifetime value is low relative to typical acquisition cost.

### Non-goals for the MVP

- Card scanning or image recognition.
- Buying, selling, trading, or in-app checkout. Outbound affiliate Buy Now links (see "Feature specification: Buy Now affiliate links") are in scope — they open the marketplace in Safari / in-app browser to buy a physical card. That is not in-app checkout and not a marketplace.
- A general portfolio tracker for graded slabs, sealed product, or other trading card games.
- Real-time prices or price alerts.
- Android, web, or desktop clients.
- Direct messaging or free-text comments.
- True-size printable proxy cards.
- A social network based on follows. Creator profiles are for attribution and browsing, not a follow graph in the MVP.

## Target users

### Primary user: page planner

A collector who plans binder pages by Pokemon, artist, color, era, set, or theme and wants inspiration before buying or rearranging cards.

### Secondary user: master-set collector

A collector completing a set in binder order who needs owned/missing progress and a clear view of remaining cards and cost.

### Secondary user: Japanese collector

A collector who buys Japanese printings and is underserved by English-first tools, especially for older sets and price coverage. This is a bonus segment, not the primary audience (Q1).

### Creator user

A collector who makes attractive pages and will publish them if saving, credit, notifications, and recognition make it worthwhile.

## Success metrics

Instrument these events from the first beta. Do not optimize for likes alone; saves/copies are the stronger signal.

| Metric | Why it matters |
|---|---|
| Pages created | Builder usefulness |
| Pages published | Feed supply |
| Search-by-card sessions | Differentiator usage |
| Page saves/copies | Strongest discovery signal |
| Save rate per feed view | Feed quality |
| Slots marked owned after copy | Fill-in loop completion |
| Cost-to-complete views | Purchase intent |
| Day 7 and Day 30 retention | Repeat use |
| Free-to-Pro conversion | Monetization |
| Reports per published page | Moderation load |

90-day gate (Q5): 500 free users + 20% save rate. Money gate after that. Park the project if nobody saves/copies after 30 days live. Likes alone do not count toward the gate (Q27).

Initial validation questions:

- Do users search by card more than they browse randomly?
- Do feed viewers save pages, or only like them?
- Do copied pages get filled in over time?
- Do creators publish a second page after receiving saves?
- Does Japanese support produce a distinct, loyal segment?

## Scope by release

### MVP (v1.0)

- Native iOS app with local-first page building.
- Sign in with Apple for sync, publishing, likes, and saves.
- Binder and page builder for 4, 9, and 12-pocket pages first (Q16). 16-pocket is later, not in the thin slice or MVP.
- Card search by name, set, number, language, and printing where data allows.
- Owned, wanted/missing, and empty slot states.
- Public/private page visibility.
- Search-by-card discovery ranked primarily by saves/copies.
- Shuffle feed with trending, personalized, and new pages.
- Like, save/copy, creator credit, and creator notifications.
- Wishlist derived from missing slots, plus standalone wishlist items.
- Master-set page generation and progress.
- Cached price display, page value, and cost to complete.
- Buy Now affiliate links per card (TCGplayer + eBay) (Q7, Q24). Per-page cart is v1.1.
- Creator profiles, monthly leaderboard (by saves, Q23), reporting, blocking, and moderation tools.
- Free and Pro tiers with in-app purchase.

### v1.1

- Weekly themes and theme pages.
- Better personalization from owned cards, wishlist, searches, likes, and saves.
- Shareable public web links for pages, if a lightweight web surface is added.
- Export a missing-card checklist as PDF or image.
- Buy Now per-page cart: `Buy missing cards` -> TCGplayer cart (Q7). eBay per-page remains a saved search / list of individual links.
- Price-history sparkline if the chosen price provider supplies history affordably.

### v2 candidates

- Price alerts for a card or for a page's cost to complete.
- Shared Pool-style collaborative binders or accountability features. Not part of this product unless separately approved.
- Android or web client.
- Additional trading card games.
- Advanced design tools: custom backgrounds, merged slots, decorative sleeves, and cover design.

Do not build v2 features during MVP implementation, even if they appear easy.

## Information architecture

Use five primary tabs:

1. **Discover** — shuffle feed, trending pages, weekly theme entry point.
2. **Search** — search cards, sets, creators, and pages; card result opens pages containing that card.
3. **Binders** — user's binders, pages, master sets, and drafts.
4. **Wishlist** — missing cards grouped by page, binder, set, or standalone list; total cost to complete.
5. **Profile** — account, published pages, saves received, likes received, Pro status, settings, blocked users, and legal links.

The builder is presented from Binders or from a saved/copied page. Publishing is an explicit action from a page, never automatic.

## Onboarding

Onboarding must get the user to a useful page before asking for commitment.

1. Brief value proposition: plan pages, discover pages by card, fill in what you own.
2. Ask preferred language focus: English, Japanese, or both. This is a filter preference, not a lock-in.
3. Ask collecting interests: favorite Pokemon, sets, or themes. Allow skipping.
4. Offer three starting actions: build a page, search a card, or browse the shuffle feed.
5. Allow local building without an account.
6. Prompt for Sign in with Apple only when the user tries to publish, like, save/copy a public page, sync, or restore Pro across devices.

Do not show a paywall before the user has built, saved, or viewed a page. Show price clearly before purchase and before any trial starts.

## Feature specification: binder and page builder

### Binders

- A user can create, rename, reorder, archive, and delete binders.
- A binder has a title, optional description, default pocket size, language focus, and ordered pages.
- Deleting a binder requires confirmation and must explain that its pages will be deleted.
- Free-tier limits are defined under Monetization. Never delete existing user content when a subscription lapses; make excess content read-only or prevent creating more until the user is under the limit.

### Pages

- Supported layouts: 2x2 (4 pockets), 3x3 (9 pockets), 4 across × 3 down (12 pockets, as in Vault X binders), and 4x4 (16 pockets).
- Default layout is 3x3.
- A page has a title, optional description, tags, layout, visibility, ordered slots, creator, source page if copied, and timestamps.
- Changing layout must preserve cards where possible. If reducing pockets would remove cards, warn the user and require confirmation.
- Users can duplicate a page, move it to another binder, reorder pages, and delete a page with confirmation.

### Slots

Each slot is one of:

- **Empty:** no card assigned.
- **Wanted/missing:** a card is planned but not owned. Display the card image desaturated or with a clear "Wanted" treatment.
- **Owned:** the user owns the card. Display normally with an owned indicator.

Slot actions:

- Add or replace card.
- Mark owned.
- Mark wanted/missing.
- Clear slot.
- View card details and price.
- Move card to another slot by drag and drop, with tap-to-move as an accessible alternative.
- Swap two slots.

Marking a wanted slot owned is the "fill in the blank" moment. Animate the transition subtly and update page progress, wishlist, and cost to complete immediately. When a page reaches 100% owned, offer to publish or share it. Do not force a share prompt every time.

### Card picker

- Search by card name with forgiving matching for punctuation, accents, and common abbreviations.
- Filter by language (English/Japanese), set, era, rarity, and printing/variant where data exists.
- Show set name, card number, language, variant, thumbnail, and latest cached price if available.
- Recently used and owned/wishlist cards should be easy to re-add.
- Empty search results must explain the active filters and offer to clear them.
- Card images are two-tier (Q30): low.webp 245x337 for grid/feed/builder/search list, high.webp 600x825 on demand for card detail only, lazy-load + cache. TCGdex docs: use `low` when displaying a lot of images that are not big, `high` when the image is the main attraction. Use WebP (recommended, compact, transparent), not JPG (black background). Placeholder + failure state if an image fails. Do not bundle a high-resolution card image library in the app binary. Do not offer download/share/print of the full-res file or true-size proxies.

## Feature specification: search by card

This is the headline differentiator. Example: searching "Entei" returns public binder pages containing any Entei card, ranked by usefulness.

### Search entry points

- Search tab with segmented results: Cards, Pages, Sets, Creators.
- Tapping a card opens a card detail screen with a "Pages with this card" section.
- Tapping a Pokemon/species result, if species data is available, opens pages containing any card of that species.

### Page results for a card

Each result shows:

- Full page preview.
- Page title and creator username.
- Saves/copies, likes, and completion percentage if public.
- Number of matching cards on the page.
- Language mix: English, Japanese, or mixed.
- Estimated cost to complete, if price coverage is sufficient.
- Save/copy button.

### Filters and sorting

- Sort: Most saved (default), Most liked, Newest, Lowest cost to complete.
- Filter: language, page size, complete/incomplete, master set/theme if tagged.
- Exact-printing search must be available from card detail: "Pages with this exact printing" versus "Pages with any Entei".

### Ranking rule

Rank primarily by saves/copies, secondarily by likes, with recency and quality adjustments defined under Ranking. A page with many likes but no saves must not outrank a page many people copied, all else equal.

## Feature specification: shuffle feed

The Discover tab is a vertical, full-screen, swipeable feed of public binder pages.

### Feed composition

Use a smart shuffle, not pure random:

- About 40% trending: high saves/likes in the last 7 days.
- About 40% personalized: pages containing owned, wishlist, searched, liked, or saved cards/species.
- About 20% new: recently published pages with low exposure, to give new creators a chance.

Avoid showing the same creator, species, or near-duplicate page repeatedly in a short sequence. Do not repeat a page in the same session unless the user explicitly refreshes after exhausting available content.

### Feed card

Each feed item shows:

- Large page preview that preserves the binder grid.
- Title, creator, tags, language mix, and page size.
- Saves/copies and likes.
- Cost to complete if available.
- Actions: Like, Save/Copy, Share, Report, Block creator.
- Double-tap to like, with a visible like button as the accessible alternative.

After saving a page, show a lightweight prompt: "Like the original to thank @creator?" with Like and Not now actions. Do not block the save flow.

### Empty and cold-start states

If there are too few public pages, show curated seed pages and a clear call to publish the first page. Never show a blank feed. Seed content must be labeled honestly in internal tooling and must not use fake likes, fake saves, or fake user accounts presented as real collectors.

## Feature specification: likes, saves, copies, and credit

### Definitions

- **Like:** lightweight appreciation. One per user per page. Toggleable.
- **Save/copy:** creates a copy of the page in the saver's account. All copied slots start as wanted/missing, even if the original creator owned them. The saver can then mark cards they already own.
- **Save count:** number of distinct users who copied the page. If a user deletes their copy, do not decrement the historical save count unless abuse or moderation requires it; document the chosen rule in code.

### Copy flow

1. User taps Save/Copy.
2. If not signed in, prompt for Sign in with Apple and resume the action after sign-in.
3. Let the user choose an existing compatible binder or create a new binder.
4. Create the copy with `sourcePageId` and `sourceCreatorId` set.
5. Show "Inspired by @creator" on the copied page. The saver may edit title, cards, and layout, but attribution remains while the page is substantially derived from the source.
6. Notify the original creator: "@user saved your page" — aggregate notifications if volume is high.
7. Open the copy or show a success state with "Mark cards you own" as the next action.

### Creator incentives

- Creator profile shows total saves received, likes received, published pages, and best-performing page.
- Monthly leaderboard ranks creators/pages by saves in that month, with likes as a tie-breaker. Reward, if offered, is one month of Pro and a profile badge. Do not promise cash prizes in the MVP.
- Weekly themes in v1.1 give creators a reason to publish fresh pages.
- Notifications for saves, likes milestones, leaderboard placement, and theme featuring.

### Anti-gaming

- Users cannot like or save their own page to inflate counts. Saving their own page is duplicate, not a public save.
- Rate-limit likes, saves, publishing, and reports.
- Detect obvious self-copy loops and duplicate-page spam for moderation review.
- Ranking must use distinct users, not raw repeated actions.

## Feature specification: wishlist and fill-in

- Every wanted/missing slot automatically appears in the wishlist, grouped by page and binder.
- Users can also add standalone wishlist cards not attached to a page.
- Wishlist item shows card, printing, language, source page, latest price, and target price field for later alerts. Target price may be stored in MVP but alerts are v2.
- Marking a wishlist card obtained updates all linked slots only after asking whether to mark every matching slot owned or only the selected page's slot. Default to the selected slot to avoid surprising changes.
- Wishlist totals show estimated cost to complete all items, by binder, and by page.
- Sort wishlist by price high-to-low, price low-to-high, set, page, or recently added.
- Export/share a checklist in v1.1. MVP may use the iOS share sheet with plain text.

## Feature specification: master sets

- User selects a set and language, then generates binder pages in set order.
- Generated slots start as wanted/missing. Users mark owned as they collect.
- Support main set only and, where data allows, variants/reverse holos as a separate toggle. Clearly label what is included so progress is not misleading.
- Master-set view shows owned count, total count, percentage, missing count, estimated cost to complete, and pages.
- Progress must handle cards with no price data: show "price unavailable" for those cards and exclude them from totals with a coverage note such as "Based on 42 of 50 missing cards".
- Japanese master sets must not be treated as translations of English sets when numbering or contents differ. Use the Japanese set data as its own set record.

## Feature specification: prices

Prices are estimates for planning, not offers to buy or sell.

### Display

- Card detail: latest cached market price, currency, source, printing, condition basis if supplied by provider, and last-updated date.
- Page: owned value, missing cost to complete, total page value, and price coverage.
- Wishlist: item price and total cost to complete.
- If no price exists, show "No price data" rather than $0.

### Calculation rules

```text
ownedValue = sum(price of owned slots with price data)
costToComplete = sum(price of wanted slots with price data)
pageValue = ownedValue + costToComplete
priceCoverage = priced slots / non-empty slots
```

- Use the exact printing's price when available.
- Do not silently substitute a different printing, language, or condition. If a fallback estimate is ever used, label it as an estimate from another printing.
- Older Japanese cards may have no TCGplayer price. The system must handle missing prices gracefully and allow adding another source later.
- Show currency consistently. MVP default is USD. Do not mix currencies in one total without conversion and labeling.

### Ingestion — card data first, prices second (separate decisions)

Card data and prices are different jobs, different costs, and different
refresh rates. Do not let the price provider pick the catalog.

**Card data — decided for MVP: TCGdex, primary and only.**
- Free, open-source, MIT-licensed, no API key. Base URL
  `https://api.tcgdex.net/v2`. Language in the path: `/v2/en/sets`,
  `/v2/ja/sets` — Japanese sets are their own sets with their own
  numbering, not English translated. This is the first-class Japanese
  support the product needs.
- Every set/card back to Base Set 1999, 10+ languages, images via its
  assets CDN. Image URLs come back without an extension; append
  `/low.webp` for thumbnails or `/high.png` for detail.
- MIT covers the database compilation, not Pokémon names/text/artwork
  (© Nintendo / Creatures / GAME FREAK). Use low-res thumbnails for
  identification only. Do not bundle high-res art or offer true-size
  proxies. Keep the MIT copyright/licence notice with redistributed data.
- Backend runs a daily ingestion job, pulls sets/cards, normalizes them
  into internal IDs, stores TCGdex IDs as a mapping, and serves the app
  from its own DB. The iOS app must never call TCGdex live on every
  search — TCGdex is community-maintained with no SLA. Cache it; do not
  depend on it at request time. New sets are added by the ingestion job,
  not an app release.
- Do NOT build new on pokemontcg.io: deprecated, new registrations
  closed, existing keys work only through 2027-03-01. Its successor
  Scrydex is paid ($29/mo, 5,000 credits, no free tier) — the easiest
  migration if you were already on pokemontcg.io, which this app is not.
- CardDex is a backup/validation source for Japanese catalogue + prices,
  not primary for MVP. TCGdex is the proven, free, multilingual one.
- Cost for card data: $0.

**Prices — MVP: TCGdex embedded snapshot. Paid aggregator only later.**
- MVP uses the prices already embedded in TCGdex card responses —
  TCGplayer USD + Cardmarket EUR snapshots. That is enough for page
  value and cost to complete.
- Only pay for a price API later if the app needs what TCGdex does not
  give: price history, per-condition, or graded sales. Shortlist then:
  JustTCG (100 requests/day free, $19/mo for 1,000/day) or Pokemon Price
  Tracker ($9.99/mo, 20,000 credits/day, TCGplayer/eBay/Cardmarket +
  graded). TCGplayer's official API is closed to new developers, so a
  third-party aggregator is the only route if a dedicated price API is
  needed. Record provider, cost, rate limits, attribution, and permitted
  use before launch.
- Prices are cached server-side and refreshed on a schedule, typically daily or every few days depending on provider limits.
- The app must not call a third-party price API directly from the client with a secret key.
- Store price snapshots with source and timestamp so totals can be explained and stale data can be detected.
- Affiliate links, if used, must be disclosed and must not change ranking (see Buy Now spec below).

## Feature specification: Buy Now affiliate links

Buy Now makes cost-to-complete actionable. A user looking at a wanted
slot already wants that exact card — this is the highest-intent surface
in the app. Affiliate is a bonus on top of Pro, not the business: a $20
card earns roughly $0.70 on TCGplayer (~3.5%) or ~$0.60 on eBay (3%),
so ~150 $20 sales/month would be needed for $100/month from affiliate
alone. Do not forecast affiliate as main revenue.

### Providers (MVP)

- **TCGplayer — best for US / English singles, exact printing.**
  Via Impact. First-click attribution, 48-hour window: credit is given
  for any purchase made when the referrer is first and the purchase is
  within 48 hours, and the whole cart counts if the user adds more
  items. Paid 45 days after the end of each month. Rate is not published
  by TCGplayer — verify the current rate inside Impact before launch.
  Apply via Impact before launch; approval takes a few days.
- **eBay — best for Japanese, vintage, graded, auctions.**
  eBay Partner Network (ePN), in-house. Up to 4% by category; trading
  cards / collectibles 3%, capped at $550 per transaction. Tracking
  window is 24 hours for Buy It Now. Monthly payout, $10 minimum.
- **Cardmarket — EU only, out of MVP.** No clean public affiliate
  program found. Revisit only if a European segment is proven.

### Surfaces

- **Per card:** on card detail and on a wanted slot, show two buttons:
  `Buy on TCGplayer` and `Buy on eBay`. Deep-link to that exact
  printing / search, never to a marketplace homepage. TCGplayer by
  product ID; eBay by search query built from card name + set + number
  + language (e.g. `Entei 151 #... Japanese`).
- **Per page (v1.1, not MVP):** on a page / wishlist, show `Buy missing cards` —
  sends the whole missing list to a TCGplayer cart (same pattern as
  9Pocket's "send the whole list straight to a TCGPlayer cart").
  eBay per-page is a saved search / list of individual links, not a
  single cart, because eBay has no multi-item cart equivalent.
- Do not show Buy Now on owned slots, empty slots, or cards with no
  price/marketplace match. If a printing has no TCGplayer listing, show
  eBay only, and vice versa. Never invent a listing.

### Rules (must)

- Generate affiliate links server-side. Never hardcode partner IDs or
  tracking parameters in the iOS app or repository.
- Label affiliate links clearly in-app ("Affiliate link — price to you
  does not change") and in the privacy / affiliate disclosure. Follow
  FTC disclosure and each program's partner guidelines. Do not use
  affiliate links for personal purchases; sellers cannot use them to
  promote their own listings.
- Affiliate must not change ranking, sorting, or cheapest-first order.
  Entei search ranks by saves/copies and likes; Buy Now is a purchase
  action after ranking, not an input to it.
- Links open the marketplace in Safari / in-app browser. This is a
  physical-goods purchase, not a digital-goods purchase, so it is not
  an App Store IAP issue — the app is not selling an unlock, it is
  sending the user out to buy a physical card.
- Track clicks and attributed conversions server-side for reporting
  only. Do not track a user across marketplaces beyond what the
  affiliate program itself reports.
- If either program rejects the application or changes rates, the app
  must degrade gracefully: hide that provider's button, keep the other,
  and never show a broken link.

### Acceptance

- Tapping Buy Now on a wanted Entei printing opens the correct
  TCGplayer product or eBay search, with tracking attached.
- Buy missing cards on a 9-pocket page opens a TCGplayer cart containing
  the missing printings where available.
- Affiliate disclosure is visible before the user leaves the app.
- Ranking of pages in search/feed is unchanged with affiliate enabled
  vs disabled (unit/integration test).

## Feature specification: accounts and sync

- Local-first: a user can build pages without an account. Local data persists on device.
- Sign in with Apple is the MVP account method. Email/password is not required unless needed for support or web access later.
- On first sign-in, offer to upload local binders to the account. Merge carefully; never overwrite cloud data silently.
- Signed-in data syncs across devices through the backend.
- Username is required before publishing. Usernames must be unique, moderated for impersonation and profanity, and changeable at any time (owner, 2026-12-24).
- Account deletion must be available in-app and must delete or anonymize personal data according to the privacy policy. Published pages are removed or anonymized on deletion; copies already made by other users remain but lose creator attribution if required.
- Blocked users' pages do not appear in the blocker's feed or search results.

## Feature specification: publishing, profiles, and moderation

### Publishing

- Pages are private by default.
- Publishing requires sign-in, username, title, and at least one non-empty slot.
- Before publishing, show a preview and remind the user that card slots, title, tags, username, likes, and saves will be public. Owned/missing status may be shown as completion percentage; do not expose private notes.
- User can unpublish at any time. Existing copies remain in other users' binders.
- Editing a published page updates the public page but does not alter copies already saved by others.

### Profiles

- Public profile: username, avatar if supported, published pages, total saves/likes received, badges, and join date.
- No follower count in MVP.
- Report and block actions available from profile and page.

### Moderation and safety

User-generated content requires safeguards before public launch:

- Report page, username, or profile with reason categories.
- Block user.
- Profanity and impersonation checks for usernames, page titles, descriptions, and tags.
- Admin moderation queue to hide/remove pages, suspend accounts, and review reports.
- Published contact/support email and a process to act on reports promptly, with a target of reviewing urgent reports within 24 hours.
- Terms of use, privacy policy, and community rules linked in-app.
- No free-text comments or direct messages in MVP, reducing harassment and moderation load.

## Notifications

Use push notifications sparingly and only with permission.

MVP notifications:

- Someone saved your page, aggregated when frequent.
- Your page reached a likes/saves milestone.
- Leaderboard or theme result.
- Important account or moderation notice.

Do not send daily engagement bait. Price alerts are v2 and require separate opt-in per card/page.

## Design requirements

Design direction: clean and minimalist. The cards are the color; the UI
disappears. A binder page is already a designed composition, so chrome,
gradients, and decoration only compete with it.

### Competitor design audit (checked 2026-12-08)

What competitors look like, and therefore what this app must not copy:

| Competitor | Their visual language | Avoid |
|---|---|---|
| PkmnBindr | Skeuomorphic real binder: page spreads, page turning, covers, spine colors, sleeves/toploaders, merged Michi panels, custom cover art | Fake binder hardware, spine/cover customization as identity, sleeve/toploader dressing |
| xBindr | Michi/extended-art first, printable templates, binder color/material (leather, canvas, gradient), badges/trophies, leaderboard podium | Art-template shop look, material textures, trophy/badge clutter |
| Michi Binder | Artwork spanning pockets, print/PDF export, themed cover emblems, 3D binder preview | Print-first framing, merged-artwork hero, 3D preview |
| Binder Builders | Holographic tilt/foil rendering, rainbow color-sort pages, real-spread framing | Foil tilt/shine effects, rainbow-gradient identity |
| Digital Binder | Checklist/planner framing, closed-cover binder opening, grey missing cards | Cover-opening metaphor as the main interaction |
| TCGPages | Named themes (e.g. Classic blue, Plum dusk), binder backgrounds, colors/gradients/uploaded images | Theme packs and gradient backgrounds |
| Collectr | Dark portfolio/finance dashboard: pure black, teal charts, green/red gains, gold PRO tag, stock-style value graph | Finance-dashboard look, teal/gold palette, gain/loss coloring |
| 9Pocket / Ninth Pocket / PocketBind | "Like a real binder" page-flip, custom binder art/designs, master-set checklist grids | Page-flip skeuomorphism, collectible binder skins |

Shared competitor pattern: imitate the physical binder (covers, spines,
sleeves, page curls, materials) or imitate a finance portfolio. This app
does neither. It looks like a quiet gallery/feed for pages.

### Differentiation rules (must)

- No fake binder hardware: no rings, spine, cover, page curl, leather/
  canvas texture, or sleeve/toploader frames in MVP.
- No foil tilt, holo shine, 3D flip, or rainbow gradients in MVP.
- No theme packs, custom binder backgrounds, or uploaded page art in MVP.
- No finance styling: no portfolio chart hero, no green/red price arrows
  as decoration, no gold PRO styling.
- No Pokemon yellow/blue, Pokeball, or set-logo motifs anywhere.
- Identity comes from restraint: warm neutrals, one quiet accent,
  generous whitespace, and the page grid itself.


### Design system

Implement as SwiftUI design tokens in `Core/DesignSystem`. No hard-coded
colors, fonts, or spacing in feature views.

Color tokens (light / dark):

| Token | Light | Dark | Use |
|---|---|---|---|
| `background` | `#FAFAF8` warm off-white | `#121212` near-black | Screen background |
| `surface` | `#FFFFFF` | `#1C1C1E` | Sheets, rows, pills |
| `ink` | `#111111` | `#F5F5F2` | Primary text |
| `secondaryInk` | `#6B7280` | `#9CA3AF` | Metadata, prices, captions |
| `hairline` | `#E5E5E0` | `#262626` | 1pt borders/dividers, instead of shadows |
| `accent` | `#334155` slate | `#CBD5E1` slate | Primary buttons, selected state, links |

- One accent only. No type-based color coding (no red-for-fire UI);
  the cards already carry that color.
- No gradients in UI chrome. Card art is the only saturated color.
- Support system light/dark; default to system appearance. Design the
  feed dark-first (holo/full-art pops on near-black, like a black-page
  binder) and the builder light-first (planning, prices, numbers).

Typography: SF Pro only, no custom display font.

- Large title: binder/page names. Title: section headers.
- Body 15pt, metadata/prices 13pt `secondaryInk`.
- Prices right-aligned, tabular numbers. No red/green arrows in MVP.

Shape and spacing:

- Card thumbnails: 10-12pt corner radius, never distorted, consistent crop.
- Slots: 8pt radius, 1pt `hairline` border, no heavy shadow. Cards look
  seated in pockets, not floating on cards.
- Buttons and filter chips: pill-shaped. Tap targets at least 44pt.
- 8pt spacing grid; generous page margins so the grid breathes.
- Wanted slots: card image desaturated at about 40% opacity, dashed
  outline, small "Wanted" label. Owned slots: full color. Empty slots:
  plain `surface` with a quiet plus. Progress must read at a glance.

Icon: abstract 3x3 grid of nine rounded rectangles on warm off-white or
near-black, center slot in `accent`, others in ink/hairline. No card art,
no ball, no lettermark that mimics a competitor. It must read at small
sizes and not resemble a Pokeball or a binder cover.


### Per-screen design

- **Discover / shuffle:** full-screen page, minimal chrome. Page fills
  the screen; title and `@creator` small at top; Like / Save / Share
  stacked vertically on the right edge; one small pill at the bottom:
  "$86 to complete - 6/9 owned". Double-tap to like, visible button as
  the accessible alternative. No comments, no badges, no clutter.
- **Search by card:** large search field; results are full pages, not a
  card list. Each result: 3x3 preview, then "214 saves - $86 to
  complete" underneath. Filters as small pills: EN / JP, 9-pocket,
  Lowest cost, Most saved.
- **Builder:** grid centered with generous gaps; card picker as a bottom
  sheet, not a side panel. Drag snaps into a slot; tap-to-move always
  available. One thin progress line at top: "7/9 - $142 total". No
  toolbar full of icons.
- **Binders:** simple list/grid of page previews with title and progress.
  No shelf, cover, or spine metaphor.
- **Wishlist / master set:** clean list, thumbnail left, name + set
  middle, price right-aligned, one thin progress bar. Missing-price
  state is plain text ("No price data"), never $0.
- **Profile:** grid of published pages, VSCO-simple. Total saves and
  likes as two small numbers. No follower count in MVP.
- **Paywall:** plain sheet, price and terms up front, visible close
  button, no gold/foil styling.

### Interaction and accessibility

- The binder grid is the hero. Thumbnails legible, consistently cropped,
  never distorted. Wanted vs owned distinct without looking broken.
- Feed actions overlaid or below must never cover cards.
- Support Dynamic Type, VoiceOver labels for every slot and action,
  sufficient contrast in both appearances, 44pt minimum tap targets.
- Drag and drop always has a non-drag alternative.
- Loading: skeletons for feed/search. Empty states state the next action.
- Offline: local binders viewable/editable; feed, search, publishing,
  and price refresh show a clear offline state with retry.
- Motion: subtle only. Marking owned animates the slot filling in;
  page transitions are simple fades/slides, not page curls.

Sources checked for the audit: PkmnBindr, xBindr, Michi Binder,
Binder Builders, Digital Binder, TCGPages, Collectr, and 9Pocket
homepages / App Store listings, 2026-12-08.

## Monetization

### Free tier (locked, Q13 / Q21)

- 20 pages free, forever, in as many binders as the user likes, plus one master set binder of any size. Master set pages don't count toward the 20: the app decides those pages, and one big set can fill 20 to 30 by itself. Changed 2026-12-22 by the owner (was 3 binders of 40 pages each). Likes and Discover saves don't count; a page copied into a binder does.
- Full access to Discover, Search, liking, and saving/copying within free binder limits. Discovery/search are free forever — do not lock them behind a trial or Pro.
- Wishlist and master-set progress for free binders.
- Basic price display and cost to complete.
- Always show capacity visibly: the Binders and Pages lists show "X of 20 free pages used" with a thin progress bar.

The free tier must let a new user feel the full loop: discover, save, mark owned, and publish. Do not paywall the first save or first published page.

### Pro tier (locked, Q13 / Q21)

Launch price: **$4.99/month or $29.99/year**. **No trial at launch.** The yearly plan was added 2026-12-24 by the owner (was: no annual at launch).

Reasoning (owner-raised, agreed): a trial blindsides users — they unlock a 4th page during the trial, forget, get charged, and feel the page was free then suddenly was not. A capacity paywall is easy to implement (a count check) and easy for the user to track when always visible; trial state transitions (5 binders created in trial, then 2 become read-only) are the hard part. If conversion is low after real users, test a trial later — opt-in only, end date shown in Profile, on the paywall, and in a reminder — not as the default.

Pro includes:

- Unlimited binders and pages/saves.
- Checklist export.
- Creator analytics: saves over time, top pages, search terms that led to saves if available.
- Profile badge and leaderboard reward eligibility (monthly leaderboard: 1 month Pro + badge, no cash, Q23).
- Future price alerts.

Do not gate discovery, search, like, or save behind Pro. Do not gate the save that proves the 20% gate.

### Affiliate revenue (secondary, not the business)

- Buy Now affiliate (TCGplayer via Impact, eBay Partner Network) is a
  secondary revenue line. Expect roughly $0.60–$0.70 per $20 card sold
  through a link. It makes cost-to-complete actionable and may lift
  retention, but Pro is the primary monetization. Do not set a revenue
  target for affiliate in MVP.

### Paywall rules

- Show price, billing period, renewal, and cancellation before purchase. There is no trial at launch, so show no trial terms.
- The paywall moments are when the user tries to add a 21st page (new page or binder, duplicate, save/copy) or start a second master set: one clear screen, "$4.99/mo or $29.99/yr for unlimited, cancel anytime, you keep everything if you cancel".
- Restore purchases must be available.
- Do not use dark patterns or hide the close button.
- If a subscription lapses, keep user data. Every binder and page stays, and stays editable; the user can't add pages past 20 or start another master set until they resubscribe or delete enough to get back under.
- Use StoreKit for iOS subscriptions and validate entitlements server-side if the backend grants Pro features.

## Intellectual property and App Store compliance

This section is product guidance, not legal advice. Get legal review before public launch if budget allows.

- The app is unofficial and must say so clearly: not affiliated with, endorsed by, or sponsored by Nintendo, Creatures Inc., GAME FREAK inc., or The Pokemon Company.
- Do not use "Pokemon" in the app name. Use it only nominatively in subtitle, keywords, description, and in-app text to identify compatibility/purpose, subject to App Store rules.
- Do not use official logos, Pokeball imagery, set logos, or lookalike yellow logo typography in branding, icon, screenshots, or marketing.
- Do not watermark card images with the app brand.
- Use card names and thumbnails only to identify cards in a user's collection/page.
- Do not offer true-size printable proxies or downloadable high-resolution card art.
- Keep a DMCA/takedown contact and process ready. If a rights holder complains, respond promptly and preserve records.
- Verify the card data and image provider's terms. An API providing data or image URLs does not necessarily grant rights to the underlying artwork.
- App Store review preparation must include a demo account or a way for reviewers to access public content, UGC safeguards, account deletion, privacy labels, and subscription terms.

## Recommended technical architecture

Claude Code may propose alternatives, but must explain trade-offs before changing this baseline.

### Client

- Swift and SwiftUI, native iOS.
- Minimum iOS version: choose the oldest version that supports required SwiftUI, StoreKit, and Sign in with Apple features without excessive workarounds. Document the choice.
- Local persistence with SwiftData or Core Data for binders, pages, slots, wishlist, and cached card metadata.
- Image caching for card thumbnails with placeholder and failure states.
- StoreKit 2 for subscriptions.
- Push notifications through APNs if creator notifications are enabled.

### Backend

Use a managed backend to avoid building auth, storage, and admin tooling from scratch. Supabase or Firebase are acceptable candidates; choose one and document why.

Backend responsibilities:

- Authentication and user profiles.
- Cloud binders/pages/slots and sync.
- Public page index for search and feed.
- Likes, saves/copies, reports, blocks, leaderboard, and notifications.
- Card catalog and price snapshot storage.
- Row-level security or equivalent authorization so private pages are never publicly readable.
- Admin moderation access with audit logging.

### Card data

- Ingest card catalog server-side from TCGdex (decided, see Prices /
  Ingestion above). Terms permit the intended use under MIT for the
  database compilation; artwork rights remain with Nintendo / Creatures /
  GAME FREAK.
- Normalize into internal IDs. Do not make a third-party ID the only primary key without a mapping table.
- Required fields: internal card ID, name, species if available, set ID, set name, card number, language, variant/printing, rarity, release date if available, thumbnail URL, provider IDs, and updated timestamp.
- New sets must be addable through an ingestion job, not an app release.
- Search must handle English and Japanese names where available. Store normalized search text for names, set names, and numbers.

### Environments and secrets

- Separate development, staging, and production backends.
- No secret API keys in the iOS app or repository.
- Provider keys live in backend environment variables or a secrets manager.
- Seed data for development must be clearly marked and must not be shipped as fake production engagement.

## Data model

Implement equivalent tables/collections with foreign keys, indexes, timestamps, and authorization rules.

### User

- `id`, `username`, `displayName`, `avatarUrl`, `languagePreference`, `isPro`, `createdAt`, `updatedAt`, `deletedAt`
- Unique normalized username.

### Binder

- `id`, `ownerId`, `title`, `description`, `defaultLayout`, `languageFocus`, `sortOrder`, `archivedAt`, `createdAt`, `updatedAt`

### Page

- `id`, `binderId`, `ownerId`, `title`, `description`, `layout`, `visibility` (`private` or `public`), `tags`, `sourcePageId`, `sourceCreatorId`, `publishedAt`, `saveCount`, `likeCount`, `createdAt`, `updatedAt`, `deletedAt`
- Denormalized counts must be maintained transactionally or reconciled by a job.

### Slot

- `id`, `pageId`, `position`, `cardId`, `state` (`empty`, `wanted`, `owned`), `createdAt`, `updatedAt`
- Unique constraint on (`pageId`, `position`).

### Card and set

- `Card`: `id`, `name`, `normalizedName`, `speciesId`, `setId`, `number`, `language`, `variant`, `rarity`, `thumbnailUrl`, `providerIds`, `updatedAt`
- `CardSet`: `id`, `name`, `normalizedName`, `language`, `releaseDate`, `totalCards`, `providerIds`, `updatedAt`
- Indexes for normalized name, species, set, language, and number.

### Social and safety

- `Like`: `userId`, `pageId`, `createdAt`; unique (`userId`, `pageId`).
- `Save`: `userId`, `sourcePageId`, `copiedPageId`, `createdAt`; unique (`userId`, `sourcePageId`) for counting distinct savers.
- `Report`: `reporterId`, `targetType`, `targetId`, `reason`, `details`, `status`, `createdAt`, `reviewedAt`, `reviewerId`.
- `Block`: `blockerId`, `blockedId`, `createdAt`; unique pair.
- `Notification`: `userId`, `type`, `actorId`, `pageId`, `readAt`, `createdAt`.

### Wishlist and prices

- `WishlistItem`: `id`, `ownerId`, `cardId`, `slotId` nullable, `targetPrice` nullable, `currency`, `createdAt`, `updatedAt`.
- `PriceSnapshot`: `id`, `cardId`, `source`, `currency`, `marketPrice`, `conditionBasis`, `capturedAt`.
- Latest-price view or materialized table for fast page totals.

## Ranking

Ranking must be explainable and testable. Start simple; do not build a machine-learning recommender for MVP.

Suggested page score for search and trending:

```text
score = 5 * log1p(saveCount)
      + 2 * log1p(likeCount)
      + recencyBoost
      + qualityBoost
      - reportPenalty
```

- `recencyBoost` decays over time so new pages can surface, but does not overwhelm saves.
- `qualityBoost` may reward complete metadata, clear title/tags, and full pages. It must not reward fake engagement.
- Pages from blocked users, removed pages, private pages, and pages under moderation hold are excluded.
- Personalized feed adds affinity for species/cards the user owns, wants, searched, liked, or saved.
- Log impressions, likes, saves, and skips so ranking can be evaluated. Respect privacy policy and data minimization.

## API and backend operations

The exact API style follows the chosen backend, but these operations must exist with authorization checks:

- Create/update/delete binder, page, and slot.
- Publish/unpublish page.
- Search cards, sets, creators, and public pages.
- Get pages containing a card or species, with filters and pagination.
- Get shuffle feed page with cursor pagination and session de-duplication.
- Like/unlike page.
- Save/copy page into a chosen binder.
- Get wishlist and mark item obtained.
- Generate master-set pages.
- Get latest prices for a list of card IDs and page totals.
- Report, block, and unblock.
- Get creator profile and leaderboard.
- Delete account.
- Admin: review reports, hide/remove page, suspend user, manage seed/curated pages.

All list endpoints must paginate. All write endpoints must validate ownership. Public endpoints must never return private pages, private notes, email addresses, or auth identifiers.

## Analytics and privacy

Track product events without collecting unnecessary personal data:

- `onboarding_completed`, `binder_created`, `page_created`, `page_published`
- `card_searched`, `card_pages_viewed`, `feed_viewed`, `feed_page_impression`
- `page_liked`, `page_saved`, `slot_marked_owned`, `wishlist_viewed`
- `master_set_created`, `paywall_viewed`, `subscription_started`, `subscription_restored`
- `report_submitted`, `user_blocked`

Do not sell personal data. Do not add advertising trackers in MVP. Update App Store privacy labels to match actual collection. Analytics identifiers must be reset or deleted with account deletion where required.

## Testing requirements

- Unit tests for page totals, cost to complete, price coverage, layout changes, copy behavior, ranking score, and free-tier limits.
- Backend authorization tests proving private pages cannot be read, liked, saved, or enumerated by other users.
- Integration tests for sign-in merge, publish, search by card, save/copy attribution, wishlist fill-in, master-set generation, report/block, and account deletion.
- UI tests for onboarding skip path, building a 3x3 page, marking owned, searching Entei, saving a feed page, and restoring purchases.
- Test with missing prices, missing thumbnails, offline mode, empty feed, and a page with mixed English/Japanese cards.
- Accessibility check for VoiceOver labels, Dynamic Type, contrast, and non-drag slot movement.

## Phased implementation plan

### Phase 0: Decisions and setup

- Confirm app name placeholder (Bindle locked as working name, Q14), bundle ID, minimum iOS version, backend choice (Supabase, decided, Q6), card data provider (TCGdex, decided), and price provider (TCGdex embedded snapshot for MVP).
- Apply to TCGplayer affiliate via Impact and eBay Partner Network; record rates/windows/disclosure.
- Create repository structure, environments, lint/format rules, and README with setup instructions.
- Document provider terms, costs, rate limits, and attribution requirements.
- Deliverable: runnable empty SwiftUI app and backend project skeleton.

### Phase 1: Local builder

- Local data model for binders, pages, slots, and cards using fixture card data.
- Binder list, page builder, 4/9/12 layouts first (Q16; 16 later), card picker with fixture search, owned/wanted states, drag and tap-to-move.
- Acceptance: user can build, edit, duplicate, and delete a page offline; data persists after relaunch.

### Phase 2: Card catalog and search

- Backend card/set schema and ingestion job.
- Real card search with language/set filters and thumbnails.
- Card detail screen.
- Acceptance: searching a card name returns correct printings, including Japanese where data exists; missing images/prices do not crash.

### Phase 3: Accounts and sync

- Sign in with Apple, username creation, local-to-cloud merge, cloud CRUD, authorization rules.
- Account deletion and blocked-user storage.
- Acceptance: private data is inaccessible to other users; local binders upload without silent overwrite.

### Phase 4: Publishing and discovery

- Publish/unpublish, public page preview, creator profile.
- Search-by-card page results with ranking, filters, and pagination.
- Shuffle feed with trending/personalized/new mix and session de-duplication.
- Acceptance: searching "Entei" returns ranked public pages containing Entei; private/blocked/removed pages never appear.

### Phase 5: Likes, saves, credit, notifications

- Like/unlike, save/copy flow, attribution, distinct save counting, creator notifications, leaderboard.
- Anti-gaming and rate limits.
- Acceptance: copied slots start wanted, creator is credited and notified, self-actions do not inflate counts.

### Phase 6: Wishlist, master sets, prices, and Buy Now

- Wishlist from missing slots plus standalone items.
- Master-set generation and progress.
- Price ingestion (TCGdex embedded snapshot), latest-price lookup, page totals, cost to complete, coverage labels.
- Buy Now affiliate links per card (TCGplayer + eBay), server-generated, with disclosure and ranking-neutrality test. Per-page cart is v1.1 (Q7).
- Acceptance: totals match unit tests; missing prices show as unavailable and are excluded with coverage shown; Buy Now opens the correct marketplace listing/cart with tracking attached.

### Phase 7: Monetization and moderation

- StoreKit Pro subscription, paywall, restore purchases, entitlement checks, free-tier limits.
- Report/block UI, admin moderation queue, terms/privacy/community links.
- Acceptance: lapsed Pro keeps data; reports can hide content; reviewer can access UGC safeguards.

### Phase 8: Beta hardening and launch preparation

- Analytics, crash reporting, accessibility pass, offline/error states, performance pass for feed images.
- Seed 50-100 high-quality pages with permission/credit where required; no fake engagement.
- TestFlight beta, App Store metadata, screenshots without official logos, privacy labels, demo/review notes.
- Acceptance: beta users can complete discover-save-fill-publish loop without developer help.

## Suggested repository structure

```text
App/
  App entry, navigation, environment
Features/
  Onboarding/
  Discover/
  Search/
  Binders/
  Builder/
  Wishlist/
  Profile/
  Paywall/
Core/
  Models/
  Persistence/
  Networking/
  DesignSystem/
  Utilities/
Backend/
  schema and migrations
  ingestion jobs
  admin/moderation
Tests/
  UnitTests/
  IntegrationTests/
  UITests/
Docs/
  decisions.md
  providers.md
  moderation.md
```

Keep feature code modular. Do not put business rules only in SwiftUI views; page totals, ranking inputs, copy behavior, and entitlement limits need testable services.

## Launch and seeding plan

Cold start is the main product risk. A feed with only a few pages will not retain users.

Before public launch:

- Create or curate 50 strong seed pages (Q8): 25 species (list in Grill-me decisions), 15 master-set, 10 rainbow/theme/artist. English first, ~10 Japanese as bonus. Owner will provide them.
- Get permission and give credit when recreating another collector's page. Do not scrape and republish community pages as if they were original.
- Prepare short videos showing: search Entei, save a page, mark cards owned, see cost to complete.
- Recruit beta users from collector communities with a clear feedback ask: "Would you save pages like this?"
- Measure saves and copies, not only likes or downloads.

Do not buy ads until organic retention and conversion show that a payer is worth more than acquisition cost.

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| Empty feed | Seed pages, weekly themes, creator incentives |
| Users like but do not save | Make save/copy prominent, prompt after save, rank by saves |
| Card/price data gaps, especially older Japanese | Missing-data states, coverage labels, second source later |
| Provider cost or rate limits | Server cache, scheduled ingestion, provider evaluation in Phase 0 |
| IP complaint | Generic branding, nominative use, disclaimer, takedown process |
| App Store UGC rejection | Report, block, moderation, contact, account deletion |
| Spam or fake engagement | Rate limits, distinct-user counts, moderation, anti-gaming |
| Scope creep into portfolio/scanner/marketplace | Non-goals above; separate approval required |
| Subscription churn | Discovery loop, creator recognition, fresh themes, useful wishlist |

## Open decisions

Resolve these before or during Phase 0. Claude Code should ask rather than invent answers.

1. Final app name and bundle ID. Tentative: Bindle, with Tuck as #2.
   Still needs App Store availability, trademark, domain, and social-handle checks before committing. Keep `{{APP_NAME}}` in code until then.
2. Backend choice: Supabase — decided (Q6).
3. Card catalog provider and image-use terms. Decided for MVP: TCGdex
   (see Ingestion). Still verify image-use terms in Phase 0 and record
   them in `Docs/providers.md`.
4. Price provider, monthly cost, refresh cadence, and Japanese coverage.
   Decided for MVP: TCGdex embedded TCGplayer/Cardmarket snapshot.
   Paid aggregator (JustTCG / Pokemon Price Tracker) is a later decision
   only if history / per-condition / graded is needed.
4a. Affiliate programs: apply to TCGplayer via Impact and eBay Partner
    Network before launch; record rates, windows, and disclosure text.
5. Free-tier binder/page limits: 3 binders free, forever, 40 pages each — replaced 2026-12-22 by 20 free pages in total plus one master set (see Free tier).
6. Pro price: $4.99/month or $29.99/year, no trial at launch — decided (Q13/Q21; yearly added 2026-12-24).
7. Whether avatar upload is in MVP or deferred to reduce moderation load.
8. Support email, privacy policy URL, terms URL, and DMCA contact. Owner to provide support email + privacy/terms URLs before TestFlight (Q33). Generator as a starting point; lawyer only if owner decides later.
9. Whether public web links are MVP, v1.1, or out of scope. Out of the thin slice; v1.1 candidate.

## Prompt to give Claude Code

Copy this prompt with the document:

```text
Read this PRD and implementation specification in full.

Implement Phase 0 only.

Before writing code, summarize:
1. The product loop you are building toward.
2. The technical choices you recommend for backend, card data, and prices.
3. Any open decisions that block Phase 0.
4. The files you will create or change.

Do not build later phases. Do not invent provider terms, prices, or API access.
Do not use Pokemon branding, logos, or high-resolution card art in the app identity.
After implementing, run the build/tests you can, and report what was completed,
what was stubbed, and what decision is needed next.
```

For each later phase, replace "Phase 0" with the next phase number and require the same summary, implementation, test, and stop-for-review pattern.

## Definition of done for MVP

The MVP is done when a new user can, without developer help:

1. Open the app and browse or search without an account.
2. Search "Entei" and see ranked public pages containing Entei.
3. Save/copy a page after signing in, with creator credit preserved.
4. Build a 4, 9, or 12-pocket page and mark slots owned or wanted (16 later).
5. See wishlist items and estimated cost to complete, with missing prices labeled.
6. Generate a master set and track progress.
7. Publish a page, receive likes/saves, and see creator credit and notifications.
8. Report or block another user.
9. Subscribe to Pro, restore purchases, and keep data if the subscription lapses.
10. Delete their account in-app.
