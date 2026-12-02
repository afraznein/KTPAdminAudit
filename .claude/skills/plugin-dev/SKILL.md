---
name: plugin-dev
description: Use BEFORE writing or modifying any KTPAdminAudit Pawn code — menu/async TOCTOU rules, cross-plugin changelevel coupling, timed-ban persistence, and the compile/review/stage/verify workflow. Also use when planning a change, to know which invariants it touches.
---

# KTPAdminAudit Development

This plugin runs the fleet's only audited kick/ban/changemap/restart path on a
production fleet with active players. Follow every rule below;
when a rule and your instinct disagree, the rule wins — each one was paid for
with a production incident or a reviewer-caught near-miss.

## Hard safety rules
- **NEVER restart game servers** or issue LinuxGSM control commands without the
  operator's explicit permission in the current conversation.
- Deploys are staged as `KTPAdminAudit.amxx.new` in each instance's plugins dir
  and swap at the 03:00 ET nightly restart. Never hot-swap the live `.amxx`.
- Run the `ktp-code-review` agent on any nontrivial change BEFORE compiling for
  deploy.

## Architecture constraints
- **Extension mode**: KTPAMXX loads as a ReHLDS extension — there is NO Metamod
  and NO fakemeta. Engine hooks come only from KTP-ReAPI (`RH_*` hook chains).
  Never add a fakemeta/engine-module dependency.
- `hook_Host_Changelevel_f()` here and KTPMatchHandler's `OnChangeLevel()` are
  **both independently registered on the same `RH_Host_Changelevel_f`
  hookchain**. This plugin's hook only gatekeeps on its own
  `g_changeMapInProgress`/`g_pendingChangeMap` state — it does not supersede.
  Any changelevel `.changemap` queues still reaches MatchHandler's hook, which
  force-ends a live match on ANY changelevel while a match is live, regardless
  of the changelevel's origin. Re-check this coupling any time either plugin's
  changelevel handling changes.
- Globals persist across map changes in extension mode, but **gametime resets
  to near-zero per map**. A lock/timeout timestamp captured on one map and
  compared against gametime on the next map can go negative — treat any
  negative/wrapped elapsed-time as "expired," never as "not yet due." (Root
  cause of a real incident: a stale `.changemap` lock survived ~20 minutes
  into the next map because its 15s timeout check silently never fired.)
- Any persistent lock/latch that must not survive a map change belongs in
  `plugin_cfg`, reset unconditionally every map — not left to a timeout to
  eventually clear it.
- **An audited action that also ends the process races its own audit post.**
  `.restart`/`.quit` fire a Discord embed asynchronously and then bring the
  server down inside the same `hlds_run` process; the relay's reply arrives
  after AMXX has reinitialised, and the completion callback then runs against
  state that no longer belongs to it — a use-after-free, which is what the
  short delay in front of the execute step is actually buying. Any new command
  that terminates or restarts the server needs the same gap, and no new work
  may be queued behind the post.
- **"Banned" is not one global state.** Each ban plane in the stack is enforced
  by whatever component owns that plane; the only thing enforced at game-server
  connect is what reaches the distributed ban file this plugin applies. When
  reasoning about whether someone can play, ask which plane the entry is in —
  never treat a ban recorded elsewhere as a connect-time block.

## The menu/async TOCTOU rule (most important rule in this file)
Every admin menu here (`show_menu(..., -1, ...)`) uses an **unbounded timeout**
— it never expires on its own, so any state checked at menu-open time can go
stale for an arbitrarily long window before the player/admin acts on it. This
plugin has already been bitten by this shape twice and fixed it twice for
kick/ban but not (yet) for `.changemap`:
- **Fixed pattern (mirror this):** `execute_kick`/`execute_ban` re-check the
  acting admin's `ADMIN_KICK`/`ADMIN_BAN` flag and the target's
  `ADMIN_IMMUNITY` at execute time, and re-validate the target's SteamID
  against the one captured at menu-selection time (slots recycle on
  disconnect; a slot index alone is never identity).
