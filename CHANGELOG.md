# Changelog

All notable changes to KTP Admin Audit will be documented in this file.

## [2.11.3] - 2026-12-28

### Changed — names are markdown-escaped in Discord embeds

Characters such as `*`, `` ` `` and `[` in a player or admin name could change the layout of an audit
embed or render as a link. The kick, ban, unban, map change, restart and shutdown embeds now escape
them, as KTPFileChecker does. Chat and the log keep the name as typed.

## [2.11.2] - 2026-12-27

### Changed — ban checks also cover map changes

`.changemap` now refuses an id with an active ban, from this server's own record or the central
list, with a chat line saying so. The check runs when the menu opens and again when a map is
picked, the way the match check does. A countdown already running finishes even if the player who
started it is then banned.

### Changed — an unchanged central list costs one line, not the whole file

The 60 s poll read and shape-checked every row before comparing the generation. It now stops at the
header while the generation is the one already applied. Each map start still reads the whole file, so
a damaged copy of the current list is reported once per file as before, at the next map rather than
within a minute. A new list is compared with the previous one by hash instead of pairwise, which at
1024 entries each was about a million string compares in one frame. The `added` / `removed` /
`expired` counts are unchanged.

## [2.11.1] - 2026-12-06

### Added — Tier 2 test hooks for the admin ban path

`KTP_TEST_MODE=1 bash compile.sh` now builds a test build into `compiled/test/` (never staged)
that reports `2.11.1+test` and adds three rcon commands, ADMIN_RCON:
`amx_ktp_audit_test_ban <steamid> <minutes>`, `amx_ktp_audit_test_join <steamid>` and
`amx_ktp_audit_test_unban <steamid>`. Tier 2's fake clients authorize as BOT, which the join
check skips, so this is how KTPInfrastructure's `test_admin_ban_reconnect.py` bans an id, reads
the join verdict across a map change and unbans it. The ban runs `.ban`'s table and record half,
the join reply is `ban_source`, which is what the join check acts on, and the unban runs
`.unban`'s path, central list refusal included. The reply lines are in the README.

### Changed

`.unban`'s table and record half moved into `lift_admin_ban()`, which the test unban shares. No
behaviour change in a normal build.

## [2.11.0] - 2026-12-05

### Fixed — an empty or non-numeric expiry read as a permanent ban

A central-list row's expiry went through `str_to_num` unchecked, so `id||reason` and
`id|abc|reason` both read as 0, which is permanent, and a negative value was banned
permanently without counting as applied. The expiry must now be all digits (the admin-ban
reader already required that). A row that fails is malformed, which leaves the list short of
its declared count, so the list is refused whole and the previous one kept.

### Changed — a refused list and its bad rows are logged once, not every minute

The poll re-reads the same file every minute, and the `AC_BANLIST_INCOMPLETE`/`CAPPED` line
and every `AC_BANLIST_MALFORMED` line were written on each read, so one bad row meant two log
lines a minute per instance for as long as it stayed. The refusal line is now written with the
embed, once per distinct refused file, and carries the generation and the malformed count; bad
rows are logged the first time a generation is read. A row with no `|` is now logged too.

### Added — a central list file that disappears is reported

A missing list file was silent, which is right before the list is first distributed, but the
distributor syncs deletions, so a removed source removes the file from every instance, and each
then kept its last list with nothing said. Once a list has been applied this process, a missing
file now logs `AC_BANLIST_MISSING` and posts one "Central Ban List MISSING" embed, red, naming
the kept generation and entry count; it posts again only after the file has come back and gone
again. The previous list is still kept, as before.

### Changed — both ban tables hold 1024 entries

`MAX_AC_BANS` and `MAX_TIMED_BANS` go from 256 to 1024. The 257th live central ban made every
instance refuse the whole list (and post a refusal embed each), freezing new bans and
revocations fleet-wide; the admin-ban table turned the 257th live ban into a kick. The arrays
are static, so the cost is memory, not time, except that a generation change compares the old
and new lists pairwise.

### Removed

`refresh_ac_ban_list` lost its `force` parameter; no caller ever passed `true`.

## [2.10.1] - 2026-12-05

### Fixed — the rcon command name ran past the engine's word breaks

The engine's tokenizer (`COM_Parse`) ends a word at `{ } ( ) ' , :` as well as at whitespace,
and makes each of those a token of its own; the plugin ended the name only at whitespace or a
quote. So `rcon_password(x` set the password while the plugin logged a command named
`rcon_password(x`, which is not on the embed list, and posted nothing. `quit(` was worse: the
engine refused the quit, the plugin posted no "RCON Quit BLOCKED", and the console audit,
whose rcon marker no longer matched, posted a "Console Server Control: quit" for a shutdown
that never happened. The name now ends at those characters too, and a command that starts
with one is named by that character alone, as the engine names it.

### Changed — rcon ban commands post as refused attempts

KTP-ReHLDS refuses `banid`, `removeid`, `addip` and `removeip` outright, but they posted as
"RCON Command", as if they had run. They now post as "RCON ban command attempt (refused by
engine)", the way `restart` already does. The description, the log line and which commands
post are unchanged.

## [2.10.0] - 2026-12-03

### Fixed — an in-game `.ban` was only a kick

