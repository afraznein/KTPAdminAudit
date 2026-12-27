"""Runs the plugin's own Pawn function bodies against Python stand-ins for natives.

A small interpreter for the loop-free subset the audit hooks are written in,
adapted from KTPMatchHandler's tests/config_parse/_pawn_sim.py. Strings are
Python str; array arguments are passed by reference the way Pawn passes them,
and `buf[i]` handed to a string native is the substring from i. Anything
outside the subset (loops, switch, unknown natives) raises, so a hook that grows
one fails loudly instead of being half-simulated.
"""
from __future__ import annotations

import re
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[1] / "KTPAdminAudit.sma"

# Constants the plugin takes from includes.
INCLUDE_CONSTANTS = {
    "HC_CONTINUE": 1, "HC_SUPERCEDE": 4, "EOS": 0,
    "PLUGIN_CONTINUE": 0, "PLUGIN_HANDLED": 1,
    "KTP_DISCORD_COLOR_ORANGE": 0xFF8800, "KTP_DISCORD_COLOR_RED": 0xFF0000,
    "print_chat": 3, "ADMIN_RCON": 1 << 11, "ADMIN_USER": 1 << 25,
    "ADMIN_IMMUNITY": 1 << 0, "ADMIN_KICK": 1 << 2, "ADMIN_BAN": 1 << 3,
    "_": 0, "MAX_PLAYERS": 32,
}

INT32_MAX = 2**31 - 1
INT32_MIN = -2**31
CONFIGS_DIR = "addons/ktpamx/configs"

# Natives whose argument at these positions is a string, so `x[i]` means "from i".
STRING_ARGS = {
    "rcon_token_end": {0},
    "copy": {2}, "contain": {0, 1}, "containi": {0, 1}, "equal": {0, 1}, "equali": {0, 1},
    "strlen": {0}, "str_to_num": {0}, "log_amx": None, "formatex": None, "format": None,
    "fprintf": None,
    "ktp_discord_send_embed_audit": {0, 1}, "client_print": None, "console_print": None,
}


def _strip_comments(text: str) -> str:
    out, i, n = [], 0, len(text)
    while i < n:
        c = text[i]
        if c == '"':
            j = i + 1
            while j < n and text[j] != '"':
                j += 2 if text[j] == "^" else 1
            out.append(text[i:j + 1])
            i = j + 1
        elif c == "'" and i + 2 < n and text[i + 2] == "'":
            out.append(text[i:i + 3])
            i += 3
        elif text.startswith("//", i):
            while i < n and text[i] != "\n":
                i += 1
        elif text.startswith("/*", i):
            j = text.index("*/", i + 2)
            out.append("\n" * text.count("\n", i, j))
            i = j + 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def _brace_block(text: str, open_at: int) -> str:
    depth, i = 0, open_at
    while True:
        c = text[i]
        if c == '"':
            i += 1
            while text[i] != '"':
                i += 2 if text[i] == "^" else 1
        elif c == "'" and text[i + 2] == "'":
            i += 2
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return text[open_at:i + 1]
        i += 1


class PerSlot(dict):
    """A global array indexed by slot; unset rows read as the default."""
    def __init__(self, default):
        super().__init__()
        self.default = default

    def __missing__(self, key):
        return self.default


def _is_number_array(dims: list[str], tagged: bool) -> bool:
    """One dimension holds numbers when it is tagged, sized per slot (33) or by a
    MAX_ table constant; any other single dimension is a string buffer."""
    return len(dims) == 1 and (tagged or dims[0] == "33" or dims[0].startswith("MAX_"))


