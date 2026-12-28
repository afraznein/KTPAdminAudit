"""Behaviour tests for the rcon and console audit hooks, run on the plugin's own source."""
import re

import pytest

from tests._pawn_sim import CONFIGS_DIR, SOURCE, Sim, Source

SECRET = "s3cr3tVALUEzz"
IP = "203.0.113.7:27005"


@pytest.fixture
def sim():
    return Sim()


def _everything(sim):
    return "\n".join(sim.logs + [t + "\n" + d for t, d in sim.embeds])


def rcon(sim, command, valid=True):
    sim.call("hook_SV_Rcon", [command, IP, valid])


def console(sim, name, source=1):
    sim.call("hook_ExecuteServerStringCmd", [name, source, 0])


# ---- rcon: every command logged, never a password ----

@pytest.mark.parametrize("command", [
    f"rcon_password {SECRET}",
    f"RCON_PASSWORD {SECRET}",
    f"sv_password {SECRET}",
    f'"rcon_password" {SECRET}',
    f'alias x "rcon_password {SECRET}"',
    f"amx_cvar rcon_password {SECRET}",
    f"amx_cvar sv_password {SECRET}",
    f"banid 0 STEAM_0:0:1 password {SECRET}",
    f"exec {SECRET}_password.cfg",
    f"rcon_password\t{SECRET}",
    f"sv_password\n{SECRET}",
    f'"rcon_password {SECRET}',
    f'"rcon_password"\t{SECRET}',
])
def test_password_argument_never_logged_or_posted(sim, command):
    rcon(sim, command)
    assert SECRET not in _everything(sim)
    assert any(line.startswith("[KTP] RCON: ") and line.endswith(f" from {IP}") for line in sim.logs)


def test_allowed_arguments_do_reach_the_embed(sim):
    # Control for the test above: without it, an embed that never shows any
    # argument would pass the password test for the wrong reason.
    rcon(sim, "banid 0 STEAM_0:0:123")
    assert sim.embeds and "STEAM_0:0:123" in sim.embeds[0][1]
    assert "STEAM_0:0:123" not in "\n".join(sim.logs)


def test_password_setter_still_posts_its_name(sim):
    rcon(sim, f"sv_password {SECRET}")
    assert len(sim.embeds) == 1
    assert "sv_password" in sim.embeds[0][1] and "arguments not shown" in sim.embeds[0][1]


def test_every_successful_command_is_logged_but_only_the_short_list_posts(sim):
    rcon(sim, "status")
    rcon(sim, "amx_ktp_versions")
    assert sim.logs == [f"[KTP] RCON: status from {IP}", f"[KTP] RCON: amx_ktp_versions from {IP}"]
    assert sim.embeds == []


@pytest.mark.parametrize("command,name", [
    ("status", "status"), ("  status  ", "status"), ('"status"', "status"),
    ("banid\t0 STEAM_0:0:1", "banid"), ("rcon_password\tx", "rcon_password"),
    ('"rcon_password x', "rcon_password"), ("", "(empty)"),
    ("rcon_password(x", "rcon_password"), ("quit(", "quit"), ("map{x}", "map"),
    ("exec)a", "exec"), ("alias'x", "alias"), ("banid,0", "banid"), ("sv_password:x", "sv_password"),
    ("(quit", "("), (":x", ":"),
])
def test_name_ends_where_the_engine_tokenizer_ends_it(sim, command, name):
    rcon(sim, command)
    assert sim.logs[0] == f"[KTP] RCON: {name} from {IP}"


def test_password_glued_on_with_a_word_break_still_posts_the_setter(sim):
    rcon(sim, f"rcon_password({SECRET}")
    assert len(sim.embeds) == 1 and "rcon_password" in sim.embeds[0][1]
    assert SECRET not in _everything(sim)


def test_quit_with_a_word_break_is_blocked_not_reported_as_console(sim):
    # The engine reads `quit(` as quit and refuses it; the console hook then
    # sees quit, which the rcon marker must cover.
    rcon(sim, "quit(")
    console(sim, "quit")
    assert [t for t, _ in sim.embeds] == ["<:KTP:1002382703020212245> RCON Quit BLOCKED"]


def test_command_names_compare_case_insensitively(sim):
    rcon(sim, "BanId 0 STEAM_0:0:5")
    assert len(sim.embeds) == 1


@pytest.mark.parametrize("command", ["banid 0 STEAM_0:0:1", "removeid STEAM_0:0:1",
                                     "addip 0 198.51.100.9", "REMOVEIP 198.51.100.9"])
def test_ban_filter_commands_post_as_refused_attempts(sim, command):
    rcon(sim, command)
    assert len(sim.embeds) == 1
    assert "ban command attempt (refused by engine)" in sim.embeds[0][0]


@pytest.mark.parametrize("command", ["changelevel dod_anzio", "map dod_avalanche", "exec server.cfg"])
def test_commands_the_engine_runs_still_post_as_commands(sim, command):
    rcon(sim, command)
    assert len(sim.embeds) == 1 and sim.embeds[0][0].endswith("RCON Command")


def test_restart_embed_says_the_engine_refuses_it(sim):
    rcon(sim, "_restart")
    assert len(sim.embeds) == 1
    assert "refused by engine" in sim.embeds[0][0]


def test_failed_auth_is_not_logged_as_a_command(sim):
    sim.as_native.add("record_rcon_failure")
    sim.native = _wrap_native(sim, {"record_rcon_failure"})
    rcon(sim, "quit", valid=False)
    assert not any(line.startswith("[KTP] RCON: ") for line in sim.logs)


