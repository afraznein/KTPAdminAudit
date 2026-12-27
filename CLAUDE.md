# KTPAdminAudit - Claude Code Context

**REQUIRED: Before writing or modifying any code in this repo, invoke the `plugin-dev` skill** (`.claude/skills/plugin-dev/SKILL.md`). It carries the menu/async TOCTOU rules and deploy workflow; do not edit the .sma without it loaded.

**A design that ships as a document is NOT done** — every proposal in a docs-only PR becomes a
tracked board item in the same act (operator ruling 2026-09-14). See `DESIGN_DOCS_ARE_NOT_DONE.md`.

## Compile Command
To compile this plugin, use:
```bash
wsl bash -c "cd '/mnt/n/Nein_/KTP Git Projects/KTPAdminAudit' && bash compile.sh"
```

This will:
1. Compile `KTPAdminAudit.sma` using KTPAMXX compiler
2. Output to `compiled/KTPAdminAudit.amxx`
3. Auto-stage to `N:\Nein_\KTP Git Projects\KTP DoD Server\serverfiles\dod\addons\ktpamx\plugins\`

## Project Structure
- `KTPAdminAudit.sma` - Main plugin source
- `compile.sh` - WSL compile script
- `compiled/` - Compiled .amxx output
- `tests/` - pytest checks of the audit hooks, run by `hook-tests.yml` (`_pawn_sim.py` simulates the Pawn paths under test), and of `compile.sh`

## Purpose
Menu-based admin system with comprehensive audit logging:
- `.kick` / `.ban` - Player management with immunity support
- `.changemap` - Map selection from ktp_maps.ini (5-second countdown)
- `.restart` / `.quit` - Server control commands (confirm required during a live match)
- RCON and console shutdown audit
- Ban enforcement at join: the engine refuses `banid`, so admin bans (`ktp_timed_bans.ini`) and the central KTP ban list (`ktp_ac_bans.ini`) are both enforced by this plugin

Admin actions are logged to the console log and posted to the Discord audit channels.
Not everything posts: RCON commands outside a short list, console shutdowns inside the
nightly restart window, and accepted central ban list changes are console-log only (README §
Discord Notification Format). A central list this server refuses (incomplete or capped)
posts one embed per distinct refused file.

## Dependencies
- **KTP-ReHLDS 3.20+** - For `RH_SV_Rcon` and `RH_Host_Changelevel_f` hooks
- **KTP-ReAPI 5.29.0.362-ktp+** - Hook exposure to AMXX
- **KTPAMXX 2.6+** - For `ktp_drop_client` native
- **KTPMatchHandler** - For `ktp_is_match_active()` native (blocks .changemap during matches)

## Admin Flags
- `c` - ADMIN_KICK - kick players
- `d` - ADMIN_BAN - ban players
- `l` - ADMIN_RCON - restart/quit server
- `a` - ADMIN_IMMUNITY - protected from kick/ban

Note: `.changemap` is available to ALL players (no admin flag required) but blocked during active matches.

## Server Deployment

A new build is staged as `KTPAdminAudit.amxx.new` in each instance's plugins dir
(`~/dod-{port}/serverfiles/dod/addons/ktpamx/plugins/`) and swaps in at the 03:00 ET nightly
restart — the only activation path; extension mode never reloads plugins on map change. Stage a
wave with `KTPInfrastructure/scripts/stage-wave.py`, never by writing `KTPAdminAudit.amxx`
directly. The live build's md5 is recorded outside this repo (the root `fleet-versions` skill), not here.

## Related Projects
- `N:\Nein_\KTP Git Projects\KTPAMXX` - Custom AMX Mod X fork (compiler source)
- `N:\Nein_\KTP Git Projects\KTPMatchHandler` - Shares ktp_maps.ini for map list
- `N:\Nein_\KTP Git Projects\KTP DoD Server` - Test server with staged plugins

## Key Files to Update on Version Bump
1. `KTPAdminAudit.sma` - `#define PLUGIN_VERSION`, the header comment, and the in-file CHANGELOG
2. `CHANGELOG.md` - Add new version section
3. `README.md` - Update version in header
