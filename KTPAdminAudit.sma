/* KTP Admin Audit v2.11.3
 * Menu-based admin kick/ban/changemap with full audit logging
 *
 * AUTHOR: Nein_
 * VERSION: 2.11.3
 * DATE: 2026-12-28
 * GITHUB: https://github.com/afraznein/KTPAdminAudit
 *
 * ========== OVERVIEW ==========
 * Provides secure, auditable kick and ban functionality. Unlike RCON-based
 * commands, this plugin requires admins to be connected to the server and
 * logs all actions to Discord for accountability.
 *
 * Designed to work with ReHLDS that has kick/ban commands blocked at the
 * engine level, ensuring all player removals go through this audited system.
 *
 * ========== FEATURES ==========
 * - Menu-based player selection for kick/ban
 * - Admin flag-based permissions (ADMIN_KICK, ADMIN_BAN)
 * - Ban duration selection (1 hour, 1 day, 1 week, permanent)
 * - Full Discord audit logging to all configured audit channels
 * - Immunity protection (ADMIN_IMMUNITY)
 * - Pagination for servers with many players
 * - Failed attempt logging
 *
 * ========== REQUIREMENTS ==========
 * - KTP AMX / AMX Mod X 1.9+
 * - KTP ReHLDS with kick/ban commands blocked (recommended)
 * - ktp_discord.inc (shared Discord integration)
 *
 * ========== COMMANDS ==========
 *   .kick [reason]         - Open kick menu (requires ADMIN_KICK flag "c")
 *   .ban  [reason]         - Open ban menu (requires ADMIN_BAN flag "d")
 *   .unban <steamid>       - Lift an admin ban: clears it from the ban table
 *                            and the record file (requires ADMIN_BAN flag "d");
 *                            refused for an id on the central KTP ban list
 *   .changemap / /changemap - Open map change menu (available to ALL players)
 *   .restart / /restart    - Restart server (requires ADMIN_RCON flag "l")
 *   .quit / /quit          - Shutdown server (requires ADMIN_RCON flag "l")
 *                            During a live match both need "<cmd> confirm"
 *                            within 10 seconds of the first try.
 *
 * ========== ADMIN FLAGS ==========
 *   c - ADMIN_KICK     - Required to kick players
 *   d - ADMIN_BAN      - Required to ban players
 *   l - ADMIN_RCON     - Required for .restart / .quit commands
 *   a - ADMIN_IMMUNITY - Protected from kick/ban
 *
 * ========== CONFIGURATION ==========
 * Uses shared discord.ini via ktp_discord.inc
 * Path: <configsdir>/discord.ini
 *
 * Audit messages are sent to all channels matching:
 *   discord_channel_id_audit*
 *   discord_channel_id_admin
 *
 * Ban record file: <configsdir>/ktp_timed_bans.ini
 * KTP-ReHLDS refuses banid/removeid, so bans are enforced here: every admin
 * ban is recorded (unban epoch, 0 = permanent), loaded at boot, and checked at
 * authorize/putinserver alongside the central list.
 *
 * ========== CHANGELOG ==========
 * v2.11.3 (2026-12-28) - Player and admin names are markdown-escaped in every
 *   Discord embed. Chat and the log keep the name as typed.
 *
 * v2.11.2 (2026-12-27) - Ban checks also cover .changemap, when the menu opens
 *   and when a map is picked. The central list poll stops at the header while
 *   the generation is the applied one, and a new list is compared by hash.
 *
 * v2.11.1 (2026-12-06) - A KTP_TEST_MODE build (KTP_TEST_MODE=1 bash compile.sh)
 *   adds amx_ktp_audit_test_ban / _join / _unban, so Tier 2 can ban an id,
 *   read the join verdict and unban it without a client. .unban's table and
 *   record half moved into lift_admin_ban(); no behaviour change in a normal build.
 *
 * v2.11.0 (2026-12-05) - Central list: an empty or non-numeric expiry is a
 *   malformed row, not a permanent ban; a refusal and a bad row are logged
 *   once, not every poll; a list file that disappears after one was applied
 *   is logged and posted once. Both ban tables hold 1024 entries (was 256).
 *
 * v2.10.1 (2026-12-05) - The rcon command name ends where the engine's
 *   tokenizer ends it, at { } ( ) ' , : too, so `quit(` is audited as quit.
 *   banid/removeid/addip/removeip over rcon post as refused attempts.
 *
 * v2.10.0 (2026-12-03) - Admin bans are enforced by this plugin at join, the
 *   way the central list already was: the engine refuses banid, so .ban had
 *   been a kick. banid/removeid/writeid calls removed. The central list
 *   generation is kept as a string, so ids past 2147 no longer overflow it.
 *   The refusal embed decodes the generation (newest ban row id, revoked
 *   count) and counts malformed rows.
 *
 * v2.9.0 (2026-12-02) - A central ban list this server refuses (incomplete or
 *   capped) posts one Discord embed per distinct refused file; an accepted
 *   list still posts nothing. A capped list is now reported as capped.
 *
 * v2.8.0 (2026-12-02) - Audit-gap fixes and four small features: separate
 *   task IDs (the failed-RCON summary works again), console shutdowns from the
 *   command buffer audited, every rcon command name logged, central-list
 *   revocations persisted and kept off admin bans, central bans drop players
 *   already connected, optional kick/ban reasons, live-match confirm for
 *   .restart/.quit. Full detail in CHANGELOG.md.
 *
 * v2.7.20 (2026-08-09) - Apply the central KTP ban list the AC API renders to
 *   <configsdir>/ktp_ac_bans.ini (distributed fleet-wide). Lifts only entries
 *   it applied itself; keeps the previous list on a truncated render. Full
 *   rationale in CHANGELOG.md.
 *
 * v2.7.19 (2026-08-09) - Page-nav branches collapsed. Both paginated menus built
 *   their Next/Previous Page rows from an if/else whose arms differed only in the
 *   colour prefix; four branches are now four single calls. No behaviour change.
 *
 * v2.7.18 (2026-07-18) - .changemap match-liveness TOCTOU closed. The map menu
 *                        has an unbounded timeout and the countdown runs 5s, so
 *                        a match could go live after the menu opened (liveness
 *                        was checked only once, at menu open) and the changelevel
 *                        would then force-end it (MatchHandler ends the match on
 *                        ANY changelevel). Now re-checked at execute time and
 *                        every countdown tick incl. the fire, plus the safety
 *                        fallback — aborts + clears the lock if a match is live.
 * v2.7.17 (2026-07-08) - .unban <steamid>: removeid + deferred writeid +
 *                        timed-ban record removal in one audited command
 *                        (closes the manual-removeid re-ban trap); strict
 *                        SteamID shape validation before server_cmd
 * v2.7.16 (2026-07-08) - Wave-2 fixes: stale changemap lock, actor re-check,
 *                        timed-ban persistence, RCON failure batching
 *   * FIXED: .changemap lock survived map changes (globals persist in extension
 *     mode) with a gametime stamp from the previous map — negative lockAge
 *     defeated the 15s timeout, letting a stale lock supersede ANY changelevel
 *     (incl. match half transitions) for ~20min of new-map gametime. Lock
 *     globals now reset in plugin_cfg; timeout treats negative age as expired.
 *   * FIXED: acting admin's flags now re-checked at kick/ban execute time
 *     (2.7.15 covered target immunity; a de-authed admin could still finish
 *     a queued action).
 *   + ADDED: timed-ban persistence via ktp_timed_bans.ini — timed bans died at
 *     the nightly restart because writeid only saves permanent filters. Each
 *     timed ban is recorded with its unban epoch and re-applied at boot for
 *     the remaining minutes; expired entries are dropped and logged.
 *   + ADDED: failed RCON auth attempts (is_valid=false, fires on .928+ engine)
 *     are now consumed — each logged locally, batched per source IP into ONE
 *     Discord summary embed per 60s window (relay has no queue).
 *   * FIXED: kick-only drop reason no longer claims a ban duration.
 *   * FIXED: console _restart is now audited like other control commands
 *     (our own .restart-issued _restart is debounced, not double-logged).
 *   * FIXED: ban menu state cleared when the target disconnects mid-menu;
 *     g_validPlayerCount now cleared on disconnect.
 *   * FIXED: one-frame window at countdown zero where a second .changemap
 *     could start before the queued changelevel flushed — the lock is now
 *     held through the changelevel and cleared on the new map.
 *   * CHANGED: countdown HUD/chat announcements use the map display name.
 *
 * v2.7.15 (2026-07-06) - Ban-flow immunity re-check + label/comment fixes
 *   * FIXED: immunity checked only at player-select — flags granted between
 *     the select and duration menus (re-auth, live grant) could still ban an
 *     immune player. execute_ban now re-checks next to the auth TOCTOU guard.
 *   * FIXED: "1 Week" menu label logged/announced as "7 days" — duration
 *     string builder gained a weeks tier.
 *   * FIXED: get_players "c" comment claimed "connected" (flag = skip bots).
 *
 * v2.7.14 (2026-06-12) - Fix Changemap Wedging Destination Map's Task Scheduler (PR #1)
 *   * FIXED: .changemap countdown wedged the next map's AMXX task scheduler.
 *     server_exec() in task_changelevel_countdown() (and the safety fallback) ran the
 *     changelevel synchronously inside the task callback, leaving every set_task() on
 *     the new map registered (task_exists==1) but never dispatched — silently killing
 *     repeating tasks in other plugins (notably KTPHudObserver's HUD/cap polling went
 *     dead for the whole map). Removed server_exec(); the queued changelevel flushes on
 *     the next engine frame. The v2.7.6 server_exec() was only needed for the old
 *     hook-supercede path that v2.7.7 removed.
 *   * FIXED: header/VERSION said 2.7.12 while PLUGIN_VERSION define was 2.7.13 — reconciled.
 *   * Contributed by Cadaver (JimmyLockhart65616), repro'd + verified on the local stack.
 *
 * v2.7.11 (2026-03-13) - Code Review Fixes
 *   * FIXED: Slot recycling TOCTOU — store SteamID at menu selection, validate before kick/ban
 *   * FIXED: banid not flushed before drop — added server_exec() before ktp_drop_client
 *   * FIXED: STEAM_ID_PENDING/LAN/BOT bans silently fail — now warns admin, kick-only
 *   * FIXED: Empty player list infinite menu redisplay — early-out guard
 *   * FIXED: INI name key prefix match — split on '=' before comparing key
 *   * FIXED: Dead case 1 in hook_ExecuteServerStringCmd switch — removed unreachable branch
 *   * FIXED: Header version mismatch (was v2.7.9, define was 2.7.10)
 *
 * v2.7.9 (2026-03-13) - Task ID Safety + Ban Flush
 *   * FIXED: fn_show_version task used raw player ID — could collide on reconnect
 *   * FIXED: banid/writeid not flushed with server_exec() — ban could be lost on crash
 *   + CHANGED: Changemap task IDs from mutable globals to #define constants
 *   + CHANGED: containi → contain in INI parser for consistency
 *   * FIXED: fn_execute_restart/fn_execute_quit used implicit task ID 0
 *   + ADDED: server_exec() after _restart and quit commands for consistency
 *   + ADDED: Source constant documentation on hook_ExecuteServerStringCmd
 *
 * v2.7.8 (2026-03-11) - Add Safety Fallback for Changemap Countdown
 *   * FIXED: set_task(1.0, ..., .flags="b") intermittently fails to register,
 *     causing the changelevel lock to get stuck for 8+ minutes until safety timeout.
 *     Added a single-fire safety task that executes changelevel after countdown+5s
 *     if the repeating countdown task never fired.
 *   + ADDED: TASK_CHANGELEVEL_SAFETY for safety fallback task
 *   * NOTE: Reported 3 failures on NY servers (Mar 1, 6, 8)
 *
 * v2.7.7 (2026-03-08) - Fix Intermittent Changemap Countdown Failure
 *   * FIXED: .changemap countdown started but never completed (~10% failure rate).
 *     execute_changemap() used a roundabout path: server_cmd("changelevel") → hook
 *     intercepts → HC_SUPERCEDE → start_changelevel_countdown(). set_task() called
 *     from inside the hookchain handler intermittently failed to register the task.
 *     Now calls start_changelevel_countdown() directly — no hook interaction needed.
 *   * REMOVED: g_changeLevelPending flag (no longer needed without hook-based routing)
 *   * NOTE: Reported on Denver 1, March 8 2026 — analysis found 4 failures across
 *     ATL2, DEN1, NY1 in March alone, all post-v2.7.6
 *
 * v2.7.6 (2026-03-04) - Fix Changemap Countdown Not Executing
 *   * FIXED: .changemap countdown completed but map never changed — server_cmd("changelevel")
 *     in task_changelevel_countdown() was not followed by server_exec(), so the command
 *     sat in the buffer and was never processed. Added server_exec() after server_cmd.
 *   + ADDED: Debug log at countdown=0 to confirm task fires for future troubleshooting
 *   * NOTE: Reported on Chicago 2 (27016), March 3 2026 — 3 consecutive failures
 *
 * v2.7.5 (2026-02-25) - Changemap Race Condition & Menu Buffer Fix
 *   * FIXED: Two players could open .changemap menu simultaneously and both
 *     complete a selection — second selection overwrote the first's countdown,
 *     sending duplicate Discord audit messages
 *   + ADDED: g_changeMapInProgress check in execute_changemap() (was only in cmd_changemap)
 *   * FIXED: Map and player menu buffers (512 bytes) could truncate with long names,
 *     cutting off navigation controls (Next/Prev/Cancel)
 *   + CHANGED: Menu buffers increased from 512 to 1024 bytes
 *
 * v2.7.4 (2026-02-19) - Fix Stuck Changelevel Lock
 *   * FIXED: g_changeMapInProgress lock could get permanently stuck if countdown
 *     task failed to fire (e.g., plugin reload mid-countdown), blocking ALL future
 *     changelevel attempts including mapcycle and manual console commands
 *   + ADDED: 15-second safety timeout on changelevel lock - auto-resets if expired
 *   + ADDED: Log warning when lock timeout triggers
 *   * NOTE: Caused 160ms phys spikes on NY 27015 for 3+ hours (2026-02-19) due to
 *     engine repeatedly attempting blocked changelevel in physics loop
 *
 * v2.7.2 (2026-01-20) - Fix Concurrent Changemap Crash
 *   * FIXED: Server crash when two players use .changemap simultaneously
 *   + ADDED: g_changeMapInProgress lock to prevent concurrent requests
 *   + ADDED: Block other changelevel commands during active countdown
 *   * NOTE: Reported crash on Atlanta 2, January 18 2026
 *
 * v2.7.1 (2026-01-11) - Block RCON Quit/Exit
 *   + ADDED: RCON quit/exit commands now BLOCKED (returns HC_SUPERCEDE)
 *   + ADDED: Discord alert when RCON quit/exit is blocked (shows source IP)
 *   * SECURITY: Prevents anonymous server shutdowns via RCON
 *   * NOTE: Use .quit in-game for audited server shutdown
 *
 * v2.6.0 (2026-01-01) - Changelevel Hook with Countdown
 *   + ADDED: RH_Host_Changelevel_f hook for .changemap (KTP-ReHLDS)
 *   + ADDED: 5-second countdown before map change with HUD display
 *   + ADDED: Chat announcements during countdown
 *   * CHANGED: .changemap now supersedes engine changelevel for countdown
 *   * TECHNICAL: Uses Host_Changelevel_f hook (console changelevel command)
 *
 * v2.5.1 (2025-12-31) - Block Changemap During Matches
 *   + ADDED: Uses ktp_is_match_active() native from KTPMatchHandler
 *   * CHANGED: .changemap blocked during active matches (live, pending, prestart)
 *
 * v2.5.0 (2025-12-31) - Changemap for All Players
 *   * CHANGED: .changemap now available to ALL players (no admin flag required)
 *   * CHANGED: Consolidated version announcement to single message
 *
 * v2.4.0 (2025-12-29) - Map Change Command
 *   + ADDED: .changemap / /changemap command with menu-based map selection
 *   + ADDED: Map list loaded from ktp_maps.ini (shared with KTPMatchHandler)
 *   + ADDED: Shows display name and actual map filename in menu
 *   + ADDED: Discord audit logging for map changes
 *
 * v2.3.1 (2025-12-29) - Fix Discord Spam on .restart/.quit
 *   * FIXED: Skip logging _restart in ExecuteServerStringCmd (already logged by admin command)
 *   * FIXED: Skip RCON source in ExecuteServerStringCmd (already caught by RH_SV_Rcon)
 *
 * v2.3.0 (2025-12-29) - Console Command Audit & Admin Aliases
 *   + ADDED: RH_ExecuteServerStringCmd hook to audit ALL console commands (not just RCON)
 *   + ADDED: .restart / .quit admin say commands with Discord audit
 *   + ADDED: HLTV proxies now appear in .kick menu (previously excluded)
 *   * CHANGED: Console commands like quit/restart from LinuxGSM are now logged
 *
 * v2.2.0 (2025-12-23) - RCON Audit Logging
 *   + ADDED: RCON quit/exit/restart command logging via RH_SV_Rcon hook
 *   + ADDED: Discord notifications for server control commands
 *   * REQUIRES: KTP-ReHLDS and KTP-ReAPI with SV_Rcon hook support
 *
 * v2.1.0 (2025-12-21) - ReHLDS DropClient Integration
 *   * CHANGED: Uses ktp_drop_client native instead of server_cmd("kick")
 *   * CHANGED: Works with ReHLDS where kick command is blocked at engine level
 *   + ADDED: ktp_drop_client calls ReHLDS DropClient API directly
 *
 * v2.0.0 (2025-12-20) - Complete Overhaul
 *   * REPLACED: Old RCON interception with menu-based kick/ban system
 *   + ADDED: Menu-based kick command (.kick)
 *   + ADDED: Menu-based ban command (.ban) with duration selection
 *   + ADDED: Ban durations: 1 hour, 1 day, 1 week, permanent
 *   + ADDED: Immunity protection (ADMIN_IMMUNITY flag)
 *   + ADDED: Pagination for player selection menus
 *   + ADDED: Failed attempt logging
 *   * CHANGED: Uses ktp_discord.inc for Discord integration
 *   * CHANGED: Designed for ReHLDS with blocked kick/ban commands
 *   - REMOVED: RCON command interception (obsolete with ReHLDS changes)
 *
 * v1.3.0 (2025-12-20) - Shared Discord Config
 *   * CHANGED: Now uses ktp_discord.inc for config loading
 *
 * v1.2.0 (2025-12-03) - KTP AMX Compatibility
 *   * FIXED: Changed from register_srvcmd to register_concmd
 *
 * v1.1.0 (2025-11-24) - Multi-Channel Audit Support
 *   + ADDED: Per-match-type audit channels
 *
 * v1.0.0 (2025-11-24) - Initial Release
 *   + ADDED: RCON kick detection and logging
 */