def _wrap_native(sim, recorded):
    inner = sim.native

    def native(name, args, out):
        if name in recorded:
            sim.logs.append(f"<{name}>")
            return 0
        return inner(name, args, out)
    return native


# ---- console: the command buffer is console unless an rcon just ran it ----

def test_console_quit_from_the_command_buffer_is_audited(sim):
    console(sim, "quit")
    assert len(sim.embeds) == 1 and "Console Server Control" in sim.embeds[0][0]
    assert "Console / command buffer" in sim.embeds[0][1]


def test_the_command_an_rcon_runs_is_not_reported_twice(sim):
    rcon(sim, "quit")
    posted = len(sim.embeds)
    console(sim, "quit")
    assert len(sim.embeds) == posted
    console(sim, "quit")   # the next one is a real console command again
    assert len(sim.embeds) == posted + 1


def test_a_stale_rcon_marker_does_not_hide_a_later_console_quit(sim):
    rcon(sim, "status")
    sim.now += 0.05
    console(sim, "quit")
    assert any("Console Server Control" in t for t, _ in sim.embeds)


def test_any_later_command_clears_the_rcon_marker(sim):
    rcon(sim, "quit")
    console(sim, "say", source=0)   # the rcon command never reached the hook
    console(sim, "quit")
    assert any("Console Server Control" in t for t, _ in sim.embeds)


def test_rcon_marker_only_matches_its_own_command(sim):
    rcon(sim, "status")
    console(sim, "quit")   # same frame, different command
    assert any("Console Server Control" in t for t, _ in sim.embeds)


def test_client_string_commands_are_ignored(sim):
    console(sim, "quit", source=0)
    assert sim.embeds == [] and sim.logs == []


@pytest.mark.parametrize("hhmm,posted", [("0254", True), ("0255", False), ("0300", False),
                                         ("0319", False), ("0320", True), ("1500", True)])
def test_nightly_restart_window_is_logged_but_not_posted(sim, hhmm, posted):
    sim.clock_hhmm = hhmm
    console(sim, "quit")
    assert bool(sim.embeds) is posted
    assert any(line.startswith("[KTP] CONSOLE: 'quit'") for line in sim.logs)


def test_own_restart_is_skipped_once(sim):
    sim.g["g_ownControlPending"] = "_restart"
    console(sim, "_restart")
    assert sim.embeds == [] and sim.g["g_ownControlPending"] == ""
    console(sim, "_restart")
    assert len(sim.embeds) == 1


# ---- live-match confirm for .restart / .quit ----

def gate(sim, args, pid=1):
    sim.say_args = args
    return sim.call("control_gate", [pid, "restart"])


def test_no_match_goes_straight_through(sim):
    assert gate(sim, ".restart") == sim.g["CONTROL_GO"]


def test_live_match_needs_confirm_inside_the_window(sim):
    sim.match_live = True
    assert gate(sim, ".restart") == sim.g["CONTROL_HOLD"]
    sim.now += 9.0
    assert gate(sim, ".restart confirm") == sim.g["CONTROL_GO_LIVE"]


def test_confirm_after_the_window_is_refused(sim):
    sim.match_live = True
    gate(sim, ".restart")
    sim.now += 10.5
    assert gate(sim, ".restart confirm") == sim.g["CONTROL_HOLD"]


def test_confirm_without_a_prompt_is_refused(sim):
    sim.match_live = True
    assert gate(sim, ".restart confirm") == sim.g["CONTROL_HOLD"]


def test_prompt_from_a_previous_map_has_expired(sim):
    sim.match_live = True
    sim.now = 500.0
    gate(sim, ".restart")
    sim.now = 3.0          # gametime restarts per map
    assert gate(sim, ".restart confirm") == sim.g["CONTROL_HOLD"]


# ---- static checks on the source ----

def test_task_ids_are_unique_and_clear_of_per_player_ranges():
    code = SOURCE.read_text(encoding="utf-8")
    ids = {m.group(1): int(m.group(2)) for m in re.finditer(r"^#define (TASK_\w+)\s+(\d+)", code, re.M)}
    assert len(ids) >= 2
    bases = {k: v for k, v in ids.items() if k.endswith("_BASE")}
    singles = {k: v for k, v in ids.items() if k not in bases}
    assert len(set(singles.values())) == len(singles), singles
    taken = set()
    for name, base in bases.items():
        span = set(range(base + 1, base + 33))
        assert not span & taken, name
        taken |= span
    assert not taken & set(singles.values())


# ---- central ban list: Discord posts only for a refusal ----

def verdict(sim, generation, parsed, declared, capped=False):
    return sim.call("ac_banlist_accepted", [generation, parsed, declared, capped])


def test_accepted_list_posts_nothing(sim):
    assert verdict(sim, "7000001", 12, 12) is True
    assert verdict(sim, "7000002", 0, 0) is True
    assert sim.embeds == []


def test_incomplete_list_posts_one_embed(sim):
    sim.g["g_acAppliedCount"] = 11
    assert verdict(sim, "7000003", 9, 12) is False
    assert len(sim.embeds) == 1
    title, body = sim.embeds[0]
    assert "REFUSED" in title
    assert "KTP - Test 1" in body and "generation 7000003" in body
    assert "INCOMPLETE (9 rows read, 12 declared)" in body and "(11 entries)" in body
    assert "newest ban row id 7, 3 revoked" in body
    assert "Acting admin" not in body and "AC API audit" not in body
    assert any("AC_BANLIST_INCOMPLETE" in line for line in sim.logs)


