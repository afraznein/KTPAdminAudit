# KTP Admin Audit Plugin

**Version:** 2.11.3
**Author:** Nein_
**Date:** December 2026

## Overview

KTP Admin Audit provides secure, menu-based admin commands (kick, ban, changemap) with Discord audit logging. Unlike RCON-based commands, this plugin requires admins to be **connected to the server** and logs its actions for accountability. What goes to Discord and what stays in the console log only is spelled out under **Discord Notification Format** below.

Designed to work with KTP ReHLDS where kick/ban console commands are blocked at the engine level, ensuring all player removals go through this audited system.

## Features

- **Menu-Based Kick/Ban** - Interactive player selection menus with pagination
- **Menu-Based Map Change** - Map selection from `ktp_maps.ini` with 5-second countdown
- **RCON Quit/Exit Audit** - The engine refuses quit/exit over RCON (KTP-ReHLDS 3.22.0.931+); the plugin records each attempt so `.quit` in-game stays the accountable path
- **Admin Flag Permissions** - Requires ADMIN_KICK (c) or ADMIN_BAN (d) flags
- **Immunity Protection** - Players with ADMIN_IMMUNITY (a) cannot be kicked/banned
- **Ban Duration Selection** - 1 hour, 1 day, 1 week, or permanent
- **Optional Reason** - `.kick <reason>` / `.ban <reason>` carries the text to the log, the embed and the drop message (v2.8.0+)
- **Admin Bans Enforced at Join** - KTP-ReHLDS refuses `banid`, so the plugin enforces every `.ban` itself: the player is dropped at connect until the ban expires or is lifted with `.unban <steamid>`; bans survive restarts via `ktp_timed_bans.ini` (v2.10.0+; before that an in-game ban was only a kick)
- **Central Ban List** - Enforces `ktp_ac_bans.ini` from the AC API at join (v2.7.20+); drops a listed player who is already connected and refuses an in-game `.unban` of a central ban (v2.8.0+). Admin bans are a separate table, so a central entry expiring or being revoked never lifts one (v2.10.0+). Accepted changes are console log only (the AC API audits them); a list this server refuses as incomplete or capped posts one embed (v2.9.0+). A row whose expiry is empty or not all digits is malformed, not a permanent ban, so the list holding it is refused (v2.11.0+)
- **Discord Audit Logging** - Real-time notifications to all configured audit channels
- **RCON Audit Logging** - Every successful RCON command is logged by **name** with its source IP, never its arguments (v2.8.0+). The name ends where the engine's tokenizer ends it: at whitespace, a quote, or any of `{ } ( ) ' , :` (v2.10.1+). With `sv_rcon_condebug 0` this is the only RCON record. A short list (ban/IP filters, map changes, `exec`, `alias`, password changes, quit/restart attempts) also posts an embed. Failed RCON auth attempts are batched into per-minute Discord summaries (ReHLDS .928+; working again from v2.8.0, a task-ID clash had stopped them)
- **Console Shutdown Audit** - `quit`/`exit`/`restart`/`_restart` from the command buffer (host console, LinuxGSM's tmux input, `server_cmd`, exec'd configs) is logged and posted, except inside the nightly restart window (02:55-03:20 server local time), where it is logged only (v2.8.0+)
- **Admin Server Commands** - `.restart` / `.quit` with ADMIN_RCON flag (v2.3.0+); during a live match they need `.restart confirm` / `.quit confirm` within 10 seconds (v2.8.0+)
- **Match Protection** - `.changemap` blocked during active matches (requires KTPMatchHandler) and for a banned id (v2.11.2+)
- **HLTV Kick Support** - HLTV proxies appear in kick menu (v2.3.0+)
- **Changelevel Countdown** - 5-second HUD countdown before map changes (v2.6.0+)
- **ReHLDS Integration** - Uses `ktp_drop_client` native to bypass blocked kick command
- **Full Accountability** - Logs admin name, SteamID, IP, target details
- **Admin Version Display** - Shows plugin version to admins with KICK/BAN flags on connect

## Requirements

- **KTP AMX 2.6+** (for ktp_discord.inc curl module and ktp_drop_client native)
- **KTP ReHLDS 3.20+** (for RH_SV_Rcon and RH_Host_Changelevel_f hooks)
- **KTP ReAPI 5.29+** (for hookchain registration)
- **KTPMatchHandler** (**required**) — supplies the `ktp_is_match_active()`
  native used for match-active detection on `.changemap`. This plugin declares
  it without a native filter, so AMXX resolves it at load: if KTPMatchHandler
  is absent or loads later, **KTPAdminAudit fails to load entirely** — it does
  not degrade to "no match detection". Order it after KTPMatchHandler in
  `plugins.ini`.
- **ktp_discord.inc** (shared Discord integration)

## Installation

1. Build the plugin — `bash compile.sh` — then copy `compiled/KTPAdminAudit.amxx`
   to `addons/ktpamx/plugins/`. The repo ships no prebuilt `.amxx`; build output is
   gitignored so a stale binary can't be mistaken for the current one.
2. Add to `plugins.ini`:
   ```
   KTPAdminAudit.amxx
   ```
3. Configure Discord in `<configsdir>/discord.ini`
4. Configure admin users in `<configsdir>/users.ini`
5. Restart server

## Commands

| Command | Permission | Description |
|---------|------------|-------------|
| `.kick [reason]` or `/kick` | ADMIN_KICK (c) | Open kick menu; the optional reason is logged, posted and shown to the player |
| `.ban [reason]` or `/ban` | ADMIN_BAN (d) | Open ban menu; optional reason as for kick |
| `.unban <steamid>` or `/unban` | ADMIN_BAN (d) | Lift an admin ban on this server: clears it from the ban table and `ktp_timed_bans.ini`. Refused for an id on the central KTP ban list |
| `.changemap` or `/changemap` | All players | Open map selection menu (blocked during matches and for banned ids) |
| `.restart` or `/restart` | ADMIN_RCON (l) | Restart server (during a live match: `.restart confirm` within 10 s) |
| `.quit` or `/quit` | ADMIN_RCON (l) | Shutdown server (during a live match: `.quit confirm` within 10 s) |
| `ktp_kick` | ADMIN_KICK (c) | Console command for kick menu |
| `ktp_ban` | ADMIN_BAN (d) | Console command for ban menu |
| `ktp_unban` | ADMIN_BAN (d) | Console command for unban |
| `ktp_changemap` | All players | Console command for map menu |

**Note:** All chat commands also work via team chat (`say_team`).

## Admin Flags

| Flag | Name | Description |
|------|------|-------------|
| `a` | ADMIN_IMMUNITY | Protected from kick/ban |
| `c` | ADMIN_KICK | Can kick players |
| `d` | ADMIN_BAN | Can ban and unban players |
| `l` | ADMIN_RCON | Can use .restart / .quit commands |

### Example users.ini

```ini
; Full admin with kick, ban, restart/quit
"STEAM_0:1:12345678" "" "cdl" "ce"