#include <amxmodx>
#include <amxmisc>
#include <ktp_discord>
#include <ktp_version_reporter>
#include <reapi>

#pragma semicolon 1

// KTP native for dropping clients via ReHLDS API (bypasses blocked kick command)
native ktp_drop_client(id, const reason[] = "");

// KTP native to check if match is in progress (from KTPMatchHandler)
native ktp_is_match_active();

#define PLUGIN_NAME    "KTP Admin Audit"
#if defined KTP_TEST_MODE
#define PLUGIN_VERSION "2.11.3+test"
#else
#define PLUGIN_VERSION "2.11.3"
#endif
#define PLUGIN_AUTHOR  "Nein_"

// Menu action constants
#define ACTION_NONE      0
#define ACTION_KICK      1
#define ACTION_BAN       2
#define ACTION_CHANGEMAP 3

// Map list
#define MAX_MAPS 64
new g_mapList[MAX_MAPS][32];      // Actual map filename (e.g., dod_anzio)
new g_mapNames[MAX_MAPS][32];     // Display name (e.g., Anzio)
new g_mapCount = 0;

// Menu state per player
new g_menuAction[33];       // ACTION_NONE, ACTION_KICK, or ACTION_BAN
new g_menuTarget[33];       // Selected target player id
new g_menuTargetAuth[33][35]; // SteamID at selection time (TOCTOU guard)
new g_menuPage[33];         // Current menu page for pagination
new g_validPlayers[33][32]; // Valid player indices for each admin
new g_validPlayerCount[33]; // Count of valid players

// Ban duration options (in minutes, 0 = permanent)
new const g_banDurations[] = { 60, 1440, 10080, 0 };
new const g_banDurationNames[][] = { "1 Hour", "1 Day", "1 Week", "Permanent" };

// Task IDs: every one lives in this block so a new one cannot reuse a number.
// remove_task() on a shared ID silently kills the other task.
#define TASK_VERSION_BASE 5000       // Version message: id + TASK_VERSION_BASE
#define TASK_AC_DROP_BASE 5100       // Ban drop on join: id + TASK_AC_DROP_BASE
#define TASK_CHANGELEVEL 54321       // Changelevel countdown
#define TASK_CHANGELEVEL_SAFETY 54322 // Changelevel safety fallback
#define TASK_RESTART 54323            // Delayed server restart
#define TASK_QUIT 54324               // Delayed server quit
#define TASK_RCON_FAIL_FLUSH 54326    // Batched RCON failure summary
#define TASK_FLUSH_BAN_RECORDS 54327  // Deferred ban record append
#define TASK_FLUSH_UNBANS 54328       // Deferred ban record removal
#define TASK_AC_BAN_POLL 54329        // Central ban list poll
#define TASK_AC_BAN_DROP 54330        // Drop connected players a new central ban covers

// Admin-ban records are buffered and appended 0.1s later so the
// fopen/fprintf/fclose never runs on the game thread inside the menu-handler frame — mid-match bans are exactly when a
// consumer-SSD journal stall would hurt.
#define MAX_PENDING_BAN_RECORDS 4
new g_pendingBanLines[MAX_PENDING_BAN_RECORDS][192];
new g_pendingBanLineCount = 0;

// Pending .unban file removals — same deferred-I/O discipline. Chronology is
// kept order-independent: a new ban cancels a same-sid pending unban, and a
// new unban drops same-sid pending ban lines, so flush order can't resurrect
// either side.
new g_pendingUnbanSids[MAX_PENDING_BAN_RECORDS][44];
new g_pendingUnbanCount = 0;

// Changelevel hook variables
new g_pendingChangeMap[64];          // Map to change to after countdown
new g_pendingChangeMapDisplay[32];   // Display name for HUD/chat announcements
new g_changeMapCountdown = 0;        // Countdown seconds remaining
new bool:g_changeMapInProgress = false; // Lock to prevent concurrent .changemap requests
new Float:g_changeMapLockTime = 0.0;   // Timestamp when lock was set (for safety timeout)
const CHANGELEVEL_COUNTDOWN_SECS = 5;   // Seconds to wait before map change
const Float:CHANGELEVEL_LOCK_TIMEOUT = 15.0; // Safety timeout to prevent permanent lock

// The shutdown command we queue ourselves from .restart/.quit, already audited
// there; the console hook skips exactly that one and clears it.
new g_ownControlPending[16];

// Name of the command a successful rcon is about to run. The engine executes it
// right after the hook, as a command-buffer (source 1) command, so the console
// hook consumes the matching one; anything else from source 1 is console.
new g_rconCmdPending[32];
new Float:g_rconCmdStamp = 0.0;

// The nightly LinuxGSM stop arrives as a console quit. Inside this local-time
// window (hosts run America/New_York) it is logged but not posted.
#define RESTART_QUIET_FROM 255   // HHMM, inclusive
#define RESTART_QUIET_TO   320   // HHMM, exclusive

// .restart/.quit during a live match need "<cmd> confirm" within this window.
#define CONTROL_CONFIRM_SECS 10.0
new g_confirmAction[33][16];
new Float:g_confirmTime[33];

// Reason text for .kick/.ban, captured when the menu opens.
#define MAX_REASON_LEN 63
// A 31-character name with a backslash before every character.
#define ESCAPED_NAME_LEN 64
#define MARKDOWN_CHARS "\*_~`|[]()<>#"
new g_menuReason[33][MAX_REASON_LEN + 1];

// Admin ban records. The engine refuses banid, so this file and the table
// below are the only place an in-game ban exists; the join check enforces them.
#define TIMED_BANS_FILE "ktp_timed_bans.ini"
#define MAX_TIMED_BANS 1024

// Admin bans this process enforces: the record file at boot plus every ban
// since. Epoch 0 = permanent.
new g_gameBanSid[MAX_TIMED_BANS][35];
new g_gameBanEpoch[MAX_TIMED_BANS];
new g_gameBanCount = 0;

#define BAN_NONE    0
#define BAN_CENTRAL 1
#define BAN_ADMIN   2

#define AC_BANS_FILE "ktp_ac_bans.ini"
#define MAX_AC_BANS 1024
#define AC_BANS_POLL_SECONDS 60.0

new g_acApplied[MAX_AC_BANS][35];
new g_acAppliedEpoch[MAX_AC_BANS];   // 0 = permanent
new g_acAppliedCount = 0;
// Generation from the list header, kept as text: it is MAX(id) * 1000000 plus a
// count, which outgrows a 32-bit cell. Empty means nothing applied yet.
new g_acGeneration[24];
// Key of the last refusal posted to Discord; cleared when a list is accepted.
new g_acRefusalPosted[64];
// The poll re-reads an unchanged file every minute; its bad rows are logged the
// first time a generation is read, not on every read.
new g_acRowsLoggedFor[24];
new bool:g_acRowsLogged = false;
// Set once a list has been applied this process, so a file that later vanishes
// is reported (once) instead of silently keeping the old list.
new bool:g_acListApplied = false;
new bool:g_acMissingPosted = false;

new bool:g_adminBansLoaded = false; // globals persist across map changes — latches the load to once per boot

// RCON failure batching — the Discord relay has no queue and failed-rcon
// storms can hit 60/min (over Discord limits), so failures accumulate per
// source IP and flush as ONE summary embed per 60s window.
#define MAX_RCON_FAIL_IPS 16
new g_rconFailIp[MAX_RCON_FAIL_IPS][24];      // "ip:port" fits 22 chars
new g_rconFailCount[MAX_RCON_FAIL_IPS];
new g_rconFailFirst[MAX_RCON_FAIL_IPS];       // systime of first failure in window
new g_rconFailLast[MAX_RCON_FAIL_IPS];        // systime of latest failure
new g_rconFailLastCmd[MAX_RCON_FAIL_IPS][32]; // command name only (passwords stripped engine-side)
new g_rconFailIpCount = 0;
new g_rconFailOverflow = 0;                   // failures from IPs past table capacity

public plugin_init()
{
	register_plugin(PLUGIN_NAME, PLUGIN_VERSION, PLUGIN_AUTHOR);
	KTP_RegisterVersion(PLUGIN_NAME, PLUGIN_VERSION);

	// Register kick commands
	register_clcmd("say .kick", "cmd_kick");
	register_clcmd("say_team .kick", "cmd_kick");
	register_clcmd("say /kick", "cmd_kick");
	register_clcmd("say_team /kick", "cmd_kick");
	register_clcmd("ktp_kick", "cmd_kick");  // Console command

	// Register ban commands
	register_clcmd("say .ban", "cmd_ban");
	register_clcmd("say_team .ban", "cmd_ban");
	register_clcmd("say /ban", "cmd_ban");
	register_clcmd("say_team /ban", "cmd_ban");
	register_clcmd("ktp_ban", "cmd_ban");  // Console command

	register_clcmd("say .unban", "cmd_unban");
	register_clcmd("say_team .unban", "cmd_unban");
	register_clcmd("say /unban", "cmd_unban");
	register_clcmd("say_team /unban", "cmd_unban");
	register_clcmd("ktp_unban", "cmd_unban");  // Console command

#if defined KTP_TEST_MODE
	// Tier 2's fake clients authorize as BOT, which the join check skips, so these
	// drive the ban table for an id with no player behind it.
	register_concmd("amx_ktp_audit_test_ban", "cmd_test_ban", ADMIN_RCON,
		"<steamid> <minutes> - TEST-MODE ONLY: record an admin ban (0 = permanent)");
	register_concmd("amx_ktp_audit_test_join", "cmd_test_join", ADMIN_RCON,
		"<steamid> - TEST-MODE ONLY: the join check's verdict for an id");
	register_concmd("amx_ktp_audit_test_unban", "cmd_test_unban", ADMIN_RCON,
		"<steamid> - TEST-MODE ONLY: the .unban path");
#endif

	// Menu handlers
	register_menucmd(register_menuid("KTP Kick Menu"), 1023, "menu_player_handler");
	register_menucmd(register_menuid("KTP Ban Menu"), 1023, "menu_player_handler");
	register_menucmd(register_menuid("KTP Ban Duration"), 1023, "menu_duration_handler");
	register_menucmd(register_menuid("KTP Map Menu"), 1023, "menu_map_handler");

	// Register .restart / .quit admin commands
	register_clcmd("say .restart", "cmd_restart");
	register_clcmd("say_team .restart", "cmd_restart");
	register_clcmd("say /restart", "cmd_restart");
	register_clcmd("say_team /restart", "cmd_restart");
	register_clcmd("say .quit", "cmd_quit");
	register_clcmd("say_team .quit", "cmd_quit");
	register_clcmd("say /quit", "cmd_quit");
	register_clcmd("say_team /quit", "cmd_quit");

	// Register .changemap admin command
	register_clcmd("say .changemap", "cmd_changemap");
	register_clcmd("say_team .changemap", "cmd_changemap");
	register_clcmd("say /changemap", "cmd_changemap");
	register_clcmd("say_team /changemap", "cmd_changemap");
	register_clcmd("ktp_changemap", "cmd_changemap");  // Console command

	// Register RCON audit hook (KTP-ReHLDS/KTP-ReAPI)
	RegisterHookChain(RH_SV_Rcon, "hook_SV_Rcon", false);

	// Register console command audit hook (catches LinuxGSM quit/restart via tmux)
	RegisterHookChain(RH_ExecuteServerStringCmd, "hook_ExecuteServerStringCmd", false);

	// Register console changelevel hook (KTP-ReHLDS) - intercepts server_cmd("changelevel") for countdown
	RegisterHookChain(RH_Host_Changelevel_f, "hook_Host_Changelevel_f", false);

	// Tasks are cleared on map change — re-register the failure-summary window
	// every map. Window data lives in globals, so it survives the change.
	remove_task(TASK_RCON_FAIL_FLUSH);
	set_task(60.0, "task_flush_rcon_failures", TASK_RCON_FAIL_FLUSH, .flags = "b");

	set_task(0.1, "task_log_init");
}