class Source:
    def __init__(self, path: Path = SOURCE, text: str | None = None):
        self.raw = path.read_text(encoding="utf-8") if text is None else text
        self.code = _strip_comments(self.raw)
        self.defines = {}
        for m in re.finditer(r"^#define (\w+)\s+(-?[\d.]+)\b", self.code, re.M):
            v = m.group(2)
            self.defines[m.group(1)] = float(v) if "." in v else int(v)
        for m in re.finditer(r"^const (?:Float:)?(\w+)\s*=\s*([\d.]+);", self.code, re.M):
            self.defines[m.group(1)] = float(m.group(2)) if "." in m.group(2) else int(m.group(2))
        for m in re.finditer(r'^#define (\w+)\s+"([^"]*)"', self.code, re.M):
            self.defines[m.group(1)] = _unescape(m.group(2))
        self.globals = {}
        for m in re.finditer(r"^new (bool:|Float:)?\s*(g_\w+)((?:\[[^\]]*\])*)(?: = ([^;]+))?;",
                             self.code, re.M):
            tag, name, array, init = m.groups()
            dims = re.findall(r"\[([^\]]*)\]", array)
            if len(dims) == 2:
                self.globals[name] = PerSlot("")       # one string per row
            elif array and _is_number_array([d.strip() for d in dims], bool(tag)):
                self.globals[name] = PerSlot(0)        # one number per row
            elif array:
                self.globals[name] = ""
            elif init is None:
                self.globals[name] = 0
            else:
                init = init.strip()
                self.globals[name] = {"true": True, "false": False}.get(
                    init, float(init) if re.fullmatch(r"-?\d+\.\d+", init)
                    else int(init) if re.fullmatch(r"-?\d+", init) else 0)

    def function(self, name: str):
        m = re.search(rf"^(?:public |stock )?(?:bool:|Float:)?{name}\((?P<params>[^)]*)\)\s*\{{",
                      self.code, re.M)
        if m is None:
            return None
        body = _brace_block(self.code, m.end() - 1)
        params, defaults = [], {}
        for p in m.group("params").split(","):
            p, _, default = p.partition("=")
            p = p.strip()
            if p:
                name = re.sub(r"^(?:const\s+)?(?:\w+:)?", "", p).split("[")[0].strip()
                params.append(name)
                if default.strip():
                    defaults[name] = Parser("{" + default.strip() + ";}").block()[1][0][1]
        return params, defaults, Parser(body).block()


_TOKEN = re.compile(r"""
    (?P<ws>\s+)
  | (?P<str>"(?:\^.|[^"^])*")
  | (?P<chr>'(?:\^.|[^'^])')
  | (?P<tag>[A-Za-z_]\w*:(?=[A-Za-z_(]))
  | (?P<num>0x[0-9A-Fa-f]+|\d+\.\d+|\d+)
  | (?P<id>[A-Za-z_]\w*)
  | (?P<op>&&|\|\||==|!=|<=|>=|<<|>>|\+\+|--|\+=|-=|[-+*/%!<>=?:(){}\[\],;&|~])
""", re.X)


def _unescape(s: str) -> str:
    return re.sub(r"\^(.)", lambda m: {"n": "\n", "t": "\t"}.get(m.group(1), m.group(1)), s)


def tokenize(text: str):
    toks, pos = [], 0
    while pos < len(text):
        m = _TOKEN.match(text, pos)
        if not m:
            raise SyntaxError(f"cannot lex {text[pos:pos + 30]!r}")
        pos = m.end()
        kind = m.lastgroup
        if kind in ("ws", "tag"):
            continue
        val = m.group()
        if kind == "str":
            val = _unescape(val[1:-1])
        elif kind == "chr":
            kind, val = "num", ord(_unescape(val[1:-1]))
        elif kind == "num":
            val = int(val, 16) if val.startswith("0x") else float(val) if "." in val else int(val)
        toks.append((kind, val))
    toks.append(("eof", None))
    return toks


_BINARY = {"||": 1, "&&": 2, "|": 3, "&": 4, "==": 5, "!=": 5, "<": 6, ">": 6, "<=": 6, ">=": 6,
           "+": 7, "-": 7, "*": 8, "/": 8, "%": 8}