KTP-ReHLDS refuses `banid` and `removeid` unconditionally, and every ban and unban here
was one of those console commands (`writeid` still ran, but only rewrote an empty
`banned.cfg`). So `.ban` dropped the player and logged and posted a
ban, and the player could reconnect at once; the boot re-apply of timed bans did nothing
either. Admin bans are now enforced by the plugin at `client_authorized`/`client_putinserver`,
the way the central list already was: the ban table (`g_gameBan*`, loaded from
`ktp_timed_bans.ini` at boot and persisting across map changes) is checked at join, a
permanent or unexpired entry drops the player, and a timed one stops matching when it expires.
`.unban` clears the table entry and the record line. Every `banid`/`removeid`/`writeid` call
is gone, and so is the central list's re-apply of an admin ban on revocation: the two tables
are separate, so a central entry that lapses or is revoked never lifts an admin ban.

The ban embed no longer goes out for a ban that will not hold: an invalid SteamID, or a full
table (256 live bans; an expired slot is reused first), posts an "Admin KICK" embed that says
the ban is not enforced, and nothing is recorded. The `.unban` embed says whether this server
had an active admin ban for the id.

The ban embed now names the server and says the ban applies there only.

### Fixed — the record file could lose live bans past the 256 cap

The boot load counted expired lines against the 256-entry cap before dropping them, so
expired lines could crowd out the newest live bans, and the pruning rewrite then deleted
those from the file. Expired lines are now dropped first (a later expired line still ends
an earlier ban for the same id), and a file with more live bans than the table holds is
left as it is rather than rewritten. The `.unban` rewrite had the same cap; it now streams
the file through a temp copy and renames it over the original, so it keeps every other
line however long the file is, and a crash mid-write leaves the old file intact.

Bans stay per server, as they were when the engine held them. `banned.cfg` is no longer
written by this plugin.

### Changed — the refusal embed decodes the generation

The "Central Ban List REFUSED" embed pointed at "the AC API audit for generation N", which
nothing stores, so it could not be looked up. It now prints the generation decoded from its
text: "newest ban row id X, Y revoked" (the generation is `MAX(id) * 1000000` plus the
revoked count). The list file still names no acting admin, by ruling. The embed also gives
the number of malformed rows skipped, the usual cause of an INCOMPLETE list.

### Fixed — central list generation overflowed at ban id 2148

The generation is `MAX(id) * 1000000` plus the revoked count, a 64-bit value, and it was read
with `str_to_num` into a 32-bit cell. From id 2148 every generation saturated to 2147483647, so
every later list looked unchanged and new central bans and revocations waited for the next
restart. The generation is now kept and compared as text.

## [2.9.0] - 2026-12-02

### Changed — a refused central ban list now reaches Discord

An accepted central ban list change still posts nothing: the AC API audits those. When this
server refuses a list and keeps its previous one, it now posts one "Central Ban List REFUSED"
embed naming the server, the generation it refused, the outcome (incomplete or capped, with
the row counts) and the entries it kept. The AC API cannot see that outcome, which is local
to one instance. The 60 s poll re-reads the same refused file every minute, so a refusal
posts once per distinct file (outcome, generation and row counts), and again only after a
list has been accepted in between. The list file does not carry who made the change, so the
embed points at the AC API audit for that generation instead of naming an admin.

### Fixed — a capped list was reported as incomplete

The reader stops at the 256-entry cap, before the terminator, so the incomplete check always
fired first and `AC_BANLIST_CAPPED` could never be logged. The cap is now checked first.

## [2.8.0] - 2026-12-02

### Fixed — the failed-RCON Discord summary had stopped firing

2.7.20 gave the central ban poll the same task ID as the 60 s failed-RCON summary.
`plugin_cfg` removed the poll's ID before re-arming it, which deleted the summary task
every map, so "RCON Auth Failures" never posted after that build went live (the per-failure
`RCON AUTH FAIL` log lines were unaffected). The poll now has its own ID, and every task ID
sits in one block so the next one cannot reuse a number.

### Fixed — console shutdowns were never audited