public task_log_init()
{
	log_amx("[%s] v%s initialized (changelevel hook active)", PLUGIN_NAME, PLUGIN_VERSION);
}

public plugin_cfg()
{
	// Load shared Discord configuration
	ktp_discord_load_config();

	// Load map list from ktp_maps.ini
	load_map_list();

	// Globals persist across map changes in extension mode — a lock carried
	// over holds a gametime stamp from the PREVIOUS map's clock, which reads
	// as negative age on the new map and would supersede every changelevel.
	// Always start a map with the lock clear.
	reset_changemap_lock();

	// A ban/unban issued <0.1s before a changelevel loses its flush task to
	// the per-map task clear; the buffered entries survive in globals, so
	// flush them on the new map before anything else touches the file.
	// Ban appends before unban removals — the pending sets are already
	// chronology-reconciled, so this order is just append-then-filter.
	if (g_pendingBanLineCount > 0)
		task_flush_ban_records();
	if (g_pendingUnbanCount > 0)
		task_flush_unbans();

	g_rconCmdPending[0] = EOS;
	g_ownControlPending[0] = EOS;

	// Load persisted admin bans once per boot; the table itself survives map changes.
	if (!g_adminBansLoaded)
	{
		g_adminBansLoaded = true;
		load_admin_bans();
	}

	// Central ban list: apply on every map (plugin_cfg runs per map in extension
	// mode) plus a poll, so a distribution push lands within a minute rather than
	// waiting for the next map. The poll stops at the header while the generation is
	// the applied one; once per map the whole file is read, so a damaged copy is reported.
	refresh_ac_ban_list(true);
	remove_task(TASK_AC_BAN_POLL);
	set_task(AC_BANS_POLL_SECONDS, "task_ac_ban_poll", TASK_AC_BAN_POLL, _, _, "b");
}

// The only ban enforcement on this engine: it refuses banid, so nothing
// filters a banned id at connect. Checked at both points because the SteamID
// may still be pending at putinserver.
ac_check_join(id)
{
	if (is_user_bot(id) || is_user_hltv(id))
		return;
	new auth[35];
	get_user_authid(id, auth, charsmax(auth));
	if (ban_source(auth) != BAN_NONE && !task_exists(id + TASK_AC_DROP_BASE))
		set_task(0.5, "task_ac_drop_player", id + TASK_AC_DROP_BASE);
}

public client_authorized(id)
{
	ac_check_join(id);
}

public client_putinserver(id)
{
	ac_check_join(id);

	// Announce to admins with a delay
	if (!is_user_bot(id) && !is_user_hltv(id))
	{
		if (get_user_flags(id) & (ADMIN_KICK | ADMIN_BAN))
		{
			set_task(5.0, "fn_show_version", id + TASK_VERSION_BASE);
		}
	}
}

public fn_show_version(taskid)
{
	new id = taskid - TASK_VERSION_BASE;
	if (id < 1 || id > MAX_PLAYERS || !is_user_connected(id))
		return;

	client_print(id, print_chat, "%s version %s by %s", PLUGIN_NAME, PLUGIN_VERSION, PLUGIN_AUTHOR);
}

public client_disconnected(id)
{
	// Clear menu state
	g_menuAction[id] = ACTION_NONE;
	g_menuTarget[id] = 0;
	g_menuTargetAuth[id][0] = EOS;
	g_menuPage[id] = 0;
	g_validPlayerCount[id] = 0;
	g_menuReason[id][0] = EOS;
	g_confirmAction[id][0] = EOS;
	remove_task(id + TASK_VERSION_BASE);
	remove_task(id + TASK_AC_DROP_BASE);

	// Cancel any admin mid-kick/ban-flow on this target — the slot can be
	// recycled before they finish. The auth TOCTOU guard would catch the swap
	// at execute, but the dangling state kept a stale duration menu alive.
	// Scoped to kick/ban: g_menuTarget can hold a stale slot from a COMPLETED
	// action (nothing clears it on finish), so matching other action types
	// would cross-fire on unrelated menus (e.g. .changemap).
	for (new admin = 1; admin <= MAX_PLAYERS; admin++)
	{
		if (admin == id)
			continue;
		if ((g_menuAction[admin] == ACTION_KICK || g_menuAction[admin] == ACTION_BAN)
			&& g_menuTarget[admin] == id)
		{
			g_menuAction[admin] = ACTION_NONE;
			g_menuTarget[admin] = 0;
			g_menuTargetAuth[admin][0] = EOS;
			if (is_user_connected(admin))
				client_print(admin, print_chat, "[KTP] Target player disconnected - action cancelled.");
		}
	}
}

// ===========================================================================
// Kick Command
// ===========================================================================

public cmd_kick(id)
{
	// Check admin flag
	if (!(get_user_flags(id) & ADMIN_KICK))
	{
		client_print(id, print_chat, "[KTP] You don't have permission to kick players.");
		log_failed_attempt(id, "kick");
		return PLUGIN_HANDLED;
	}

	// Build list of kickable players
	if (!build_player_list(id, true))
	{
		client_print(id, print_chat, "[KTP] No players available to kick.");
		return PLUGIN_HANDLED;
	}

	capture_reason(id);

	// Show player selection menu — clear any stale target so the disconnect
	// sweep only matches a real selection from THIS flow
	g_menuAction[id] = ACTION_KICK;
	g_menuTarget[id] = 0;
	g_menuTargetAuth[id][0] = EOS;
	g_menuPage[id] = 0;
	show_player_menu(id);

	return PLUGIN_HANDLED;
}

// ===========================================================================
// Ban Command
// ===========================================================================

public cmd_ban(id)
{
	// Check admin flag
	if (!(get_user_flags(id) & ADMIN_BAN))
	{
		client_print(id, print_chat, "[KTP] You don't have permission to ban players.");
		log_failed_attempt(id, "ban");
		return PLUGIN_HANDLED;
	}

	// Build list of bannable players
	if (!build_player_list(id, true))
	{
		client_print(id, print_chat, "[KTP] No players available to ban.");
		return PLUGIN_HANDLED;
	}

	capture_reason(id);

	// Show player selection menu — clear any stale target so the disconnect
	// sweep only matches a real selection from THIS flow
	g_menuAction[id] = ACTION_BAN;
	g_menuTarget[id] = 0;
	g_menuTargetAuth[id][0] = EOS;
	g_menuPage[id] = 0;
	show_player_menu(id);

	return PLUGIN_HANDLED;
}

// ===========================================================================
// Unban Command
// Both the table entry and the record line must go, or the next boot reloads
// the ban.
// ===========================================================================

// STEAM_X:Y:Z — X and Y single digits, Z one or more digits. Deliberately
// strict: a record line or list entry of any other shape is refused.
stock bool:is_all_digits(const s[])
{
	if (!s[0]) return false;
	for (new i = 0; s[i]; i++)
	{
		if (!isdigit(s[i])) return false;
	}
	return true;
}

stock bool:is_valid_steamid_shape(const sid[])
{
	if (!equal(sid, "STEAM_", 6)) return false;
	if (!isdigit(sid[6]) || sid[7] != ':') return false;
	if (!isdigit(sid[8]) || sid[9] != ':') return false;
	if (!sid[10]) return false;
	for (new i = 10; sid[i]; i++)
	{
		if (!isdigit(sid[i])) return false;
	}
	return true;
}

// Text after the command word. The say path arrives as ".cmd text" (the
// command token is stripped here); the console path arrives as bare text.
read_command_args(out[], len)
{
	read_args(out, len);
	remove_quotes(out);
	trim(out);

	if (out[0] == '.' || out[0] == '/')
	{
		new pos = contain(out, " ");
		if (pos == -1)
			out[0] = EOS;
		else
		{
			new stripped[128];
			copy(stripped, charsmax(stripped), out[pos + 1]);
			copy(out, len, stripped);
			trim(out);
		}
	}
}

// Optional free-text reason for .kick/.ban. It reaches log, embed and the
// drop message, never server_cmd; control characters are blanked so it stays
// on one line.
capture_reason(id)
{
	new text[128];
	read_command_args(text, charsmax(text));
	for (new i = 0; text[i]; i++)
	{
		if (text[i] < ' ')
			text[i] = ' ';
	}
	trim(text);
	copy(g_menuReason[id], charsmax(g_menuReason[]), text);
}

public cmd_unban(id)
{
	if (!(get_user_flags(id) & ADMIN_BAN))
	{
		client_print(id, print_chat, "[KTP] You don't have permission to unban players.");
		log_failed_attempt(id, "unban");
		return PLUGIN_HANDLED;
	}

	new args[96];
	read_command_args(args, charsmax(args));

	// Strict STEAM_X:Y:Z shape: the id is written into the record file and
	// the audit trail, and a '|' or newline would corrupt the record format.
	if (!is_valid_steamid_shape(args))
	{
		client_print(id, print_chat, "[KTP] Usage: .unban STEAM_0:X:Y");
		return PLUGIN_HANDLED;
	}

	new adminName[32], adminAuth[44];
	get_user_name(id, adminName, charsmax(adminName));
	get_user_authid(id, adminAuth, charsmax(adminAuth));

	// The central list wins: lifting its ban here would only hold on this one
	// instance, and the refresh would never put it back.
	if (ac_is_applied(args))
	{
		client_print(id, print_chat, "[KTP] %s is on the central KTP ban list - lift it in the AC admin tools.", args);
		log_amx("[KTP] UNBAN REFUSED (central ban list) target=%s admin='%s' admin_steamid=%s", args, adminName, adminAuth);
		return PLUGIN_HANDLED;
	}

	new bool:hadBan = lift_admin_ban(args);

	if (hadBan)
		client_print(id, print_chat, "[KTP] Unbanned %s.", args);
	else
		client_print(id, print_chat, "[KTP] %s had no active admin ban here; any stale record is cleared.", args);
	log_amx("[KTP] UNBAN target=%s admin='%s' admin_steamid=%s had_ban=%d", args, adminName, adminAuth, hadBan);

	new description[320], adminEsc[ESCAPED_NAME_LEN];
	escape_markdown(adminName, adminEsc, charsmax(adminEsc));
	formatex(description, charsmax(description),
		"**Admin:** %s (`%s`)^n**Target:** `%s`^n**Action:** %s",
		adminEsc, adminAuth, args,
		hadBan ? "admin ban lifted on this server" : "no active admin ban on this server; record cleared");
	ktp_discord_send_embed_audit("<:KTP:1002382703020212245> Admin UNBAN", description, KTP_DISCORD_COLOR_ORANGE);

	return PLUGIN_HANDLED;
}

// True when an active admin ban was lifted; a stale record is cleared either way.
bool:lift_admin_ban(const sid[])
{
	new bool:hadBan = game_ban_active(sid);
	game_ban_untrack(sid);
	queue_timed_ban_removal(sid);
	return hadBan;
}

#if defined KTP_TEST_MODE
bool:test_read_sid(id, sid[], len)
{
	read_argv(1, sid, len);
	if (is_valid_steamid_shape(sid))
		return true;
	console_print(id, "KTP_AUDIT_TEST: ERROR reason=bad_steamid sid=%s", sid);
	return false;
}

// The table and record half of .ban: execute_ban's own order, track then record.
public cmd_test_ban(id, level, cid)
{
	// register_concmd's level is not enforced at client dispatch.
	if (!cmd_access(id, level, cid, 3))
		return PLUGIN_HANDLED;

	new sid[35], arg[16];
	if (!test_read_sid(id, sid, charsmax(sid)))
		return PLUGIN_HANDLED;
	read_argv(2, arg, charsmax(arg));
	if (!is_all_digits(arg))
	{
		console_print(id, "KTP_AUDIT_TEST: ERROR reason=bad_minutes minutes=%s", arg);
		return PLUGIN_HANDLED;
	}

	new minutes = str_to_num(arg);
	new epoch = minutes > 0 ? get_systime() + minutes * 60 : 0;
	new bool:recorded = game_ban_track(sid, epoch);
	if (recorded)
		record_timed_ban(sid, "tier2-test", "SERVER", "tier2-test", epoch);
	log_amx("[KTP] TEST BAN sid=%s minutes=%d recorded=%d", sid, minutes, recorded);
	console_print(id, "KTP_AUDIT_TEST: ban sid=%s recorded=%d", sid, recorded);
	return PLUGIN_HANDLED;
}

// What ac_check_join decides for this id.
public cmd_test_join(id, level, cid)
{
	if (!cmd_access(id, level, cid, 2))
		return PLUGIN_HANDLED;

	new sid[35];
	if (!test_read_sid(id, sid, charsmax(sid)))
		return PLUGIN_HANDLED;

	new source = ban_source(sid), name[8];
	if (source == BAN_CENTRAL)
		copy(name, charsmax(name), "central");
	else if (source == BAN_ADMIN)
		copy(name, charsmax(name), "admin");
	else
		copy(name, charsmax(name), "none");
	console_print(id, "KTP_AUDIT_TEST: join sid=%s source=%s", sid, name);
	return PLUGIN_HANDLED;
}

// .unban without the chat and embed: the central list still wins.
public cmd_test_unban(id, level, cid)
{
	if (!cmd_access(id, level, cid, 2))
		return PLUGIN_HANDLED;

	new sid[35];
	if (!test_read_sid(id, sid, charsmax(sid)))
		return PLUGIN_HANDLED;

	new bool:cleared = false;
	if (!ac_is_applied(sid))
		cleared = lift_admin_ban(sid);
	log_amx("[KTP] TEST UNBAN sid=%s cleared=%d", sid, cleared);
	console_print(id, "KTP_AUDIT_TEST: unban sid=%s cleared=%d", sid, cleared);
	return PLUGIN_HANDLED;
}
#endif

queue_timed_ban_removal(const sid[])
{
	// Chronology: an unban supersedes any same-sid ban line still waiting to
	// be appended. Prefix compare against "sid|" — sid is field 1 and can't
	// contain '|'.
	new sidLen = strlen(sid);
	for (new i = 0; i < g_pendingBanLineCount; i++)
	{
		if (equal(g_pendingBanLines[i], sid, sidLen) && g_pendingBanLines[i][sidLen] == '|')
		{
			// compact the pending array over the superseded line
			for (new j = i + 1; j < g_pendingBanLineCount; j++)
				copy(g_pendingBanLines[j - 1], charsmax(g_pendingBanLines[]), g_pendingBanLines[j]);
			g_pendingBanLineCount--;
			i--;
		}
	}

	// Already queued? (double .unban)
	for (new i = 0; i < g_pendingUnbanCount; i++)
	{
		if (equal(g_pendingUnbanSids[i], sid))
			return;
	}

	if (g_pendingUnbanCount >= MAX_PENDING_BAN_RECORDS)
		task_flush_unbans();

	copy(g_pendingUnbanSids[g_pendingUnbanCount], charsmax(g_pendingUnbanSids[]), sid);
	g_pendingUnbanCount++;

	remove_task(TASK_FLUSH_UNBANS);
	set_task(0.1, "task_flush_unbans", TASK_FLUSH_UNBANS);
}