def test_missing_terminator_is_incomplete(sim):
    assert verdict(sim, "7000003", 9, -1) is False
    assert len(sim.embeds) == 1 and "no END terminator" in sim.embeds[0][1]


def test_capped_list_posts_one_embed_as_capped(sim):
    # The read stops at the cap before the terminator, so declared is -1 here.
    assert verdict(sim, "7000004", sim.g["MAX_AC_BANS"], -1, True) is False
    assert len(sim.embeds) == 1
    assert f"CAPPED (more than {sim.g['MAX_AC_BANS']} entries)" in sim.embeds[0][1]
    assert any("AC_BANLIST_CAPPED" in line for line in sim.logs)
    assert not any("AC_BANLIST_INCOMPLETE" in line for line in sim.logs)


def test_each_distinct_refusal_posts_its_own_embed(sim):
    verdict(sim, "7000005", 9, 12)
    verdict(sim, "7000006", 3, 14)
    verdict(sim, "7000007", 256, -1, True)
    assert len(sim.embeds) == 3


def test_the_poll_rereading_one_refused_file_posts_and_logs_once(sim):
    for _ in range(5):
        assert verdict(sim, "7000008", 9, 12) is False
    assert len(sim.embeds) == 1
    assert sum("AC_BANLIST_INCOMPLETE" in line for line in sim.logs) == 1
    verdict(sim, "7000012", 9, 12)    # control: a new refused file logs again
    assert sum("AC_BANLIST_INCOMPLETE" in line for line in sim.logs) == 2


def test_same_refusal_after_an_accepted_list_posts_again(sim):
    verdict(sim, "7000009", 9, 12)
    verdict(sim, "7000010", 12, 12)
    verdict(sim, "7000009", 9, 12)
    assert len(sim.embeds) == 2


def test_refusal_embed_carries_no_secret(sim):
    sim.cvars["rcon_password"] = SECRET
    sim.cvars["sv_password"] = SECRET
    verdict(sim, "7000011", 1, 2)
    assert sim.embeds and SECRET not in _everything(sim)


@pytest.mark.parametrize("generation,pair", [
    ("2148000003", "newest ban row id 2148, 3 revoked"),
    ("9223372036854775807", "newest ban row id 9223372036854, 775807 revoked"),
    ("42", "newest ban row id 0, 42 revoked"),
    ("", "no generation in the header"),
])
def test_refusal_embed_decodes_the_generation(sim, generation, pair):
    verdict(sim, generation, 9, 12)
    assert pair in sim.embeds[0][1]


def test_refusal_embed_counts_malformed_rows(sim):
    sim.call("ac_banlist_accepted", ["2148000003", 9, 10, False, 1])
    assert "9 rows read, 10 declared, 1 malformed row skipped" in sim.embeds[0][1]


def test_refresh_passes_the_malformed_count_to_the_embed(sim):
    sim.files[f"{CONFIGS_DIR}/ktp_ac_bans.ini"] = (
        "; version=1 generation=2148000003 rows=2 rendered_utc=x\n"
        "STEAM_0:0:1|0|ok\nnot-a-steamid|0|bad\n; END rows=2 generation=2148000003\n")
    sim.call("refresh_ac_ban_list", [])
    body = sim.embeds[0][1]
    assert "1 rows read, 2 declared, 1 malformed row skipped" in body
    assert "newest ban row id 2148, 3 revoked" in body


def test_refresh_posts_only_through_the_refusal_path():
    # Pin the shape as well as running it: the verdict gates the generation
    # compare, and nothing in the refresh posts (other than through the refusal
    # and missing-file helpers) or reaches the engine.
    code = SOURCE.read_text(encoding="utf-8")
    start = code.index("\nrefresh_ac_ban_list(")
    body = code[start:code.index("\nban_source(", start)]
    assert "ktp_discord" not in body and "server_cmd" not in body
    assert body.index("if (!ac_banlist_accepted(") < body.rindex("ac_generation_applied(generation)")


# ---- bans are enforced by the plugin at join (the engine refuses banid) ----

ADMIN, TARGET, OTHER = 1, 2, 3
ADMIN_SID, TARGET_SID, OTHER_SID = "STEAM_0:0:100", "STEAM_0:1:777", "STEAM_0:0:888"
BANS_FILE = f"{CONFIGS_DIR}/ktp_timed_bans.ini"
AC_FILE = f"{CONFIGS_DIR}/ktp_ac_bans.ini"


def seat(sim, pid, auth, flags=0):
    sim.players[pid] = {"auth": auth, "name": f"P{pid}", "connected": True, "flags": flags}


def arm(sim):
    seat(sim, ADMIN, ADMIN_SID, sim.g["ADMIN_BAN"])
    seat(sim, TARGET, TARGET_SID)
    seat(sim, OTHER, OTHER_SID)
    return sim


@pytest.fixture
def bans(sim):
    return arm(sim)


def ban(sim, minutes, target=TARGET, flush=True):
    sim.g["g_menuTargetAuth"][ADMIN] = sim.players[target]["auth"]
    sim.call("execute_ban", [ADMIN, target, minutes])
    if flush:
        sim.run_tasks()