The console hook skipped source 1 as "RCON", but source 1 is the engine's command buffer:
the host console, LinuxGSM's tmux input, `server_cmd`, exec'd configs and the command an
rcon runs all arrive there. So "Console Server Control" never fired, and a shutdown routed
through an rcon `alias` or `exec` (which the engine's rcon refusal does not cover) left no
line from this plugin. The rcon hook now marks the one command it is about to run and the
console hook skips only that one; every other source-1 `quit`/`exit`/`restart`/`_restart`
is logged and posted. Inside the nightly restart window (02:55-03:20 server local time) it is
logged but not posted, so the 03:00 LinuxGSM stop does not post an embed per instance. Our own
`.restart`/`.quit` are skipped once each and the marker is cleared after the call, so the
`.restart` debounce no longer lingers.

### Fixed — central ban list (2.7.20 follow-ups)

- **A revocation is persisted.** A revocation ran `removeid` with no `writeid`. If an
  earlier in-game ban had written the AC ban to `banned.cfg`, it came back at the next boot
  and nothing lifted it. The refresh now schedules the deferred `writeid` whenever it
  removes or restores anything.
- **The central list and in-game bans no longer overrule each other.** `.unban` of an id on
  the central list is refused (logged), since it would only hold on one instance until the
  next restart. In-game bans are now tracked, permanent ones included, so a central
  revocation of an id an admin also banned puts the admin's ban back instead of lifting it.
  Admin bans are re-applied at boot before the central list, so the central `banid` lands last,
  and an in-game ban of an id the central list already covers is recorded without replacing
  the central filter. An expired timed central entry no longer counts as listed.
- **A pending `writeid` survives a map change.** It is flagged and flushed in `plugin_cfg`
  if the changelevel cleared its task.
- **A newly listed player already on the server is dropped** (`AC_BANLIST_DROPPED`), on the
  refresh that adds them and on join (both `client_authorized` and `client_putinserver`),
  which also covers a player who stayed connected across a map change.
- **SteamIDs from the ban record file and the central list must have the strict
  `STEAM_X:Y:Z` shape** before they reach `server_cmd`; anything else counts as malformed.
  A missing or non-numeric epoch in the record file is malformed too, now that epoch 0
  means permanent.

### Changed

- **Every successful RCON command is logged by name and source IP** (`RCON: <name> from
  <ip>`), never with its arguments, compared case-insensitively. With `sv_rcon_condebug 0`
  on the fleet this is the only RCON record. The name ends at any byte the engine's
  tokenizer ends it at (tab and newline included), so a tab-separated password cannot ride
  in on it. An embed ("RCON Command") posts only for
  `banid`, `removeid`, `addip`, `removeip`, `changelevel`, `map`, `exec`, `alias`,
  `sv_password` and `rcon_password`. Arguments are shown only for the filter, map and
  `exec` commands and never when they mention a password.
- The RCON restart embed is titled "RCON restart attempt (refused by engine)": the engine
  refuses `restart`/`_restart` over rcon since 3.22.0.931.
- `.changemap` is open to every player, so the log, embed and chat say "Player" unless the
  caller holds an admin flag.
- `task_flush_unbans` reads with `while (fgets(...))` like the other readers, and keeps
  reading past the cap so a match further down still counts.
- README and CLAUDE.md no longer claim every action reaches Discord.

### Added

- **Optional kick/ban reason.** `.kick <reason>` / `.ban <reason>` carries the text to the
  log line, the embed and the drop message. Never required.
- **Live-match guard on `.restart` / `.quit`.** During a live match the first try is held
  and the admin must send `.restart confirm` / `.quit confirm` within 10 seconds. A confirmed
  one is marked as such in the log and embed.

### Upgrade notes

- The ban record file now also holds permanent in-game bans (`unban_epoch` 0) and its cap is
  256 lines. Rolling back to 2.7.20 is safe: that build reads an epoch-0 line as malformed
  and drops it at its boot rewrite, which loses only the marker (the ban itself is in
  `banned.cfg`).
- Permanent records never expire, so the file grows with every permanent ban. Past 256
  distinct ids the boot rewrite drops the extra records (logged); the bans themselves stay in
  `banned.cfg`, only their admin-ban marker is lost.
- Permanent in-game bans made before 2.8.0 have no record, so a central revocation of the
  same id would still lift them.

## [2.7.20] - 2026-08-09

### Added — apply the central KTP ban list distributed from the AC API

Game-layer SteamID bans have never had a central store. They lived only in each
instance's engine ban list, applied by an admin pasting `amx_addban` into 24
servers by hand — no fleet-wide answer to "who is banned", and no way to unban in
one action. The AC API now renders the full active list to
`<configsdir>/ktp_ac_bans.ini` and the file distributor pushes it; this applies it.

**Why a plugin rather than `banned.cfg`.** The engine OWNS `banned.cfg` via
`writeid`, so a distributed copy fights the engine's own rewrites. The failure
lands on UNBAN: an instance holding a stale in-memory entry re-persists it on the
next `writeid`, silently re-banning one person on one box. Only a game-side actor
can `removeid`, which is what makes a revocation actually propagate.

**Removes only what it applied.** `g_acApplied` is that record — an in-game admin
ban never enters it and is therefore never lifted by a list refresh.

**A partial file is not a shorter ban list.** The render carries a
`; END rows=N` terminator; if it is missing or disagrees with the parsed count,
the previous list is kept and the mismatch logged. Applying a fragment would
silently unban everyone past the truncation point — the one failure here that
looks exactly like success. An empty-but-*valid* list is deliberately distinct and
does unban everyone.

The list carries an absolute unban **epoch**, never minutes-remaining, and minutes
are computed at apply time: a stored duration expires differently on every
instance depending on when it last booted.

Applied on every map (`plugin_cfg` runs per map in extension mode) plus a 60s
poll, so a push lands within a minute. Unchanged generations short-circuit before
any reconcile work.

Logs `AC_BANLIST_APPLIED generation= active= added= removed= expired= malformed=`,
or `AC_BANLIST_INCOMPLETE` / `AC_BANLIST_CAPPED` when it declines to apply.

## [2.7.19] - 2026-08-09

### Changed — collapsed the redundant if/else in the four page-nav branches

Both paginated menus (`.kick`/`.ban` player list, `.changemap` map list) built
their "Next Page" and "Previous Page" rows from an `if`/`else` whose two arms
were the same `formatex` call with the same destination, the same length bound
and the same trailing text — differing only in the AMXX colour prefix
(selectable vs. greyed out). Four two-line branches became four one-line calls
that select the row text instead. **No behaviour change** — the emitted menu
strings are byte-identical.

### Fixed — KTPMatchHandler documented as optional; it is required

The Requirements list called KTPMatchHandler "(optional - for match-active
detection on .changemap)", while the Features list three lines earlier said
`.changemap` protection "requires KTPMatchHandler".

Required is correct. `ktp_is_match_active()` is declared as a plain `native` with
no `set_native_filter`, so AMXX resolves it at load: without KTPMatchHandler this
plugin **fails to load entirely** rather than degrading to "no match detection".
(KTPPracticeMode makes the same dependency genuinely optional by installing a
native filter — this plugin does not.) Documented as required, with a note to
order it after KTPMatchHandler in `plugins.ini`.