public task_flush_unbans()
{
	if (g_pendingUnbanCount <= 0)
		return;

	new path[192], tmpPath[200];
	get_timed_bans_path(path, charsmax(path));
	formatex(tmpPath, charsmax(tmpPath), "%s.tmp", path);

	// Streamed through a temp file, so a file of any length is copied whole
	// apart from the removed lines, and a crash leaves the old file intact.
	new file = fopen(path, "r");
	if (!file)
	{
		// No file = nothing persisted = nothing to remove.
		g_pendingUnbanCount = 0;
		return;
	}
	new out = fopen(tmpPath, "w");
	if (!out)
	{
		fclose(file);
		log_amx("[KTP] WARNING: Could not write %s - unban of %d id(s) not persisted", tmpPath, g_pendingUnbanCount);
		g_pendingUnbanCount = 0;
		return;
	}

	new keptCount = 0, removedCount = 0;
	new line[192];
	while (fgets(file, line, charsmax(line)))
	{
		trim(line);
		if (!line[0])
			continue;

		// Prefix compare against "sid|" — sid is field 1, can't contain '|'.
		new bool:drop = false;
		for (new i = 0; i < g_pendingUnbanCount; i++)
		{
			new sidLen = strlen(g_pendingUnbanSids[i]);
			if (equal(line, g_pendingUnbanSids[i], sidLen) && line[sidLen] == '|')
			{
				drop = true;
				break;
			}
		}
		if (drop)
		{
			removedCount++;
			continue;
		}
		fprintf(out, "%s^n", line);
		keptCount++;
	}
	fclose(file);
	fclose(out);

	// Nothing matched (no record): the temp copy is identical, so the
	// original stays and the temp is overwritten next time.
	if (removedCount > 0)
	{
		if (!rename_file(tmpPath, path, 1))
			log_amx("[KTP] WARNING: Could not replace %s - unban not persisted", path);
		else
		{
			for (new i = 0; i < g_pendingUnbanCount; i++)
				log_amx("[KTP] TIMED_BAN_UNBAN_REMOVED sid=%s", g_pendingUnbanSids[i]);
			log_amx("[KTP] Ban record file rewritten after unban: kept=%d removed=%d", keptCount, removedCount);
		}
	}
	g_pendingUnbanCount = 0;
}

// ===========================================================================
// Player List Building
// ===========================================================================

build_player_list(admin_id, bool:checkImmunity)
{
	new players[32], num;
	get_players(players, num, "c");  // "c" = skip bots; HLTV proxies intentionally NOT filtered — kickable by design (v2.3.0)

	g_validPlayerCount[admin_id] = 0;

	for (new i = 0; i < num; i++)
	{
		new pid = players[i];

		// Skip self
		if (pid == admin_id)
			continue;

		// Skip bots
		if (is_user_bot(pid))
			continue;

		// Check immunity if enabled
		if (checkImmunity && (get_user_flags(pid) & ADMIN_IMMUNITY))
			continue;

		if (g_validPlayerCount[admin_id] >= sizeof(g_validPlayers[]))
			continue;
		g_validPlayers[admin_id][g_validPlayerCount[admin_id]] = pid;
		g_validPlayerCount[admin_id]++;
	}

	return g_validPlayerCount[admin_id];
}

// ===========================================================================
// Player Selection Menu
// ===========================================================================

show_player_menu(id)
{
	new menu[1024], len = 0;
	new title[64];

	if (g_menuAction[id] == ACTION_KICK)
		copy(title, charsmax(title), "Select player to KICK:");
	else
		copy(title, charsmax(title), "Select player to BAN:");

	len = formatex(menu, charsmax(menu), "\y%s^n^n", title);

	// Pagination
	new startIdx = g_menuPage[id] * 7;
	new endIdx = min(startIdx + 7, g_validPlayerCount[id]);
	new totalPages = (g_validPlayerCount[id] + 6) / 7;

	// Add players
	new itemNum = 0;
	for (new i = startIdx; i < endIdx; i++)
	{
		new pid = g_validPlayers[id][i];
		new playerName[32];
		get_user_name(pid, playerName, charsmax(playerName));

		itemNum++;
		len += formatex(menu[len], charsmax(menu) - len, "\r%d.\w %s^n", itemNum, playerName);
	}

	// Padding for unused slots
	while (itemNum < 7)
	{
		len += formatex(menu[len], charsmax(menu) - len, "^n");
		itemNum++;
	}

	// Navigation — \r\w is the selectable colouring, \d greys the entry out
	len += formatex(menu[len], charsmax(menu) - len, "^n%s",
		(endIdx < g_validPlayerCount[id]) ? "\r8.\w Next Page" : "\d8. Next Page");
	len += formatex(menu[len], charsmax(menu) - len, "^n%s",
		(g_menuPage[id] > 0) ? "\r9.\w Previous Page" : "\d9. Previous Page");

	len += formatex(menu[len], charsmax(menu) - len, "^n^n\r0.\w Cancel");

	// Page indicator
	if (totalPages > 1)
		len += formatex(menu[len], charsmax(menu) - len, " \d(Page %d/%d)", g_menuPage[id] + 1, totalPages);

	new menuName[32];
	if (g_menuAction[id] == ACTION_KICK)
		copy(menuName, charsmax(menuName), "KTP Kick Menu");
	else
		copy(menuName, charsmax(menuName), "KTP Ban Menu");

	show_menu(id, 1023, menu, -1, menuName);
}

public menu_player_handler(id, key)
{
	// Cancel
	if (key == 9)
	{
		g_menuAction[id] = ACTION_NONE;
		return PLUGIN_HANDLED;
	}

	// Guard: all players disconnected while menu was open
	if (g_validPlayerCount[id] == 0)
	{
		client_print(id, print_chat, "[KTP] No players available.");
		g_menuAction[id] = ACTION_NONE;
		return PLUGIN_HANDLED;
	}

	// Next page
	if (key == 7)
	{
		new maxPage = (g_validPlayerCount[id] - 1) / 7;
		if (g_menuPage[id] < maxPage)
		{
			g_menuPage[id]++;
			show_player_menu(id);
		}
		else
		{
			show_player_menu(id);  // Stay on current page
		}
		return PLUGIN_HANDLED;
	}

	// Previous page
	if (key == 8)
	{
		if (g_menuPage[id] > 0)
		{
			g_menuPage[id]--;
		}
		show_player_menu(id);
		return PLUGIN_HANDLED;
	}

	// Player selection (keys 0-6 = items 1-7)
	new playerIndex = g_menuPage[id] * 7 + key;

	if (playerIndex >= g_validPlayerCount[id])
	{
		show_player_menu(id);  // Invalid selection, redisplay
		return PLUGIN_HANDLED;
	}

	new target = g_validPlayers[id][playerIndex];

	// Verify target is still valid
	if (!is_user_connected(target))
	{
		client_print(id, print_chat, "[KTP] Player is no longer connected.");
		g_menuAction[id] = ACTION_NONE;
		return PLUGIN_HANDLED;
	}

	// Double-check immunity
	if (get_user_flags(target) & ADMIN_IMMUNITY)
	{
		client_print(id, print_chat, "[KTP] That player has admin immunity.");
		g_menuAction[id] = ACTION_NONE;
		return PLUGIN_HANDLED;
	}

	g_menuTarget[id] = target;
	get_user_authid(target, g_menuTargetAuth[id], charsmax(g_menuTargetAuth[]));

	if (g_menuAction[id] == ACTION_KICK)
	{
		// Execute kick directly
		execute_kick(id, target);
	}
	else if (g_menuAction[id] == ACTION_BAN)
	{
		// Show ban duration menu
		show_duration_menu(id);
	}

	return PLUGIN_HANDLED;
}

// ===========================================================================
// Ban Duration Menu
// ===========================================================================

show_duration_menu(id)
{
	// Verify target is still connected (could have disconnected between menu selections)
	if (!is_user_connected(g_menuTarget[id])) {
		client_print(id, print_chat, "[KTP] Target player disconnected.");
		return;
	}

	new menu[256], len = 0;
	new targetName[32];
	get_user_name(g_menuTarget[id], targetName, charsmax(targetName));

	len = formatex(menu, charsmax(menu), "\yBan Duration for %s:^n^n", targetName);

	for (new i = 0; i < sizeof(g_banDurations); i++)
	{
		len += formatex(menu[len], charsmax(menu) - len, "\r%d.\w %s^n", i + 1, g_banDurationNames[i]);
	}

	len += formatex(menu[len], charsmax(menu) - len, "^n^n\r0.\w Cancel");

	show_menu(id, 1023, menu, -1, "KTP Ban Duration");
}

public menu_duration_handler(id, key)
{
	// Cancel
	if (key == 9)
	{
		g_menuAction[id] = ACTION_NONE;
		return PLUGIN_HANDLED;
	}

	// Duration selection
	if (key >= 0 && key < sizeof(g_banDurations))
	{
		new target = g_menuTarget[id];

		// Verify target is still valid
		if (!is_user_connected(target))
		{
			client_print(id, print_chat, "[KTP] Player is no longer connected.");
			g_menuAction[id] = ACTION_NONE;
			return PLUGIN_HANDLED;
		}

		execute_ban(id, target, g_banDurations[key]);
	}

	g_menuAction[id] = ACTION_NONE;
	return PLUGIN_HANDLED;
}

// ===========================================================================
// Execute Kick
// ===========================================================================

execute_kick(admin_id, target_id)
{
	// Actor re-check: flags can be revoked between menu open and execute
	// (2.7.15 re-checked target immunity; the actor needs the same treatment)
	if (!(get_user_flags(admin_id) & ADMIN_KICK))
	{
		client_print(admin_id, print_chat, "[KTP] You no longer have permission to kick players.");
		log_failed_attempt(admin_id, "kick (at execute)");
		g_menuAction[admin_id] = ACTION_NONE;
		return;
	}

	// TOCTOU guard: verify slot still holds the same player selected in menu
	new currentAuth[35];
	get_user_authid(target_id, currentAuth, charsmax(currentAuth));
	if (!equal(currentAuth, g_menuTargetAuth[admin_id]))
	{
		client_print(admin_id, print_chat, "[KTP] Target player changed - kick cancelled.");
		log_amx("[KTP] KICK CANCELLED (slot changed occupant): expected <%s> found <%s>", g_menuTargetAuth[admin_id], currentAuth);
		g_menuAction[admin_id] = ACTION_NONE;
		return;
	}

	new adminName[32], targetName[32], adminAuth[35], targetAuth[35];
	new adminIP[22], targetIP[22];

	get_user_name(admin_id, adminName, charsmax(adminName));
	get_user_name(target_id, targetName, charsmax(targetName));
	get_user_authid(admin_id, adminAuth, charsmax(adminAuth));
	copy(targetAuth, charsmax(targetAuth), currentAuth);
	get_user_ip(admin_id, adminIP, charsmax(adminIP), 1);
	get_user_ip(target_id, targetIP, charsmax(targetIP), 1);

	new reason[MAX_REASON_LEN + 1];
	copy(reason, charsmax(reason), g_menuReason[admin_id]);

	// Log to server
	log_amx("[KTP] KICK: Admin '%s' <%s> (%s) kicked '%s' <%s> (%s) reason='%s'",
		adminName, adminAuth, adminIP,
		targetName, targetAuth, targetIP, reason);

	// Send to Discord audit channels
	new description[448], adminEsc[ESCAPED_NAME_LEN], targetEsc[ESCAPED_NAME_LEN];
	escape_markdown(adminName, adminEsc, charsmax(adminEsc));
	escape_markdown(targetName, targetEsc, charsmax(targetEsc));
	formatex(description, charsmax(description),
		"**Admin:** %s (`%s`)^n**Target:** %s (`%s`)%s%s",
		adminEsc, adminAuth, targetEsc, targetAuth,
		reason[0] ? "^n**Reason:** " : "", reason);
	ktp_discord_send_embed_audit("<:KTP:1002382703020212245> Admin KICK", description, KTP_DISCORD_COLOR_ORANGE);

	// Notify players
	client_print(0, print_chat, "[KTP] %s was kicked by admin %s.", targetName, adminName);

	// Execute the kick using ReHLDS DropClient API (bypasses blocked kick command)
	new dropMsg[128];
	if (reason[0])
		formatex(dropMsg, charsmax(dropMsg), "Kicked by admin: %s", reason);
	else
		copy(dropMsg, charsmax(dropMsg), "Kicked by admin");
	ktp_drop_client(target_id, dropMsg);

	g_menuAction[admin_id] = ACTION_NONE;
}

// ===========================================================================
// Execute Ban
// ===========================================================================