def join(sim, pid, auth):
    """Connect pid with auth the usual way round: authorized while still
    loading (not in game), then put in server. Returns the drop reasons."""
    seat(sim, pid, auth)
    sim.players[pid]["connected"] = False
    sim.drops.clear()
    sim.call("client_authorized", [pid])
    sim.run_tasks()
    sim.players[pid]["connected"] = True
    sim.call("client_putinserver", [pid])
    sim.run_tasks()
    return [reason for who, reason in sim.drops if who == pid]


def unban(sim, sid):
    sim.say_args = f".unban {sid}"
    sim.call("cmd_unban", [ADMIN])
    sim.run_tasks()


def restart(sim):
    """A new process: fresh globals, the same disk and clock."""
    fresh = arm(Sim(Source(text=sim.src.raw)))
    fresh.files = sim.files
    fresh.systime = sim.systime
    fresh.call("plugin_cfg", [])
    fresh.run_tasks()
    return fresh


def central_list(sim, generation, rows):
    body = "".join(f"{sid}|{epoch}|test\n" for sid, epoch in rows)
    sim.files[AC_FILE] = (f"; version=1 generation={generation} rows={len(rows)} rendered_utc=x\n"
                          f"{body}; END rows={len(rows)} generation={generation}\n")
    sim.call("refresh_ac_ban_list", [])
    sim.run_tasks()


def mutated(old, new):
    raw = SOURCE.read_text(encoding="utf-8")
    assert raw.count(old) == 1, old
    return arm(Sim(Source(text=raw.replace(old, new))))


@pytest.fixture
def small(sim):
    """The admin-ban table cut to 256, so the cap tests stay quick."""
    return mutated("#define MAX_TIMED_BANS 1024", "#define MAX_TIMED_BANS 256")


def test_ban_then_reconnect_is_dropped_at_join(bans):
    ban(bans, 0)
    assert bans.drops == [(TARGET, "Banned by admin (permanent)")]
    assert join(bans, TARGET, TARGET_SID) == ["Banned by admin (permanent)"]
    assert join(bans, OTHER, OTHER_SID) == []   # control: an unbanned id joins
    assert any("ADMIN_BAN_DROPPED" in line for line in bans.logs)


def test_the_engine_is_never_asked_to_ban(bans):
    ban(bans, 60)
    join(bans, TARGET, TARGET_SID)
    unban(bans, TARGET_SID)
    central_list(bans, "1000001", [(OTHER_SID, 0)])
    central_list(bans, "1000002", [])
    assert bans.server_cmds == []


def test_no_engine_ban_command_is_left_in_the_source():
    code = SOURCE.read_text(encoding="utf-8")
    assert not re.search(r'server_cmd\("(banid|removeid|writeid)', code)


def test_ban_embed_claims_no_engine_filter(bans):
    ban(bans, 1440)
    title, body = bans.embeds[-1]
    assert "Admin BAN" in title and "**Duration:** 1 day" in body
    assert "this server only (KTP - Test 1)" in body
    assert not re.search(r"banid|filter|engine", body, re.I)


def test_timed_ban_holds_until_it_expires(bans):
    ban(bans, 60)
    assert join(bans, TARGET, TARGET_SID) == ["Banned by admin (1 hour left)"]
    bans.systime += 1800
    assert join(bans, TARGET, TARGET_SID) == ["Banned by admin (30 minutes left)"]
    bans.systime += 1801
    assert join(bans, TARGET, TARGET_SID) == []


def test_unban_lets_the_player_back_in(bans):
    ban(bans, 0)
    unban(bans, TARGET_SID)
    assert join(bans, TARGET, TARGET_SID) == []
    title, body = bans.embeds[-1]
    assert "UNBAN" in title and "admin ban lifted" in body
    assert not re.search(r"removeid|writeid", body)
    assert TARGET_SID not in bans.files[BANS_FILE]
    assert join(restart(bans), TARGET, TARGET_SID) == []


def test_unban_of_an_id_with_no_ban_says_so(bans):
    unban(bans, OTHER_SID)
    assert "no active admin ban" in bans.embeds[-1][1]


def test_bans_survive_a_restart(bans):
    ban(bans, 0)
    ban(bans, 60, target=OTHER)
    after = restart(bans)
    assert join(after, TARGET, TARGET_SID) == ["Banned by admin (permanent)"]
    assert join(after, OTHER, OTHER_SID) == ["Banned by admin (1 hour left)"]


def test_an_expired_ban_is_pruned_at_restart(bans):
    ban(bans, 60)
    bans.systime += 3601
    after = restart(bans)
    assert join(after, TARGET, TARGET_SID) == []
    assert TARGET_SID not in after.files[BANS_FILE]
    assert any("TIMED_BAN_EXPIRED" in line for line in after.logs)


def test_a_ban_just_before_a_map_change_is_kept(bans):
    ban(bans, 0, flush=False)
    bans.tasks.clear()                 # the changelevel clears every task
    bans.call("plugin_cfg", [])
    assert TARGET_SID in bans.files[BANS_FILE]
    assert join(bans, TARGET, TARGET_SID) == ["Banned by admin (permanent)"]


def test_invalid_steamid_is_kick_only(bans):
    seat(bans, TARGET, "STEAM_ID_PENDING")
    ban(bans, 0)
    assert "Admin KICK (invalid SteamID)" in bans.embeds[-1][0]
    assert bans.g["g_gameBanCount"] == 0 and BANS_FILE not in bans.files


