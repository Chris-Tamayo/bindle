# Bindle

Bindle is a native iOS app for planning trading card binder pages and
discovering pages other collectors made: search a card, save a page you
like, mark the cards you own, see what it costs to finish.

Working name only. The full product spec is in [Docs/PRD.md](Docs/PRD.md);
it is built one phase at a time.

> Unofficial fan app. Not affiliated with, endorsed by, or sponsored by
> Nintendo, Creatures Inc., GAME FREAK inc., or The Pokémon Company.

## Status

**Phase 3 — accounts and sync.** Everything from Phases 1-2, plus Sign in
with Apple (optional), usernames, two-way sync of binders and pages with a
Supabase backend, and in-app account deletion. Sign-in needs a Supabase
project and an Apple Developer team (see `Config/Secrets.example.xcconfig`).

## Stack

- iOS 17+, Swift, SwiftUI (SwiftData from Phase 1), StoreKit 2 later
- Supabase (Postgres, Auth with Sign in with Apple, edge functions)
- TCGdex for card data and embedded price snapshots, ingested server-side

## Layout

```text
App/          app entry and tab navigation
Features/     one folder per tab / flow (Discover, Search, Binders, ...)
Core/         DesignSystem, Models, Persistence, Networking, Utilities
Resources/    asset catalog (app icon, accent color)
Tests/        UnitTests, UITests
Backend/      Supabase project: migrations, edge functions, ingestion
Docs/         PRD, decisions, providers, moderation
Config/       xcconfig files per build configuration
```

## iOS setup

Requires a Mac with Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen swiftlint swiftformat
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig   # optional, for a backend
xcodegen generate
open Bindle.xcodeproj
```

Run tests from the command line:

```sh
xcodebuild test -project Bindle.xcodeproj -scheme Bindle \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Lint and format:

```sh
swiftlint
swiftformat --lint .
```

## Backend setup

See [Backend/README.md](Backend/README.md).

## Rules worth knowing

- No secrets in the app or repo. The app only gets the Supabase URL and anon key.
- Feature views use `BindleColor` / `BindleFont` / `BindleSpacing` tokens, never raw values.
- No Pokémon branding, logos, Poké Ball motifs or high-res card art in the app identity.