### Removed — stale tracked plugin binary the install docs pointed at

`KTPAdminAudit.amxx` sat in the repo root at **2.1.0**, last touched 2025-12-21,
while source is 2.7.18. Installation step 1 said "Copy `KTPAdminAudit.amxx` to
`addons/ktpamx/plugins/`" — so following the README verbatim deployed a
seven-month-old plugin to a production server.

Build output belongs in the gitignored `compiled/` dir (which `compile.sh`
already writes to); the root binary predated that convention. Removed, README
now directs you to build first and deploy `compiled/KTPAdminAudit.amxx`, and a
`/*.amxx` rule keeps a root binary from reappearing.

### Documentation

Every documented admin permission flag was re-verified against the flag actually
checked in its handler — `.kick`/`ktp_kick` ADMIN_KICK, `.ban`/`ktp_ban` ADMIN_BAN,
`.restart` and `.quit` ADMIN_RCON, `.changemap` unrestricted, immunity filtered in
the menu and re-checked at execute. **All correct, no flag was misstated.** The
gaps were coverage and build docs:

- **`.unban` / `/unban` / `ktp_unban` were missing from the Commands table.** They
  are registered and gated on ADMIN_BAN. The command was described in prose twice,
  but an admin scanning the table for "what can I run" would not find it. Added,
  and the `d` flag row now reads "Can ban and unban players".
- The Building section paired a `compile.bat` invocation with `compile.sh`'s
  staging path. `compile.bat` stages somewhere else — a path that does not exist.
  The section now gives the canonical WSL `compile.sh` command, which makes the
  staging sentence true as written; `compile.bat` carries an in-file deprecation
  banner.
- Discord Notification Format documented 2 of the 11 audit embed types the plugin
  emits. All eleven are now listed, and the two samples are labelled illustrative
  (real embeds carry the KTP emoji title and markdown body).

## [2.7.18] - 2026-07-18

### Changed
- Swapped the dead `<:ktp:…>` Discord emoji token for the current `<:KTP:1002382703020212245>` in all audit-embed titles (the old one renders as raw text since 2026-07-17). Cosmetic; part of the fleet-wide emoji sweep.

### Fixed
- **`.changemap` match-liveness TOCTOU (match-integrity)** — `ktp_is_match_active()` was checked exactly once, when the map menu opened in `cmd_changemap`. The menu uses `show_menu(..., -1, ...)` (unbounded timeout) and the changelevel then runs after a 5s countdown, so a match going live anywhere in that window would still be force-ended: KTPMatchHandler's own `RH_Host_Changelevel_f` hook ends a live match on *any* changelevel regardless of origin, so suppressing our own changelevel is the only thing that protects the match. Liveness is now re-checked at `execute_changemap()` (before the lock is taken and the countdown starts), on every `task_changelevel_countdown` tick (which covers the final tick immediately before the `changelevel` fire), and in the `task_changelevel_safety` fallback before its independent fire. If a match is live, the changemap aborts, broadcasts a chat notice, and clears the lock (`reset_changemap_lock`, which also removes both changelevel tasks) so future changemaps still work. The pre-existing kick/ban actor/target re-check pattern covered other races on this path but not this one.

## [2.7.17] - 2026-07-08

### Added
- **`.unban <steamid>` command** (`/unban`, `ktp_unban`; ADMIN_BAN) — closes the manual-removeid trap 2.7.16's persistence introduced: a bare `removeid` cleared the in-memory filter but left the timed-ban record on disk, so the next boot's re-apply silently re-banned the player. The command does all three halves atomically from the operator's view: `removeid` (in-memory, immediate), `writeid` (persists removal of permanent filters — deferred 0.1s via the same task the ban path uses), and removal of the SteamID's lines from `ktp_timed_bans.ini` (deferred 0.1s, same game-thread-I/O discipline as ban-record appends; pending removals survive a changelevel via the `plugin_cfg` flush; no-op unbans leave the file untouched). The SteamID is strictly shape-validated (`STEAM_X:Y:Z`) before it reaches `server_cmd` — the command buffer splits on `;`, so a loose check would let an ADMIN_BAN admin smuggle ADMIN_RCON-tier commands past the privilege gate and the audit trail. Chronology is order-independent: an unban drops same-SID pending ban appends, and a re-ban cancels a same-SID pending removal (the stale file line is then superseded by latest-wins dedup at boot). Audited (`UNBAN` log line + Discord embed).

## [2.7.16] - 2026-07-08

Fix wave from the 2026-07-06 Wave-2 full-surface assessment (AA-1/AA-2/AA-3/AA-4/AA-5 + the .928 RCON-audit consumer).