def fill_ban_table(sim, epoch):
    for i in range(sim.g["MAX_TIMED_BANS"]):
        sim.g["g_gameBanSid"][i] = f"STEAM_0:0:{50000 + i}"
        sim.g["g_gameBanEpoch"][i] = epoch
    sim.g["g_gameBanCount"] = sim.g["MAX_TIMED_BANS"]


def test_full_table_reports_a_kick_not_a_ban(bans):
    fill_ban_table(bans, 0)
    ban(bans, 0)
    assert "admin ban table full" in bans.embeds[-1][0]
    assert "ban not enforced" in bans.embeds[-1][1]
    assert BANS_FILE not in bans.files
    assert join(bans, TARGET, TARGET_SID) == []


def test_full_table_reuses_an_expired_slot(bans):
    fill_ban_table(bans, bans.systime + 600)
    bans.g["g_gameBanEpoch"][7] = bans.systime - 1
    ban(bans, 0)
    assert bans.embeds[-1][0].endswith("Admin BAN")
    assert join(bans, TARGET, TARGET_SID) == ["Banned by admin (permanent)"]


def test_unban_of_a_central_ban_is_refused(bans):
    central_list(bans, "1000001", [(TARGET_SID, 0)])
    unban(bans, TARGET_SID)
    assert join(bans, TARGET, TARGET_SID) == ["Banned (KTP central ban list)"]


def test_central_addition_drops_a_connected_player(bans):
    central_list(bans, "1000001", [(TARGET_SID, 0)])
    assert (TARGET, "Banned (KTP central ban list)") in bans.drops
    assert (OTHER, "Banned (KTP central ban list)") not in bans.drops


def test_central_ban_lapsing_keeps_an_admin_ban(bans):
    ban(bans, 0)
    central_list(bans, "1000001", [(TARGET_SID, bans.systime + 600), (OTHER_SID, bans.systime + 600)])
    assert join(bans, TARGET, TARGET_SID) == ["Banned (KTP central ban list)"]
    bans.systime += 601
    assert join(bans, TARGET, TARGET_SID) == ["Banned by admin (permanent)"]
    assert join(bans, OTHER, OTHER_SID) == []    # control: central-only ban lapsed
    central_list(bans, "2000000", [])            # and a revocation
    assert join(bans, TARGET, TARGET_SID) == ["Banned by admin (permanent)"]


# ---- central list generation: 64-bit, compared as text ----

@pytest.mark.parametrize("first,second", [
    ("2147483647", "2148000001"),
    ("2148000001", "2148000002"),
    ("9223372036854775806", "9223372036854775807"),
])
def test_generation_change_past_32_bits_is_applied(bans, first, second):
    central_list(bans, first, [(OTHER_SID, 0)])
    central_list(bans, second, [(OTHER_SID, 0), (TARGET_SID, 0)])
    assert bans.g["g_acGeneration"] == second
    assert join(bans, TARGET, TARGET_SID) == ["Banned (KTP central ban list)"]


def test_unchanged_generation_is_not_reapplied(bans):
    central_list(bans, "2148000001", [(OTHER_SID, 0)])
    central_list(bans, "2148000001", [(OTHER_SID, 0)])
    assert sum("AC_BANLIST_APPLIED generation=2148000001" in line for line in bans.logs) == 1


# ---- mutation checks: each scenario fails when its fix is taken out ----

def test_join_scenario_fails_without_admin_ban_enforcement():
    m = mutated("if (ban_source(auth) != BAN_NONE && !task_exists",
                "if (ac_is_applied(auth) && !task_exists")
    ban(m, 0)
    assert join(m, TARGET, TARGET_SID) == []


def test_generation_scenario_fails_with_a_32_bit_compare():
    m = mutated("generation[0] && equal(generation, g_acGeneration)",
                "generation[0] && str_to_num(generation) == str_to_num(g_acGeneration)")
    central_list(m, "2148000001", [(OTHER_SID, 0)])
    central_list(m, "2148000002", [(OTHER_SID, 0), (TARGET_SID, 0)])
    assert join(m, TARGET, TARGET_SID) == []


# ---- both join points are needed ----

def test_authorized_before_ingame_is_dropped_at_putinserver(bans):
    ban(bans, 0)
    seat(bans, TARGET, TARGET_SID)
    bans.players[TARGET]["connected"] = False
    bans.drops.clear()
    bans.call("client_authorized", [TARGET])
    bans.run_tasks()                       # fires while loading: nothing to drop yet
    assert bans.drops == []
    bans.players[TARGET]["connected"] = True
    bans.call("client_putinserver", [TARGET])
    bans.run_tasks()
    assert bans.drops == [(TARGET, "Banned by admin (permanent)")]


def test_pending_steamid_at_putinserver_is_dropped_at_authorize(bans):
    ban(bans, 0)
    seat(bans, TARGET, "STEAM_ID_PENDING")
    bans.drops.clear()
    bans.call("client_putinserver", [TARGET])
    bans.run_tasks()
    assert bans.drops == []
    bans.players[TARGET]["auth"] = TARGET_SID
    bans.call("client_authorized", [TARGET])
    bans.run_tasks()
    assert bans.drops == [(TARGET, "Banned by admin (permanent)")]


def test_drop_reason_never_reads_permanent_for_a_timed_ban(bans):
    ban(bans, 1)
    bans.systime += 59
    assert join(bans, TARGET, TARGET_SID) == ["Banned by admin (1 minute left)"]