execute_ban(admin_id, target_id, duration)
{
	// Actor re-check: flags can be revoked between menu open and execute
	// (2.7.15 re-checked target immunity; the actor needs the same treatment)
	if (!(get_user_flags(admin_id) & ADMIN_BAN))
	{
		client_print(admin_id, print_chat, "[KTP] You no longer have permission to ban players.");
		log_failed_attempt(admin_id, "ban (at execute)");
		g_menuAction[admin_id] = ACTION_NONE;
		return;
	}

	// TOCTOU guard: verify slot still holds the same player selected in menu
	new currentAuth[35];
	get_user_authid(target_id, currentAuth, charsmax(currentAuth));
	if (!equal(currentAuth, g_menuTargetAuth[admin_id]))
	{
		client_print(admin_id, print_chat, "[KTP] Target player changed - ban cancelled.");
		log_amx("[KTP] BAN CANCELLED (slot changed occupant): expected <%s> found <%s>", g_menuTargetAuth[admin_id], currentAuth);
		g_menuAction[admin_id] = ACTION_NONE;
		return;
	}

	// Immunity re-check: the select menu filtered immune players, but flags
	// can be granted between the select and duration menus (re-auth, live
	// admin grant) — without this, that window bans an immune player.
	if (get_user_flags(target_id) & ADMIN_IMMUNITY)
	{
		new aName[32], tName[32];
		get_user_name(admin_id, aName, charsmax(aName));
		get_user_name(target_id, tName, charsmax(tName));
		client_print(admin_id, print_chat, "[KTP] That player has admin immunity - ban cancelled.");
		log_amx("[KTP] BAN CANCELLED (immunity gained mid-flow): admin '%s' target '%s'", aName, tName);
		g_menuAction[admin_id] = ACTION_NONE;
		return;
	}

	new adminName[32], targetName[32], adminAuth[35], targetAuth[35];
	new adminIP[22], targetIP[22];

	get_user_name(admin_id, adminName, charsmax(adminName));
	get_user_name(target_id, targetName, charsmax(targetName));
	get_user_authid(admin_id, adminAuth, charsmax(adminAuth));
	copy(targetAuth, charsmax(targetAuth), currentAuth);
	get_user_ip(admin_id, adminIP, charsmax(adminIP), 1);
	get_user_ip(target_id, targetIP, charsmax(targetIP), 1);

	new durationStr[32];
	format_duration(duration, durationStr, charsmax(durationStr));

	new reason[MAX_REASON_LEN + 1];
	copy(reason, charsmax(reason), g_menuReason[admin_id]);

	// Only a STEAM_X:Y:Z id can be recorded and matched at join; anything else
	// (pending, LAN, bot) is a kick.
	new bool:invalidSteamId = !is_valid_steamid_shape(targetAuth);
	new epoch = duration > 0 ? get_systime() + duration * 60 : 0;
	new bool:tableFull = (!invalidSteamId && !game_ban_track(targetAuth, epoch));

	new adminEsc[ESCAPED_NAME_LEN], targetEsc[ESCAPED_NAME_LEN];
	escape_markdown(adminName, adminEsc, charsmax(adminEsc));
	escape_markdown(targetName, targetEsc, charsmax(targetEsc));

	if (invalidSteamId || tableFull)
	{
		new why[48];
		copy(why, charsmax(why), invalidSteamId ? "invalid SteamID" : "admin ban table full");
		log_amx("[KTP] KICK (%s): Admin '%s' <%s> (%s) kicked '%s' <%s> (%s) reason='%s' — ban not enforced",
			why, adminName, adminAuth, adminIP,
			targetName, targetAuth, targetIP, reason);

		new description[448], title[96];
		formatex(description, charsmax(description),
			"**Admin:** %s (`%s`)^n**Target:** %s (`%s`)%s%s^n**Note:** %s — kick only, ban not enforced",
			adminEsc, adminAuth, targetEsc, targetAuth,
			reason[0] ? "^n**Reason:** " : "", reason, why);
		formatex(title, charsmax(title), "<:KTP:1002382703020212245> Admin KICK (%s)", why);
		ktp_discord_send_embed_audit(title, description, KTP_DISCORD_COLOR_ORANGE);

		client_print(0, print_chat, "[KTP] %s was kicked by admin %s (ban failed: %s).", targetName, adminName, why);
		client_print(admin_id, print_chat, "[KTP] Warning: %s. Player kicked but the ban will not hold.", why);
	}
	else
	{
		// Normal ban path — SteamID is valid and persistent
		log_amx("[KTP] BAN: Admin '%s' <%s> (%s) banned '%s' <%s> (%s) for %s reason='%s'",
			adminName, adminAuth, adminIP,
			targetName, targetAuth, targetIP,
			durationStr, reason);

		new description[512], server[64];
		get_cvar_string("hostname", server, charsmax(server));
		formatex(description, charsmax(description),
			"**Admin:** %s (`%s`)^n**Target:** %s (`%s`)^n**Duration:** %s%s%s^n**Scope:** this server only (%s)",
			adminEsc, adminAuth, targetEsc, targetAuth, durationStr,
			reason[0] ? "^n**Reason:** " : "", reason, server);
		ktp_discord_send_embed_audit("<:KTP:1002382703020212245> Admin BAN", description, KTP_DISCORD_COLOR_RED);

		client_print(0, print_chat, "[KTP] %s was banned by admin %s (%s).", targetName, adminName, durationStr);

		// The table entry (tracked above) is what the join check enforces; the
		// record carries it across restarts.
		record_timed_ban(targetAuth, targetName, adminAuth, adminName, epoch);
	}

	// Drop the client using ReHLDS DropClient API (bypasses blocked kick command)
	// A kick-only drop must never claim a ban duration
	new banReason[128];
	if (invalidSteamId || tableFull)
		copy(banReason, charsmax(banReason), "Kicked by admin");
	else
		formatex(banReason, charsmax(banReason), "Banned by admin (%s)", durationStr);
	if (reason[0])
		format(banReason, charsmax(banReason), "%s: %s", banReason, reason);
	ktp_drop_client(target_id, banReason);

	g_menuAction[admin_id] = ACTION_NONE;
}

stock format_duration(minutes, out[], len)
{
	if (minutes == 0)
		copy(out, len, "permanent");
	else if (minutes < 60)
		formatex(out, len, "%d minute%s", minutes, minutes == 1 ? "" : "s");
	else if (minutes < 1440)
		formatex(out, len, "%d hour%s", minutes / 60, minutes / 60 == 1 ? "" : "s");
	else if (minutes < 10080)
		formatex(out, len, "%d day%s", minutes / 1440, minutes / 1440 == 1 ? "" : "s");
	else
		// weeks tier so "1 Week" in the menu does not log as "7 days"
		formatex(out, len, "%d week%s", minutes / 10080, minutes / 10080 == 1 ? "" : "s");
}

// ===========================================================================
// Admin-Ban Persistence
// KTP-ReHLDS refuses banid/removeid (writeid only rewrote an empty banned.cfg),
// so the engine holds no bans at all. Every in-game ban appends a record here; boot loads the unexpired ones
// into g_gameBan*, which the join check enforces.
// Record format (one per line, names last so a '|' in a name can't corrupt
// the load-bearing fields):
//   steamid|unban_epoch|admin_steamid|target_name|admin_name
// ===========================================================================

get_timed_bans_path(path[], len)
{
	new configsDir[128];
	get_configsdir(configsDir, charsmax(configsDir));
	formatex(path, len, "%s/%s", configsDir, TIMED_BANS_FILE);
}

game_ban_find(const sid[])
{
	for (new i = 0; i < g_gameBanCount; i++)
		if (equal(g_gameBanSid[i], sid))
			return i;
	return -1;
}

bool:game_ban_active(const sid[])
{
	new idx = game_ban_find(sid);
	return (idx != -1 && (g_gameBanEpoch[idx] == 0 || g_gameBanEpoch[idx] > get_systime()));
}

// False when the table is full of live bans: the caller must not report a ban.
bool:game_ban_track(const sid[], epoch)
{
	new idx = game_ban_find(sid);
	if (idx == -1)
	{
		if (g_gameBanCount >= MAX_TIMED_BANS)
		{
			// Expired entries stay until the next boot prunes them; reuse one.
			new now = get_systime();
			for (new i = 0; i < g_gameBanCount; i++)
			{
				if (g_gameBanEpoch[i] != 0 && g_gameBanEpoch[i] <= now)
				{
					idx = i;
					break;
				}
			}
			if (idx == -1)
			{
				log_amx("[KTP] WARNING: admin-ban table full (%d live bans) - %s not banned", MAX_TIMED_BANS, sid);
				return false;
			}
		}
		else
			idx = g_gameBanCount++;
		copy(g_gameBanSid[idx], charsmax(g_gameBanSid[]), sid);
	}
	g_gameBanEpoch[idx] = epoch;
	return true;
}

game_ban_untrack(const sid[])
{
	new idx = game_ban_find(sid);
	if (idx == -1)
		return;
	g_gameBanCount--;
	if (idx != g_gameBanCount)
	{
		copy(g_gameBanSid[idx], charsmax(g_gameBanSid[]), g_gameBanSid[g_gameBanCount]);
		g_gameBanEpoch[idx] = g_gameBanEpoch[g_gameBanCount];
	}
}

record_timed_ban(const targetAuth[], const targetName[], const adminAuth[], const adminName[], epoch)
{
	// Chronology: a re-ban supersedes any same-sid pending unban removal.
	for (new i = 0; i < g_pendingUnbanCount; i++)
	{
		if (equal(g_pendingUnbanSids[i], targetAuth))
		{
			for (new j = i + 1; j < g_pendingUnbanCount; j++)
				copy(g_pendingUnbanSids[j - 1], charsmax(g_pendingUnbanSids[]), g_pendingUnbanSids[j]);
			g_pendingUnbanCount--;
			break;
		}
	}

	if (g_pendingBanLineCount >= MAX_PENDING_BAN_RECORDS)
	{
		// 4+ bans inside one 0.1s window: flush inline rather than lose a
		// record — the stall risk beats a silent drop.
		task_flush_ban_records();
	}

	formatex(g_pendingBanLines[g_pendingBanLineCount], charsmax(g_pendingBanLines[]),
		"%s|%d|%s|%s|%s",
		targetAuth, epoch, adminAuth, targetName, adminName);
	g_pendingBanLineCount++;

	remove_task(TASK_FLUSH_BAN_RECORDS);
	set_task(0.1, "task_flush_ban_records", TASK_FLUSH_BAN_RECORDS);
}

public task_flush_ban_records()
{
	if (g_pendingBanLineCount <= 0)
		return;

	new path[192];
	get_timed_bans_path(path, charsmax(path));

	new file = fopen(path, "a");
	if (!file)
	{
		log_amx("[KTP] WARNING: Could not open %s - %d admin ban record(s) will not survive a restart",
			path, g_pendingBanLineCount);
		g_pendingBanLineCount = 0;
		return;
	}

	for (new i = 0; i < g_pendingBanLineCount; i++)
		fprintf(file, "%s^n", g_pendingBanLines[i]);
	fclose(file);
	g_pendingBanLineCount = 0;
}

// Boot-time load: read records, drop expired ones (rewrite the file without
// them), track the remainder. Duplicate steamids: latest line wins.
load_admin_bans()
{
	new path[192];
	get_timed_bans_path(path, charsmax(path));

	new file = fopen(path, "r");
	if (!file)
		return; // fresh install or no bans recorded

	// static: too large for the AMX stack; only touched once per boot
	static sids[MAX_TIMED_BANS][35];
	static epochs[MAX_TIMED_BANS];
	static rawLines[MAX_TIMED_BANS][160];
	new count = 0, malformed = 0, expired = 0, overflow = 0;
	new now = get_systime();

	new line[160];
	while (fgets(file, line, charsmax(line)))
	{
		trim(line);
		if (!line[0] || line[0] == ';' || line[0] == '#')
			continue;

		// steamid|unban_epoch|...
		new pipe1 = contain(line, "|");
		new bool:ok = (pipe1 > 0);
		new sid[35], epoch = 0;
		if (ok)
		{
			copy(sid, min(pipe1, charsmax(sid)), line);
			new epochStart = pipe1 + 1;
			new pipe2 = contain(line[epochStart], "|");
			new epochStr[16];
			if (pipe2 > 0)
				copy(epochStr, min(pipe2, charsmax(epochStr)), line[epochStart]);
			// epoch 0 is a permanent ban, so a missing or non-numeric field must
			// not read as one.
			ok = (is_all_digits(epochStr) && is_valid_steamid_shape(sid));
			if (ok)
				epoch = str_to_num(epochStr);
		}
		if (!ok)
		{
			malformed++;
			log_amx("[KTP] TIMED_BAN_MALFORMED skipped: '%s'", line);
			continue;
		}

		// latest-wins dedup
		new idx = -1;
		for (new i = 0; i < count; i++)
		{
			if (equal(sids[i], sid))
			{
				idx = i;
				break;
			}
		}

		// Expired lines are dropped before the cap, so they never crowd out a
		// live ban; a later expired line still ends an earlier one for its id.
		if (epoch != 0 && epoch <= now)
		{
			expired++;
			log_amx("[KTP] TIMED_BAN_EXPIRED sid=%s (dropped from %s)", sid, TIMED_BANS_FILE);
			if (idx != -1)
			{
				count--;
				copy(sids[idx], charsmax(sids[]), sids[count]);
				epochs[idx] = epochs[count];
				copy(rawLines[idx], charsmax(rawLines[]), rawLines[count]);
			}
			continue;
		}

		if (idx == -1)
		{
			if (count >= MAX_TIMED_BANS)
			{
				overflow++;
				continue;
			}
			idx = count++;
			copy(sids[idx], charsmax(sids[]), sid);
		}
		epochs[idx] = epoch;
		copy(rawLines[idx], charsmax(rawLines[]), line);
	}
	fclose(file);

	new timed = 0, permanent = 0;
	for (new i = 0; i < count; i++)
	{
		game_ban_track(sids[i], epochs[i]);
		if (epochs[i] == 0)
			permanent++;
		else
		{
			timed++;
			log_amx("[KTP] ADMIN_BAN_LOADED sid=%s remaining_min=%d", sids[i], (epochs[i] - now + 59) / 60);
		}
	}

	if (overflow)
	{
		// The rewrite holds only what fits in the table, so it would delete the rest.
		log_amx("[KTP] WARNING: %s has more than %d live bans - %d not enforced this boot; file left as is", path, MAX_TIMED_BANS, overflow);
	}
	else if (expired || malformed)
	{
		// In-place "w" rewrite: a crash between truncate and fclose loses the
		// file — accepted (boot-only, ms-wide window; the table already holds
		// the bans for this process).
		new out = fopen(path, "w");
		if (!out)
		{
			log_amx("[KTP] WARNING: Could not rewrite %s - expired entries not pruned", path);
		}
		else
		{
			for (new i = 0; i < count; i++)
				fprintf(out, "%s^n", rawLines[i]);
			fclose(out);
		}
	}

	if (timed || permanent || expired || malformed)
		log_amx("[KTP] Admin bans loaded: %d timed, %d permanent, %d expired, %d malformed", timed, permanent, expired, malformed);
}

// Discord renders markdown in an embed, so a name could carry a masked link or break the fields after it.
// Same helper as KTPFileChecker and KTPCvarChecker; keep the three alike.
bool:contain_char(const set[], c)
{
	for (new i = 0; set[i] != EOS; i++)
	{
		if (set[i] == c)
			return true;
	}
	return false;
}

escape_markdown(const input[], output[], maxlen)
{
	new pos = 0;
	for (new i = 0; input[i] != EOS; i++)
	{
		if (contain_char(MARKDOWN_CHARS, input[i]))
		{
			if (pos + 2 > maxlen)
				break;
			output[pos++] = '\';
		}
		else if (pos + 1 > maxlen)
			break;
		output[pos++] = input[i];
	}
	output[pos] = EOS;
	return pos;
}

// ===========================================================================
// Failed Attempt Logging
// ===========================================================================

log_failed_attempt(id, const action[])
{
	new name[32], auth[35], ip[22];
	get_user_name(id, name, charsmax(name));
	get_user_authid(id, auth, charsmax(auth));
	get_user_ip(id, ip, charsmax(ip), 1);

	log_amx("[KTP] DENIED: '%s' <%s> (%s) attempted .%s without permission", name, auth, ip, action);
}

// ===========================================================================
// RCON Audit Logging (KTP-ReHLDS hook)
// ===========================================================================

