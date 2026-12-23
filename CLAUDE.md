# Working on Bindle (MyBinder)

Read [README.md](README.md) for the layout and [DESIGN.md](DESIGN.md) for the
visual rules. This file is the workflow every change follows. For the backend
rules, merge rules, decisions already made and open work, read
[Docs/handoff.md](Docs/handoff.md).

## Change flow: install first, test second

Chris looks at every change on the **MyBinder Fresh** simulator on their Mac.
Put the change there as soon as it builds, and run the long tests afterwards.
Tests still gate the merge; they just don't hold up the look.

On Chris's Mac, in your own git worktree (never the `~/Desktop/bindle`
checkout, another thread may be using it):

1. **Install:** `scripts/fresh.sh`
   Builds the checkout and installs it over the app on MyBinder Fresh,
   keeping Chris's data (never erase, uninstall or reset that simulator),
   then launches it. Tell Chris it's installed right away, before testing.
2. **Test:** `scripts/test.sh`
   SwiftLint, then a build that reuses step 1's build, then unit tests.
   It ends with a summary and the slowest tests. It never touches MyBinder
   Fresh. While fixing a failure, `scripts/test.sh unit` re-runs the unit
   tests. After a fix, run `scripts/fresh.sh` again so Chris sees the fixed
   build.
   - **The automated UI tests are paused until launch** (Chris, Dec 2026):
     they are too slow and costly to run on every change. They stay in
     `Tests/UITests` and still compile. Check each change by hand on a
     simulator instead (step 3). `scripts/test.sh ui SearchUITests` still
     runs named classes when one is worth a look. See "Bringing the UI tests
     back" below.
3. **Check it on the device:** open the screens the change touched on the
   simulator and make sure the change shows up and works as expected, and
   take screenshots of those screens only, not every screen.
4. **Merge** once one run of the Mac's lint and unit tests passed, the
   device check looks right, and the GitHub checks that ran are green (they
   don't need a Mac; see CI below). If main moves after that run, merge main
   into the branch and run the tests again only when the merge had conflicts
   or brought in changes to the same code; otherwise merge on that run. If
   the merged main is the same code that was installed (the branch was up to
   date with main), don't rebuild and reinstall after the merge. Reinstall
   main only when the merge brought in other changes.

Both scripts share `build/dd` (derived data) inside the worktree, so keep
using the same worktree for a branch: a second run builds only what changed.
`TEST_SIM`, `FRESH_SIM` and `UI_WORKERS` override the simulator names and the
number of parallel UI test simulators (3 measured fastest on the M3 Pro; 5 was
slower). When writing UI tests, wait with `appears(timeout:)`, not `waitForExistence`,
and don't add endless animations under `-ui-testing`: both cost seconds a test.
Both scripts keep the Mac awake (`caffeinate -i -s`, which also holds through maintenance wakes on AC power) only while they run.
Delete a finished worktree's test simulator with
`xcrun simctl delete "Bindle Test (<folder>)"`.

## CI

GitHub runs only the checks that need no Mac: SwiftLint (`ios.yml`, Linux),
the database and ingestion tests (`backend.yml`, on Backend changes), the AWS
type check, tests and synth (`aws.yml`) and the website check. Keep these: a
merged migration updates the live database, so the database tests must pass
first. A failed GitHub check still blocks the merge.

The GitHub Mac jobs in `ios.yml` (unit tests, and the four UI test shards) are
kept but skipped until launch: the same unit tests run on the Mac before every
merge, and GitHub's Mac runners were often unavailable. When the UI job runs,
a new UI test class goes in shard 4 automatically; move it to another shard if
shard 4's test step passes about 15 minutes (slow runners take up to twice as
long; the job limit is 35 minutes).

## Bringing the paused tests back

They were paused, not deleted, and new UI tests can still be written as
features land. Turning them back on is on the launch checklist
(`Docs/launch/app-store.md`). For good at launch, or for a one-off run:

- **GitHub, every push and PR:** set the repository variables `RUN_MAC_CI`
  (unit tests on a GitHub Mac) and `RUN_UI_TESTS` (UI tests) to `true`
  (Settings > Secrets and variables > Actions > Variables), or delete the
  `if:` lines on the `unit` and `ui` jobs in `.github/workflows/ios.yml`.
- **GitHub, once:** Actions tab > iOS > Run workflow, tick "unit" or "ui".
- **Mac, once:** `RUN_UI_TESTS=1 scripts/test.sh`.
- **Mac, for good:** change the `RUN_UI_TESTS` default in `scripts/test.sh`
  to 1, and put the UI test lines back in step 2 above.

Expect some failures the first time: they were already red on main when they
were paused (BinderDashboard, BinderCardBank, PriceSparkline, Export), and
screens changed since will need their tests updated.

## Rules worth knowing

- Never skip, disable or weaken a test to get green.
- No secrets in the repo; `Config/Secrets.xcconfig` stays local.
- Feature views use `BindleColor` / `BindleFont` / `BindleSpacing` tokens.
- Commit with the trailer lines your session gives you; don't force-push.