# ---- the record file is never truncated by the table cap ----

def write_records(sim, rows):
    sim.files[BANS_FILE] = "".join(f"{sid}|{epoch}|{ADMIN_SID}|t|a\n" for sid, epoch in rows)


def record_ids(sim):
    return [line.split("|")[0] for line in sim.files[BANS_FILE].splitlines() if line]


def test_expired_lines_do_not_crowd_out_live_bans(small):
    perm = [(f"STEAM_0:0:{10000 + i}", 0) for i in range(250)]
    stale = [(f"STEAM_0:0:{20000 + i}", small.systime - 10) for i in range(6)]
    write_records(small, perm + stale)
    for pid, sid in ((TARGET, TARGET_SID), (OTHER, OTHER_SID), (4, "STEAM_0:1:999")):
        seat(small, pid, sid)
        ban(small, 0, target=pid)       # appended after the expired lines
    final = restart(small)
    assert final.g["g_gameBanCount"] == 253
    ids = record_ids(final)
    assert len(ids) == 253 and set(ids) == {sid for sid, _ in perm} | {TARGET_SID, OTHER_SID, "STEAM_0:1:999"}
    assert join(final, TARGET, TARGET_SID) == ["Banned by admin (permanent)"]


def test_a_later_expired_line_still_ends_an_earlier_ban(bans):
    write_records(bans, [(TARGET_SID, 0), (TARGET_SID, bans.systime - 10)])
    after = restart(bans)
    assert join(after, TARGET, TARGET_SID) == []
    assert record_ids(after) == []


def test_overflowing_file_is_left_whole_at_boot(small):
    rows = [(f"STEAM_0:0:{30000 + i}", 0) for i in range(300)]
    write_records(small, rows)
    after = restart(small)
    assert len(record_ids(after)) == 300
    assert any("more than 256 live bans" in line for line in after.logs)


def test_unban_rewrite_keeps_a_file_over_the_cap(small):
    rows = [(f"STEAM_0:0:{30000 + i}", 0) for i in range(300)]
    write_records(small, rows)
    unban(small, "STEAM_0:0:30005")
    ids = record_ids(small)
    assert len(ids) == 299 and "STEAM_0:0:30005" not in ids
    assert f"{BANS_FILE}.tmp" not in small.files


def test_join_scenario_fails_without_the_putinserver_check():
    m = mutated("""	ac_check_join(id);

	// Announce""", """
	// Announce""")
    ban(m, 0)
    assert join(m, TARGET, TARGET_SID) == []


def test_pending_scenario_fails_without_the_authorize_check():
    m = mutated("""public client_authorized(id)
{
	ac_check_join(id);
}""", """public client_authorized(id)
{
}""")
    ban(m, 0)
    seat(m, TARGET, "STEAM_ID_PENDING")
    m.call("client_putinserver", [TARGET])
    m.players[TARGET]["auth"] = TARGET_SID
    m.drops.clear()
    m.call("client_authorized", [TARGET])
    m.run_tasks()
    assert m.drops == []


# ---- central list: what counts as a row, and what is said about the file ----

@pytest.mark.parametrize("row", [f"{TARGET_SID}||empty", f"{TARGET_SID}|abc|word",
                                 f"{TARGET_SID}|-5|negative", f"{TARGET_SID}|1e9|exponent"])
def test_a_non_numeric_expiry_is_malformed_not_permanent(bans, row):
    # A skipped row leaves the list one short of its declared count, so it is
    # refused whole rather than applied with that row read as permanent.
    bans.files[AC_FILE] = ("; version=1 generation=3000002 rows=2 rendered_utc=x\n"
                           f"{row}\n{OTHER_SID}|0|ok\n; END rows=2 generation=3000002\n")
    bans.call("refresh_ac_ban_list", [])
    bans.run_tasks()
    assert join(bans, TARGET, TARGET_SID) == []
    assert any(line.startswith("[KTP] AC_BANLIST_MALFORMED") and row in line for line in bans.logs)
    assert "INCOMPLETE" in bans.embeds[-1][1] and "1 malformed row skipped" in bans.embeds[-1][1]


def test_a_numeric_expiry_still_applies(bans):
    # Control for the test above: the same file with digits in the field.
    central_list(bans, "3000001", [(TARGET_SID, bans.systime + 600), (OTHER_SID, 0)])
    assert join(bans, TARGET, TARGET_SID) == ["Banned (KTP central ban list)"]
    assert bans.embeds == []


def test_a_row_with_no_pipe_is_logged(bans):
    bans.files[AC_FILE] = ("; version=1 generation=3000003 rows=1 rendered_utc=x\n"
                           "no-pipe-here\n; END rows=1 generation=3000003\n")
    bans.call("refresh_ac_ban_list", [])
    assert any("AC_BANLIST_MALFORMED skipped: 'no-pipe-here'" in line for line in bans.logs)


def test_a_bad_row_is_logged_once_per_generation(bans):
    rows = [(OTHER_SID, 0), ("STEAM_0:0:x", 0)]
    for _ in range(4):
        central_list(bans, "3000004", rows)
    assert sum("AC_BANLIST_MALFORMED" in line for line in bans.logs) == 1
    central_list(bans, "3000005", rows)     # a new generation logs its bad rows again
    assert sum("AC_BANLIST_MALFORMED" in line for line in bans.logs) == 2


def _missing(sim):
    return [e for e in sim.embeds if "MISSING" in e[0]]