// COM_Parse makes each of these a token of its own, ending the word before it.
bool:rcon_is_word_break(c)
{
	return (c == '{' || c == '}' || c == '(' || c == ')' || c == '^'' || c == ',' || c == ':');
}

// The engine's tokenizer ends a token at any byte <= ' ' (tab, newline too) and
// at a word break, so the name must end there as well or a tab-separated
// password rides in on it, and `quit(` would not read as quit.
rcon_token_end(const s[])
{
	if (rcon_is_word_break(s[0]))
		return 1;
	new i = 0;
	while (s[i] > ' ' && s[i] != '"' && !rcon_is_word_break(s[i]))
		i++;
	return i;
}

// First token of an rcon command (an opening quote is skipped) and the text after it.
rcon_split(const command[], name[], nameLen, args[], argsLen)
{
	new buf[192];
	copy(buf, charsmax(buf), command);
	trim(buf);

	new start = (buf[0] == '"') ? 1 : 0;
	new len = strlen(buf);
	new stop = start + rcon_token_end(buf[start]);

	copy(name, min(stop - start, nameLen), buf[start]);
	if (stop < len)
		copy(args, argsLen, buf[stop + 1]);
	else
		args[0] = EOS;
	trim(args);
}

// Commands that change who can play, the map, or the server's passwords, plus
// the two that run other commands. Everything else is logged only.
bool:rcon_is_listed(const name[])
{
	return (equali(name, "banid") || equali(name, "removeid")
		|| equali(name, "addip") || equali(name, "removeip")
		|| equali(name, "changelevel") || equali(name, "map")
		|| equali(name, "exec") || equali(name, "alias")
		|| equali(name, "sv_password") || equali(name, "rcon_password"));
}

// KTP-ReHLDS refuses these four outright; only the plugin's join check bans.
bool:rcon_engine_refuses(const name[])
{
	return (equali(name, "banid") || equali(name, "removeid")
		|| equali(name, "addip") || equali(name, "removeip"));
}

// Whose arguments may be shown. Never a password setter or alias (its body can
// hold one), and never args that mention a password whatever the command.
bool:rcon_args_showable(const name[], const args[])
{
	if (containi(args, "password") != -1)
		return false;
	return (equali(name, "banid") || equali(name, "removeid")
		|| equali(name, "addip") || equali(name, "removeip")
		|| equali(name, "changelevel") || equali(name, "map")
		|| equali(name, "exec"));
}

public hook_SV_Rcon(const command[], const from_ip[], bool:is_valid)
{
	// Failed auth (fires on .928+ engines): consume with batching — one
	// summary embed per 60s window, never one embed per failure
	if (!is_valid)
	{
		record_rcon_failure(command, from_ip);
		return HC_CONTINUE;
	}

	new name[32], args[160];
	rcon_split(command, name, charsmax(name), args, charsmax(args));

	// The engine runs this command right after the hook, from the command
	// buffer; the console audit consumes it there instead of reporting it.
	copy(g_rconCmdPending, charsmax(g_rconCmdPending), name);
	g_rconCmdStamp = get_gametime();

	// With sv_rcon_condebug 0 this line is the only rcon record. Name only:
	// the arguments can carry a password.
	log_amx("[KTP] RCON: %s from %s", name[0] ? name : "(empty)", from_ip);

	new description[256];

	// The engine refuses quit/exit over rcon; record the attempt.
	if (equali(name, "quit") || equali(name, "exit"))
	{
		formatex(description, charsmax(description),
			"**Blocked Command:** `%s`^n**Source IP:** %s^n^n*RCON quit/exit is disabled. Use `.quit` in-game.*",
			name, from_ip);
		ktp_discord_send_embed_audit("<:KTP:1002382703020212245> RCON Quit BLOCKED", description, KTP_DISCORD_COLOR_RED);
		return HC_CONTINUE;
	}

	if (equali(name, "restart") || equali(name, "_restart"))
	{
		formatex(description, charsmax(description),
			"**Command:** `%s`^n**Source IP:** %s",
			name, from_ip);
		ktp_discord_send_embed_audit("<:KTP:1002382703020212245> RCON restart attempt (refused by engine)", description, KTP_DISCORD_COLOR_ORANGE);
		return HC_CONTINUE;
	}

	if (rcon_is_listed(name))
	{
		if (args[0] && rcon_args_showable(name, args))
			formatex(description, charsmax(description),
				"**Command:** `%s %s`^n**Source IP:** %s", name, args, from_ip);
		else
			formatex(description, charsmax(description),
				"**Command:** `%s`%s^n**Source IP:** %s", name, args[0] ? " (arguments not shown)" : "", from_ip);
		ktp_discord_send_embed_audit(rcon_engine_refuses(name)
			? "<:KTP:1002382703020212245> RCON ban command attempt (refused by engine)"
			: "<:KTP:1002382703020212245> RCON Command", description, KTP_DISCORD_COLOR_ORANGE);
	}

	return HC_CONTINUE;
}

// ===========================================================================
// RCON Failure Batching
// Every failure gets a local log line (log_amx is async-safe on this fleet);
// Discord sees ONE per-IP summary per 60s window — the relay has no queue
// and failure storms can exceed Discord limits.
// ===========================================================================

record_rcon_failure(const command[], const from_ip[])
{
	// Passwords are stripped engine-side; keep just the command name
	new cmd[32];
	copy(cmd, charsmax(cmd), command);
	trim(cmd);
	new space = contain(cmd, " ");
	if (space != -1)
		cmd[space] = 0;

	log_amx("[KTP] RCON AUTH FAIL from %s (cmd: '%s')", from_ip, cmd);

	new idx = -1;
	for (new i = 0; i < g_rconFailIpCount; i++)
	{
		if (equal(g_rconFailIp[i], from_ip))
		{
			idx = i;
			break;
		}
	}
	if (idx == -1)
	{
		if (g_rconFailIpCount >= MAX_RCON_FAIL_IPS)
		{
			g_rconFailOverflow++;
			return;
		}
		idx = g_rconFailIpCount++;
		copy(g_rconFailIp[idx], charsmax(g_rconFailIp[]), from_ip);
		g_rconFailCount[idx] = 0;
		g_rconFailFirst[idx] = get_systime();
	}
	g_rconFailCount[idx]++;
	g_rconFailLast[idx] = get_systime();
	copy(g_rconFailLastCmd[idx], charsmax(g_rconFailLastCmd[]), cmd);
}

public task_flush_rcon_failures()
{
	if (g_rconFailIpCount == 0 && g_rconFailOverflow == 0)
		return; // quiet window — no embed

	new total = g_rconFailOverflow;
	for (new i = 0; i < g_rconFailIpCount; i++)
		total += g_rconFailCount[i];

	// "Audited": the engine throttles failure audits (~1/s global), so these
	// counts are a floor — a brute-force storm shows ~60/window regardless of
	// its real rate. The local per-failure log has the same ceiling.
	new description[768], len = 0;
	new now = get_systime();
	len = formatex(description, charsmax(description),
		"**Audited failed attempts (last 60s):** %d from %d IP%s",
		total, g_rconFailIpCount, g_rconFailIpCount == 1 ? "" : "s");

	for (new i = 0; i < g_rconFailIpCount; i++)
	{
		len += formatex(description[len], charsmax(description) - len,
			"^n`%s` — %d attempt%s (first %ds ago, last %ds ago, last cmd: `%s`)",
			g_rconFailIp[i], g_rconFailCount[i], g_rconFailCount[i] == 1 ? "" : "s",
			now - g_rconFailFirst[i], now - g_rconFailLast[i],
			g_rconFailLastCmd[i][0] ? g_rconFailLastCmd[i] : "(none)");

		if (len >= charsmax(description) - 128)
		{
			len += formatex(description[len], charsmax(description) - len, "^n(list truncated)");
			break;
		}
	}
	if (g_rconFailOverflow)
		formatex(description[len], charsmax(description) - len,
			"^n(+%d attempts from IPs beyond table capacity)", g_rconFailOverflow);

	log_amx("[KTP] RCON failure window flushed: %d attempts from %d IPs (+%d overflow)",
		total - g_rconFailOverflow, g_rconFailIpCount, g_rconFailOverflow);
	ktp_discord_send_embed_audit("<:KTP:1002382703020212245> RCON Auth Failures", description, KTP_DISCORD_COLOR_RED);

	// Reset the window
	g_rconFailIpCount = 0;
	g_rconFailOverflow = 0;
}

// ===========================================================================
// Console Command Audit Hook (host console, LinuxGSM's tmux input, server_cmd)
// ===========================================================================

bool:in_restart_quiet_window()
{
	new hhmm[8];
	get_time("%H%M", hhmm, charsmax(hhmm));
	new t = str_to_num(hhmm);
	return (t >= RESTART_QUIET_FROM && t < RESTART_QUIET_TO);
}

public hook_ExecuteServerStringCmd(const cmd[], source, id)
{
	// cmd is the command name alone. Source 0 is a client string command, which
	// never runs a shutdown; 1 is the command buffer: host console, LinuxGSM,
	// server_cmd, exec'd configs, and the command a successful rcon runs.
	// The rcon command runs straight after its hook, so whatever comes next
	// either is that command or proves it never ran: clear the marker either way.
	if (g_rconCmdPending[0])
	{
		new bool:fromRcon = (source == 1 && equali(cmd, g_rconCmdPending) && get_gametime() == g_rconCmdStamp);
		g_rconCmdPending[0] = EOS;
		if (fromRcon)
			return HC_CONTINUE;   // already audited by hook_SV_Rcon
	}

	if (source == 0)
		return HC_CONTINUE;

	if (!(equali(cmd, "quit") || equali(cmd, "exit") || equali(cmd, "restart") || equali(cmd, "_restart")))
		return HC_CONTINUE;

	// Our own .restart/.quit, already audited there
	if (g_ownControlPending[0] && equali(cmd, g_ownControlPending))
	{
		g_ownControlPending[0] = EOS;
		return HC_CONTINUE;
	}

	new sourceStr[32];
	if (source == 1)
		copy(sourceStr, charsmax(sourceStr), "Console / command buffer");
	else
		formatex(sourceStr, charsmax(sourceStr), "Unknown (%d)", source);

	if (in_restart_quiet_window())
	{
		log_amx("[KTP] CONSOLE: '%s' (source: %s, nightly restart window - not posted)", cmd, sourceStr);
		return HC_CONTINUE;
	}

	log_amx("[KTP] CONSOLE: '%s' (source: %s)", cmd, sourceStr);

	new description[256];
	formatex(description, charsmax(description),
		"**Command:** `%s`^n**Source:** %s",
		cmd, sourceStr);
	ktp_discord_send_embed_audit("<:KTP:1002382703020212245> Console Server Control", description, KTP_DISCORD_COLOR_ORANGE);

	return HC_CONTINUE;
}

// ===========================================================================
// Live-match guard for .restart / .quit
// ===========================================================================

#define CONTROL_HOLD 0
#define CONTROL_GO 1
#define CONTROL_GO_LIVE 2   // confirmed during a live match

// During a live match the first call arms a prompt; "<cmd> confirm" from the
// same player inside the window goes ahead. gametime restarts per map, so a
// negative age is an expired prompt.
control_gate(id, const action[])
{
	if (!ktp_is_match_active())
	{
		g_confirmAction[id][0] = EOS;
		return CONTROL_GO;
	}

	new args[32];
	read_command_args(args, charsmax(args));

	new Float:age = get_gametime() - g_confirmTime[id];
	if (equali(args, "confirm") && equal(g_confirmAction[id], action)
		&& age >= 0.0 && age <= CONTROL_CONFIRM_SECS)
	{
		g_confirmAction[id][0] = EOS;
		return CONTROL_GO_LIVE;
	}

	copy(g_confirmAction[id], charsmax(g_confirmAction[]), action);
	g_confirmTime[id] = get_gametime();
	client_print(id, print_chat, "[KTP] A match is live. Type .%s confirm within %d seconds to go ahead.",
		action, floatround(CONTROL_CONFIRM_SECS));

	new name[32], auth[35];
	get_user_name(id, name, charsmax(name));
	get_user_authid(id, auth, charsmax(auth));
	log_amx("[KTP] %s HELD (match live, awaiting confirm): '%s' <%s>", action, name, auth);
	return CONTROL_HOLD;
}

// ===========================================================================
// Admin .restart Command
// ===========================================================================

public cmd_restart(id)
{
	// Check admin flag
	if (!(get_user_flags(id) & ADMIN_RCON))
	{
		client_print(id, print_chat, "[KTP] You don't have permission to restart the server.");
		log_failed_attempt(id, "restart");
		return PLUGIN_HANDLED;
	}

	new gate = control_gate(id, "restart");
	if (gate == CONTROL_HOLD)
		return PLUGIN_HANDLED;

	new adminName[32], adminAuth[35];
	get_user_name(id, adminName, charsmax(adminName));
	get_user_authid(id, adminAuth, charsmax(adminAuth));

	new liveNote[48];
	if (gate == CONTROL_GO_LIVE)
		copy(liveNote, charsmax(liveNote), " during a live match (confirmed)");

	// Log to server
	log_amx("[KTP] RESTART: Admin '%s' <%s> initiated server restart%s", adminName, adminAuth, liveNote);

	// Send to Discord audit channels
	new description[320], adminEsc[ESCAPED_NAME_LEN];
	escape_markdown(adminName, adminEsc, charsmax(adminEsc));
	formatex(description, charsmax(description),
		"**Admin:** %s (`%s`)^n**Action:** Server Restart%s",
		adminEsc, adminAuth, liveNote);
	ktp_discord_send_embed_audit("<:KTP:1002382703020212245> Admin Server Restart", description, KTP_DISCORD_COLOR_ORANGE);

	// Notify players
	client_print(0, print_chat, "[KTP] Server restart initiated by admin %s.", adminName);

	// Execute restart with a small delay for Discord message to send
	set_task(1.0, "fn_execute_restart", TASK_RESTART);

	return PLUGIN_HANDLED;
}

public fn_execute_restart(taskid)
{
	// cmd_restart already sent the audit embed; the console hook skips this
	// one _restart. It fires inside server_exec, so clear it after either way.
	copy(g_ownControlPending, charsmax(g_ownControlPending), "_restart");
	server_cmd("_restart");
	server_exec();
	g_ownControlPending[0] = EOS;
}

// ===========================================================================
// Admin .quit Command
// ===========================================================================

public cmd_quit(id)
{
	// Check admin flag
	if (!(get_user_flags(id) & ADMIN_RCON))
	{
		client_print(id, print_chat, "[KTP] You don't have permission to shutdown the server.");
		log_failed_attempt(id, "quit");
		return PLUGIN_HANDLED;
	}

	new gate = control_gate(id, "quit");
	if (gate == CONTROL_HOLD)
		return PLUGIN_HANDLED;

	new adminName[32], adminAuth[35];
	get_user_name(id, adminName, charsmax(adminName));
	get_user_authid(id, adminAuth, charsmax(adminAuth));

	new liveNote[48];
	if (gate == CONTROL_GO_LIVE)
		copy(liveNote, charsmax(liveNote), " during a live match (confirmed)");

	// Log to server
	log_amx("[KTP] QUIT: Admin '%s' <%s> initiated server shutdown%s", adminName, adminAuth, liveNote);

	// Send to Discord audit channels
	new description[320], adminEsc[ESCAPED_NAME_LEN];
	escape_markdown(adminName, adminEsc, charsmax(adminEsc));
	formatex(description, charsmax(description),
		"**Admin:** %s (`%s`)^n**Action:** Server Shutdown%s^n_Server may take up to 60 seconds to restart._",
		adminEsc, adminAuth, liveNote);
	ktp_discord_send_embed_audit("<:KTP:1002382703020212245> Admin Server Shutdown", description, KTP_DISCORD_COLOR_RED);

	// Notify players
	client_print(0, print_chat, "[KTP] Server shutdown initiated by admin %s.", adminName);

	// Execute quit with a small delay for Discord message to send
	set_task(1.0, "fn_execute_quit", TASK_QUIT);

	return PLUGIN_HANDLED;
}

public fn_execute_quit(taskid)
{
	copy(g_ownControlPending, charsmax(g_ownControlPending), "quit");
	server_cmd("quit");
	server_exec();
	g_ownControlPending[0] = EOS;
}

// ===========================================================================
// Map List Loading
// ===========================================================================

load_map_list()
{
	g_mapCount = 0;

	new configsDir[128], filePath[192];
	get_configsdir(configsDir, charsmax(configsDir));
	formatex(filePath, charsmax(filePath), "%s/ktp_maps.ini", configsDir);

	new file = fopen(filePath, "r");
	if (!file)
	{
		log_amx("[KTP] Warning: Could not open %s for map list", filePath);
		return;
	}

	new line[128], currentMap[32], currentName[32];
	currentMap[0] = EOS;
	currentName[0] = EOS;

	while (fgets(file, line, charsmax(line)) && g_mapCount < MAX_MAPS)
	{
		trim(line);

		// Skip empty lines and comments
		if (!line[0] || line[0] == ';' || line[0] == '#')
			continue;

		// Check for section header [map_name]
		if (line[0] == '[')
		{
			// Save previous map if we had one with a name
			if (currentMap[0] && currentName[0])
			{
				// Verify map exists before adding
				new mapPath[64];
				formatex(mapPath, charsmax(mapPath), "maps/%s.bsp", currentMap);
				if (file_exists(mapPath))
				{
					copy(g_mapList[g_mapCount], charsmax(g_mapList[]), currentMap);
					copy(g_mapNames[g_mapCount], charsmax(g_mapNames[]), currentName);
					g_mapCount++;
				}
			}

			// Extract map name from [map_name]
			new endBracket = contain(line, "]");
			if (endBracket > 1)
			{
				// endBracket is position in original line, subtract 1 for the '[' offset
				new copyLen = endBracket - 1;
				if (copyLen > charsmax(currentMap)) copyLen = charsmax(currentMap);
				copy(currentMap, copyLen, line[1]);
				currentName[0] = EOS;  // Reset name for new section
			}
		}
		// Check for name = value (split on '=' first, then match key)
		else
		{
			new equals = contain(line, "=");
			if (equals > 0)
			{
				new key[32];
				copy(key, min(equals, charsmax(key)), line);
				trim(key);
				if (equal(key, "name"))
				{
					copy(currentName, charsmax(currentName), line[equals + 1]);
					trim(currentName);
				}
			}
		}
	}

	// Don't forget the last map in the file
	if (currentMap[0] && currentName[0] && g_mapCount < MAX_MAPS)
	{
		new mapPath[64];
		formatex(mapPath, charsmax(mapPath), "maps/%s.bsp", currentMap);
		if (file_exists(mapPath))
		{
			copy(g_mapList[g_mapCount], charsmax(g_mapList[]), currentMap);
			copy(g_mapNames[g_mapCount], charsmax(g_mapNames[]), currentName);
			g_mapCount++;
		}
	}

	fclose(file);
	log_amx("[KTP] Loaded %d maps from %s", g_mapCount, filePath);
}

// ===========================================================================
// Changemap Command
// ===========================================================================

// A ban applies to .changemap as it does to joining.
bool:changemap_refused_for_ban(id)
{
	new auth[35];
	get_user_authid(id, auth, charsmax(auth));
	if (ban_source(auth) == BAN_NONE)
		return false;
	client_print(id, print_chat, "[KTP] You are banned from this server and cannot change the map.");
	return true;
}

public cmd_changemap(id)
{
	// No admin flag required - any player can change map
	// This encourages map rotation and keeps servers active
	if (changemap_refused_for_ban(id))
		return PLUGIN_HANDLED;

	// Block during active matches
	if (ktp_is_match_active())
	{
		client_print(id, print_chat, "[KTP] Cannot change map during an active match.");
		return PLUGIN_HANDLED;
	}

	// Block if a changemap is already in progress (prevents race condition crash).
	// The lock is now held through the queued changelevel and normally cleared
	// by plugin_cfg on the new map — if the changelevel somehow never ran, a
	// wedged lock self-heals here on the same timeout the hook uses.
	if (g_changeMapInProgress)
	{
		new Float:lockAge = get_gametime() - g_changeMapLockTime;
		if (lockAge < 0.0 || lockAge > CHANGELEVEL_LOCK_TIMEOUT)
		{
			log_amx("[KTP] WARNING: Changelevel lock expired after %.1f seconds - resetting (was locked for '%s')", lockAge, g_pendingChangeMap);
			reset_changemap_lock();
		}
		else
		{
			client_print(id, print_chat, "[KTP] Map change already in progress. Please wait.");
			return PLUGIN_HANDLED;
		}
	}

	if (g_mapCount == 0)
	{
		client_print(id, print_chat, "[KTP] No maps available. Check ktp_maps.ini.");
		return PLUGIN_HANDLED;
	}

	// Show map selection menu
	g_menuAction[id] = ACTION_CHANGEMAP;
	g_menuPage[id] = 0;
	show_map_menu(id);

	return PLUGIN_HANDLED;
}

// ===========================================================================
// Map Selection Menu
// ===========================================================================

show_map_menu(id)
{
	new menu[1024], len = 0;

	len = formatex(menu, charsmax(menu), "\ySelect map to change to:^n^n");

	// Pagination
	new startIdx = g_menuPage[id] * 7;
	new endIdx = min(startIdx + 7, g_mapCount);
	new totalPages = (g_mapCount + 6) / 7;

	// Add maps (show display name, actual map name in gray)
	new itemNum = 0;
	for (new i = startIdx; i < endIdx; i++)
	{
		itemNum++;
		len += formatex(menu[len], charsmax(menu) - len, "\r%d.\w %s \d(%s)^n", itemNum, g_mapNames[i], g_mapList[i]);
	}

	// Padding for unused slots
	while (itemNum < 7)
	{
		len += formatex(menu[len], charsmax(menu) - len, "^n");
		itemNum++;
	}

	// Navigation — \r\w is the selectable colouring, \d greys the entry out
	len += formatex(menu[len], charsmax(menu) - len, "^n%s",
		(endIdx < g_mapCount) ? "\r8.\w Next Page" : "\d8. Next Page");
	len += formatex(menu[len], charsmax(menu) - len, "^n%s",
		(g_menuPage[id] > 0) ? "\r9.\w Previous Page" : "\d9. Previous Page");

	len += formatex(menu[len], charsmax(menu) - len, "^n^n\r0.\w Cancel");

	// Page indicator
	if (totalPages > 1)
		len += formatex(menu[len], charsmax(menu) - len, " \d(Page %d/%d)", g_menuPage[id] + 1, totalPages);

	show_menu(id, 1023, menu, -1, "KTP Map Menu");
}

public menu_map_handler(id, key)
{
	// Cancel
	if (key == 9)
	{
		g_menuAction[id] = ACTION_NONE;
		return PLUGIN_HANDLED;
	}

	// Next page
	if (key == 7)
	{
		new maxPage = (g_mapCount - 1) / 7;
		if (g_menuPage[id] < maxPage)
		{
			g_menuPage[id]++;
			show_map_menu(id);
		}
		else
		{
			show_map_menu(id);  // Stay on current page
		}
		return PLUGIN_HANDLED;
	}

	// Previous page
	if (key == 8)
	{
		if (g_menuPage[id] > 0)
		{
			g_menuPage[id]--;
		}
		show_map_menu(id);
		return PLUGIN_HANDLED;
	}

	// Map selection (keys 0-6 = items 1-7)
	new mapIndex = g_menuPage[id] * 7 + key;

	if (mapIndex >= g_mapCount)
	{
		show_map_menu(id);  // Invalid selection, redisplay
		return PLUGIN_HANDLED;
	}

	execute_changemap(id, g_mapList[mapIndex], g_mapNames[mapIndex]);

	g_menuAction[id] = ACTION_NONE;
	return PLUGIN_HANDLED;
}

// ===========================================================================
// Execute Changemap
// ===========================================================================

execute_changemap(admin_id, const mapName[], const displayName[])
{
	// Double-check lock — two players may have opened the menu before either selected
	if (g_changeMapInProgress)
	{
		client_print(admin_id, print_chat, "[KTP] Map change already in progress. Please wait.");
		return;
	}

	// Re-check liveness at execute time. The menu has an unbounded timeout, so a
	// match may have gone live since cmd_changemap opened it (that's the only
	// liveness check). Firing now would force-end the match.
	if (ktp_is_match_active())
	{
		client_print(admin_id, print_chat, "[KTP] Cannot change map during an active match.");
		return;
	}

	// Checked again for the same reason: a ban can land while the menu is open.
	if (changemap_refused_for_ban(admin_id))
		return;

	new adminName[32], adminAuth[35];
	get_user_name(admin_id, adminName, charsmax(adminName));
	get_user_authid(admin_id, adminAuth, charsmax(adminAuth));

	new currentMap[32];
	get_mapname(currentMap, charsmax(currentMap));

	// .changemap is open to every player; only say "Admin" for one who holds a flag.
	new role[8];
	copy(role, charsmax(role), (get_user_flags(admin_id) & ~ADMIN_USER) ? "Admin" : "Player");

	// Log to server
	log_amx("[KTP] CHANGEMAP: %s '%s' <%s> changed map from %s to %s (%s)",
		role, adminName, adminAuth, currentMap, mapName, displayName);

	// Send to Discord audit channels
	new description[384], title[64], adminEsc[ESCAPED_NAME_LEN];
	escape_markdown(adminName, adminEsc, charsmax(adminEsc));
	formatex(description, charsmax(description),
		"**%s:** %s (`%s`)^n**From:** %s^n**To:** %s (`%s`)",
		role, adminEsc, adminAuth, currentMap, displayName, mapName);
	formatex(title, charsmax(title), "<:KTP:1002382703020212245> %s Map Change", role);
	ktp_discord_send_embed_audit(title, description, KTP_DISCORD_COLOR_ORANGE);

	// Notify players
	client_print(0, print_chat, "[KTP] Map changing to %s in %d seconds (%s: %s)",
		displayName, CHANGELEVEL_COUNTDOWN_SECS, role, adminName);

	// Lock to prevent concurrent changemap requests (race condition fix)
	g_changeMapInProgress = true;
	g_changeMapLockTime = get_gametime();

	// Store the pending map and start countdown directly
	// (Previously used a roundabout server_cmd → hook → supercede → start_countdown path,
	// but set_task inside hookchain handlers intermittently failed to register)
	copy(g_pendingChangeMap, charsmax(g_pendingChangeMap), mapName);
	copy(g_pendingChangeMapDisplay, charsmax(g_pendingChangeMapDisplay), displayName);

	// Start countdown directly — after 5 seconds, task_changelevel_countdown will
	// call server_cmd("changelevel") which goes through the hook normally
	start_changelevel_countdown();
}

// ===========================================================================
// Console Changelevel Hook (KTP-ReHLDS)
// Intercepts server_cmd("changelevel") and console changelevel commands
// ===========================================================================

public hook_Host_Changelevel_f(const map[], const startspot[])
{
	// If a changemap countdown is in progress, block any other changelevel attempts
	// This prevents race conditions from concurrent .changemap or other sources
	if (g_changeMapInProgress) {
		// Allow changelevel if it's for the same map we're counting down to
		// (e.g., match-end changelevel to the same map during our countdown)
		if (equali(map, g_pendingChangeMap)) {
			return HC_CONTINUE;
		}

		// Safety timeout: if the lock has been held too long, something went wrong
		// (e.g., countdown task failed to fire after plugin reload). Reset and allow.
		// Negative age = stamp from a previous map's clock (gametime restarts per
		// map) — treat as expired, never as fresh.
		new Float:lockAge = get_gametime() - g_changeMapLockTime;
		if (lockAge < 0.0 || lockAge > CHANGELEVEL_LOCK_TIMEOUT) {
			log_amx("[KTP] WARNING: Changelevel lock expired after %.1f seconds - resetting (was locked for '%s')", lockAge, g_pendingChangeMap);
			reset_changemap_lock();
			return HC_CONTINUE;
		}
		log_amx("[KTP] Blocked changelevel to '%s' - changemap to '%s' already in progress (%.1fs ago)", map, g_pendingChangeMap, lockAge);
		return HC_SUPERCEDE;
	}

	// Not our changelevel - allow it (could be from match end, vote, etc.)
	return HC_CONTINUE;
}

// Clear all changemap lock state — called per map from plugin_cfg (globals
// persist across map changes in extension mode) and on lock timeout
reset_changemap_lock()
{
	g_changeMapInProgress = false;
	g_changeMapCountdown = 0;
	g_changeMapLockTime = 0.0;
	g_pendingChangeMap[0] = EOS;
	g_pendingChangeMapDisplay[0] = EOS;
	remove_task(TASK_CHANGELEVEL);
	remove_task(TASK_CHANGELEVEL_SAFETY);
}

// Start the countdown before map change
stock start_changelevel_countdown()
{
	g_changeMapCountdown = CHANGELEVEL_COUNTDOWN_SECS;
	remove_task(TASK_CHANGELEVEL);
	remove_task(TASK_CHANGELEVEL_SAFETY);
	set_task(1.0, "task_changelevel_countdown", TASK_CHANGELEVEL, .flags = "b");

	// Safety fallback: if the repeating task fails to register (intermittent AMX bug),
	// this single-fire task executes the changelevel after countdown + 5s buffer
	set_task(float(CHANGELEVEL_COUNTDOWN_SECS) + 5.0, "task_changelevel_safety", TASK_CHANGELEVEL_SAFETY);

	log_amx("[KTP] Changelevel countdown started: %d seconds to %s",
		CHANGELEVEL_COUNTDOWN_SECS, g_pendingChangeMap);

	// Initial HUD announcement (display name; raw filename stays in the logs)
	set_hudmessage(255, 255, 0, -1.0, 0.35, 0, 0.0, 0.9, 0.0, 0.0, -1);
	show_hudmessage(0, "Map changing to %s in %d...",
		g_pendingChangeMapDisplay[0] ? g_pendingChangeMapDisplay : g_pendingChangeMap, g_changeMapCountdown);
}

// A match can go live while the map menu sits open or during the 5s countdown.
// Firing the changelevel then would force-end it (MatchHandler ends the match on
// ANY changelevel). Abort + clear the lock instead. Returns true if it aborted.
bool:abort_changemap_if_match_live()
{
	if (!ktp_is_match_active())
		return false;

	log_amx("[KTP] Changemap to '%s' aborted - a match went live before the changelevel fired", g_pendingChangeMap);
	client_print(0, print_chat, "[KTP] Map change aborted - a match is now live.");
	reset_changemap_lock();  // also removes both changelevel tasks
	return true;
}

// Countdown task for map change
public task_changelevel_countdown()
{
	// Runs every tick, so this covers the final tick immediately before the fire.
	if (abort_changemap_if_match_live())
		return;

	g_changeMapCountdown--;

	if (g_changeMapCountdown <= 0) {
		// Time's up - execute changelevel
		remove_task(TASK_CHANGELEVEL);
		remove_task(TASK_CHANGELEVEL_SAFETY);

		// Keep the lock held: the queued changelevel flushes NEXT frame, and
		// clearing here opened a one-frame window where a second .changemap
		// could start and overwrite the pending state. The hook lets our own
		// (same-map) changelevel through; plugin_cfg clears the lock on the
		// new map, and the timeout self-heal covers a changelevel that dies.

		// Execute the changelevel
		log_amx("[KTP] Changelevel countdown complete - executing changelevel to %s", g_pendingChangeMap);
		server_cmd("changelevel %s", g_pendingChangeMap);
		// Do NOT server_exec() here. Forcing the changelevel to run synchronously
		// inside this task callback corrupts the AMXX task scheduler on the
		// DESTINATION map: every set_task() in the new map's plugin_cfg registers
		// (task_exists() == 1) but never dispatches — silently killing repeating
		// tasks in other plugins (e.g. KTPHudObserver's HUD timer / cap polling go
		// dead for that whole map). Let the queued command flush on the next engine
		// frame instead (same pattern KTPMatchHandler uses for its changelevels).
		// The v2.7.6 server_exec() was only needed for the old hook-supercede path
		// that v2.7.7 removed; reproduced + verified on the local stack 2026-06.
		return;
	}

	// Announce countdown in chat for last 3 seconds
	if (g_changeMapCountdown <= 3) {
		client_print(0, print_chat, "[KTP] Map changing in %d...", g_changeMapCountdown);
	}

	// HUD countdown (display name; raw filename stays in the logs)
	set_hudmessage(255, 255, 0, -1.0, 0.35, 0, 0.0, 0.9, 0.0, 0.0, -1);
	show_hudmessage(0, "Map changing to %s in %d...",
		g_pendingChangeMapDisplay[0] ? g_pendingChangeMapDisplay : g_pendingChangeMap, g_changeMapCountdown);
}

// Safety fallback: fires if the repeating countdown task failed to register
public task_changelevel_safety()
{
	if (!g_changeMapInProgress)
		return;  // Countdown already completed normally

	// Same liveness re-check as the countdown fire path — a match may have gone
	// live while the repeating task was dead.
	if (abort_changemap_if_match_live())
		return;

	// The repeating task never fired - execute changelevel directly
	log_amx("[KTP] WARNING: Changelevel countdown task failed - safety fallback executing changelevel to %s", g_pendingChangeMap);
	remove_task(TASK_CHANGELEVEL);

	// Lock stays held through the queued changelevel (same one-frame race as
	// the normal countdown path); plugin_cfg clears it on the new map
	g_changeMapCountdown = 0;
	server_cmd("changelevel %s", g_pendingChangeMap);
	// No server_exec() — see task_changelevel_countdown(): a synchronous exec from
	// inside a task callback wedges the destination map's AMXX task scheduler. The
	// queued command flushes on the next engine frame.
}

// ─────────────────────────────────────────────────────────────────────────────
// Central ban list (KTP AC) — distributed file, applied here.
//
// The AC API renders the FULL active ban list to <configsdir>/ktp_ac_bans.ini and
// the file distributor pushes it to every instance. This applies it.
//
// KTP-ReHLDS refuses banid, so the list is enforced here, at join and by
// dropping anyone already connected when an entry is added. g_acApplied is the
// active set. Admin bans live in g_gameBan*, a separate table, so a central entry
// lapsing or being revoked never touches one; an in-game .unban cannot lift a
// central ban.
// ─────────────────────────────────────────────────────────────────────────────
get_ac_bans_path(path[], len)
{
	new configsDir[128];
	get_configsdir(configsDir, charsmax(configsDir));
	formatex(path, len, "%s/%s", configsDir, AC_BANS_FILE);
}

// Header line: "; version=1 generation=<n> rows=<n> rendered_utc=..."
// Copies the generation's digits into out (empty when the line carries none).
// Never str_to_num: the value is 64-bit and a 32-bit read saturates, which makes
// every later list look unchanged.
parse_ac_header_generation(const line[], out[], len)
{
	out[0] = EOS;
	new pos = contain(line, "generation=");
	if (pos < 0)
		return;
	pos += 11;
	new n = 0;
	while (n < len && isdigit(line[pos + n]))
		n++;
	copy(out, n, line[pos]);
}

// Terminator: "; END rows=<n> generation=<n>". Its ABSENCE is the whole point —
// a truncated transfer otherwise reads as a shorter ban list, and applying that
// would lift every ban past the cut.
parse_ac_end_rows(const line[])
{
	new pos = contain(line, "; END rows=");
	if (pos != 0)
		return -1;
	return str_to_num(line[11]);
}

// An expired timed entry stays in the set until the generation changes, but
// it has expired, so it no longer counts.
bool:ac_is_applied(const sid[])
{
	new now = get_systime();
	for (new i = 0; i < g_acAppliedCount; i++)
		if (equal(g_acApplied[i], sid))
			return (g_acAppliedEpoch[i] == 0 || g_acAppliedEpoch[i] > now);
	return false;
}

// Refusals only: the AC API audits every central-list change, but it cannot see
// this instance keep its old list. Posted once per distinct refused file, since
// the poll re-reads the same file every minute.
// The generation is MAX(id) * 1000000 + revoked count: the last six digits are the
// count, the rest the newest ban row's id. Decoded from the text, never a cell.
ac_generation_pair(const generation[], out[], len)
{
	new n = strlen(generation);
	if (!n)
	{
		copy(out, len, "no generation in the header");
		return;
	}
	new id[24];
	if (n > 6)
		copy(id, n - 6, generation);
	else
		copy(id, charsmax(id), "0");
	formatex(out, len, "newest ban row id %s, %d revoked", id, str_to_num(generation[n > 6 ? n - 6 : 0]));
}

bool:ac_banlist_accepted(const generation[], parsed, declared, bool:capped, malformed = 0)
{
	new outcome[16];
	// Capped first: the read stops at the cap, so a capped file never reaches its
	// terminator and would otherwise be reported as incomplete.
	if (capped)
		copy(outcome, charsmax(outcome), "CAPPED");
	// A list that does not carry its terminator is a PARTIAL file. Keep whatever we
	// already applied and say so — applying a fragment would silently unban everyone
	// past the truncation point, which is the one failure that looks like success.
	else if (declared < 0 || declared != parsed)
		copy(outcome, charsmax(outcome), "INCOMPLETE");
	else
	{
		g_acRefusalPosted[0] = EOS;
		return true;
	}

	// The poll re-reads the same refused file every minute: log and post it once.
	new key[64];
	formatex(key, charsmax(key), "%s %s %d %d", outcome, generation, parsed, declared);
	if (equal(key, g_acRefusalPosted))
		return false;
	copy(g_acRefusalPosted, charsmax(g_acRefusalPosted), key);

	if (capped)
		log_amx("[KTP] AC_BANLIST_CAPPED generation=%s list exceeds %d entries — KEEPING previous list (%d entries)",
			generation[0] ? generation : "(none)", MAX_AC_BANS, g_acAppliedCount);
	else
		log_amx("[KTP] AC_BANLIST_INCOMPLETE generation=%s parsed=%d declared=%d malformed=%d — KEEPING previous list (%d entries)",
			generation[0] ? generation : "(none)", parsed, declared, malformed, g_acAppliedCount);

	new server[64], detail[128], pair[64], description[512];
	get_cvar_string("hostname", server, charsmax(server));
	if (capped)
		formatex(detail, charsmax(detail), "more than %d entries", MAX_AC_BANS);
	else if (declared < 0)
		formatex(detail, charsmax(detail), "%d rows read, no END terminator", parsed);
	else
		formatex(detail, charsmax(detail), "%d rows read, %d declared", parsed, declared);
	// A row this plugin's shape check rejects is the usual cause of INCOMPLETE.
	if (malformed)
		format(detail, charsmax(detail), "%s, %d malformed row%s skipped", detail, malformed, malformed == 1 ? "" : "s");
	ac_generation_pair(generation, pair, charsmax(pair));
	formatex(description, charsmax(description),
		"**Server:** %s^n**Action:** apply central ban list generation %s (%s)^n**Outcome:** %s (%s); kept the previous list (%d entries)",
		server, generation[0] ? generation : "(none)", pair, outcome, detail, g_acAppliedCount);
	ktp_discord_send_embed_audit("<:KTP:1002382703020212245> Central Ban List REFUSED", description, KTP_DISCORD_COLOR_RED);
	return false;
}

// The list is distributed with deletions synced, so a removed source removes it
// here, and this instance would keep its last list until the next restart.
ac_banlist_missing(const path[])
{
	log_amx("[KTP] AC_BANLIST_MISSING %s is gone — KEEPING previous list generation=%s (%d entries)",
		path, g_acGeneration[0] ? g_acGeneration : "(none)", g_acAppliedCount);

	new server[64], description[384];
	get_cvar_string("hostname", server, charsmax(server));
	formatex(description, charsmax(description),
		"**Server:** %s^n**Action:** read the central ban list^n**Outcome:** MISSING (the file is gone); kept the previous list, generation %s (%d entries), until it returns or the server restarts",
		server, g_acGeneration[0] ? g_acGeneration : "(none)", g_acAppliedCount);
	ktp_discord_send_embed_audit("<:KTP:1002382703020212245> Central Ban List MISSING", description, KTP_DISCORD_COLOR_RED);
}

public task_ac_ban_poll()
{
	refresh_ac_ban_list();
}

bool:ac_generation_applied(const generation[])
{
	return (generation[0] && equal(generation, g_acGeneration));
}

refresh_ac_ban_list(bool:wholeFile = false)
{
	new path[192];
	get_ac_bans_path(path, charsmax(path));

	new file = fopen(path, "r");
	if (!file)
	{
		// Nothing applied yet is the normal state before the list is distributed.
		if (g_acListApplied && !g_acMissingPosted)
		{
			g_acMissingPosted = true;
			ac_banlist_missing(path);
		}
		return;
	}
	g_acMissingPosted = false;

	static sids[MAX_AC_BANS][35];
	static epochs[MAX_AC_BANS];
	new count = 0, malformed = 0, endRows = -1;
	new generation[24];
	new bool:capped = false;

	new line[192];
	while (fgets(file, line, charsmax(line)))
	{
		trim(line);
		if (!line[0])
			continue;
		if (line[0] == ';' || line[0] == '#')
		{
			if (!generation[0])
			{
				parse_ac_header_generation(line, generation, charsmax(generation));
				if (!wholeFile && ac_generation_applied(generation))
				{
					// A refused list of another generation is gone, so it posts again if it
					// returns. A damaged copy of this one stays reported.
					if (contain(g_acRefusalPosted, generation) < 0)
						g_acRefusalPosted[0] = EOS;
					fclose(file);
					return;
				}
			}
			new e = parse_ac_end_rows(line);
			if (e >= 0)
				endRows = e;
			continue;
		}

		// steamid|unban_epoch|reason  (epoch 0 = permanent)
		new pipe1 = contain(line, "|");
		new sid[35], epochStr[16];
		if (pipe1 > 0)
		{
			copy(sid, min(pipe1, charsmax(sid)), line);
			new epochStart = pipe1 + 1;
			new pipe2 = contain(line[epochStart], "|");
			if (pipe2 > 0)
				copy(epochStr, min(pipe2, charsmax(epochStr)), line[epochStart]);
			else
				copy(epochStr, charsmax(epochStr), line[epochStart]);
		}

		// Strict shape: only a real SteamID can ever match at join, and epoch 0
		// is a permanent ban, so an empty or non-numeric expiry must not read as one.
		if (!is_valid_steamid_shape(sid) || !is_all_digits(epochStr))
		{
			malformed++;
			if (!g_acRowsLogged || !equal(generation, g_acRowsLoggedFor))
				log_amx("[KTP] AC_BANLIST_MALFORMED skipped: '%s'", line);
			continue;
		}
		new epoch = str_to_num(epochStr);
		if (count >= MAX_AC_BANS)
		{
			capped = true;
			break;
		}
		copy(sids[count], charsmax(sids[]), sid);
		epochs[count] = epoch;
		count++;
	}
	fclose(file);
	copy(g_acRowsLoggedFor, charsmax(g_acRowsLoggedFor), generation);
	g_acRowsLogged = true;

	if (!ac_banlist_accepted(generation, count, endRows, capped, malformed))
		return;
	if (ac_generation_applied(generation))
		return;

	// Counted against the previous set before it is replaced: an addition gates the
	// drop sweep below, a removal is only logged.
	new now = get_systime();
	new added = 0, removed = 0, skippedExpired = 0;

	// Hashed: comparing the two sets pairwise is a frame hitch once both are long.
	// First entry wins, as in ac_is_applied.
	new Trie:previous = TrieCreate();
	new Trie:listed = TrieCreate();
	for (new i = 0; i < g_acAppliedCount; i++)
		if (!TrieKeyExists(previous, g_acApplied[i]))
			TrieSetCell(previous, g_acApplied[i], g_acAppliedEpoch[i]);

	for (new i = 0; i < count; i++)
	{
		if (epochs[i] > 0 && epochs[i] <= now)
		{
			skippedExpired++;
			continue;
		}
		TrieSetCell(listed, sids[i], 1);
		new was = 0;
		if (!TrieGetCell(previous, sids[i], was) || (was != 0 && was <= now))
			added++;
	}
	for (new i = 0; i < g_acAppliedCount; i++)
	{
		if (g_acAppliedEpoch[i] != 0 && g_acAppliedEpoch[i] <= now)
			continue;
		if (!TrieKeyExists(listed, g_acApplied[i]))
			removed++;
	}
	TrieDestroy(previous);
	TrieDestroy(listed);

	// An entry is an absolute unban instant: one already past is left out, and one
	// that passes later stops counting in ac_is_applied.
	g_acAppliedCount = 0;
	for (new i = 0; i < count && g_acAppliedCount < MAX_AC_BANS; i++)
	{
		if (epochs[i] > 0 && epochs[i] <= now)
			continue;
		copy(g_acApplied[g_acAppliedCount], charsmax(g_acApplied[]), sids[i]);
		g_acAppliedEpoch[g_acAppliedCount] = epochs[i];
		g_acAppliedCount++;
	}
	copy(g_acGeneration, charsmax(g_acGeneration), generation);
	g_acListApplied = true;

	// Drop anyone already on the server whom a new entry covers.
	if (added)
	{
		remove_task(TASK_AC_BAN_DROP);
		set_task(0.5, "task_ac_ban_drop", TASK_AC_BAN_DROP);
	}

	log_amx("[KTP] AC_BANLIST_APPLIED generation=%s active=%d added=%d removed=%d expired=%d malformed=%d",
		generation[0] ? generation : "(none)", g_acAppliedCount, added, removed, skippedExpired, malformed);
}

// The central list first: it is the one an in-game .unban cannot lift.
ban_source(const sid[])
{
	if (ac_is_applied(sid))
		return BAN_CENTRAL;
	if (game_ban_active(sid))
		return BAN_ADMIN;
	return BAN_NONE;
}

drop_if_banned(id)
{
	if (!is_user_connected(id) || is_user_bot(id) || is_user_hltv(id))
		return;

	new auth[35];
	get_user_authid(id, auth, charsmax(auth));
	new source = ban_source(auth);
	if (source == BAN_NONE)
		return;

	new name[32], ip[22];
	get_user_name(id, name, charsmax(name));
	get_user_ip(id, ip, charsmax(ip), 1);
	if (source == BAN_CENTRAL)
	{
		log_amx("[KTP] AC_BANLIST_DROPPED '%s' <%s> (%s)", name, auth, ip);
		ktp_drop_client(id, "Banned (KTP central ban list)");
		return;
	}

	new epoch = g_gameBanEpoch[game_ban_find(auth)];
	new left[32], dropReason[64];
	if (epoch == 0)
	{
		copy(left, charsmax(left), "permanent");
		copy(dropReason, charsmax(dropReason), "Banned by admin (permanent)");
	}
	else
	{
		// At least one minute, so a ban expiring this second never reads "permanent".
		new remaining = epoch - get_systime();
		format_duration(max(1, (remaining + 59) / 60), left, charsmax(left));
		formatex(dropReason, charsmax(dropReason), "Banned by admin (%s left)", left);
	}
	log_amx("[KTP] ADMIN_BAN_DROPPED '%s' <%s> (%s) %s", name, auth, ip, left);
	ktp_drop_client(id, dropReason);
}

public task_ac_ban_drop()
{
	new players[32], num;
	get_players(players, num, "ch");
	for (new i = 0; i < num; i++)
		drop_if_banned(players[i]);
}

public task_ac_drop_player(taskid)
{
	drop_if_banned(taskid - TASK_AC_DROP_BASE);
}