- **`.changemap` re-checks match liveness at every step (since 2.7.18).**
  `ktp_is_match_active()` runs when the menu opens, again at execute time,
  and through `abort_changemap_if_match_live()` on every
  `task_changelevel_countdown` tick and in `task_changelevel_safety` before
  its fire. The menu has no timeout and `.changemap` needs no admin flag, so a
  match can go live while it sits open; KTPMatchHandler ends a live match on
  ANY changelevel. Keep every one of those checks if you touch this path —
  dropping one reopens the force-end.
- When adding any new menu or deferred action: capture the actor's and
  target's authid (not just slot) at capture time, and re-verify every
  permission/state precondition immediately before the action fires, not just
  when the menu was opened. Suppressing on mismatch is the safe direction; log
  the outcome unconditionally.

## Display-name freshness
Any player name shown in a menu, chat line, or log must be read live via
`get_user_name(id)` at build/format time. A name cached at connect time and
reused later goes stale on a mid-session rename (this is a filed, not-yet-fixed
class — the `.kick` menu list is the known instance). Keep cached names only
where identity-at-capture is the actual point (e.g. the SteamID stored for the
TOCTOU re-check above); never reuse a cached field purely for display.

## Command-injection discipline
Any user-supplied string that reaches `server_cmd`/`client_cmd` must be
shape-validated first — the command buffer splits on `;`, so a loose check
(e.g. accepting any string that merely "looks like" a SteamID) lets a
lower-privilege admin smuggle a higher-privilege command past the flag gate
and the audit trail. This is why `.unban <steamid>` strictly validates
`STEAM_X:Y:Z` shape before it touches `server_cmd`.

## Discord batching
The relay has **no rate limiting or queue of its own** — a failure storm can
exceed Discord's limits directly. Any consumer that can fire on a hot path
(the failed-RCON-auth audit is the existing example: per-source-IP counters,
one summary embed per 60s window, only when the window saw failures) must
batch, never emit one embed per event.

## Never run a destructive simulation inside the working tree
Verifying a fix often means simulating the failure — writing a fake `build.sh`, a
fake artifact, a fake staging dir. Do it in a **verified** scratch dir, never in
the repo:

```bash
T="$(mktemp -d)" || exit 1
[ -n "$T" ] && [ -d "$T" ] || exit 1   # verify BEFORE you cd — this is the whole rule
cd "$T" || exit 1
```

`cd "$T"` with an empty `$T` **silently succeeds and leaves you where you were** —
in the repo. A simulation that then writes `build.sh` overwrites the real one. On
2026-07-16 exactly that truncated a tracked 60-line upstream file to 2 lines and
dropped a junk `.so` into `build/`, where a `find | head -1` could have staged it.
It was caught only because `git status` showed a modification nobody made.

So: verify the scratch dir before `cd`, and **run `git status` after any test that
touches the filesystem** — an unexpected change is the tell. Prefer copying inputs
out to the scratch dir over running tools "in place".

## Workflow
1. **Version bump** (every shipped change): `#define PLUGIN_VERSION` and the header
   comment in the `.sma` (keep both in sync — mismatches have shipped before),
   new `CHANGELOG.md` section, README version line.
2. **Compile**: `wsl bash -c "cd '/mnt/n/Nein_/KTP Git Projects/KTPAdminAudit' && bash compile.sh"`
   (outputs `compiled/`, auto-stages to the KTP DoD Server test tree).
3. **Review**: `ktp-code-review` agent before any fleet stage.
4. **Fleet stage**: `KTPInfrastructure/scripts/stage-wave.py`, run through
   `run-fleet-script.py` from a detached worktree at `origin/main`, with
   `--pull-live <dir>` (the fleet keeps no rollback copy) and an
   `--expect <basename>=<md5>` pin per artifact. It stages `.new` for the
   03:00 ET swap and verifies the staged md5 on every target instance.
5. **Post-activation verify** (after the nightly): every instance on the new
   md5, no leftover `.new`, and check `/tmp` for cores — `find /tmp -maxdepth 1
   -name 'core.*' ! -name '*.bt' ! -name '*.reported' -mtime -1` on every host
   (without the exclusions the crash reporter's sidecars count as cores). A
   game-tree core search proves nothing (matches only core.so/core.ini/core.wav).

## Comments
Short, explain *why* not *what*, no ticket/finding IDs, never delete a
tripwire fact (a hard-won incident detail) while editing near it.