def test_a_list_that_disappears_is_reported_once_and_kept(bans):
    central_list(bans, "3000006", [(TARGET_SID, 0)])
    del bans.files[AC_FILE]
    for _ in range(3):
        bans.call("refresh_ac_ban_list", [])
    assert len(_missing(bans)) == 1
    assert "generation 3000006 (1 entries)" in _missing(bans)[0][1]
    assert sum("AC_BANLIST_MISSING" in line for line in bans.logs) == 1
    assert join(bans, TARGET, TARGET_SID) == ["Banned (KTP central ban list)"]


def test_a_list_that_returns_and_vanishes_again_is_reported_again(bans):
    central_list(bans, "3000007", [(TARGET_SID, 0)])
    del bans.files[AC_FILE]
    bans.call("refresh_ac_ban_list", [])
    central_list(bans, "3000007", [(TARGET_SID, 0)])
    del bans.files[AC_FILE]
    bans.call("refresh_ac_ban_list", [])
    assert len(_missing(bans)) == 2


# ---- the poll reads one line while the generation is the applied one ----

def _read_to(sim):
    """How far into the list file the last refresh read."""
    return sim._handles[-1][1]


def test_an_unchanged_list_is_read_only_to_its_header(bans):
    central_list(bans, "3000010", [(TARGET_SID, 0), (OTHER_SID, 0)])
    size = len(bans.files[AC_FILE])
    assert _read_to(bans) == size                  # control: a new list is read whole
    bans.call("refresh_ac_ban_list", [])
    assert _read_to(bans) == bans.files[AC_FILE].index("\n") + 1
    bans.call("refresh_ac_ban_list", [True])       # what each map start does
    assert _read_to(bans) == size


def test_a_damaged_copy_of_the_applied_list_is_reported_once_by_map_starts(bans):
    central_list(bans, "3000011", [(TARGET_SID, 0), (OTHER_SID, 0)])
    bans.files[AC_FILE] = bans.files[AC_FILE].split("; END")[0]
    for _ in range(3):
        bans.call("refresh_ac_ban_list", [True])
        bans.call("refresh_ac_ban_list", [])
    assert sum("REFUSED" in t for t, _ in bans.embeds) == 1
    assert join(bans, TARGET, TARGET_SID) == ["Banned (KTP central ban list)"]


def test_a_refused_list_posts_again_after_the_applied_one_returns(bans):
    good = [(TARGET_SID, 0), (OTHER_SID, 0)]
    for _ in range(2):
        central_list(bans, "3000012", good)
        bans.files[AC_FILE] = "; version=1 generation=3000013 rows=1 rendered_utc=x\n"
        bans.call("refresh_ac_ban_list", [])
    assert sum("REFUSED" in t for t, _ in bans.embeds) == 2


def _counts(sim):
    line = [entry for entry in sim.logs if "AC_BANLIST_APPLIED" in entry][-1]
    return {k: int(v) for k, v in re.findall(r"(active|added|removed|expired)=(\d+)", line)}


def test_a_new_list_is_counted_against_the_previous_one(bans):
    now = bans.systime
    central_list(bans, "3000020", [("STEAM_0:0:1", 0), ("STEAM_0:0:2", now + 60), ("STEAM_0:0:3", 0)])
    assert _counts(bans) == {"active": 3, "added": 3, "removed": 0, "expired": 0}
    bans.systime = now + 61     # :2 has lapsed, so listing it again is an addition
    central_list(bans, "3000021", [("STEAM_0:0:1", 0), ("STEAM_0:0:2", 0), ("STEAM_0:0:4", 0),
                                   ("STEAM_0:0:5", now)])
    assert _counts(bans) == {"active": 3, "added": 2, "removed": 1, "expired": 1}
    assert bans.tries == [None] * len(bans.tries)   # every handle is released


def test_a_long_list_is_not_compared_pairwise(bans):
    rows = [(f"STEAM_0:0:{40000 + i}", 0) for i in range(200)]
    central_list(bans, "3000030", rows)
    calls = {"equal": 0}
    native = bans.native

    def counting(name, args, out):
        calls["equal"] += name == "equal"
        return native(name, args, out)
    bans.native = counting
    bans.files[AC_FILE] = bans.files[AC_FILE].replace("3000030", "3000031")
    bans.call("refresh_ac_ban_list", [])
    assert _counts(bans) == {"active": 200, "added": 0, "removed": 0, "expired": 0}
    assert calls["equal"] < 2 * len(rows)


# ---- .changemap ----

@pytest.fixture
def maps(bans):
    """Map changes recorded instead of drawn: the menu and countdown are stand-ins."""
    bans.g["g_mapCount"] = 1
    bans.g["g_mapList"][0], bans.g["g_mapNames"][0] = "dod_flash", "Flash"
    bans.shown, bans.countdowns = [], []
    native = bans.native

    def record(name, args, out):
        if name == "show_map_menu":
            bans.shown.append(args[0])
            return 0
        if name == "start_changelevel_countdown":
            bans.countdowns.append(bans.g["g_pendingChangeMap"])
            return 0
        return native(name, args, out)
    bans.as_native |= {"show_map_menu", "start_changelevel_countdown"}
    bans.native = record
    return bans


def record_ban(sim, source, sid):
    if source == "central":
        central_list(sim, "5000001", [(sid, 0)])
    else:
        sim.call("game_ban_track", [sid, 0])


