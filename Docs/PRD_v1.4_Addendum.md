# Pokemon Binder App — PRD v1.4 Addendum

**Status:** Addendum to PRD v1.3. Do NOT rebuild v1.3.
**Date:** 2026-12-09
**Why this is a separate document:** v1.3 was already sent to the implementation team (Claude Code). This document only adds, clarifies, and re-prioritises. It does not replace v1.3.

## How to use this document

1. Read `pokemon-binder-app-prd.md` (v1.3) first. All locked grill-me decisions Q1–Q33 still stand.
2. Read this addendum second.
3. Where this addendum says **add**, **move**, or **do not build**, that instruction supersedes the v1.3 section it names.
4. Where this addendum is silent, v1.3 still applies.
5. Do not re-open Q1–Q33, the thin slice, the design system, or the $4.99/mo Pro price without owner approval.

**Naming note:** v1.3 uses `{{APP_NAME}}` / Bindle as the working name. That name check failed on 2026-12-08 (multiple live Bindle apps on the US App Store). No final name has been chosen. Keep the placeholder in code. Do not put Bindle on screenshots, website, or handles until the owner decides. Current leading candidate is Toji, 2 syllables, romaji, store-clear at last check — not a final decision.

## Summary of changes

Competitor review on 2026-12-09 (3Ring, Bindercle, Binder Page, Binder Builder, 9Pocket, Binderhaul, Togedex, Takara, Vaultfolio, Pulio, Collectr, Dex, Unbinder) found praised features worth stealing, and pricing that clusters tightly. The differentiator is unchanged: search-by-card + shuffle feed + save/copy, ranked by saves/copies.

Changes in this addendum:
- A. Bulk multi-select add — **add to the thin slice / Phase 1**.
- B. Master-set tiers — **clarify in Phase 6**, already in scope, no new phase.
- C. Full binder view (two-page spread) — **move to v1.1**.
- D. Export page as image — **move to v1.1**.
- E. Whole-page scan — **v1.1, free, with a review screen** (was Pro-only; owner decision 2026-12-12).
- F. Custom art / Michi spanning — **defer to v1.1, Pro-only**.
- G. Pricing context — **no change to Pro price**. Table below is for context only.
- H. Explicit do-not-build list — **do not build in MVP or v1.1**.
- I. Blank-page flow + Instagram-style multi-select from Search AND Owned — **add to thin slice / Phase 1**. This extends Section A.
- J. "Complete this page" recommendations — **v1.1, rule-based first, co-occurrence later**. Do not build in the thin slice.
- K. Other praised competitor features — **v1.1 / v2 / skip, as listed below**. Scanning was NOT in the thin slice — see K1.
- L. Onboarding + guest mode — **clarify, already in v1.3, thin slice**. No new phase. This section tightens it so it cannot be built as a login wall.
- M. Binder-level view + master-set section + binder colours — **clarify / add, mostly MVP (Phase 6), spread + colours v1.1**. This is the owner's "scan all my pages for progress" idea.
- N. Tabs + create placement — **clarify, locked 2026-12-09, amended same day**. No Page tab, but All Pages view inside Binders tab ([Binders | Pages] segmented control). No centre create button in the thin slice. Wishlist gets sorting/filters + Buy Now, as below.
- O. Vision + audience — **add, locked 2026-12-09**. Two personas: Collector and Designer. Name shortlist updated: True Collector, Setwise, and Ninefold are all taken in this space — see Section O.

## A. Bulk multi-select add — ADD to thin slice / Phase 1

**Evidence:** Binder Page review, App Store: "I wish you can select multiple cards when adding them to your binder, instead of needing to type out the Pokémon's name again and again. It becomes really difficult to choose which cards I have and updating is more of a hassle."

**Requirement:**
- In the card picker, allow multi-select: search once, tap multiple cards, then add them all at once.
- After adding, the user places them into slots, or the app fills the next empty slots in order and lets the user drag to rearrange.
- This applies to builder add and to wishlist add.
- Do not require re-typing a name for each card.

**Acceptance:** A user can add 5 cards from one search in under 30 seconds, without re-typing a name.

## B. Master-set tiers — CLARIFY, Phase 6 (already in scope)

v1.3 already has master-set generation and progress (Q19: main set only, variants as a separate toggle). Clarify the tiers, because 9Pocket and Takara users praise exactly this:

- **Standard / Complete:** one of every numbered card, including secret rares.
- **Master:** every variant pullable from booster packs — Normal, Reverse Holo, Holo, alt arts, secret rares, as data allows.
- **Grand Master:** every catalogued variant across pack and non-pack releases, where data allows. Label clearly what is included so progress is not misleading.

**Requirements:**
- Master-set view must show owned count, total count, percentage, missing count, estimated cost to complete, and pages — already in v1.3.
- Cost to complete must show "price unavailable" for cards with no price data and exclude them from totals, with a coverage note (e.g. "Based on 42 of 50 missing cards") — already in v1.3.
- Do not silently substitute a different printing, language, or condition for a price.
- Japanese master sets are their own sets, not English translated — already in v1.3.
- Custom master sets (hand-picked cards for a character / type / theme) are **v1.1**, not MVP. 9Pocket Pro does this; it is a good Pro hook later, not a thin-slice requirement.

## C. Full binder view — v1.1

**Evidence:** Pokébinder and Eyevo both do a two-page spread on desktop / iPad, one page at a time on phone. Eyevo: "Open the binder view to page through a collection like a real binder. Missing cards appear grayed out in their pocket, so gaps are easy to spot. On iPad and an unfolded iPhone Duo, the binder opens as a two-page spread." Binder by beep: "Flip through your set as pages of 4, 9, 12 or 16 pockets, with a strip of pages along the bottom showing which are finished."

**Requirements (v1.1, after the thin slice works):**
- iPhone portrait: one page at a time, swipe to turn.
- iPad / landscape: two-page spread, left + right page side by side.
- Page strip along the bottom showing which pages are finished / in progress.
- Missing cards appear desaturated / greyed in their pocket, same treatment as wanted slots in v1.3 design.
- No page curl, no rings, no spine, no cover, no leather/canvas texture, no 3D flip. This is a flat, clean spread, consistent with the v1.3 design system (warm off-white `#FAFAF8` / near-black `#121212`, slate accent `#334155`, SF Pro only).
- Do not build Binder Builder's 3D binder, foil tilt, or walnut shelf. That is their identity, not ours.

**Acceptance:** On iPad, a 9-pocket binder opens as two pages side by side, with the page strip visible, and a missing card is identifiable at a glance.

## D. Export page as image — v1.1

**Evidence:** 3Ring reviewers call out "being able to export pages as images is such a cool feature." Binder Builder also offers "Export any binder as a PDF or images."

**Requirements (v1.1):**
- Export a single page as an image (PNG/JPG) via the iOS share sheet.
- Export must include the page grid, title, and creator credit where applicable. Do not export full-resolution card art for download/print — same two-tier image rule as v1.3 Q30: low 245x337 for grid/feed, high 600x825 on demand for card detail only, no download/share/print of full-res.
- PDF export is later, after image export works. Do not build true-size printable proxy cards (v1.3 non-goal).
- This is also a marketing surface: a shared page image should be legible on Reddit/TikTok without opening the app.

## E. Whole-page scan — v1.1, free (owner decision 2026-12-12; was Pro-only)

**Evidence:** Users love it when it works. 3Ring: "Scanning a whole binder page at once is HUGE. Also being able to export pages as images is such a cool feature. I love it!" / "Cant get that on other apps". Binder Builder: "photograph a whole binder page to add up to nine cards at once." 9Pocket Pro: "scan an entire 9- or 12-pocket binder page and collect every card on it at once."