; Kick-only admin
"STEAM_0:1:87654321" "" "c" "ce"

; Admin with immunity (cannot be kicked/banned by others)
"STEAM_0:0:11111111" "" "acdl" "ce"
```

**Connection Flags:**
- `c` = Steam ID authentication
- `e` = No password required

## Configuration

### Map List (`ktp_maps.ini`)

Maps available in `.changemap` menu are loaded from `<configsdir>/ktp_maps.ini`. This file is shared with KTPMatchHandler.

```ini
[dod_anzio]
name = Anzio

[dod_avalanche]
name = Avalanche

[dod_charlie]
name = Charlie
```

Only maps that exist on the server (verified via `maps/<mapname>.bsp`) are shown in the menu.

**Limits:** Maximum 64 maps can be loaded from ktp_maps.ini.

### Admin Bans (`ktp_timed_bans.ini`)

KTP-ReHLDS refuses the `banid` and `removeid` console commands (since 3.19.0.895), so the engine holds no bans. `writeid` still runs, but with nothing in memory it only rewrote an empty `banned.cfg`, and any `banid` lines in that file are refused at boot. From v2.10.0 the plugin enforces admin bans itself, the same way it enforces the central list:

- Every in-game ban is recorded in memory and appended to `<configsdir>/ktp_timed_bans.ini`:
  ```
  steamid|unban_epoch|admin_steamid|target_name|admin_name
  ```
  `unban_epoch` is a Unix timestamp (`get_systime()` + duration), or 0 for a permanent ban. The names are informational only.
- At `client_authorized` and again at `client_putinserver`, a player whose SteamID has a permanent or unexpired ban is dropped half a second later with `Banned by admin (permanent)` or `Banned by admin (<time> left)`, logged as `ADMIN_BAN_DROPPED`. A timed ban stops matching the moment it expires; no restart is needed.
- At boot the plugin reads the file once, **drops expired entries** (rewriting the file without them, logged as `TIMED_BAN_EXPIRED`; a file holding more than 1024 live bans is left untouched and the extra bans are logged as not enforced), dedups duplicate SteamIDs (latest line wins), skips malformed lines (content logged), and loads the rest (`ADMIN_BAN_LOADED sid=... remaining_min=...` per timed ban). The table lives in plugin globals, which persist across map changes.
- **To lift a ban early: `.unban <steamid>`** removes it from the table at once and from the file on the next frame.
- Bans are per server: the file is per instance and nothing distributes it. For a fleet-wide ban use the central list (AC admin tools).
- Only a `STEAM_X:Y:Z` id can be banned. A pending, LAN or bot id is kicked instead, and so is any target when the table already holds 1024 live bans; both post an "Admin KICK (...)" embed saying the ban is not enforced.
- The file is created on the first ban; a missing file is normal.

### Failed-RCON Audit Batching (ReHLDS .928+)

On engines where `SV_Rcon` fires for **failed** auth attempts too (KTP-ReHLDS 3.22.0.928+), the plugin consumes them:

- Every failure is logged locally immediately: `RCON AUTH FAIL from <ip:port> (cmd: '<name>')`. Passwords are stripped engine-side before the hook fires.
- Discord sees **one summary embed per 60-second window**, and only when the window saw failures — per source IP: attempt count, first/last timestamp, last command name (up to 16 IPs per window, extra attempts counted in an overflow line). The relay has no queue, and brute-force storms can exceed Discord rate limits — never one embed per failure.
- On .927 engines the failure path never fires; the code is inert.

### Discord Configuration (`discord.ini`)

```ini
discord_relay_url=https://your-relay-endpoint.com/webhook
discord_channel_id=1234567890123456789
discord_auth_secret=your_secret_key_here

