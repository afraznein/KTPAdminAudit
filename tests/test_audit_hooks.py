"""Behaviour tests for the rcon and console audit hooks, run on the plugin's own source."""
import re

import pytest

from tests._pawn_sim import SOURCE, Sim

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
])
def test_name_ends_where_the_engine_tokenizer_ends_it(sim, command, name):
    rcon(sim, command)
    assert sim.logs[0] == f"[KTP] RCON: {name} from {IP}"


def test_command_names_compare_case_insensitively(sim):
    rcon(sim, "BanId 0 STEAM_0:0:5")
    assert len(sim.embeds) == 1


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