class Parser:
    def __init__(self, text: str):
        self.toks = tokenize(text)
        self.i = 0

    def peek(self, val=None):
        kind, v = self.toks[self.i]
        return v == val and kind == "op" if val is not None else (kind, v)

    def take(self, val=None):
        tok = self.toks[self.i]
        if val is not None and not (tok[0] == "op" and tok[1] == val):
            raise SyntaxError(f"expected {val!r}, got {tok!r}")
        self.i += 1
        return tok

    def block(self):
        self.take("{")
        out = []
        while not self.peek("}"):
            out.append(self.statement())
        self.take("}")
        return ("block", out)

    def statement(self):
        kind, v = self.peek()
        if kind == "op" and v == "{":
            return self.block()
        if kind == "id" and v == "if":
            self.take()
            self.take("(")
            cond = self.expr()
            self.take(")")
            then = self.statement()
            other = None
            if self.peek() == ("id", "else"):
                self.take()
                other = self.statement()
            return ("if", cond, then, other)
        if kind == "id" and v == "return":
            self.take()
            value = None if self.peek(";") else self.expr()
            self.take(";")
            return ("return", value)
        if kind == "id" and v in ("new", "static"):
            self.take()
            decls = []
            while True:
                _, name = self.take()
                init = ("num", 0)
                dims = []
                while self.peek("["):
                    self.take("[")
                    size = []
                    while not self.peek("]"):
                        size.append(str(self.take()[1]))
                    self.take("]")
                    dims.append("".join(size))
                if len(dims) == 2:
                    init = ("rows", "")
                elif dims:
                    init = ("rows", 0) if _is_number_array(dims, False) else ("str", "")
                if self.peek("="):
                    self.take()
                    init = self.expr()
                decls.append((name, init))
                if not self.peek(","):
                    break
                self.take(",")
            self.take(";")
            return ("new", decls)
        if kind == "id" and v == "while":
            self.take()
            self.take("(")
            cond = self.expr()
            self.take(")")
            return ("while", cond, self.statement())
        if kind == "id" and v in ("break", "continue"):
            self.take()
            self.take(";")
            return (v,)
        if kind == "id" and v == "for":
            self.take()
            self.take("(")
            if self.peek(";"):
                self.take(";")
                init = None
            elif self.peek() == ("id", "new"):
                init = self.statement()
            else:
                init = ("expr", self.expr())
                self.take(";")
            cond = None if self.peek(";") else self.expr()
            self.take(";")
            step = None if self.peek(")") else self.expr()
            self.take(")")
            return ("for", init, cond, step, self.statement())
        if kind == "id" and v in ("do", "switch"):
            raise NotImplementedError(f"statement {v!r} is not simulated")
        e = self.expr()
        self.take(";")
        return ("expr", e)

    def expr(self):
        left = self.ternary()
        for op in ("=", "+=", "-="):
            if self.peek(op):
                self.take()
                return ("assign", op, left, self.expr())
        return left

    def ternary(self):
        cond = self.binary(1)
        if self.peek("?"):
            self.take()
            a = self.expr()
            self.take(":")
            b = self.expr()
            return ("cond", cond, a, b)
        return cond

    def binary(self, level):
        left = self.unary()
        while True:
            kind, v = self.peek()
            if kind != "op" or v not in _BINARY or _BINARY[v] < level:
                return left
            self.take()
            left = ("bin", v, left, self.binary(_BINARY[v] + 1))

    def unary(self):
        for op, kind in (("!", "not"), ("-", "neg"), ("~", "inv")):
            if self.peek(op):
                self.take()
                return (kind, self.unary())
        return self.postfix(self.primary())

    def primary(self):
        kind, v = self.take()
        if kind in ("num", "str"):
            return (kind, v)
        if kind == "id":
            if v in ("true", "false"):
                return ("num", v == "true")
            return ("var", v)
        if kind == "op" and v == "(":
            e = self.expr()
            self.take(")")
            return e
        raise SyntaxError(f"unexpected {v!r}")

    def postfix(self, node):
        while True:
            if self.peek("("):
                self.take()
                args = []
                while not self.peek(")"):
                    args.append(self.expr())
                    if self.peek(","):
                        self.take()
                self.take(")")
                node = ("call", node[1], args)
            elif self.peek("++") or self.peek("--"):
                _, op = self.take()
                node = ("postinc", node, 1 if op == "++" else -1)
            elif self.peek("["):
                self.take()
                if self.peek("]"):          # charsmax(x[]): the row, not an element
                    self.take()
                    continue
                idx = self.expr()
                self.take("]")
                node = ("index", node, idx)
            else:
                return node


class _Break(Exception):
    pass


class _Continue(Exception):
    pass


class _Return(Exception):
    def __init__(self, value):
        self.value = value


def pawn_format(fmt: str, args) -> str:
    conv = iter(args)

    def one(m):
        spec = m.group()
        if spec == "%%":
            return "%"
        val = next(conv)
        if spec.endswith(("d", "i")):
            return str(int(val))
        if spec.endswith("f"):
            return spec % float(val)
        return str(val)
    return re.sub(r"%%|%[-\d.]*[dsfi]", one, fmt)