# Audit channels (notifications sent to ALL matching channels)
discord_channel_id_audit=1111111111111111111
discord_channel_id_admin=2222222222222222222
```

## How It Works

1. Admin types `.kick` or `.ban` in chat
2. Plugin verifies admin has required flag
3. Player selection menu is displayed
4. Admin selects target player
5. For bans, duration selection menu appears
6. Action is logged to server and Discord
7. `ktp_drop_client` native kicks the player via ReHLDS API
8. For bans, the join check drops the player again on every reconnect until the ban expires or is lifted

### Why ktp_drop_client?

KTP ReHLDS blocks the `kick` console command to prevent remote/untraceable kicks via HLSW or RCON. The `ktp_drop_client` native calls ReHLDS's `DropClient` API directly, bypassing the blocked command while still going through the audited plugin.

## Discord Notification Format

Audit alerts are Discord embeds: the title carries the KTP emoji and the description
uses markdown. Player and admin names are markdown-escaped (v2.11.3+). The two samples below
are illustrative, not literal.

**Kick:**
```
Admin KICK
Admin: PlayerName (STEAM_0:1:12345678)
Target: TargetName (STEAM_0:1:87654321)
```

**Ban:**
```
Admin BAN
Admin: PlayerName (STEAM_0:1:12345678)
Target: TargetName (STEAM_0:1:87654321)
Duration: 1 day
```

Audit embed types: Admin KICK, Admin KICK (invalid SteamID), Admin KICK (admin ban table full), Admin BAN, Admin UNBAN,
Admin Map Change / Player Map Change (by whether the caller holds an admin flag), Admin
Server Restart, Admin Server Shutdown, Console Server Control, RCON Command, RCON ban command
attempt (refused by engine) (v2.10.1+: `banid`, `removeid`, `addip`, `removeip`, which the engine
refuses), RCON restart attempt (refused by engine), RCON Quit BLOCKED, RCON Auth Failures, and Central Ban List
REFUSED (v2.9.0+: this server kept its previous list because the new one was incomplete or
over the entry cap, 1024 from v2.11.0 and 256 before; one embed per distinct refused file, not
one per poll, and from v2.11.0 one log line too), and Central Ban List MISSING (v2.11.0+: the
list file disappeared after this process had applied one; posted once until the file returns,
and the previous list is kept until it does or the server restarts).

**Console log only, no embed:** every RCON command outside the short list, a refused
`.unban` of a central ban, a held `.restart`/`.quit`, console shutdowns inside the nightly
restart window, and every accepted central ban list change (`AC_BANLIST_APPLIED`,
`AC_BANLIST_DROPPED` and the rest). The AC API already audits those changes.

## Troubleshooting

### Where the audit trail actually lives

Discord aside, this plugin's KICK/BAN lines and the engine's `Reason:` codes exist
**only in the server console log**. The game's own `dod/logs/L*.log` files carry no
plugin lines at all, so a search there returns nothing and reads exactly like an
action that was never audited. Two things follow from that. Console logs are
CRLF-terminated, so any `$`-anchored pattern silently matches zero lines. And an
admin kick **destroys evidence**: kicking a slot that looks stuck pre-empts the
engine timeout that would have written down why the player was leaving, replacing a
diagnosis with an administrative action. Let a suspected crash time out on its own
if anyone will need to know the cause.

### "You don't have permission to kick players"
- Check `users.ini` - ensure SteamID is correct
- Verify connection flags are `ce` (steam auth + no password)
- Confirm admin flags include `c` for kick or `d` for ban

### Kick executes but player stays connected
- Ensure `ktpamx_i386.so` has the `ktp_drop_client` native (KTP AMX 2.6+)
- Restart server to load new module

### Discord messages not sending
- Check `discord.ini` configuration
- Verify relay endpoint is accessible
- Check server logs for cURL errors

## Building

```bash
wsl bash -c "cd '/mnt/n/Nein_/KTP Git Projects/KTPAdminAudit' && bash compile.sh"
```

Uses WSL with KTPAMXX compiler. Output is staged to `N:\Nein_\KTP Git Projects\KTP DoD Server\serverfiles\dod\addons\ktpamx\plugins\`.

`KTP_TEST_MODE=1 bash compile.sh` builds the Tier 2 test build into `compiled/test/` and never stages it.
It reports `<version>+test` and adds three rcon commands (ADMIN_RCON) for an id with no player behind it,
because Tier 2's fake clients authorize as BOT and the join check skips bots:

| Command | Reply |
|---|---|
| `amx_ktp_audit_test_ban <steamid> <minutes>` (0 = permanent) | `KTP_AUDIT_TEST: ban sid=<sid> recorded=<0\|1>` |
| `amx_ktp_audit_test_join <steamid>` | `KTP_AUDIT_TEST: join sid=<sid> source=<none\|admin\|central>` |
| `amx_ktp_audit_test_unban <steamid>` | `KTP_AUDIT_TEST: unban sid=<sid> cleared=<0\|1>` |

The ban and unban write the real record file (`ktp_timed_bans.ini`). Never stage a test build on a fleet instance.

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for full version history.

## License

MIT - See [LICENSE](LICENSE).
