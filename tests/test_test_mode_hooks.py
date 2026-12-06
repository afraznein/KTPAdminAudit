"""The KTP_TEST_MODE rcons Tier 2 drives (KTPInfrastructure tests/integration/test_admin_ban_reconnect.py).

Tier 2's fake clients authorize as BOT and the join check skips bots, so the reconnect case
bans, checks and unbans an id with no player behind it. The reply lines are its contract.
"""
import re

import pytest

from tests._pawn_sim import SOURCE, Sim, _strip_comments
from tests.test_audit_hooks import (BANS_FILE, OTHER, OTHER_SID, TARGET, TARGET_SID, arm,
                                    central_list, join, restart)

REPLY = re.compile(r"KTP_AUDIT_TEST: (?P<kind>\w+) sid=(?P<sid>\S+) (?P<key>\w+)=(?P<value>\w+)")
SERVER = 0


@pytest.fixture
def sim():
    return arm(Sim())


def rcon(sim, *argv):
    """One rcon from the server console; returns the parsed reply, as the Tier 2 case reads it."""
    sim.argv = list(argv)
    sim.console.clear()
    sim.call({"amx_ktp_audit_test_ban": "cmd_test_ban",
              "amx_ktp_audit_test_join": "cmd_test_join",
              "amx_ktp_audit_test_unban": "cmd_test_unban"}[argv[0]], [SERVER, sim.g["ADMIN_RCON"], 0])
    sim.run_tasks()
    m = REPLY.search("\n".join(sim.console))
    return m.groupdict() if m else None


def verdict(sim, sid):
    return rcon(sim, "amx_ktp_audit_test_join", sid)["value"]


def test_ban_join_unban_round_trip(sim):
    assert verdict(sim, TARGET_SID) == "none"
    assert rcon(sim, "amx_ktp_audit_test_ban", TARGET_SID, "0") == {
        "kind": "ban", "sid": TARGET_SID, "key": "recorded", "value": "1"}
    assert verdict(sim, TARGET_SID) == "admin"
    assert verdict(sim, OTHER_SID) == "none"      # control
    assert rcon(sim, "amx_ktp_audit_test_unban", TARGET_SID)["value"] == "1"
    assert verdict(sim, TARGET_SID) == "none"
    assert rcon(sim, "amx_ktp_audit_test_unban", TARGET_SID)["value"] == "0"


def test_the_join_verdict_is_what_the_join_check_does(sim):
    rcon(sim, "amx_ktp_audit_test_ban", TARGET_SID, "60")
    assert verdict(sim, TARGET_SID) == "admin"
    assert join(sim, TARGET, TARGET_SID) == ["Banned by admin (1 hour left)"]
    assert verdict(sim, OTHER_SID) == "none"
    assert join(sim, OTHER, OTHER_SID) == []


def test_a_test_ban_is_recorded_and_survives_a_restart(sim):
    rcon(sim, "amx_ktp_audit_test_ban", TARGET_SID, "0")
    assert sim.files[BANS_FILE].startswith(f"{TARGET_SID}|0|SERVER|")
    assert verdict(restart(sim), TARGET_SID) == "admin"


def test_a_test_unban_rewrites_the_record(sim):
    rcon(sim, "amx_ktp_audit_test_ban", TARGET_SID, "0")
    rcon(sim, "amx_ktp_audit_test_unban", TARGET_SID)
    assert TARGET_SID not in sim.files[BANS_FILE]
    assert verdict(restart(sim), TARGET_SID) == "none"


def test_a_timed_test_ban_expires(sim):
    rcon(sim, "amx_ktp_audit_test_ban", TARGET_SID, "1")
    sim.systime += 61
    assert verdict(sim, TARGET_SID) == "none"


def test_the_central_list_wins_over_a_test_unban(sim):
    rcon(sim, "amx_ktp_audit_test_ban", TARGET_SID, "0")
    central_list(sim, "1000001", [(TARGET_SID, 0)])
    assert verdict(sim, TARGET_SID) == "central"
    assert rcon(sim, "amx_ktp_audit_test_unban", TARGET_SID)["value"] == "0"
    # Refused whole, as .unban is: the admin ban underneath is still there.
    central_list(sim, "1000002", [])
    assert verdict(sim, TARGET_SID) == "admin"


@pytest.mark.parametrize("argv", [
    ("amx_ktp_audit_test_ban", "STEAM_0:1:2;quit", "0"),
    ("amx_ktp_audit_test_ban", TARGET_SID, "-5"),
    ("amx_ktp_audit_test_ban", TARGET_SID, "abc"),
    ("amx_ktp_audit_test_join", "BOT"),
    ("amx_ktp_audit_test_unban", "STEAM_0:1:2|x"),
])
def test_bad_arguments_are_refused_and_record_nothing(sim, argv):
    assert rcon(sim, *argv) is None
    assert any("KTP_AUDIT_TEST: ERROR" in line for line in sim.console)
    assert BANS_FILE not in sim.files


def test_a_client_without_rcon_cannot_run_them(sim):
    sim.argv = ["amx_ktp_audit_test_ban", TARGET_SID, "0"]
    sim.call("cmd_test_ban", [TARGET, sim.g["ADMIN_RCON"], 0])
    sim.run_tasks()
    assert sim.console == [] and BANS_FILE not in sim.files


def test_the_hooks_are_test_mode_only():
    code = _strip_comments(SOURCE.read_text(encoding="utf-8"))
    test_blocks = re.findall(r"#if defined KTP_TEST_MODE\n(.*?)#endif", code, re.S)
    inside = "".join(test_blocks)
    for name in ("amx_ktp_audit_test_", "public cmd_test_ban", "public cmd_test_join",
                 "public cmd_test_unban"):
        assert name in inside, name
    outside = re.sub(r"#if defined KTP_TEST_MODE\n.*?#endif", "", code, flags=re.S)
    assert "amx_ktp_audit_test_" not in outside and "cmd_test_" not in outside


def test_a_test_build_reports_a_marked_version():
    code = SOURCE.read_text(encoding="utf-8")
    m = re.search(r'#if defined KTP_TEST_MODE\n#define PLUGIN_VERSION "([^"]+)"\n#else\n'
                  r'#define PLUGIN_VERSION "([^"]+)"\n#endif', code)
    assert m and m.group(1) == m.group(2) + "+test"
