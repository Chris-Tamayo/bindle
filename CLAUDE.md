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
   SwiftLint, then a build that reuses step 1's build, then unit tests, then
   all UI tests spread over 3 parallel clones of this worktree's own test
   simulator ("Bindle Test (<folder>)", made on the first run, so threads
   testing at once don't kill each other's runs),
   with one retry for a flaky UI test. It ends with a summary, the slowest
   tests and any flaky ones. It never touches MyBinder Fresh.
   - While fixing a failure, re-run only what failed:
     `scripts/test.sh ui SearchUITests` or `scripts/test.sh unit`.
   - After a fix, run `scripts/fresh.sh` again so Chris sees the fixed build.
3. **Screenshots** only for screens the change touched, not every screen.
4. **Merge** once the Mac tests pass and CI is green. If the merged main is
   the same code that was installed (the branch was up to date with main),
   don't rebuild and reinstall after the merge. Reinstall main only when the
   merge brought in other changes.

Both scripts share `build/dd` (derived data) inside the worktree, so keep
using the same worktree for a branch: a second run builds only what changed.
`TEST_SIM`, `FRESH_SIM` and `UI_WORKERS` override the simulator names and the
number of parallel UI test simulators (3 measured fastest on the M3 Pro; 5 was
slower). In UI tests wait with `appears(timeout:)`, not `waitForExistence`,
and don't add endless animations under `-ui-testing`: both cost seconds a test.
Both scripts keep the Mac awake (`caffeinate -i -s`, which also holds through maintenance wakes on AC power) only while they run.
Delete a finished worktree's test simulator with
`xcrun simctl delete "Bindle Test (<folder>)"`.

## CI

`.github/workflows/ios.yml` runs SwiftLint in its own Linux job and splits the
tests over four macOS runners. A new UI test class runs in shard 4
automatically; move it to another shard if shard 4's test step passes about 15 minutes (slow runners take up to twice as long; the job limit is 35 minutes). CI is a backstop; the Mac run above is what gives fast answers.

## Rules worth knowing

- Never skip, disable or weaken a test to get green.
- No secrets in the repo; `Config/Secrets.xcconfig` stays local.
- Feature views use `BindleColor` / `BindleFont` / `BindleSpacing` tokens.
- Commit with the trailer lines your session gives you; don't force-push.