class Sim:
    def __init__(self, source: Source | None = None):
        self.src = source or Source()
        self.g = dict(INCLUDE_CONSTANTS)
        self.g.update(self.src.globals)
        self.g.update(self.src.defines)
        self.now = 1.0
        self.clock_hhmm = "1200"
        self.match_live = False
        self.say_args = ""
        self.cvars = {"hostname": "KTP - Test 1"}
        self.logs: list[str] = []
        self.embeds: list[tuple[str, str]] = []
        self.chat: list[str] = []
        self.console: list[str] = []
        self.argv: list[str] = []   # read_argv(0) is the command name
        self.systime = 1_800_000_000
        self.players: dict[int, dict] = {}
        self.drops: list[tuple[int, str]] = []
        self.server_cmds: list[str] = []
        self.tasks: dict[int, str] = {}
        self.files: dict[str, str] = {}
        self._handles: list[list] = []
        self.tries: list[dict | None] = []
        self._funcs = {}
        self.as_native: set[str] = set()   # plugin functions a test replaces

    def player(self, pid):
        return self.players.setdefault(int(pid), {})

    def run_tasks(self):
        """Fire every pending task once, the way the next server frames would."""
        while self.tasks:
            tid, fn = self.tasks.popitem()
            self.call(fn, [tid])

    # ---- natives ----
    def native(self, name, args, out):
        if name == "copy":
            n = int(args[1])
            out(0, str(args[2])[:n])
            return 0
        if name == "formatex":
            out(0, pawn_format(args[2], args[3:])[:int(args[1])])
            return 0
        if name == "trim":
            out(0, str(args[0]).strip())
            return 0
        if name == "remove_quotes":
            s = str(args[0])
            if len(s) >= 2 and s[0] == '"' and s[-1] == '"':
                s = s[1:-1]
            out(0, s)
            return 0
        if name == "read_args":
            out(0, self.say_args[:int(args[1])])
            return 0
        if name == "get_time":
            out(1, self.clock_hhmm)
            return 0
        if name == "get_user_name":
            out(1, self.player(args[0]).get("name", "PlayerOne"))
            return 0
        if name == "get_user_authid":
            out(1, self.player(args[0]).get("auth", "STEAM_0:0:42"))
            return 0
        if name == "get_user_ip":
            out(1, self.player(args[0]).get("ip", "198.51.100.1"))
            return 0
        if name == "get_user_flags":
            return self.player(args[0]).get("flags", 0)
        if name in ("is_user_bot", "is_user_hltv"):
            return self.player(args[0]).get(name[8:], False)
        if name == "is_user_connected":
            # KTPAMXX answers pPlayer->ingame: false from authorize until putinserver.
            return self.player(args[0]).get("connected", False)
        if name == "get_players":
            ids = [i for i, p in sorted(self.players.items())
                   if p.get("connected") and not p.get("bot") and not p.get("hltv")]
            out(0, ids)
            out(1, len(ids))
            return 0
        if name == "ktp_drop_client":
            self.drops.append((int(args[0]), str(args[1])))
            self.player(args[0])["connected"] = False
            return 1
        if name == "TrieCreate":
            self.tries.append({})
            return len(self.tries)
        if name == "TrieSetCell":
            self.tries[int(args[0]) - 1][str(args[1])] = args[2]
            return 1
        if name == "TrieKeyExists":
            return str(args[1]) in self.tries[int(args[0]) - 1]
        if name == "TrieGetCell":
            trie = self.tries[int(args[0]) - 1]
            if str(args[1]) not in trie:
                return False
            out(2, trie[str(args[1])])
            return True
        if name == "TrieDestroy":
            self.tries[int(args[0]) - 1] = None    # a use after this raises
            return 1
        if name == "get_mapname":
            out(0, "dod_anzio")
            return 0
        if name == "isdigit":
            return 48 <= int(args[0]) <= 57
        if name == "get_systime":
            return self.systime
        if name == "get_configsdir":
            out(0, CONFIGS_DIR)
            return 0
        if name in ("server_cmd", "server_exec"):
            self.server_cmds.append(pawn_format(args[0], args[1:]) if args else name)
            return 0
        if name == "format":
            out(0, pawn_format(args[2], args[3:])[:int(args[1])])
            return 0
        if name == "set_task":
            self.tasks[int(args[2]) if len(args) > 2 else 0] = str(args[1])
            return 1
        if name == "remove_task":
            return 1 if self.tasks.pop(int(args[0]), None) else 0
        if name == "task_exists":
            return int(args[0]) in self.tasks
        if name == "fopen":
            path, mode = str(args[0]), str(args[1])
            if mode == "r" and path not in self.files:
                return 0
            if mode == "w":
                self.files[path] = ""
            self.files.setdefault(path, "")
            self._handles.append([path, 0])
            return len(self._handles)
        if name == "fgets":
            handle = self._handles[int(args[0]) - 1]
            text = self.files[handle[0]]
            if handle[1] >= len(text):
                return 0
            end = text.find("\n", handle[1])
            end = len(text) if end == -1 else end + 1
            line = text[handle[1]:end]
            handle[1] = end
            out(1, line[:int(args[2])])
            return len(line)
        if name == "fprintf":
            path = self._handles[int(args[0]) - 1][0]
            self.files[path] += pawn_format(args[1], args[2:])
            return 0
        if name == "fclose":
            return 0
        if name == "rename_file":
            old, new = str(args[0]), str(args[1])
            if old not in self.files:
                return 0
            self.files[new] = self.files.pop(old)
            return 1
        if name == "ktp_discord_load_config":
            return 0
        if name == "get_cvar_string":
            out(1, self.cvars.get(str(args[0]), ""))
            return 0
        if name in ("contain", "containi"):
            hay, needle = str(args[0]), str(args[1])
            if name == "containi":
                hay, needle = hay.lower(), needle.lower()
            return hay.find(needle)
        if name == "equal":
            a, b = str(args[0]), str(args[1])
            if len(args) > 2 and int(args[2]) > 0:
                a, b = a[:int(args[2])], b[:int(args[2])]
            return a == b
        if name == "equali":
            return str(args[0]).lower() == str(args[1]).lower()
        if name == "strlen":
            return len(str(args[0]))
        if name == "str_to_num":
            # strtol into a 32-bit long saturates, as the 32-bit server does.
            m = re.match(r"\s*-?\d+", str(args[0]))
            return max(INT32_MIN, min(INT32_MAX, int(m.group()))) if m else 0
        if name == "min":
            return min(args[0], args[1])
        if name == "max":
            return max(args[0], args[1])
        if name == "charsmax":
            return 10_000
        if name == "floatround":
            return int(round(args[0]))
        if name == "get_gametime":
            return self.now
        if name == "ktp_is_match_active":
            return self.match_live
        if name == "log_amx":
            self.logs.append(pawn_format(args[0], args[1:]))
            return 0
        if name == "ktp_discord_send_embed_audit":
            self.embeds.append((args[0], args[1]))
            return 1
        if name == "client_print":
            self.chat.append(pawn_format(args[2], args[3:]))
            return 0
        if name == "read_argv":
            argv = self.argv
            out(1, (argv[int(args[0])] if int(args[0]) < len(argv) else "")[:int(args[2])])
            return 0
        if name == "console_print":
            self.console.append(pawn_format(args[1], args[2:]))
            return 0
        if name == "cmd_access":
            # amxmisc: the server console always passes; a client needs the flag and the arg count.
            pid, level, argc = int(args[0]), int(args[1]), int(args[3])
            if len(self.argv) < argc:
                return 0
            return pid == 0 or bool(self.player(pid).get("flags", 0) & level)
        raise NotImplementedError(f"native {name!r} is not simulated")

    # ---- evaluation ----
    def call(self, name, args, refs=None):
        if name not in self._funcs:
            self._funcs[name] = None if name in self.as_native else self.src.function(name)
        fn = self._funcs[name]
        if fn is None:
            store = {}
            ret = self.native(name, args, lambda i, v: store.__setitem__(i, v))
            for i, v in store.items():
                if refs is None or refs[i] is None:
                    raise NotImplementedError(f"{name} writes argument {i}, which is not a variable")
                refs[i](v)
            return ret
        params, defaults, body = fn
        local = dict(zip(params, args))
        for name in params[len(args):]:
            if name in defaults:
                local[name] = self._eval(defaults[name], {})
        try:
            self._exec(body, local)
            ret = 0
        except _Return as r:
            ret = r.value
        if refs:
            for i, p in enumerate(params):
                if i < len(refs) and refs[i] is not None and isinstance(local.get(p), str):
                    refs[i](local[p])
        return ret

    def _exec(self, node, local):
        kind = node[0]
        if kind == "block":
            for st in node[1]:
                self._exec(st, local)
        elif kind == "if":
            if self._eval(node[1], local):
                self._exec(node[2], local)
            elif node[3] is not None:
                self._exec(node[3], local)
        elif kind == "return":
            raise _Return(None if node[1] is None else self._eval(node[1], local))
        elif kind == "new":
            for name, init in node[1]:
                local[name] = self._eval(init, local)
        elif kind == "expr":
            self._eval(node[1], local)
        elif kind == "while":
            guard = 0
            while self._eval(node[1], local):
                guard += 1
                if guard > 100_000:
                    raise RuntimeError("runaway loop")
                try:
                    self._exec(node[2], local)
                except _Break:
                    break
                except _Continue:
                    continue
        elif kind == "for":
            _, init, cond, step, body = node
            if init is not None:
                self._exec(init, local)
            guard = 0
            while cond is None or self._eval(cond, local):
                guard += 1
                if guard > 100_000:
                    raise RuntimeError("runaway loop")
                try:
                    self._exec(body, local)
                except _Break:
                    break
                except _Continue:
                    pass
                if step is not None:
                    self._eval(step, local)
        elif kind == "break":
            raise _Break()
        elif kind == "continue":
            raise _Continue()
        else:
            raise NotImplementedError(kind)

    def _lookup(self, name, local):
        if name in local:
            return local[name]
        if name in self.g:
            return self.g[name]
        raise NameError(f"unknown symbol {name!r}")

    def _store(self, name, value, local):
        (local if name in local else self.g)[name] = value

    def _ref(self, node, local):
        if node[0] == "var":
            return lambda v, n=node[1]: self._store(n, v, local)
        if node[0] == "index":
            base = self._eval(node[1], local)
            if isinstance(base, PerSlot):
                key = int(self._eval(node[2], local))
                return lambda v: base.__setitem__(key, v)
        return None

    def _arg(self, fname, i, node, local):
        positions = STRING_ARGS.get(fname, ())
        if node[0] == "index" and (positions is None or i in positions):
            base = self._eval(node[1], local)
            if isinstance(base, str):
                return base[int(self._eval(node[2], local)):]
        return self._eval(node, local)

    def _eval(self, node, local):
        kind = node[0]
        if kind in ("num", "str"):
            return node[1]
        if kind == "rows":
            return PerSlot(node[1])
        if kind == "var":
            return self._lookup(node[1], local)
        if kind == "not":
            return not self._eval(node[1], local)
        if kind == "neg":
            return -self._eval(node[1], local)
        if kind == "inv":
            return ~int(self._eval(node[1], local))
        if kind == "cond":
            return self._eval(node[2] if self._eval(node[1], local) else node[3], local)
        if kind == "index":
            base, idx = self._eval(node[1], local), int(self._eval(node[2], local))
            if isinstance(base, (PerSlot, list)):
                return base[idx]
            return ord(base[idx]) if idx < len(base) else 0
        if kind == "bin":
            op = node[1]
            if op == "&&":
                return bool(self._eval(node[2], local)) and bool(self._eval(node[3], local))
            if op == "||":
                return bool(self._eval(node[2], local)) or bool(self._eval(node[3], local))
            a, b = self._eval(node[2], local), self._eval(node[3], local)
            return {"==": lambda: a == b, "!=": lambda: a != b, "<": lambda: a < b,
                    ">": lambda: a > b, "<=": lambda: a <= b, ">=": lambda: a >= b,
                    "+": lambda: a + b, "-": lambda: a - b, "*": lambda: a * b,
                    "/": lambda: a // b if isinstance(a, int) and isinstance(b, int) else a / b,
                    "%": lambda: a % b, "&": lambda: int(a) & int(b), "|": lambda: int(a) | int(b)}[op]()
        if kind == "postinc":
            if node[1][0] != "var":
                raise NotImplementedError("++ on a non-variable")
            old = self._lookup(node[1][1], local)
            self._store(node[1][1], old + node[2], local)
            return old
        if kind == "assign":
            op, target, value = node[1], node[2], self._eval(node[3], local)
            if target[0] == "index" and op == "=":
                container = self._eval(target[1], local)
                idx = int(self._eval(target[2], local))
                if isinstance(container, PerSlot):
                    container[idx] = value
                    return value
                if not isinstance(container, str):
                    raise NotImplementedError("assignment into a non-string array")
                s = container[:idx] if value == 0 else container[:idx] + chr(value) + container[idx + 1:]
                write = self._ref(target[1], local)
                if write is None:
                    raise NotImplementedError("string write through an unsupported reference")
                write(s)
                return value
            if target[0] != "var":
                raise NotImplementedError("assignment to a non-variable")
            if op == "+=":
                value = self._lookup(target[1], local) + value
            elif op == "-=":
                value = self._lookup(target[1], local) - value
            self._store(target[1], value, local)
            return value
        if kind == "call":
            name, arg_nodes = node[1], node[2]
            args = [self._arg(name, i, a, local) for i, a in enumerate(arg_nodes)]
            refs = [self._ref(a, local) for a in arg_nodes]
            return self.call(name, args, refs)
        raise NotImplementedError(kind)