@pytest.mark.parametrize("source", ["central", "admin"])
def test_changemap_menu_is_refused_for_a_banned_id(maps, source):
    record_ban(maps, source, TARGET_SID)
    maps.call("cmd_changemap", [TARGET])
    assert maps.shown == [] and "banned" in maps.chat[-1]
    maps.call("cmd_changemap", [OTHER])       # control: anyone else gets the menu
    assert maps.shown == [OTHER]


@pytest.mark.parametrize("source", ["central", "admin"])
def test_a_ban_that_lands_while_the_menu_is_open_stops_the_change(maps, source):
    maps.call("cmd_changemap", [TARGET])
    assert maps.shown == [TARGET]
    record_ban(maps, source, TARGET_SID)
    embeds = len(maps.embeds)
    maps.call("menu_map_handler", [TARGET, 0])
    assert maps.countdowns == [] and not maps.g["g_changeMapInProgress"]
    assert len(maps.embeds) == embeds and "banned" in maps.chat[-1]
    maps.call("menu_map_handler", [OTHER, 0])  # control: anyone else changes the map
    assert maps.countdowns == ["dod_flash"]


def test_changemap_works_again_once_the_ban_is_lifted(maps):
    record_ban(maps, "admin", TARGET_SID)
    unban(maps, TARGET_SID)
    maps.call("cmd_changemap", [TARGET])
    assert maps.shown == [TARGET]


def test_no_list_yet_is_silent(bans):
    for _ in range(3):
        bans.call("refresh_ac_ban_list", [])
    assert bans.embeds == [] and not any("AC_BANLIST" in line for line in bans.logs)


# ---- caps: well past the 256 that froze the list ----

def test_a_central_list_past_256_entries_is_applied(bans):
    rows = [(f"STEAM_0:0:{40000 + i}", 0) for i in range(300)] + [(TARGET_SID, 0)]
    central_list(bans, "4000001", rows)
    assert not any("CAPPED" in t + d for t, d in bans.embeds)
    assert join(bans, TARGET, TARGET_SID) == ["Banned (KTP central ban list)"]


def test_a_central_list_over_the_cap_is_still_refused(bans):
    cap = bans.g["MAX_AC_BANS"]
    central_list(bans, "4000002", [(f"STEAM_0:0:{40000 + i}", 0) for i in range(cap + 1)])
    assert any(f"CAPPED (more than {cap} entries)" in d for _, d in bans.embeds)


def test_a_257th_admin_ban_holds(bans):
    for i in range(256):
        bans.g["g_gameBanSid"][i] = f"STEAM_0:0:{50000 + i}"
        bans.g["g_gameBanEpoch"][i] = 0
    bans.g["g_gameBanCount"] = 256
    ban(bans, 0)
    assert bans.embeds[-1][0].endswith("Admin BAN")
    assert join(bans, TARGET, TARGET_SID) == ["Banned by admin (permanent)"]


# ---- names are not live markdown in an embed ----

MARKDOWN_NAME = "[rules](http://x.test)*b*_`|>#~"
ESCAPED_NAME = "\\[rules\\]\\(http://x.test\\)\\*b\\*\\_\\`\\|\\>\\#\\~"


def kick(sim):
    sim.players[ADMIN]["flags"] = sim.g["ADMIN_KICK"]
    sim.g["g_menuTargetAuth"][ADMIN] = TARGET_SID
    sim.call("execute_kick", [ADMIN, TARGET])


def kick_only_ban(sim):
    sim.players[TARGET]["auth"] = "STEAM_ID_PENDING"
    ban(sim, 0)


def control(command):
    def run(sim):
        sim.players[ADMIN]["flags"] = sim.g["ADMIN_RCON"]
        sim.call(command, [ADMIN])
    return run


def change_map(sim):
    sim.call("execute_changemap", [ADMIN, "dod_flash", "Flash"])


@pytest.mark.parametrize("act, title, names", [
    (kick, "Admin KICK", 2),
    (lambda sim: ban(sim, 0), "Admin BAN", 2),
    (kick_only_ban, "Admin KICK (invalid SteamID)", 2),
    (lambda sim: unban(sim, TARGET_SID), "Admin UNBAN", 1),
    (control("cmd_restart"), "Admin Server Restart", 1),
    (control("cmd_quit"), "Admin Server Shutdown", 1),
    (change_map, "Admin Map Change", 1),
])
def test_names_are_escaped_in_the_embed_only(maps, act, title, names):
    for pid in (ADMIN, TARGET):
        maps.players[pid]["name"] = MARKDOWN_NAME
    act(maps)
    posted = [d for t, d in maps.embeds if t.endswith("> " + title)]
    assert len(posted) == 1
    assert posted[0].count(ESCAPED_NAME) == names and MARKDOWN_NAME not in posted[0]
    # The log is not markdown; it keeps the name as typed.
    assert any(MARKDOWN_NAME in line for line in maps.logs)


@pytest.mark.parametrize("name, maxlen, expected", [
    ("Plain Name 123", 63, "Plain Name 123"),
    ("*" * 31, 63, "\\*" * 31),
    ("ab*", 3, "ab"),       # no room for the pair: a lone backslash would escape what follows
    ("ab*", 4, "ab\\*"),
])
def test_escape_fits_the_buffer(sim, name, maxlen, expected):
    got = {}
    sim.call("escape_markdown", [name, "", maxlen], [None, lambda v: got.update(v=v), None])
    assert got["v"] == expected