### Fixed
- **Stale `.changemap` lock survived map changes (AA-1, match-integrity)** — globals persist across map changes in extension mode, so a lock set in the last ~10s of a map carried a gametime timestamp from the *previous* map's clock onto the new one. Gametime restarts per map, so `lockAge` computed negative and the 15s timeout never fired — the stale lock could supersede ANY server changelevel (including KTPMatchHandler half transitions) for ~20 minutes of new-map gametime. All lock state (`g_changeMapInProgress`, `g_changeMapLockTime`, countdown, pending map/display name) now resets in `plugin_cfg` on every map, and the timeout check treats `lockAge < 0` as expired.
- **Acting admin's flags not re-checked at execute (AA-2)** — 2.7.15 closed the *target* immunity TOCTOU but not *actor* auth: an admin de-flagged (re-auth, live revoke) after opening the menu could still finish a queued kick/ban. `execute_kick`/`execute_ban` now re-check `ADMIN_KICK`/`ADMIN_BAN` at execute time and log the denial.
- **One-frame countdown-zero overwrite race (AA-3)** — the countdown cleared `g_changeMapInProgress` one frame before the queued `changelevel` flushed; a `.changemap` landing in that frame could start a second flow over the first. The lock is now held through the queued changelevel (the hook already passes our own same-map changelevel), cleared by `plugin_cfg` on the new map. A wedged lock self-heals via the existing 15s timeout, now also checked in `cmd_changemap`.
- **Kick-only drop reason claimed a ban duration (AA-5)** — the invalid-SteamID (kick-only) path handed the client a drop reason with a duration in it. A kick reason never mentions a duration now.
- **`_restart` console commands skipped by the audit hook** — `hook_ExecuteServerStringCmd` unconditionally skipped `_restart`, so an un-audited console `_restart` was invisible. Only the `_restart` issued by our own `.restart` command (already audited) is debounced; any other `_restart` is now logged and embedded like `quit`/`exit`/`restart`.
- **Menu state dangled on target disconnect** — an admin sitting in the ban duration menu kept `g_menuTarget`/`g_menuAction` pointing at a disconnected (recyclable) slot; the auth TOCTOU guard masked the worst outcome but the stale menu stayed alive. `client_disconnected` now cancels any admin mid-flow on that target (with a chat notice) and clears the departing player's `g_validPlayerCount`, which was never reset.
- **Countdown HUD/chat used the raw map filename** — announcements now use the display name from `ktp_maps.ini` (the Discord embed already did); logs keep the raw filename. *Note: the assessment wording said the countdown "Discord embed" used the raw name — in source the embed already used the display name; the raw-name surfaces were the HUD/chat announcements, fixed here.*

### Added
- **Timed-ban persistence (AA-4, full fix)** — the engine's `SV_WriteId_f` writes only permanent filters (`banTime == 0`), so a "1 Week" ban really lasted until the next 03:00 nightly restart while the audit log and Discord embed claimed the full duration. Every timed ban now appends a record to `<configsdir>/ktp_timed_bans.ini` (`steamid|unban_epoch|admin_steamid|target_name|admin_name`); at boot (`plugin_cfg`, latched to once per process) the file is read, expired entries are dropped and logged (`TIMED_BAN_EXPIRED`), duplicates dedup latest-wins, malformed lines are skipped with their content logged, and each live entry is re-applied via `banid <remaining_minutes> <steamid>` (`TIMED_BAN_REAPPLY sid=... remaining_min=...`, remaining recomputed from the stored epoch, rounded up). No `writeid` — re-application every boot carries it. To fully lift a timed ban early, `removeid` alone is not enough: also delete its line from `ktp_timed_bans.ini`.
- **Failed-RCON audit with batching (.928 consumer)** — `hook_SV_Rcon` previously discarded `is_valid == false` audits (which fire on ReHLDS .928+; inert on .927). Each failure is now logged locally (`RCON AUTH FAIL`, passwords already stripped engine-side), and accumulated per source IP (count, first/last timestamp, last command name, 16-IP table with overflow counter). A repeating 60s task flushes ONE summary embed per window, and only when the window saw failures — the Discord relay has no queue and failure storms can hit 60/min, past Discord limits. `is_valid == true` handling unchanged.

### Removed
- **Stale repo-local `amxxpc32.so`** — a glibc-2.38 build that shadowed the fleet compiler when compiling from the repo cwd. Both `compile.sh` and `compile.bat` copy the compiler from the KTPAMXX build tree, so nothing referenced it.

## [2.7.15] - 2026-07-06

Fix wave from the 2026-07-05 full-stack review (Part 2 P2 items).

### Fixed
- **Ban-flow immunity TOCTOU** — immunity was checked when the admin selected the player (menu filter + double-check), but never re-checked after the duration menu. Flags granted in that window (target re-auths as admin, live flag grant) could still get an immune player banned. `execute_ban` now re-checks `ADMIN_IMMUNITY` right next to the existing SteamID TOCTOU guard, covering the whole select→duration→execute chain.
- **"1 Week" ban logged and announced as "7 days"** — the duration string builder had no weeks tier, so the 10080-minute option's log line, Discord embed, chat announcement, and drop reason all disagreed with the menu label. Added a weeks tier (`1 week`).
- **`get_players "c"` comment** claimed the flag means "connected" — it means *skip bots*. HLTV proxies still pass and are intentionally NOT filtered: they've been kickable from the menu by design since v2.3.0 (stuck-proxy recovery).

## [2.7.14] - 2026-06-12

### Fixed
- **`.changemap` countdown wedged the next map's AMXX task scheduler** (PR #1, contributed by Cadaver / JimmyLockhart65616). `server_exec()` in `task_changelevel_countdown()` and `task_changelevel_safety()` ran the changelevel synchronously inside the AMXX task callback, which left every `set_task()` in the destination map's `plugin_cfg` registered (`task_exists() == 1`) but never dispatched — silently killing repeating tasks in other plugins. The visible casualty was **KTPHudObserver** (HUD timer + capture-zone polling dead for the whole map, only after an admin `.changemap`). Removed both `server_exec()` calls; the queued `changelevel` flushes on the next engine frame (same pattern KTPMatchHandler uses). The v2.7.6 `server_exec()` was only needed for the old hook-supercede routing that v2.7.7 removed, so its rationale no longer applies. Reproduced + A/B-verified on the local KTP stack (`dod_anzio → dod_flash`): with `server_exec()` the new map's HudObserver tasks got 0 dispatches; without it, ~300.
- **Header/define version mismatch** — the file header and `VERSION:` comment said `2.7.12` while `PLUGIN_VERSION` was `2.7.13`. Reconciled all three to `2.7.14`.