**Why defer:** This is the hardest feature in this addendum — camera ML, glare on sleeves, misreads (FastScan's own test had 6 wrong-card cases on 163 photos, mostly misread digits). It does not help the core loop (discover → save → copy). People scan *their own* binder; they discover *other people's* pages.

**Requirements (v1.1, free):**
- Point the camera at a 9- or 12-pocket page, recognise all cards at once.
- Always show a review screen before adding: list recognised cards, let the user fix mix-ups, then confirm. Never auto-add without asking.
- Handle empty pockets (ignore them), duplicates (do not add a second copy unless the user opts in), and low-confidence matches (ask, do not guess).
- Free for everyone (owner decision 2026-12-12), unlike 9Pocket / Dex. Recognition runs on the device.
- Owner approved building it now (2026-12-12), along with the rest of v1.1.

## F. Custom art / Michi spanning — DEFER to v1.1, Pro-only

**Evidence:** Pokébinder: "Five art layouts let an image fill one pocket, run down a column, cross a row of three, fill pockets one by one, or sit behind a whole page." Binder Page users ask for it: "the ability to add custom pictures would be amazing too for my themed pages."

**Requirements (v1.1, Pro-only):**
- Art can fill 1 pocket, a row of 3, a column, or sit behind a whole page, with cards on top in chosen pockets.
- This is for themed pages — the feed's core content — not for master-set pages, where set order matters.
- Do not build in MVP. It complicates the builder and the feed preview.
- Keep v1.3 design bans: no theme packs, no custom binder backgrounds, no uploaded page art in MVP. This v1.1 feature is *card-page art spanning*, not a binder skin.

## G. Pricing context — NO CHANGE

Pro price stays locked per v1.3 Q13/Q21: **$4.99/month, no annual at launch, no trial at launch, 3 binders free forever, paywall only at the 4th binder.** Amended 2026-12-10 by the owner: each free binder holds up to 40 pages, and the 41st page also opens the paywall. Amended 2026-12-24 by the owner: a $29.99 yearly plan at launch, beside $4.99 a month.

Competitor pricing, checked 2026-12-09 (US App Store / developer sites, prices change by country and over time — verify again before launch):

| App | Free tier | Paid |
|---|---|---|
| 3Ring - TCG Binder Tracker | 3 binders, 180 cards each, live prices, community | Collector $3.99/mo or $39.99/yr. App Store IAP also shows $5.99/mo / $59.99/yr — website and store disagree, verify before quoting |
| Binder Builder | 1 binder, up to 12 cards, track every card/variant, prices | Pro $3.99/mo or $3.19/mo billed yearly ($38.28/yr) |
| 9Pocket | Free, master-set tracking | Pro $1.99/mo or $19.99/yr. Full-page scan is Pro |
| Binderhaul | Free to start, scan/price/want-list/share | Pro $4.99/mo, $29.99/yr, $59.99 lifetime |
| Takara TCG | 2 binders, 5 scans/day | Pro $1.99/mo or $19.99/yr, 7-day / 14-day trial |
| Togedex | Free, prices/binders/wishlist/trades | Pro $12.99/mo or $129.99/yr — portfolio performance + card shows, not binder capacity |
| Vaultfolio | Free: 1 binder/game, 30 pages, 50 cards | Pro $4.99/mo (one game), Ultimate $9.99/mo (all games). App Store IAP varies by region |
| Bindercle | Free, download free | Currently free, no paid tier yet. Terms: "If we introduce paid features in the future (a 'Plus' tier or similar), the price and what's included will be disclosed before purchase" |
| Binder Page | Free, binders to get started + 1 Pokédex binder | Premium one-time $8.99 — unlimited binders/pages, master-set fill, CSV export, ad-free. No subscription |
| Pulio | Free, scan/track/bind, no paid subscription to add cards | Plus Weekly $8.99 or Annual $39.99 (US listing varies $9.99–$11.99 weekly in other regions) |
| Unbinder | Free, daily scan limits | Pro $4.99/mo or $34.99/yr |
| BindrTCG | Free | Pro $4.99/mo or $39.99/yr |
| Collectr | Free, 25+ games, unlimited portfolios | PRO $7.99/mo or $59.99/yr — unlimited scanning, export, 5+ yr price history |
| Dex | Free, all cards, unlimited owned, 3 folders | Dex+ $3.99/mo or $34.99/yr — camera scanner, CSV export, unlimited folders |
| ChaseBinder | Free, 2 binders, 25 scans/mo | Pro $4.99/mo or $39.99/yr — unlimited scans, page scans, unlimited binders |
| BinderDex | Free, search/tracking, 1 mo price history | Pro $9.99/mo or $59.99/yr, 7-day trial |
| 9pockets (different app from 9Pocket) | Free, 2 binders, unlimited cards | Plus adds unlimited binders, bigger binders, vendor mode — price not listed in search result, verify |

**Pattern, for the owner only — do not put this in the app:**
- Almost everyone is freemium, free download, subscription Pro.
- The cluster price is $3.99–$4.99/mo, $19.99–$39.99/yr. Takara and 9Pocket undercut at $1.99/mo. Collectr / BinderDex / Togedex charge more ($7.99–$12.99/mo) because they sell portfolio / price history / trade, not just binder capacity.
- The paywall is almost always capacity: number of binders, number of cards, scan limits, or price history. Almost no one charges for discovery/search.
- Outliers: Binder Page is one-time $8.99 (no subscription). Bindercle is currently free with no paid tier. Binder Builder is fully free on the App Store listing, Pro is web-only via Polar.
- Implication for this app: $4.99/mo is at the top of the binder-only cluster, not above it. It is defensible *only* if discovery (search-by-card + feed) works and saves happen. If conversion is low after real users, the lever to test first is an annual option ($29.99–$39.99/yr, matching Binderhaul / ChaseBinder / 3Ring), not a price cut to $1.99 — and do not test a trial as the default, per Q21 reasoning.

Affiliate (TCGplayer via Impact, eBay Partner Network) remains secondary, ~$0.60–$0.70 per $20 card, per v1.3. Do not forecast it as main revenue.

## I. Blank-page flow + multi-select from Search AND Owned — ADD to thin slice / Phase 1

**What was already in v1.3 (do not re-build):**
- Yes — wishlist AND owned are both tracked. Every slot is Empty / Wanted / Owned. Wanted slots automatically appear in the wishlist, grouped by page and binder. Marking a wanted slot owned updates progress, wishlist, and cost to complete immediately. Standalone wishlist cards (not attached to a page) are also supported.
- What was NOT explicit in v1.3: multi-select, and picking from Owned. v1.3 had a card picker as a bottom sheet, search by name, drag to a slot, tap-to-move — one card at a time. That is the annoying flow the owner hit in other apps. Section A added multi-select from Search. This section extends it to Owned and defines the blank-page flow.

**Ideal blank-page flow (thin slice):**
1. User creates a new blank page (4 / 9 / 12 pockets). Do not show an empty grid with no guidance.
2. Show 3 clear starting actions on the blank page itself, not in a menu:
   - **Search cards** — search the full catalog, add as Wanted.
   - **Pick from my Owned** — pick from cards the user already owns, add as Owned.
   - **Copy a page** — browse seed / community pages and save/copy one, then edit it. This is the fastest start for a new user.
   - Optional 4th, if master-set generation is already built in Phase 6: **Start a master set** — pick a set, pages pre-laid out in set order.
3. Tapping Search or Owned opens the same picker, Instagram photo-picker style.

**Instagram-style picker (must):**
- Grid of card thumbnails, tap to select, checkmark / number badge on selected cards, tap again to deselect. Exactly like selecting photos in Instagram / Photos.
- Tabs at the top of the picker: **Search | Owned | Wishlist | All cards**. The user can switch tabs without losing their current selection. Selection persists across tabs.
- Search tab: search by name / set / number, filters for language (EN/JP), set, rarity, printing. Results are a grid, not a list.
- Owned tab: the user's owned cards only, grouped by set or by recently added, with a search field inside the tab. Owned cards added from here default to **Owned** state on the page.
- Wishlist tab: the user's wishlist cards only. Wishlist cards added from here default to **Wanted** state.
- Search / All cards tab: cards added from here default to **Wanted** state, unless the user already owns that printing — then default to Owned and show the owned badge.
- **Recommended section inside the picker (Spotify playlist style):** Below the search results / owned grid, show a "Recommended for this page" section that updates live as the user selects cards. This is Section J ("Complete this page"), surfaced *inside* the picker, not only under the builder grid. Spotify does this when building a playlist: add 2–3 songs, it suggests more songs that fit. Same pattern here.
  - When 0 cards are selected / on the page: show popular starters for the page's theme, if any — e.g. popular Eevee-family cards, or the most-saved cards for the set the user is building. If no theme is known, hide the section rather than showing random cards.
  - When 1–3 cards are selected / on the page: show 6 recommendations ranked by Section J rules (same species / evolution line first, then same set, then same artist, then same type as tie-breaker; "Often saved together" later, once co-occurrence data exists).
  - Each recommendation shows the same tiny reason label as Section J: "Same family — Eevee", "Same set — Prismatic Evolutions", "Same artist — Arita".
  - Tapping a recommendation adds it to the *selection* (checkmark, counted in the bottom bar), not directly to the page. The user still taps **Add (n)** once to commit the whole batch. This keeps the flow one-tap-per-card, no re-search, and lets the user mix searched, owned, wishlist, and recommended cards in a single batch.
  - Recommendations must not duplicate cards already selected or already on the page. If the user deselects a card, the Recommended section refreshes.
  - Recommended cards default to Wanted, unless the user already owns that printing — then default to Owned and show the owned badge.
- Bottom bar always shows the selection count and a single action: **Add 5 cards** (or however many are selected). Tapping it fills the next empty slots in order, in the order the user selected them.
- After adding, the user can drag to rearrange, or tap-to-move. Do not force the user to place each card one by one into a specific slot before they can add the next one.
- If the user selects more cards than empty slots, show "9 selected, 6 empty slots — the first 6 will be added" and offer to add a new page for the rest, or let them deselect. Do not silently drop cards.
- Keep the picker open after adding, with the selection cleared, so the user can add a second batch without re-opening it. Provide a clear Done / Close button.

**Owned vs Wanted state rules (must, clarifies v1.3):**
- Owned = user has the physical card. Full colour, owned indicator.
- Wanted = user plans to get it. Desaturated ~40% + dashed outline, "Wanted" label.
- Empty = no card assigned. Plain surface with a quiet plus.
- Marking a wanted slot owned is the fill-in moment: animate subtly, update page progress, wishlist, and cost to complete immediately. When a page hits 100% owned, offer to publish/share — do not force it.
- Wishlist fill-in: default to the selected slot only, ask before marking every matching slot owned (v1.3 Q26, unchanged).

**Acceptance:**
- From a blank 9-pocket page, a user can select 5 owned cards + 4 searched cards, in one picker session, tap Add, and see all 9 slots filled in under 60 seconds, with owned cards full colour and searched cards desaturated as Wanted.
- A user can switch Search → Owned → Wishlist tabs without losing their selection.
- No flow in the builder requires adding cards one at a time, with a re-search per card.

## J. "Complete this page" recommendations — v1.1, rule-based first

**Owner question 2026-12-09:** if a user adds 2–3 cards, can the app recommend other cards to add? Based on what — colour, or what other people usually add with that card?

**Answer, locked for v1.1 (do not build in the thin slice):**
Yes, feasible. v1 is rule-based, no ML, using TCGdex metadata the app already ingests. v2 is co-occurrence, once there is enough user data.

Ranking of signals, strongest first:
1. **What other people add with that card (co-occurrence)** — "Pages with this card also contain…" from saved/copied pages. Strongest, but cold-start: with 50 seed pages there is almost no data. Log co-occurrence from day 1 (which cards appear together on saved pages), turn it on in v2 at 500–1,000+ published pages.
2. **Same species / evolution line** — Eevee → Vaporeon, Jolteon, Flareon, Espeon, Umbreon, Leafeon, Glaceon, Sylveon. Charmander → Charmeleon, Charizard. Free, from TCGdex metadata, works day 1.
3. **Same set / same artist / same era** — Prismatic Evolutions, Mitsuhiro Arita, Base Set, 151. Real collector themes, already in seed pages.
4. **Same type / colour** — weakest alone, use only as a tie-breaker. A page of "all red cards" is boring; type is already implied by species/set.

**Requirements (v1.1):**
- After 2–3 cards are on a page, show a "Complete this page" row under the grid: 6 suggestions, each with a tiny reason label — "Same family — Eevee", "Same set — Prismatic Evolutions", "Same artist — Arita", later "Often saved together".
- The same recommendations also appear as a "Recommended for this page" section *inside* the picker (Section I, Spotify playlist style). The picker version updates live as the user selects cards, and tapping a recommendation adds it to the selection, not directly to the page. The builder-grid version and the picker version share the same ranking logic — do not build two different recommenders.
- Tap a suggestion to add it (multi-select applies — tap several, then Add). Do not auto-add.
- Suggestions must respect empty slots, language focus, and owned/wanted state. Do not suggest a card already on the page.
- Keep the reason label visible. "Often saved together" is trust; a black-box "Recommended for you" is not.
- Do not build a machine-learning recommender for v1.1. Rule-based filtering + co-occurrence counts only.

**Acceptance (v1.1):** Adding Eevee, Vaporeon, and Jolteon to a blank page surfaces the other Eeveelutions as the top suggestions, with "Same family" labels, and tapping 3 of them adds them as Wanted.

## K. Other praised competitor features — v1.1 / v2 / skip

**Scanning status, corrected:** No scanning of any kind is in the thin slice or MVP. v1.3 explicitly lists "Card scanning or image recognition" as a non-goal. Section E added whole-page scan as **v1.1, Pro-only**. Single-card scan was not in v1.3 or v1.4 until this section. That is the gap the owner spotted — users praise scanning in 3Ring, Binder Builder, 9Pocket, Takara, and Pulio reviews, especially Pulio (4.8 stars, 2.1K ratings, "incredibly accurate" camera ID, price tracking) and Binder Builder (on-device, ~1 second, whole page up to 9 at once).

### ADD to v1.1

**K1. Single-card scan — free and unlimited for everyone (owner decision 2026-12-12; was: 5/day free, unlimited in Pro).**
- Point the camera at one card, identify it in seconds, show card + set + price, then offer Add to Owned / Wishlist / a page.
- This is the fast way to fill the Owned library that Section I's picker draws from. Scanning a stack of pulls one by one is the use case; whole-page scan (Section E) is for an already-filled physical page.
- Free and unlimited for everyone. Recognition runs on the device (Vision text recognition + image feature prints), so a scan costs nothing. Always show a review screen before adding — never auto-add a misread card.
- Whole-page scan (Section E) is also free (owner decision 2026-12-12: scans are always free unless a scan has a real cost).

**K2. Auto-arrange a page — v1.1.**
- One tap: arrange the page by set order, by type, by rarity, or by value. Binder Builders users praise this ("auto-arrange a page into a color rainbow in one click", search by real dominant art colour).
- Keep it clean/minimalist: arrange by the data, do not add rainbow gradients, foil tilt, or holo shine to the UI. Colour order is fine as a sort; colour as decoration is not.
- This is sorting, not ML. No new data source required beyond set number, type, rarity, and cached price.

**K3. Quantity + condition in the Owned library — v1.1.**
- 3Ring, Pulio, and Binder Builder all log each copy with condition (NM / LP / MP / HP) and grade. Users praise it for insurance / resale / trade decisions.
- Scope it to the Owned library only: a card entry can have a quantity (e.g. 2x) and a condition per copy. Page slots stay single-card Owned / Wanted — a slot is a display position, not an inventory count. Do not put condition/grade on the page itself.

**K4. Shareable want list — v1.1, extends the v1.1 web-link work.**
- Ninth Pocket users praise this: publish a binder and share one link showing exactly which cards are still needed.
- One link per binder (or per page): shows missing cards only, with set, number, and cost to complete. No account needed to view. This is the "help me finish this" share, distinct from the public page showcase.

**K5. 100% celebration — v1.1, cheap delight.**
- 9Pocket users praise confetti + 28 milestones when a set hits 100%. When a page or master set hits 100% owned, show a small celebration (confetti, milestone badge) and offer to publish/share. Do not force it. Do not build a badge/trophy system beyond this — one moment, not a gamification layer.

**K6. Folders for binders — v1.1, low priority.**
- 9Pocket: group binders into folders, keep the home screen tidy. Only matters once a user has many binders (Pro, unlimited). Free tier has 3 binders — folders are pointless there. Build it only if Pro users ask for it.

### v2 only (do not build in v1.1)

**K7. Price alerts — v2, opt-in per card/page.**
- Pulio and Binder Builder users praise price alerts and value timelines. v1.3 already puts price alerts in v2, with separate opt-in per card/page. Keep that. Do not build a portfolio value chart or green/red gain/loss dashboard — v1.3 bans finance styling, and the app is a discovery/planner app, not a portfolio tracker.

### SKIP — do not build

- **Trade builder / fairness meter / marketplace / card shows near you** (Binder Builder trade, Togedex trades, 9pockets vendor mode). v1.3 do-not-build: buying / selling / trading / in-app checkout. A trade feature is a different app with trust, fraud, and shipping problems.
- **AI assistant / voice assistant** (9Pocket AI Assistant, Pro). A chatbot that logs cards by voice is a novelty, not the loop. The picker + scan flow is faster.
- **Graded-slab tracking / sealed-product portfolio** (Pulio grade-specific pricing, 9pockets slabs). v1.3 non-goal: general portfolio tracker for graded slabs / sealed product.
- **Placeholder printing** (9Pocket Pro: print missing-card placeholders). Physical printing is out of scope for a discovery app; export as image (Section D) is the shareable version.
- **3D binder / foil tilt / walnut shelf / Display Case** (Binder Builder). Already in Section H, do-not-build. It is the most praised visual in Binder Builder listings, and it is also the most expensive to build well and the furthest from clean/minimalist.

## L. Onboarding + guest mode — CLARIFY, thin slice (already in v1.3)

**What was already in v1.3 (do not re-build):**
- Q22: "no account to build, sign-in only to publish/like/save/sync/restore Pro. No paywall before the first save."
- Onboarding section: "Onboarding must get the user to a useful page before asking for commitment." Steps 1–6: value proposition, language focus, collecting interests (skippable), three starting actions (build a page / search a card / browse the shuffle feed), local building without an account, Sign in with Apple only when the user tries to publish, like, save/copy, sync, or restore Pro.
- Accounts section: "Local-first: a user can build pages without an account. Local data persists on device." On first sign-in, offer to upload local binders, merge carefully, never overwrite cloud data silently.
- Q28: local binders viewable/editable offline.

**Decision, locked 2026-12-09 (owner question: "Or should we force them to create an account?"): No. Do not force an account.**
- Guest-first is the model. Forcing sign-up before the first page kills the exact moment the app proves itself — a new user who has not yet built or saved anything has no reason to trust the app with an account, and a login wall is the #1 drop-off in a TestFlight / cold-start launch.
- The app's value is local first (plan a page, mark owned/wanted), then social second (publish, save, like). An account is only needed for the social/sync half. Forcing it for the local half charges the user before delivering value.
- App Store / UGC: public feed browsing must work without an account. Sign-in is only required to *act* on the feed (publish/like/save), not to view it.

**Tightened requirements (thin slice, supersede any looser reading of v1.3):**
- Onboarding is **max 3 screens, all skippable, no login screen in the flow**:
  1. Value prop, one screen, one sentence + one example page: "Plan binder pages. Discover pages by card. Fill in what you own." With a clear **Skip** and **Continue as guest** button.
  2. Language focus + collecting interests, combined on one optional screen: English / Japanese / both, favourite Pokémon / sets / themes. All optional, all skippable, defaults are English + no interests. This is a filter preference, not a lock-in, and it must not block entry.
  3. Starting actions, one screen: Build a page / Search a card / Browse the feed. Tapping any one enters the app. No account prompt on this screen.
- **"Continue as guest" must be a real, visible button, not a tiny grey "skip" link.** Label it exactly that. Guest data saves locally on device (SwiftData / Core Data, v1.3), persists across launches, and works offline for local binders.
- **Never show a sign-in wall, paywall, or account prompt before the user has built, saved, or viewed a page.** No paywall before the first save (v1.3, unchanged).
- **Prompt for Sign in with Apple only at the moment of need, and resume the action after sign-in:** publish, like, save/copy a public page, sync across devices, or restore Pro. The prompt must name the action ("Sign in to publish this page") and say what happens to their local data ("Your local binders will be kept and uploaded — nothing will be overwritten").
- **Local-to-cloud merge on first sign-in:** offer to upload local binders, merge carefully, never overwrite cloud data silently, never delete local binders on sign-in. If there is a conflict (same binder in both places), keep both and let the user rename / merge — do not silently pick one.
- **Guest limits are the same as free-tier limits:** 3 binders, local only. Guest is not a separate tier with fewer features, except the social/sync actions that inherently need an account. Do not use guest mode as a paywall.
- **Account deletion in-app** (v1.3, unchanged) must also be reachable for a guest who later signs in — it is not a reason to force sign-up earlier.

**Acceptance:**
- A new user can open the app, tap Skip / Continue as guest, build a 9-pocket page, mark cards owned/wanted, close the app, reopen it, and see that page intact — without ever seeing a sign-in or paywall screen.
- The first sign-in prompt the user sees is after they tap Publish, Like, or Save on a public page, and it resumes that action after sign-in.

## M. Binder-level view + master-set section + binder colours

**What was already in v1.3 (do not re-build):**
- Binders tab: user's binders, pages, master sets, and drafts.
- Master sets (Phase 6): pick a set + language, generate pages in set order, slots start Wanted, mark Owned as collected, view shows owned/total/percentage/missing/cost-to-complete/pages, Standard/Master/Grand Master tiers clarified in Section B.
- Prices: per-card cached price, page owned value + cost to complete, wishlist total, "No price data" never $0, per-card Buy Now (affiliate) in MVP, per-page cart v1.1.
- Full binder view, two-page spread + page strip: already Section C, **v1.1**. iPad/landscape spread, phone one page at a time, flat clean, no curl/rings/spine/3D.
- Design bans (v1.3, unchanged): no fake binder hardware, no theme packs, no custom binder backgrounds, no gradients, no foil tilt. Cards are the colour; UI is warm off-white `#FAFAF8` / near-black `#121212`, slate accent `#334155`, SF Pro only.

**What was NOT in v1.3: a unified binder-level dashboard.** Master sets lived in the Binders tab, pages lived in the builder, missing cards lived in the Wishlist tab. The user had to visit three places to answer "how close am I, and what do I still need?" This section fixes that, without changing the differentiator.

**Binder detail view — ADD to MVP / Phase 6 (not thin slice, but before v1.1):**
When the user taps a binder, show one screen with three sections, in this order:
1. **Header — progress at a glance:** binder name, total owned / total slots, percentage, total owned value, total cost to complete, price coverage note ("Based on 42 of 50 missing cards"). One progress bar, not a chart. Tap the bar to jump to the Missing section.
2. **Pages — the binder itself:** grid of page thumbnails in order, with per-page owned count (e.g. 7/9) and a finished-page check. **Add Page** button at the end of the grid and in the header. Tap a page to open it in the builder. Reorder / duplicate / delete from here, with confirmation for delete. This is where the side-by-side view lives in v1.1 (Section C) — in MVP it is a clean grid, not a spread.
3. **Master Sets — inside this binder:** list every master set generated in this binder, each row showing set name + language, tier (Standard / Master / Grand Master), owned/total, percentage, missing count, cost to complete. Tap a row to open the master-set view (pages in set order, Section B). If the binder has no master set yet, show one quiet action: "Start a master set from this binder" — do not show an empty section with no guidance.
4. **Missing — all missing cards in this binder, in one shoppable list:** every Wanted slot across all pages in this binder, grouped by set (or sorted by price, user toggle). Each row: thumbnail, name, set + number, price, **Buy Now** (affiliate, per-card, v1.3 Q7 — TCGplayer via Impact / eBay Partner Network, disclosure, ranking-neutral). Tap a row to jump to its page/slot and mark it owned. This is the affiliate loop the owner described: scan progress → see what's missing → buy the missing card, without leaving the binder. Do not auto-add a bought card as owned — the user marks it owned when it arrives, or via scan (Section K1).

**Binder colours — v1.1, constrained, not a theme system:**
- **Binder cover colour: yes, v1.1.** A small curated palette of solid, muted colours (6 max, e.g. slate, forest, navy, burgundy, charcoal, cream — final palette by design, no bright/neon, no gradients, no patterns, no uploaded images). The colour is for organisation / identification on the Binders home screen and as a thin header accent in the binder view. It is not a skin, not a material (no leather/canvas), not a spine/cover 3D render.
- **Page background colour inside the binder: yes, v1.1, but neutral solids only.** 4 options max: warm off-white `#FAFAF8` (default), pure white, near-black `#121212`, pure black. That is it. Real binder pages are black or white — this is the realistic look the owner wants, and it keeps Wanted desaturation + dashed outlines readable. No colours, no patterns, no gradients, no uploaded backgrounds, no per-page colour in MVP — one background per binder, applied to all its pages.
- **Why the limit:** a coloured page background fights the card art, which is the only saturated colour in the design system. A pink or blue page makes a page look designed in a screenshot and unreadable in use, and it is the first step to theme packs, which v1.3 bans. If a user wants a colourful page, they build a colourful page of cards — the background stays neutral.
- **Do not build:** binder spine/cover 3D, rings, page curl, leather/canvas textures, shelf view, theme packs, custom binder art uploads. Already banned in v1.3 / Section H.

**Acceptance:**
- From a binder, a user can see total progress, all pages, all master sets in that binder, and all missing cards with prices + Buy Now, without leaving the binder view.
- Tapping a missing card jumps to its page/slot; marking it owned updates binder progress, master-set progress, wishlist, and cost to complete immediately.
- Changing binder cover colour or page background (v1.1) changes only solid neutral colours, and Wanted slots remain visibly desaturated + dashed on every background.

## N. Tabs + create placement — CLARIFY, locked 2026-12-09

**What was already in v1.3 (do not re-build):**
- Five primary tabs: Discover (shuffle feed, trending, weekly theme), Search (cards, sets, creators, pages; card result opens pages containing that card), Binders (user's binders, pages, master sets, drafts), Wishlist (missing cards grouped by page/binder/set/standalone, total cost to complete), Profile (account, published pages, saves/likes received, Pro, settings, blocked users, legal).
- Builder is presented from Binders or from a saved/copied page. Publishing is an explicit action from a page, never automatic.

**Owner proposal 2026-12-09:** Binder tab, Page tab (design pages, then add pages to binders), Wishlist tab with affiliate Buy Now + price sorting/filters, Explore page, plus a centre create button (create binder or page) vs create on the respective views.

**Decision:**
- **No Page tab. Do not add one — but DO add an All Pages view inside the Binders tab (amended 2026-12-09, owner request).** Pages are not a separate top-level tab, but Designers need a flat gallery of all their pages without clicking into a binder or thinking about binder hierarchy. That is a real need, and the earlier "no Page tab" decision did not kill it — it only said the view should not be a sixth tab.
  - **Binders tab has a segmented control at the top: [Binders | Pages].** Default is Binders. Tapping Pages shows a flat, Pinterest-style grid of every page the user owns, across all binders, plus drafts/unassigned pages, in one place.
  - **All Pages view:** grid of page thumbnails (3 across on phone), each with title, owned count (e.g. 7/9), and binder name in small text if assigned, or "Draft" if unassigned. Sort by most recent, by binder, by most complete; filter by theme / set / species / language. Search within your own pages by card name.
  - **From a page in this view:** tap to open it in the builder; long-press / menu for Duplicate, Move to binder, Add to binder, Delete (with confirmation). "Add to binder" is the action that assigns a draft page to a binder and a position — a page can live in the gallery without a binder, and gain one later. A page in a binder also appears in this gallery — it is the same page, not a copy.
  - **Draft / unassigned pages live here, not in a buried section at the bottom of Binders.** The earlier "Drafts section at the bottom" is superseded by this view. A new blank page created from Binders → "New blank page" appears here first, as a Draft, until the user assigns it.
  - **The builder itself is still a full-screen flow,** presented from Binders, from All Pages, from a draft, from Search, or from Discover — never a tab.
  - This serves the Designer persona (Section O) directly: view all designs, no binder thinking required. The Collector persona uses the Binders segment (Section M). Same tab, two views, no mode toggle, no sixth tab.
- **Keep Search as its own tab. Do not fold it into Explore/Discover.** Search-by-card is the differentiator (Entei → pages containing Entei, ranked by saves/copies). Burying it inside the feed makes the hero feature one tap harder to reach and one swipe harder to find. Discover is for browsing/shuffle; Search is for intent. They are different jobs.
- **Keep the five tabs as v1.3: Discover, Search, Binders, Wishlist, Profile.** "Explore" is the Discover tab — same thing, do not rename it or add a sixth tab. Five is the iOS maximum for a legible tab bar; a sixth tab breaks it.
- **Wishlist tab — strengthen, MVP, as the owner proposed:** keep the v1.3 grouping (by page / binder / set / standalone), and add: sort by price (low→high, high→low), by set, by binder, by most recent; filters by set, language (EN/JP), price range, and owned/wanted; per-item price + total cost to complete at the top; per-item **Buy Now** (affiliate, v1.3 Q7) on every row; tap a row to jump to its page/slot and mark owned. **v1.1 addition:** "Add all missing on this page / in this binder to TCGplayer cart in one tap" (9Pocket does this as Pro) — do not build it in MVP, it needs the per-page cart first.
- **No centre create button in the thin slice / MVP. Create lives where the thing lives.**
  - New Binder: **+ New Binder** button on the Binders home screen.
  - New Page: **Add Page** button inside a binder (Section M), and **New blank page** in the Drafts section.
  - New master set: inside a binder, "Start a master set" (Section M).
  - A centre + button (Instagram/TikTok style) looks good, but it adds a tap + a decision ("binder or page?") to the most common action, and in this app most pages do not start from a blank create — they start from Discover (copy), Search (a card), or a master set. Contextual create is one tap, no decision. Revisit a centre create only if analytics show users hunting for it — do not build it on speculation.
  - Do not use a floating action button over the feed either — it covers cards, and feed actions must never cover cards (v1.3).

**Acceptance:**
- A user can create a binder from Binders, add a page from inside that binder, and create a draft page from Binders, all without a centre create button and without a Page tab.
- Wishlist sorts by price and filters by set/language, every row has Buy Now, and tapping a row jumps to its page/slot.
- A Designer can open the Binders tab, tap Pages, and see every page they own in one grid, across all binders, without opening a binder — and open any page in the builder from there.

## O. Vision + audience — ADD, locked 2026-12-09

**Vision (one sentence, use this in onboarding, App Store subtitle, and marketing):**
> For collectors who track master sets *and* designers who design binder pages — plan the page, see where it goes in the binder, and finish the set.

**Target audience — two personas, one app. Do not split them into two apps or two modes.**

### 1. The Collector
- **Job:** track master sets, know what they own, what is missing, and what it will cost to finish.
- **What they care about:** set order, variants (Standard / Master / Grand Master), owned/wanted state, cost to complete, price coverage, wishlist, Buy Now for the missing card.
- **Features that serve them first:** master-set generation + tiers (Section B), binder-level view + Missing list (Section M), wishlist sorting/filters + Buy Now (Section N), cost to complete, quantity + condition in Owned library (Section K3), single-card scan to log pulls fast (Section K1), offline local binders.
- **What they do NOT need:** foil tilt, 3D binder, theme packs, portfolio charts, trade builder. They need a checklist they can trust, not a showcase.

### 2. The Designer
- **Job:** design binder pages — by species, artist, colour, era, set, or theme — and see where that page goes in the binder, side by side with the pages around it.
- **What they care about:** the page as a designed object, not a list. Colour flow, art, balance, the spread, how it looks in real life.
- **Features that serve them first:** Discover feed + search-by-card (the differentiator), shuffle feed, copy/save a page, blank-page flow + Instagram-style multi-select (Section I), "Complete this page" recommendations + Recommended in the picker (Sections J / I), auto-arrange by colour/type/set (Section K2), custom art / Michi spanning (Section F, v1.1), full binder view two-page spread (Section C, v1.1), binder cover colour + neutral page background (Section M, v1.1), export page as image (Section D, v1.1).
- **What they do NOT need:** a portfolio value dashboard, price alerts as the hero, or a spreadsheet. They need inspiration first, then a plan.

**How the two personas meet (this is the product):**
- A Designer publishes a page → a Collector saves/copies it → the Collector's copy becomes a plan for their master set → the Collector marks cards owned → the finished page is published → another Designer discovers it.
- Every feature must answer: does it help a Collector finish a set, or a Designer design a better page, or both? If it helps neither, do not build it. If it helps only a third persona (trader, investor, grader), do not build it — see Section H / K skip list.
- Do not add a "Collector mode" / "Designer mode" toggle. The same binder view serves both: progress + missing for the Collector, pages + spread + colours for the Designer, on the same screen (Section M).

**Name ideas — checked 2026-12-09, owner suggestion "True Collector" evaluated:**
- **True Collector — KILLED, do not use.** True Collector Goods already exists in this exact space: free Pokémon card price lookup + collector app, truecollectorgoods.com, Instagram @truecollectorgoods, beta collector app announced Nov 14–15, 2026. Same audience, same words, same "true value of your collection" pitch. Also fails the owner's 2-syllable rule (True Col-lec-tor = 4 syllables) and is generic — "Collector" alone has multiple live TCG scanner apps on the App Store.
- **Setwise — KILLED, do not use.** Setwise TCG already exists: "Your trading card collection, set by set", Overlord Game Design, collection tracker with set completion, wants, trade binder. Same space, same word.
- **Ninefold — KILLED, do not use.** Ninefold TCG binder app already exists / coming soon: Instagram @9foldd, Nov 2026, "Your cards. Your vision. One binder.", art binder + search by card, ninefold.gg (Riftbound tracker). Directly in the designer-binder space.
- **Pagecraft — CLEAR in iOS App Store search 2026-12-09, candidate.** No iOS App Store match found; only Shopify PageCraft apps (landing-page / product builders, different store, different audience). 2 syllables (Page-craft), designer-forward, says "craft a page". Weakness: sounds like a website builder, not a TCG app, and says nothing about collecting / master sets. Needs the subtitle to carry the collector half: "Discover & fill master sets". Not a final decision.
- **Setcraft — NOT CHECKED, candidate.** 2 syllables (Set-craft), bridges both personas: set (Collector) + craft (Designer). Needs App Store / trademark / domain check before any use. Do not put it on screenshots, website, or handles until checked.
- **Ranking after this check, no final decision:** Toji > Pagecraft ≈ Setcraft (unchecked) > Satsu ≈ Kaede > Bindle (failed check) > True Collector / Setwise / Ninefold (all taken, do not use).
- **Second round, checked 2026-12-09 (owner asked for non-generic-AI names, given the Collector + Designer vision):**
  - **Kanzen — KILLED.** KanZen Games is a TCG store app (KanZenGames.com, "Your Ultimate Trading Card Game Destination", App Store, Mar 2025), and Kanzen is also a JLPT kanji app. 完全 (kanzen) means "complete / perfect" — perfect for a master set — but the name is taken in TCG.
  - **Hako — KILLED.** DexHako (dexhako.com) is a free Pokémon TCG organiser with a "Binder Studio" that designs pages with 9, 12 or 16 pockets, using TCGdex. Direct competitor, same space, same data source. 箱 (hako) means "box" — also a weak fit, a box is not a binder.
  - **Setfolio — CLEAR in iOS search, but weak.** No iOS App Store match found, only a DJ archive at setfolio.app. 3 syllables (Set-fo-li-o), fails the 2-syllable rule, and sits in the huge Folio cluster (Foliobound, Fillfolio, Gridfolio, Folio notebooks/planners/read-later apps). It names the set + folio, but it reads like a portfolio app.
  - **Masterfold — CLEAR in app search, but weak.** No app found; only Bobst industrial folder-gluer machines called Masterfold. 3 syllables, sounds like industrial printing equipment, not a collector app.
  - **Unchecked candidates, do not use until checked (App Store / trademark / domain):**
    - **Sorou — そろう, "to be complete / to align / to gather together."** 2 syllables (So-rou). This is the verb for a set coming together — exactly the Collector job (master set complete) and the Designer job (cards aligned on a page). Not a dictionary noun, which is a plus for distinctiveness. Needs a check: is there a Sorou app?
    - **Kata — 型 / 形, "form / pattern / model."** 2 syllables (Ka-ta). Designer-forward: the form of a page. Also a martial-arts word in English, which is a confusion risk. Needs a check.
    - **Ori — 折り, "fold."** 1 syllable. Origami root, page-folding, shortest possible name. Risk: too short, too generic, hard to search ("Ori" matches everything). Needs a check.
    - **Fullset — English, "a complete set."** 2 syllables (Full-set). Says the Collector job directly, no translation needed, hear-once clear. Weakness: no designer half, and "full set" is a generic phrase — trademark will be hard. Needs a check.
  - **What NOT to do:** do not add -folio, -ly, -wise, -hub, -ify, -r, or -io suffixes, and do not use Binder / Pocket / Page + a generic word (Binderly, Pocketly, Pagewise, Bindhub). That is the AI-default cluster the owner is trying to avoid. A good name here is either a real Japanese word with a specific job (Toji, Satsu, Sorou, Kata) or a plain English compound that names both jobs (Setcraft, Pagecraft, Fullset).
  - **Updated ranking, no final decision:** Toji > Setcraft (unchecked) ≈ Pagecraft > Sorou (unchecked) > Satsu ≈ Kaede > Setfolio / Masterfold (clear but weak, 3 syllables) > Bindle > Kanzen / Hako / True Collector / Setwise / Ninefold (all taken).
- **CORRECTION 2026-12-09 — deep research on "Toji" (report at research_notes/toji-word-usage-research-20261209-0841/report.md): "Toji = binding" is NOT accurate. Do not make that claim in marketing. This supersedes the earlier "Toji means binding" note in this doc.**
  - **杜氏 — tōji (long ō, とうじ) = chief brewer / master brewer at a sake brewery.** Jisho's sole definition. UNESCO-inscribed sake tradition, Dec 2024. Written 杜氏 means sake, full stop. Do NOT put 杜氏 in the logo, App Store description, or "our name means…" copy.
  - **Binding is a different word: 綴じ — toji (SHORT o, とじ), verb 綴じる tojiru, "to bind; to file."** Bookbinding as a craft is 製本 seihon, not toji. Plain romaji "Toji" erases the vowel-length distinction that separates them in Japanese.
  - **First association for a Japanese speaker hearing tōji is most likely 当時 ("at that time"),** the most common word with that sound, then 冬至 (winter solstice), 湯治 (hot-spring cure), 統治 (rule) — not binding, and not sake unless in a sake context.
  - **Example sentences (from the report):** 杜氏（とうじ）とは、酒造りの最高責任者のことを言います — "A tōji is the person with the highest responsibility for sake brewing." / 会議で配布された資料はパンチで穴をあけ、日付順にバインダーに綴じて保管している — "I hole-punch the materials from meetings and file them in a binder by date." Note: 綴じる is a verb used with バインダーに ("into a binder") — it is not a noun name for a binder.
  - **Other risk: Toji Fushiguro (伏黒甚爾), Jujutsu Kaisen, the "Sorcerer Killer" assassin,** is the dominant "Toji" association for anime-aware users, who overlap heavily with Pokémon TCG collectors. Kanji 甚爾 mean "extremely strong", not binding.
  - **Defensible framing if the name is used at all:** only as a play on the *sound* of とじる/綴じ ("to bind, to file loose pages together"), showing kanji 綴じ/綴じる, explicitly NOT claiming it means bookbinding and NOT using 杜氏. Even then, expect Japanese speakers to be confused, and the sake/alcohol association is off-brand for a Pokémon app with minors.
  - **Revised ranking after this correction, no final decision:** Setcraft (unchecked) ≈ Pagecraft > Sorou (unchecked) > Satsu ≈ Kaede > Toji (demoted — salvageable only as an evocative invented-feeling brand, Japanese etymology downplayed, never claim "means binding") > Setfolio / Masterfold > Bindle > Kanzen / Hako / True Collector / Setwise / Ninefold (all taken).
- **Naming round 3, 2026-12-09 — patterns from famous apps (deep research, report at research_notes/catchy-app-names-patterns-20261209-0846/report.md):**
  - **What the famous names have in common:** none is a literal description. Slack (1 syll, acronym "Searchable Log of All Conversation and Knowledge", also real word = loose/relaxed), Notion (2 syll, real word = idea, no founder etymology found), Snapchat (2 syll, Snap + Chat, launched as Picaboo, renamed after a trademark cease-and-desist), Safari (3 syll, metaphor = journey, codename Alexander, Jobs tried "Freedom", lead engineer first reaction "It doesn't suck"), Word (1 syll, the unit, not the category; was Multi-Tool Word 1983) / Docs (Writely → Google Documents → Google Docs), Yelp (1 syll, sound word + Yellow Pages + help, founders first wanted "Yocal", first thought Yelp sounded like a cry for help), YouTube (2 syll, You + Tube, first pitch was video-dating "Tune In, Hook Up", name survived the pivot), Beli (2 syll, founder Eliot Frost's high-school nickname, "belly" near-homophone is a lucky accident).
  - **Patterns:** real word repurposed, compound, sound word, metaphor, object one level down (Word = unit, not "processor"), acronym with a real-word surface, personal nickname. All 1–2 syllables except Safari, hear-once/spell-it, verb-able or a place ("it's in Notion / on Beli"), name the job/feeling/object not the category, survive a pivot or a bad first reaction.
  - **Applied to this app:** name the snap of a card into a pocket, the shine of a finished page, the nine pockets, or the feeling of a set coming together — not the category "binder". Must serve both personas: Collector = progress/completion, Designer = making/arranging.
  - **New candidates, ranked, all 1–2 syllables, all UNCHECKED (no App Store/trademark clearance claimed):**
    1. **Pachi** — パチッ, sound word (Yelp/Snap pattern), "a short sharp snap/click". Collector: snap of a card into its pocket, click of a set completing. Designer: snap of a card locking into place. Cleanest quick search — no standalone Pachi app, nearest PachiNavi pachinko app. Risk: pachinko association in Japan.
    2. **Foil** — real word repurposed, object one level down (Word pattern). In TCG, a foil/holo card is the chase printing. Collector: foil = rare/shiny hunt. Designer: foil = shine, visual payoff. No standalone Foil app found; nearest FoilLens TCG scanner.
    3. **Nove** — "nine" in Latin/Italian/Portuguese; a binder page is 9 pockets. Collector: nine = unit of progress. Designer: the page is nine, the grid is the canvas. Pronunciation risk: "nohv" vs "no-vay".
    4. **Slot** — verb, strongest verb in the list: "slot it in". Every missing card is an empty slot. Risk: generic, casino/slot-machine apps flood search, hard to own.
    5. **Pocka** — invented, pocket + pachi snap. Bouncy/shareable, risk heard as "polka/poker". Live Pocka web clipboard + Play party game exist, distant categories.
    6. **Kumu** — 組む, "to assemble, put together, compose". Serves both personas equally. Risk HIGH: live Kumu livestream app, exact name.
    7. **Saku** — 咲く "to bloom" / 作 "to make". Bloom/make double meaning = whole product. Risk HIGH: live Saku AI stock/crypto app + Saku flashcard app.
    8. **Tsumu** — 積む, "to stack/pile up/accumulate". Risk MEDIUM: live Tsumu habit tracker, exact name.
    9. **Keeps** — keepsakes, what you keep. Risk MEDIUM: live Keeps link-saver app.
    10. **Lumo** — invented, Latin lumen = light, holo shine. Risk HIGH: many live Lumo apps.
  - **Excluded after collision check (not proposed):** Curio (live Curio TCG rival), Trove (live Trove TCG pack app), Mint (Intuit prohibits "Mint" in app titles), Niji (Midjourney niji·journey), Mochi/Holo/Vela/Pita, Kachi/Tsugi/Bindo/Klip/Dex — all live.
  - **Shortlist to test next (say-aloud + App Store + trademark): Pachi, Foil, Nove, in that order.**
  - **Updated ranking, no final decision:** Pachi (unchecked) > Foil (unchecked) > Nove (unchecked) > Setcraft ≈ Pagecraft > Sorou > Satsu ≈ Kaede > Toji (demoted, see correction above) > Setfolio / Masterfold > Bindle > Kanzen / Hako / True Collector / Setwise / Ninefold / Curio / Trove (all taken).
- **DECISION 2026-12-09 (owner): name is MyBinder. This supersedes all rankings above.**
  - **App Store title: MyBinder: TCG Binder Pages.** Subtitle (≤30 chars, no repeat of title words): "Discover & fill master sets" — same subtitle as PRD v1.3, carried over.
  - **Owner instruction, recorded verbatim in spirit:** do NOT share this name with others / do NOT add it to any shared server or recommendation pool where other people could get recommended the same name. Treat MyBinder as Chris's confidential product name, like all his other product/app ideas (standing Oct 14, 2026 instruction). It lives only in his private docs and this conversation.
  - **Honest assessment, recorded at the owner's request (assistant's view, Dec 9, 2026):**
    - What works: it is instantly clear — "my binder" is exactly what a collector says ("my binder"), 2 syllables (My-Bin-der is 3 spoken, but "MyBinder" reads as 2 words), hear-once/spell-it, and it fits both personas — a Collector's binder, and a Designer's pages inside their binder. No Japanese translation risk, no sake/JJK baggage, no -folio/-craft suffix.
    - What does NOT work, and the owner should know before launch: it is a generic, descriptive name, and it breaks the pattern from the famous-apps research. "Binder" alone is the most crowded word in this category — a quick search Dec 9, 2026 surfaced Binder Trading, Binder: TCG & Sports Cards, TCG Binder® (Oct 2026), Binder by beep, Binder X, MyDex Binder (June 2026), Binder Card Case, and CardQuest TCG uses "My Binder" as a screen title in its screenshots. No standalone app with the exact base name "MyBinder" surfaced in that search, but that is NOT clearance — App Store + trademark + domain checks are still required before public use, and "MyBinder" as a two-word string is hard to own as a trademark (My + a category word).
    - Search will be the hard part: searching "MyBinder" / "My Binder" will return every Binder app, not just this one. Word-of-mouth still works ("download MyBinder"), but App Store search will not reliably surface it first. The subtitle + keywords ("TCG Binder Pages", "Discover & fill master sets", "binder pages", "discover") have to do the discovery work, and the icon / screenshots have to do the differentiation work.
    - Distinctiveness: "MyBinder" is so plain that other people will independently land on it — that is the opposite risk to Bindle (too many AIs recommending one cute word) and also a risk here (too generic for anyone to own). The confidentiality instruction above protects Chris's docs, it does not stop anyone else inventing the same obvious name on their own.
    - Verdict: usable, clear, and honest — and the weakest of the shortlist on distinctiveness/search. If Chris wants clarity over distinctiveness, ship it. If he wants a name that can be owned and found, Pachi / Foil / Nove are stronger. The decision is his, recorded here as made.
  - **What changes in the docs:** wherever PRD v1.3 / v1.4 said "[Name]" / "Bindle (working name)" / "Toji (leading candidate)", read it as MyBinder for implementation, TestFlight, and App Store Connect reservation. Do NOT put the old working names on screenshots, website, or handles. Bundle ID, domain, and handle checks for MyBinder are still open — do them before public launch.
  - **What does NOT change:** vision (Section O, Collectors + Designers, one app, no mode toggle), tabs, guest-first onboarding, thin slice, pricing ($4.99/mo Pro, 3 binders free), and the 90-day gate (500 free users + 20% save rate).
- **Naming rules, unchanged:** 2-syllable max, romaji not kana/kanji, catchy / hear-once / spell-it / shareable, general-collector-first (a Japanese name risks branding Japanese-first), no Pokémon in the name, no Collectr-style respelling. Definitive check is reserving in App Store Connect, not search absence.

## H. Do NOT build — MVP or v1.1

- 3D binder, foil tilt / holo shine, page curl, walnut shelf, Display Case, binder skins, leather/canvas textures.
- Placeholder printing / true-size printable proxy cards.
- Portfolio / value charts, graded-slab portfolio, sealed-product tracking.
- Voice / AI assistant to add cards.
- Price alerts, price history charts (v2 in v1.3, unchanged).
- Android, web, or desktop clients.
- Direct messaging, free-text comments.
- Buying / selling / trading / in-app checkout.
- A follow graph / social network. Creator profiles are for attribution and browsing only.

## Updated scope by release

### Thin slice (unchanged, plus A + I)
v1.3 thin slice, **plus** bulk multi-select add (Section A) **and** blank-page flow + multi-select from Search AND Owned (Section I). Nothing else from this addendum goes in the thin slice.

Out of slice (unchanged): 16-pocket, per-page Buy Now cart, weekly themes, leaderboard, price history/alerts, web links — **plus** whole-page scan, custom art, two-page spread, image export, "Complete this page" recommendations (Section J).

### v1.0 / MVP (unchanged, plus B clarification and M binder view)
v1.3 MVP, with master-set tiers clarified in Section B, **plus** the binder-level view in Section M (header progress + Pages grid with Add Page + Master Sets section + Missing list with per-card Buy Now). Two-page spread (Section C) and binder colours (Section M) stay v1.1 — the MVP binder view is a clean grid, not a spread, and uses the default background.

### v1.1 (updated)
- Weekly themes and theme pages (v1.3).
- Better personalisation (v1.3).
- Shareable public web links, if a lightweight web surface is added (v1.3).
- Export a missing-card checklist as PDF or image (v1.3 — image export in Section D is the page-image version of this).
- Buy Now per-page cart (v1.3, Q7).
- Price-history sparkline if affordable (v1.3).
- **NEW: Full binder view, two-page spread + page strip (Section C).**
- **NEW: Export page as image (Section D).**
- **NEW: Whole-page scan, free, with review screen (Section E).**
- **NEW: Custom art / Michi spanning, Pro-only (Section F).**
- **NEW: Custom master sets, Pro-only (Section B).**
- **NEW: "Complete this page" recommendations, rule-based first (Section J).**
- **NEW: Binder-level view with Master Sets section + Missing list with Buy Now (Section M, MVP).**
- **NEW: Binder cover colour + neutral page background, v1.1 only, solid neutrals only (Section M).**
- **NEW: Single-card scan, free 5/day, unlimited Pro (Section K1).**
- **NEW: Auto-arrange page, quantity + condition in Owned library, shareable want list, 100% celebration (Sections K2–K5).**

### v2 (unchanged)
v1.3 v2 candidates still apply. Do not pull v2 features into v1.1.

## Acceptance additions

- **A:** Add 5 cards from one search in under 30 seconds, without re-typing a name.
- **B:** Master-set view shows Standard / Master / Grand Master progress separately, with cost to complete and price coverage labelled.
- **C (v1.1):** iPad two-page spread works, page strip shows finished pages, missing cards are identifiable at a glance.
- **D (v1.1):** Export a page as an image via share sheet, legible when posted to Reddit/TikTok.
- **E (v1.1):** Scan a 9-pocket page, review screen shows all recognised cards, user can fix a mix-up before confirming, empty pockets ignored.
- **F (v1.1):** Art can span a row / column / full page, cards sit on top in chosen pockets, master-set pages are unaffected.
- **I:** From a blank 9-pocket page, select 5 owned + 4 searched cards in one picker session, tap Add, see all 9 filled in under 60 seconds, owned full colour, searched desaturated as Wanted. Switching Search → Owned → Wishlist does not lose the selection.
- **J (v1.1):** Adding Eevee, Vaporeon, and Jolteon surfaces the other Eeveelutions as top suggestions, with "Same family" labels, and tapping 3 adds them as Wanted.
- **K1 (v1.1):** Point the camera at a single card, it is identified, review screen shows the match, user confirms Add to Owned. Free and unlimited for everyone.
- **K2 (v1.1):** One tap arranges a page by set order / type / rarity / value, with no foil/gradient UI change.
- **L:** A new user can open, tap Continue as guest, build a 9-pocket page, close and reopen, and see it intact — with no sign-in or paywall seen. First sign-in prompt is only after tapping Publish / Like / Save.
- **M (MVP):** From a binder, see total progress, all pages, all master sets, and all missing cards with prices + Buy Now, without leaving the binder. Tapping a missing card jumps to its page/slot; marking owned updates all progress immediately.

## Prompt to give Claude Code

Copy this prompt with both documents:

```text
Read pokemon-binder-app-prd.md (v1.3) in full, then read
pokemon-binder-app-prd-v1.4-addendum.md in full.

v1.3 is the build spec. v1.4 only adds, clarifies, and re-prioritises.
Do not rebuild v1.3. Do not re-open Q1–Q33.

Implement only the phase you are currently on, plus Section A
(bulk multi-select add) if you are on Phase 1 / builder work.
Sections C–F are v1.1 — do not build them in the thin slice or MVP.
Section E (whole-page scan) and Section F (custom art) are Pro-only
when they are built in v1.1.

Before writing code, summarise:
1. Which v1.4 section applies to this phase, if any.
2. What you will NOT build in this phase, from Section H and the
   v1.1 list.
3. Any open decision that blocks this phase.

After implementing, run the build/tests you can, and report what was
completed, what was stubbed, and what decision is needed next.
```