## [2.7.13] - 2026-04-25

### Added
- **Adopted `ktp_version_reporter` shared include** — plugin now registers with the fleet-wide `amx_ktp_versions` rcon command (ADMIN_RCON). Output reports name, version, build SHA, and build time alongside other KTP plugins. See KTPMatchHandler 0.10.116 for the canary release introducing the include.
- **`compile.sh` build-info generation** — git short SHA + UTC build time written to `build_info.inc` and baked into the .amxx so the rcon command can report what's actually deployed.

### Changed
- **Standardized version constants** — `PLUGIN`/`VERSION`/`AUTHOR` `#define`s renamed to `PLUGIN_NAME`/`PLUGIN_VERSION`/`PLUGIN_AUTHOR` (matching every other KTP plugin's convention). All call sites updated (`register_plugin`, init log, version client_print). No behavioral change.

### Fixed
- **`compile.sh` temp-dir nesting bug** — `cp -r src dst` accumulates nested `include/` dirs on re-runs. Added `rm -rf "$TEMP_BUILD"` before `mkdir`. Discovered while wiring `ktp_version_reporter`.

## [2.7.12] - 2026-03-24

### Fixed
- **Ban duration menu shows wrong name if target disconnected** — `show_duration_menu` read the target player's name without checking if they were still connected. If the target disconnected between player selection and duration menu display, the name shown was from whoever now occupied that slot. Added `is_user_connected` guard.
- **`task_flush_banlist` could accumulate on rapid sequential bans** — Used no task ID, so two rapid bans queued two separate `writeid` tasks. Added `TASK_FLUSH_BANLIST` constant with `remove_task` before `set_task` to collapse into a single deferred write.
- **Changelevel hook blocked match-end changelevel during countdown** — `hook_Host_Changelevel_f` returned `HC_SUPERCEDE` for ANY changelevel while the countdown lock was held, including match-end changelevel from KTPMatchHandler. Now allows changelevel if the requested map matches `g_pendingChangeMap`.
- **`get_user_authid` hardcoded buffer length** — Passed `34` instead of `charsmax(g_menuTargetAuth[])`. Numerically identical but inconsistent with the rest of the file. Normalized.

---

## [2.7.11] - 2026-03-13

### Fixed
- **Slot recycling TOCTOU on kick/ban** — Between menu selection and action execution, a player slot could be recycled to a different player. Now stores target's SteamID at selection time (`g_menuTargetAuth`) and validates it matches before executing kick or ban. Prevents wrong-player actions.
- **`banid` not flushed before player drop** — `server_cmd("banid ...")` queued the command but `ktp_drop_client` fired before the buffer was flushed. Added `server_exec()` immediately after `banid` so the ban is in memory before the player is dropped. Deferred `writeid` still handles disk flush.
- **`STEAM_ID_PENDING`/LAN/BOT bans silently fail** — Pre-auth or LAN players have non-persistent SteamIDs that `banid` can't use. Now warns the admin and falls back to kick-only with a log entry.
- **Empty player list infinite menu redisplay** — If all players disconnect while admin has the menu open, navigation keys caused an infinite redisplay loop. Added early-out guard when `g_validPlayerCount` is zero.
- **INI `name` key prefix match** — `contain(line, "name") == 0` matched any key starting with "name" (e.g., `nameserver=...`). Now splits on `=` first and compares the extracted key, consistent with `ktp_discord.inc`.
- **Dead `case 1` in `hook_ExecuteServerStringCmd`** — Unreachable branch (RCON source filtered by early return). Removed and added comment explaining why.
- **Header version mismatch** — Comment block said v2.7.9, `#define VERSION` was 2.7.10. Synchronized to 2.7.11.

---

## [2.7.10] - 2026-03-13

### Changed
- **Deferred ban file flush** — `writeid` + `server_exec()` moved from `execute_ban()` to a 0.1s deferred task (`task_flush_banlist`). The `banid` command adds the SteamID to the in-memory ban list immediately; the disk flush can happen asynchronously. Removes 5-10ms of synchronous disk I/O from the menu handler frame.

---

## [2.7.9] - 2026-03-13

### Fixed
- **Version message task used raw player ID as task ID** — Could collide if an admin reconnects within 5 seconds. Now uses `id + TASK_VERSION_BASE` offset and extracts player ID from task ID in the callback. Task is also removed on `client_disconnected`.
- **`banid`/`writeid` not flushed with `server_exec()`** — Ban commands were queued but not guaranteed to flush before `ktp_drop_client` fired. If the server crashed in the same frame, the ban record could be lost. Added `server_exec()` after `writeid`.
- **`fn_execute_restart`/`fn_execute_quit` used implicit task ID 0** — Could silently collide with other default-ID tasks. Now use dedicated `TASK_RESTART` (54323) and `TASK_QUIT` (54324) constants. Also added `server_exec()` after both commands for consistency.

### Changed
- Changemap task IDs from mutable globals (`g_changeMapTaskId`/`g_changeMapSafetyTaskId`) to `#define` constants (`TASK_CHANGELEVEL`/`TASK_CHANGELEVEL_SAFETY`).
- `containi` → `contain` in INI map parser for consistency with rest of codebase.
- Added source constant documentation comment on `hook_ExecuteServerStringCmd` (0=Console, 1=RCON, 2=Redirect).

---

## [2.7.8] - 2026-03-11

### Fixed
- **Changelevel countdown safety fallback** — Added single-fire `task_changelevel_safety()` at countdown+5s as fallback for when the repeating countdown task fails to register (~10% failure rate from hookchain context). If the normal countdown completes, the safety task is a no-op.
- **`copy()` buffer overflow in INI map parser** — `load_map_list()` did not clamp the copy length to `charsmax(currentMap)`. A map name longer than 31 chars in `ktp_maps.ini` could overflow the `currentMap[32]` buffer.
- **`build_player_list` missing bounds check** — No guard against writing past `g_validPlayers[admin_id][32]` inner dimension. Added `sizeof` bounds check before insertion.
- **Safety fallback did not clear `g_changeMapCountdown`** — `task_changelevel_safety()` reset `g_changeMapInProgress` but left the countdown variable at a stale value.
- **`compile.sh` dead error block** — `set -e` caused the script to exit before the manual `$? -ne 0` check could run. Removed `set -e` so the error message is actually reachable.

## [2.7.7] - 2026-03-08

### Fixed
- **Intermittent changemap countdown failure** (~10% failure rate) - `.changemap` countdown started but never completed. `execute_changemap()` used a roundabout path: `server_cmd("changelevel")` → hook intercepts → `HC_SUPERCEDE` → `start_changelevel_countdown()`. Calling `set_task()` from inside the hookchain handler intermittently failed to register the task. Now calls `start_changelevel_countdown()` directly — no hook interaction needed.
  - Reported on Denver 1, March 8 2026 — analysis found 4 failures across ATL2, DEN1, NY1 in March

### Removed
- **`g_changeLevelPending` flag** - No longer needed without hook-based routing for `.changemap`

## [2.7.6] - 2026-03-04

### Fixed
- **Changemap countdown never executed changelevel** - `task_changelevel_countdown()` called `server_cmd("changelevel")` without `server_exec()`, so the command sat in the buffer and was never processed. The initial call in `execute_changemap()` worked because it used both `server_cmd()` + `server_exec()`. Added `server_exec()` after the countdown's `server_cmd` call.
  - Reported on Chicago 2 (27016), March 3 2026 — admin attempted `.changemap dod_anjou_a4` three consecutive times, each time the countdown started but the map never changed, requiring `.quit` to restart

### Added
- **Debug logging at countdown completion** - Logs confirmation when countdown reaches zero and changelevel is executed, for future troubleshooting

## [2.7.5] - 2026-02-25

### Fixed
- **Changemap race condition** - Two players could open `.changemap` menu simultaneously and both complete a selection. The second selection overwrote the first's pending map and restarted the countdown, sending duplicate Discord audit messages. Added `g_changeMapInProgress` check in `execute_changemap()` (was only checked in `cmd_changemap()` when opening the menu).
- **Menu buffer truncation** - Player and map selection menus used 512-byte buffers that could overflow with long map/player names (up to ~675 bytes with max-length names), silently cutting off navigation controls (Next/Prev/Cancel). Increased to 1024 bytes.

## [2.7.4] - 2026-02-19

### Fixed
- **Changelevel lock could get permanently stuck** - `g_changeMapInProgress` lock could remain set if the countdown task failed to fire (e.g., plugin reload mid-countdown), blocking ALL future changelevel attempts including mapcycle rotation and manual console commands
  - Caused 160ms phys spikes on NY 27015 for 3+ hours (2026-02-19) — engine repeatedly attempting blocked changelevel in physics loop

### Added
- **15-second safety timeout on changelevel lock** - Auto-resets if expired, with log warning
- **Lock age shown in block log** - Blocked changelevel messages now include time since lock was set

## [2.7.3] - 2026-01-23

### Fixed
- **Changemap countdown completion blocked itself** - After 5-second countdown, the changelevel command was blocked by its own race condition protection (`g_changeMapInProgress` still true)
  - Fix: Reset `g_changeMapInProgress = false` before executing the final changelevel command

## [2.7.2] - 2026-01-20

### Fixed
- **Concurrent changemap crash** - Server crash when two players use `.changemap` simultaneously
  - Reported on Atlanta 2, January 18 2026

### Added
- **g_changeMapInProgress lock** - Prevents race condition from concurrent `.changemap` requests
- **Changelevel blocking during countdown** - Other changelevel attempts blocked while changemap in progress

### Technical
- Added check in `cmd_changemap` to reject if changemap already in progress
- Added check in `hook_Host_Changelevel_f` to block other changelevel sources during countdown

## [2.7.1] - 2026-01-11

### Added
- **RCON quit/exit commands now BLOCKED** - Returns HC_SUPERCEDE to prevent anonymous server shutdowns
- **Discord alert when RCON quit/exit is blocked** - Shows source IP for accountability

### Changed
- **Discord embed titles now include `:ktp:` emoji** - Consistent branding across all Discord notifications
  - Admin KICK, Admin BAN, RCON Quit BLOCKED, RCON Server Control
  - Console Server Control, Admin Server Restart, Admin Server Shutdown, Admin Map Change

### Security
- RCON quit/exit blocked - use `.quit` in-game for audited server shutdown

## [2.6.0] - 2026-01-01

### Added
- **Changelevel Hook with Countdown** - `RH_Host_Changelevel_f` hook for `.changemap` (KTP-ReHLDS)
- **5-second countdown before map change** - HUD display and chat announcements
- **Chat countdown announcements** - Last 3 seconds shown in chat

### Changed
- `.changemap` now supersedes engine changelevel to show countdown

### Technical
- Uses `Host_Changelevel_f` hook (console changelevel command)

## [2.5.1] - 2025-12-31

### Added
- **Match active check** - Uses `ktp_is_match_active()` native from KTPMatchHandler

### Changed
- `.changemap` blocked during active matches (live, pending, prestart)

## [2.5.0] - 2025-12-31

### Changed
- **Changemap for all players** - `.changemap` now available to ALL players (no admin flag required)
- **Consolidated version announcement** - Single message on admin join

## [2.4.0] - 2025-12-29

### Added
- **Map Change Command** - `.changemap` / `/changemap` menu-based map selection
  - Maps loaded from `ktp_maps.ini` (shared with KTPMatchHandler)
  - Shows display name with actual map filename in parentheses
  - Requires ADMIN_MAP flag ("f")
  - Discord audit logging with from/to map names
- `ktp_changemap` console command for map menu access

### Notes
- ADMIN_MAP is flag "f" (not "g" as sometimes documented)

## [2.3.1] - 2025-12-29

### Fixed
- Skip logging `_restart` in ExecuteServerStringCmd hook (already logged by admin command)
- Skip RCON source in ExecuteServerStringCmd hook (already caught by RH_SV_Rcon)

## [2.3.0] - 2025-12-29

### Added
- **Console Command Audit** - RH_ExecuteServerStringCmd hook to audit ALL console commands
  - Catches quit/restart commands from LinuxGSM (via tmux), not just RCON
  - Logs source type (Console, RCON, Redirect) to Discord
- **Admin Server Control Commands** - `.restart` and `.quit` say commands
  - Requires ADMIN_RCON flag ("l")
  - Full Discord audit logging with admin name and SteamID
  - 1-second delay for Discord message before execution
- **HLTV Kick Support** - HLTV proxies now appear in `.kick` player menu
  - Changed get_players filter from "ch" to "c" to include HLTV

### Requirements
- KTP-ReHLDS with RH_ExecuteServerStringCmd hook support
- KTP-ReAPI v5.29.0.361-ktp+ with ExecuteServerStringCmd hookchain

## [2.2.0] - 2025-12-23

### Added
- **RCON Audit Logging** - Server control commands logged via RH_SV_Rcon hook
  - Logs `quit`, `exit`, `restart`, `_restart` RCON commands
  - Discord notifications to all audit channels
  - Shows command and source IP for accountability

### Requirements
- KTP-ReHLDS with SV_Rcon hook support
- KTP-ReAPI v5.29.0.361-ktp+ with RH_SV_Rcon hookchain

## [2.1.0] - 2025-12-21

### Changed
- **ktp_drop_client native** - Uses new KTPAMXX native instead of `server_cmd("kick")`
  - Calls ReHLDS `DropClient` API directly
  - Bypasses blocked kick console command in KTP ReHLDS
  - Requires KTP AMX 2.5+ with ReHLDS API integration

### Fixed
- Kick execution now works with KTP ReHLDS where kick command is blocked at engine level

### Build
- Updated compile.bat to use WSL with KTPAMXX Linux compiler
- Automatic staging to server plugins directory

## [2.0.0] - 2025-12-20

### Added
- **Menu-based kick/ban** - Interactive player selection menus
- **Ban duration selection** - 1 hour, 1 day, 1 week, or permanent
- **Admin flag permissions** - ADMIN_KICK (c) for kick, ADMIN_BAN (d) for ban
- **Immunity protection** - Players with ADMIN_IMMUNITY (a) cannot be kicked/banned
- `.kick` and `/kick` commands for kick menu
- `.ban` and `/ban` commands for ban menu

### Changed
- Complete rewrite from RCON interception to menu-based system
- Admins must be **connected to server** to use kick/ban
- All actions require appropriate admin flags in users.ini

### Removed
- RCON kick command interception (no longer needed)
- Console-based kick command hook

### Security
- Prevents remote/untraceable kicks via HLSW or RCON
- Full audit trail: admin name, SteamID, IP, target details, action

## [1.3.0] - 2025-12-20

### Changed
- Now uses `ktp_discord.inc` for shared Discord configuration loading
- Unified Discord integration with other KTP plugins

## [1.2.0] - 2025-12-03

### Fixed
- Changed from `register_srvcmd` to `register_concmd` for kick command interception
  - `register_srvcmd` cannot hook built-in engine commands like `kick`
  - Now properly intercepts kick commands before engine processes them
- Use `get_configsdir()` for dynamic config path resolution

### Improved
- Now works properly with both KTP AMX and standard AMX Mod X
- Documentation updated to reflect dynamic path handling

## [1.1.0] - 2025-11-24

### Added
- Multi-channel support - sends to ALL configured audit channels
- Per-match-type audit channels (competitive, 12man, scrim)

### Changed
- Now collects any key containing `discord_channel_id_audit` or `discord_channel_id_admin`

### Improved
- Better configuration flexibility with up to 10 audit channels
- Detailed logging shows which channels received notifications

## [1.0.0] - 2025-11-24

### Added
- Initial release
- RCON kick detection and logging
- Discord notification with admin and target details
- SteamID, name, and IP logging for accountability
- Separate admin audit Discord channel support
- AMX log integration
- cURL-based Discord webhook support
