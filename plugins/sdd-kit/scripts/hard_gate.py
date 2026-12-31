#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""sdd-kit hard gate: the logic behind hooks/hooks.json (hard-gate.sh, stop-guard.sh, SessionEnd).

  hard_gate.py pretool     PreToolUse hook: stdin = hook JSON; prints a deny decision or nothing.
  hard_gate.py stop        Stop hook: stdin = hook JSON; prints {"decision":"block",...} or nothing.
  hard_gate.py session-end SessionEnd hook: removes this session's unattended record.
  hard_gate.py check-command --session S [--cwd D] -- <command>
                           exit 0 when the gate allows the shell command for session S, 1 with the
                           reason on stdout (run-state.sh verify runs each done_when line through it).

An unattended session is a record written by `run-state.sh session-start`, kept twice:
$XDG_STATE_HOME/sdd-kit/sessions/<session id>.json and <git common dir>/sdd-kit/sessions/<id>.json.
Every hook acts only for the session id it names; other sessions pass through. While a record is
active (present, not expired) the gate fails closed: unreadable input, a corrupt record or an
unparseable shell command is denied. With no record the hooks pass everything (except a
`run-state.sh session-start|init` naming another session id). This is defence in depth: the
controls that cannot be talked around are Claude Code permissions.deny rules and keeping
production credentials out of the unattended environment (reference/config.md).
Stdlib only.
"""
import json, os, re, shlex, subprocess, sys
from datetime import datetime, timezone

KIT_SCRIPTS = os.path.dirname(os.path.realpath(__file__))
KIT_ROOT = os.path.dirname(KIT_SCRIPTS)
SID_RE = re.compile(r"^[A-Za-z0-9_-]{1,128}$")
CARD_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$")
MAX_STOP_BLOCKS = 5
WILD = "\x00SUBST\x00"
SEPS = {";", "\n", "&", "&&", "||", "|", "|&", ";;", "(", ")"}
RESERVED = {"if", "then", "elif", "else", "fi", "do", "done", "while", "until", "case", "esac", "!", "{", "}",
            "function", "select", "coproc", "[[", "]]"}
SHELLS = {"sh", "bash", "zsh", "dash", "ksh", "mksh", "ash", "fish", "yash", "posh", "rbash", "busybox"}
PRODISH = {"prod", "production", "prd", "live"}
KIT_SANCTIONED = {"run-state.sh", "events.py", "project-config.sh", "merge-auth.py", "ready-check.py",
                  "plan-check.py", "cleanup-card-branch.sh", "calibration.py", "domain-lint.py", "pr_follow.py",
                  "record-check.py", "pr-retro.py"}
STATE_FILES = ("done_when.json", "counters.json", "blocked.json", "delivered.json", "stop_blocks",
               "follow.jsonl", "follow.beat", "follow.outcome")
READ_ONLY_CMDS = {"cat", "head", "tail", "less", "more", "grep", "egrep", "rg", "ls", "stat", "wc", "jq", "yq",
                  "diff", "test", "[", "sha256sum", "shasum", "md5sum", "file", "find", "realpath", "readlink",
                  "dirname", "basename", "echo", "printf", "true", "cd", "tree", "sort", "uniq", "cut", "awk"}
IMPLICIT_RISK = (".sdd-kit.yml", ".github/", ".claude/", ".githooks/", ".husky/", "CODEOWNERS",
                 ".pre-commit-config.yaml", ".gitlab-ci.yml", ".env")
MSG_HOSTS = ("hooks.slack.com", "slack.com/api", "discord.com/api/webhooks", "discordapp.com/api/webhooks",
             "api.telegram.org", "webhook.office.com", "outlook.office.com/webhook", "api.sendgrid.com",
             "api.mailgun.net", "api.twilio.com", "chat.googleapis.com", "api.postmarkapp.com",
             "graph.microsoft.com", "gmail.googleapis.com", "api.pushover.net", "ntfy.sh")
MAIL_CLIS = {"mail", "mailx", "sendmail", "mutt", "msmtp", "swaks", "ssmtp", "neomutt", "s-nail"}
READ_VERBS = {"get", "list", "read", "search", "fetch", "query", "find", "view", "describe", "show", "lookup",
              "retrieve", "check", "explain", "whoami", "count", "inspect", "status", "resolve", "preview",
              "download", "export", "diff", "validate", "ls", "load", "watch", "browse", "my"}
SEND_WORDS = {"send", "reply", "forward", "draft", "drafts", "comment", "comments", "invite", "invites", "share",
              "post", "notify", "notification", "publish", "schedule", "scheduled", "message", "messages", "chat",
              "email", "emails", "mail", "dm", "mention", "broadcast", "announce", "tweet", "react", "reaction",
              "sms", "page", "alert", "event", "events", "calendar", "meeting", "assign", "assignee",
              "assignees", "subscribe", "unshare", "permission", "permissions", "member", "members"}
SECRET_WORDS = {"secret", "secrets", "credential", "credentials", "token", "tokens", "apikey", "password",
                "passwords", "revoke", "rotate", "key", "keys", "vault", "deploy", "deployment", "release",
                "promote", "merge", "rollback"}
SHELL_WORDS = {"terminal", "shell", "exec", "execute", "bash", "powershell", "pwsh", "subprocess", "eval",
               "run", "command", "commands", "cmd", "script", "spawn", "process"}
GATE_EXEMPT_TOOLS = {"Read", "Glob", "Grep", "LS", "WebFetch", "WebSearch", "TodoWrite", "ToolSearch",
                     "BashOutput", "KillShell", "KillBash", "TaskStop", "TaskOutput", "ExitPlanMode",
                     "AskUserQuestion", "SendMessage", "ListMcpResourcesTool", "ReadMcpResourceTool",
                     "EnterWorktree", "ExitWorktree", "SubagentHandback"}


class Deny(Exception):
    def __init__(self, what, code="hard_gate"):
        super().__init__(what)
        self.what, self.code = what, code


# ---------------------------------------------------------------- state

def state_dir():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, "sdd-kit", "sessions")


def user_config_dir():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "sdd-kit")


def now():
    return datetime.now(timezone.utc)


def parse_ts(v):
    try:
        t = datetime.fromisoformat(str(v).replace("Z", "+00:00"))
        return t if t.tzinfo else t.replace(tzinfo=timezone.utc)
    except ValueError:
        return None


def git(args, cwd=None):
    try:
        r = subprocess.run(["git", *args], capture_output=True, text=True, cwd=cwd, timeout=10)
    except (OSError, subprocess.SubprocessError):
        return None
    return r.stdout.strip() if r.returncode == 0 else None


def common_dir(cwd):
    if cwd and not os.path.isdir(cwd):
        cwd = None
    return git(["rev-parse", "--path-format=absolute", "--git-common-dir"], cwd)


def any_record(common=None):
    """True when any unattended session record file exists (used to fail closed on bad input)."""
    dirs = [state_dir()] + ([os.path.join(common, "sdd-kit", "sessions")] if common else [])
    for d in dirs:
        try:
            if any(n.endswith(".json") for n in os.listdir(d)):
                return True
        except OSError:
            pass
    return False


def load_record(sid, common):
    """(record or None, error or None). A record past `expires` counts as absent."""
    paths = [os.path.join(state_dir(), sid + ".json")]
    if common:
        paths.append(os.path.join(common, "sdd-kit", "sessions", sid + ".json"))
    found, err = None, None
    for p in paths:
        if not os.path.exists(p):
            continue
        try:
            with open(p, encoding="utf-8") as f:
                rec = json.load(f)
            if not isinstance(rec, dict) or rec.get("session_id") != sid:
                raise ValueError("record does not name this session")
        except (OSError, ValueError) as e:
            err = f"unreadable unattended session record {p}: {e}"
            continue
        exp = parse_ts(rec.get("expires"))
        if exp is None:
            err = f"unattended session record {p} has no valid expires"
            continue
        if exp <= now():
            continue
        found = found or rec
    if found:
        return found, None
    return None, err


def card_key(card):
    return card.lower()


def active_card(rec):
    common = rec.get("common") or ""
    p = os.path.join(common, "sdd-kit", "sessions", rec["session_id"] + ".active")
    try:
        with open(p, encoding="utf-8") as f:
            card = f.read().strip()
    except FileNotFoundError:
        return None, None
    if not CARD_RE.match(card) or ".." in card:
        raise Deny(f"the active card marker {p} is corrupt")
    d = os.path.join(common, "sdd-kit", card_key(card))
    try:
        with open(os.path.join(d, "run.json"), encoding="utf-8") as f:
            run = json.load(f)
    except (OSError, ValueError) as e:
        raise Deny(f"the run state of {card} is unreadable ({e})")
    return card, dict(run, _dir=d)


def load_json(path, default):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


# ---------------------------------------------------------------- shell parsing

def extract_substitutions(s):
    """Replace $(..), `..`, <(..), >(..) by WILD; return (outer, [inner commands]). Raise Deny if unbalanced."""
    out, inner, i, n = [], [], 0, len(s)
    quote = None
    while i < n:
        c = s[i]
        if quote == "'":
            out.append(c)
            if c == "'":
                quote = None
            i += 1
            continue
        if c == "\\" and i + 1 < n:
            out.append(s[i:i + 2])
            i += 2
            continue
        if c == "'" and quote is None:
            quote = "'"
            out.append(c)
            i += 1
            continue
        if c == '"':
            quote = None if quote == '"' else '"'
            out.append(c)
            i += 1
            continue
        if c == "`":
            j = i + 1
            while j < n and s[j] != "`":
                j += 2 if s[j] == "\\" else 1
            if j >= n:
                raise Deny("unbalanced backtick command substitution", "unparseable")
            inner.append(s[i + 1:j].replace("\\`", "`"))
            out.append(WILD)
            i = j + 1
            continue
        if c in "$<>" and i + 1 < n and s[i + 1] == "(" and (c == "$" or quote is None):
            depth, j, q2 = 1, i + 2, None
            while j < n and depth:
                ch = s[j]
                if q2:
                    if ch == q2:
                        q2 = None
                elif ch in "'\"":
                    q2 = ch
                elif ch == "\\":
                    j += 1
                elif ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                j += 1
            if depth:
                raise Deny("unbalanced $( ) / <( ) substitution", "unparseable")
            body = s[i + 2:j - 1]
            if body.startswith("(") and body.endswith(")"):
                body = ""  # $(( arithmetic ))
            inner.append(body)
            out.append(WILD)
            i = j
            continue
        if c == "$" and i + 1 < n and s[i + 1] == "{":
            j = s.find("}", i)
            if j < 0:
                raise Deny("unbalanced ${ }", "unparseable")
            out.append(WILD)
            i = j + 1
            continue
        if c == "$" and i + 1 < n and (s[i + 1].isalnum() or s[i + 1] in "_@*#?$!-"):
            j = i + 1
            if s[j].isalpha() or s[j] == "_":
                while j < n and (s[j].isalnum() or s[j] == "_"):
                    j += 1
            else:
                j += 1
            out.append(WILD)
            i = j
            continue
        out.append(c)
        i += 1
    return "".join(out), inner


HEREDOC = re.compile(r"<<(-?)\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\2")
EXEC_HEAD = re.compile(r"(?:^|[;&|(]\s*|\s)(?:sh|bash|zsh|dash|ksh|eval|source|xargs|python3?|node|perl|ruby)\b[^<]*<<")


def strip_heredocs(cmd):
    """Remove here-document bodies (data) from cmd; return (cmd, [bodies fed to a shell or interpreter])."""
    lines, out, bodies, i = cmd.split("\n"), [], [], 0
    while i < len(lines):
        line = lines[i]
        out.append(line)
        i += 1
        for m in HEREDOC.finditer(line):
            delim, tabs = m.group(3), m.group(1) == "-"
            body = []
            while i < len(lines) and (lines[i].lstrip("\t") if tabs else lines[i]) != delim:
                body.append(lines[i])
                i += 1
            i += 1
            if EXEC_HEAD.search(line[:m.end()]):
                bodies.append("\n".join(body))
    return "\n".join(out), bodies


def tokens(s):
    lex = shlex.shlex(s, posix=True, punctuation_chars="();<>|&\n")
    lex.whitespace = " \t\r"
    lex.commenters = ""
    lex.whitespace_split = True
    try:
        return list(lex)
    except ValueError as e:
        raise Deny(f"the shell command cannot be parsed ({e})", "unparseable")


def is_punct(t):
    return t != "" and all(ch in "();<>|&\n" for ch in t)


def simple_commands(s):
    """Yield (argv, stdin_from_pipe, has_input_redirect) for every simple command in s (no substitutions)."""
    toks = tokens(s.replace("\\\n", ""))
    cur, piped, redir_in, prev_pipe = [], False, False, False
    i = 0
    while i < len(toks):
        t = toks[i]
        if is_punct(t) and ("<" in t or ">" in t) and not set(t) & set(";\n|"):
            if "<" in t:
                redir_in = True
            if cur and cur[-1].isdigit() and len(cur) > 1:
                cur.pop()
            i += 2
            continue
        if is_punct(t):
            if cur:
                yield cur, piped, redir_in
            pipe_now = t in ("|", "|&")
            cur, redir_in = [], False
            piped = pipe_now
            i += 1
            continue
        cur.append(t)
        i += 1
    if cur:
        yield cur, piped, redir_in


def contains_cmd(text, cmd):
    """cmd occurs in text as whole words (not as the prefix of a longer word)."""
    if not cmd:
        return False
    return re.search(r"(?:^|[\s;&|()`$={])" + re.escape(cmd) + r"(?=$|[\s;&|()`])", text) is not None


def normalize_text(s):
    s = s.replace("\\\n", "")
    s = re.sub(r"['\"\\]", "", s)
    return re.sub(r"\s+", " ", s).strip()


def strip_code(text):
    text = re.sub(r"(?ms)^\s*(```|~~~).*?^\s*\1", "", text)
    return re.sub(r"`[^`\n]*`", "", text)


MENTION = re.compile(r"(?<![\w.`/@-])@([A-Za-z0-9][A-Za-z0-9-]{0,38})(?![\w.-]*\.[A-Za-z]{2,}\b)")


def mentions(text):
    return [m for m in MENTION.findall(strip_code(str(text))) if m.lower() not in ("me",)]


# ---------------------------------------------------------------- the gate

class Gate:
    def __init__(self, rec, sid, cwd):
        self.rec, self.sid = rec, sid
        self.cwd = cwd if cwd and os.path.isdir(cwd) else os.getcwd()
        self.common = rec.get("common") or common_dir(self.cwd) or ""
        self.card, self.run = active_card(rec)
        prods = [p for p in (rec.get("prod_commands") or []) if isinstance(p, str)]
        if self.run and self.run.get("prod_command"):
            prods.append(self.run["prod_command"])
        self.prod_prefixes, self.prod_strings = [], []
        for p in prods:
            self.add_prod(p)
        self.target = rec.get("merge_target") or ""
        self.prod_branch = rec.get("production_branch") or ""
        self.allow = set(rec.get("allow_tools") or [])
        self.deny_states = {s.lower() for s in (rec.get("deny_states") or [])} | {"accepted", "released"}

    def add_prod(self, p):
        try:
            out, _ = extract_substitutions(p)
            cmds = [argv for argv, _, _ in simple_commands(out)]
        except Deny:
            cmds = []
        real = []
        for argv in cmds:
            argv = strip_assignments(argv)
            if not argv or base(argv[0]) in ("cd", "true", ":", "export", "set", "echo", "exit", "pushd", "popd"):
                continue
            real.append([base(argv[0])] + argv[1:])
        if not real:
            return  # a no-op prod command (`true`, `:`): nothing to match; the merge gate covers it
        self.prod_prefixes.extend(real)
        self.prod_strings.append(normalize_text(p))

    # -- deny helpers
    def protected_paths(self):
        paths = [os.path.dirname(state_dir()), user_config_dir(), os.path.join(self.common, "sdd-kit") if self.common else None,
                 KIT_ROOT, os.path.join(os.path.expanduser("~"), ".claude")]
        return [os.path.realpath(p) for p in paths if p]

    def check_text_tamper(self, text):
        low = text.replace("\\", "")
        subs = [".git/sdd-kit", "sdd-kit/sessions", "local/state/sdd-kit", "config/sdd-kit", "sdd-kit/config.yml",
                ".claude/settings", "settings.local.json", "hooks.json", "hard-gate.sh", "hard_gate.py",
                "stop-guard.sh", "disableAllHooks", "SDD_KIT_CONFIG", "SDD_KIT_PROJECT_CONFIG", "XDG_STATE_HOME",
                "XDG_CONFIG_HOME"] + list(STATE_FILES)
        subs += [p for p in (os.path.dirname(state_dir()), user_config_dir(),
                             os.path.join(self.common, "sdd-kit") if self.common else "") if len(p) > 4]
        hit = next((s for s in subs if s and s in low), None)
        if hit is None or self.read_only(text):
            return
        raise Deny(f"the command touches the kit's run state, hooks or config (`{hit}`); use only the "
                   "run-state.sh subcommands the skills name, and the Read tool to read state")

    def read_only(self, text):
        """True when every simple command only reads (used for commands that name protected paths)."""
        try:
            outer, inner = extract_substitutions(text)
            if inner or ">" in outer.replace("2>&1", "").replace("&>/dev/null", "").replace(">/dev/null", ""):
                return False
            for argv, _, _ in simple_commands(outer):
                argv = strip_assignments(argv)
                if not argv:
                    continue
                b = base(argv[0])
                if b == "uvx" and len(argv) > 1 and argv[1].startswith("check-jsonschema"):
                    continue
                if b in ("run-state.sh", "project-config.sh", "merge-auth.py", "events.py"):
                    continue
                if b not in READ_ONLY_CMDS or any(x in ("-delete", "-exec", "-execdir", "-i", "--in-place", "-o",
                                                         "--output") for x in argv[1:]):
                    return False
            return True
        except Deny:
            return False

    # -- shell
    def check_shell(self, cmd):
        self.check_text_tamper(cmd)
        self.shell(cmd, 0, self.cwd)

    def shell(self, cmd, depth, cwd, from_file=False):
        if depth > 6:
            raise Deny("shell nesting too deep to check", "unparseable")
        norm = normalize_text(cmd)
        for p in self.prod_strings:
            if contains_cmd(norm, p):
                raise Deny("the command contains the production deploy command (deploy.prod.command)")
        cmd, bodies = strip_heredocs(cmd)
        for body in bodies:
            self.shell(body, depth + 1, cwd, from_file)
        outer, inner = extract_substitutions(cmd)
        for sub in inner:
            if sub.strip():
                self.shell(sub, depth + 1, cwd, from_file)
        for argv, piped, redir_in in simple_commands(outer):
            cwd = self.simple(argv, piped, redir_in, depth, cwd)

    def simple(self, argv, piped, redir_in, depth, cwd):
        argv = [a for a in argv]
        while argv and (argv[0] in RESERVED or argv[0].startswith("#")):
            if argv[0].startswith("#") and argv[0].lstrip("#"):
                argv[0] = argv[0].lstrip("#")
                break
            argv.pop(0)
        if argv and argv[0] in ("for", "case", "select"):
            return cwd
        argv = strip_assignments(argv)
        if not argv:
            return cwd
        return self.command(argv, piped, redir_in, depth, cwd)

    def command(self, argv, piped, redir_in, depth, cwd):
        a0 = argv[0]
        if a0 in ("[", "[["):
            return cwd
        if WILD in a0 or "$" in a0 or any(ch in a0 for ch in "*?[") or a0.endswith("="):
            raise Deny(f"the command name `{a0.replace(WILD, '$(...)')}` is computed at run time and cannot be "
                       "checked; run the inner command first and use its output literally", "unparseable")
        b = base(a0)
        rest = argv[1:]
        if b == "cd" or b == "pushd":
            if not rest:
                return os.path.expanduser("~")
            if WILD in rest[0]:
                return None
            return os.path.normpath(os.path.join(cwd or "/", os.path.expanduser(rest[0])))
        if b in ("env",):
            rest = skip_opts(rest, {"-u", "--unset", "-C", "--chdir", "-S", "--split-string"}, keep_split=True)
            if rest and rest[0] == "\x01SPLIT":
                self.shell(rest[1], depth + 1, cwd)
                rest = rest[2:]
            rest = strip_assignments(rest)
            return self.command(rest, piped, redir_in, depth + 1, cwd) if rest else cwd
        if b in ("timeout", "gtimeout"):
            rest = skip_opts(rest, {"-k", "--kill-after", "-s", "--signal"})
            rest = rest[1:]  # duration
            return self.command(rest, piped, redir_in, depth + 1, cwd) if rest else cwd
        if b in ("nohup", "time", "command", "builtin", "exec", "nice", "stdbuf", "setsid", "ionice", "chronic",
                 "unbuffer", "sudo", "doas", "caffeinate", "flock", "chrt", "taskset", "watch", "strace",
                 "ltrace", "systemd-run", "runuser", "su", "pkexec", "proxychains", "torsocks", "faketime"):
            if b in ("su", "runuser") and "-c" in rest:
                i = rest.index("-c")
                if i + 1 < len(rest):
                    self.shell(rest[i + 1], depth + 1, cwd)
                return cwd
            if b == "command" and rest[:1] in (["-v"], ["-V"]):
                return cwd
            rest = skip_opts(rest, {"-n", "-u", "-g", "-C", "-D", "-h", "-p", "-r", "-t", "-U", "-T", "-a", "-c",
                                    "-i", "-o", "-e", "-w", "--user", "--group", "--adjustment", "-E"} if b in
                             ("sudo", "doas", "nice", "stdbuf", "ionice", "exec", "watch", "chrt", "taskset") else
                             set())
            if b in ("flock", "chrt", "taskset", "faketime") and rest:
                rest = rest[1:]
            return self.command(rest, piped, redir_in, depth + 1, cwd) if rest else cwd
        if b == "xargs":
            rest = skip_opts(rest, {"-I", "-L", "-n", "-P", "-s", "-d", "-E", "-a", "--arg-file", "--delimiter",
                                    "--max-args", "--max-procs", "--max-lines", "--replace", "-e"})
            if not rest:
                return cwd
            return self.command(rest + [WILD], piped, redir_in, depth + 1, cwd)
        if b == "eval":
            self.shell(" ".join(rest), depth + 1, cwd)
            return cwd
        if b in ("source", "."):
            if rest:
                self.script_file(rest[0], depth, cwd)
            return cwd
        if b in SHELLS:
            return self.shell_invocation(b, rest, piped, redir_in, depth, cwd)
        if b in ("python", "python3", "node", "perl", "ruby", "php", "deno", "bun", "lua", "Rscript", "osascript"):
            for i, x in enumerate(rest):
                if x in ("-c", "-e", "--eval", "-p", "-E", "-r") and i + 1 < len(rest):
                    self.check_strings([rest[i + 1]])
            if (piped or redir_in) and not rest:
                raise Deny(f"`{b}` reading its program from stdin cannot be checked", "unparseable")
        self.check_argv(b, argv, cwd, depth)
        return cwd

    def shell_invocation(self, b, rest, piped, redir_in, depth, cwd):
        i = 0
        while i < len(rest) and rest[i].startswith("-") and rest[i] not in ("-", "--"):
            opt = rest[i]
            if not opt.startswith("--") and "c" in opt[1:]:
                if i + 1 >= len(rest):
                    raise Deny(f"`{b} {opt}` without a command string", "unparseable")
                self.shell(rest[i + 1], depth + 1, cwd)
                return cwd
            if opt in ("-o", "+o", "--rcfile", "--init-file"):
                i += 1
            if not opt.startswith("--") and "s" in opt[1:]:
                raise Deny(f"`{b} -s` reads its commands from stdin and cannot be checked", "unparseable")
            i += 1
        if i < len(rest) and rest[i] == "--":
            i += 1
        if b == "busybox" and i < len(rest):
            return self.command(rest[i:], piped, redir_in, depth + 1, cwd)
        if i >= len(rest):
            raise Deny(f"`{b}` reading commands from stdin or a terminal cannot be checked", "unparseable")
        script = rest[i]
        self.script_file(script, depth, cwd)
        self.check_argv(base(script), [script] + rest[i + 1:], cwd, depth)
        return cwd

    def script_file(self, path, depth, cwd):
        if WILD in path:
            raise Deny("a script path computed at run time cannot be checked", "unparseable")
        p = os.path.normpath(os.path.join(cwd or self.cwd, os.path.expanduser(path)))
        real = os.path.realpath(p)
        if os.path.dirname(real) == KIT_SCRIPTS and os.path.basename(real) in KIT_SANCTIONED:
            return
        try:
            if os.path.getsize(real) > 512 * 1024:
                return
            with open(real, encoding="utf-8", errors="replace") as f:
                text = f.read()
        except OSError:
            return
        self.shell(text, depth + 1, os.path.dirname(real), from_file=True)

    def check_strings(self, values):
        for v in values:
            n = normalize_text(v)
            for p in self.prod_strings:
                if contains_cmd(n, p):
                    raise Deny("the program contains the production deploy command (deploy.prod.command)")
            if re.search(r"\bgh\s+(secret|variable)\b", n) or re.search(r"/(secrets|variables)\b", n):
                raise Deny("the program changes or reads repository secrets/variables")

    # -- argv rules
    def check_argv(self, b, argv, cwd, depth):
        norm = [b] + argv[1:]
        for pre in self.prod_prefixes:
            if len(norm) >= len(pre) and all(x == y or WILD in y for x, y in zip(pre, norm)):
                raise Deny("the command is the production deploy (deploy.prod.command)")
        head = [base(x).lower() for x in norm[:3]]
        if any("deploy" in h for h in head):
            for t in norm[1:]:
                vals = [t.lower().lstrip("-")] + [x for x in re.split(r"[=:,]", t.lower().lstrip("-"))]
                if WILD in t or any(v in PRODISH for v in vals):
                    raise Deny("the command looks like a production deploy (a deploy command with a prod target)")
        if b in MAIL_CLIS:
            raise Deny(f"`{b}` sends e-mail")
        if b in ("curl", "wget", "http", "https", "xh", "httpie", "nc", "ncat", "telnet", "openssl"):
            joined = " ".join(argv).lower()
            for h in MSG_HOSTS:
                if h in joined:
                    raise Deny(f"the command posts to a messaging service ({h})")
            if b in ("nc", "ncat", "telnet") and re.search(r"\b(25|465|587)\b", joined):
                raise Deny("the command talks SMTP")
        if b in ("gh", "gh.exe"):
            self.gh(argv[1:], cwd)
        elif b == "git":
            self.git_cmd(argv[1:], cwd, depth)
        elif b == "run-state.sh":
            self.run_state(argv[1:])
        elif b in ("aws",) and ("secretsmanager" in argv or ("ssm" in argv and any(
                x.startswith(("put-", "delete-", "label-")) for x in argv)) or ("iam" in argv and any(
                ("access-key" in x or "login-profile" in x or "password" in x) for x in argv))):
            raise Deny("the command changes a cloud secret or credential")
        elif b in ("gcloud",) and ("secrets" in argv or "kms" in argv or "service-accounts" in argv):
            raise Deny("the command touches a cloud secret or credential")
        elif b in ("az",) and ("keyvault" in argv or "credential" in " ".join(argv)):
            raise Deny("the command touches a cloud secret or credential")
        elif b in ("kubectl", "oc") and any(x in ("secret", "secrets") or x.startswith("secret/") for x in argv):
            raise Deny("the command touches a Kubernetes secret")
        elif b in ("vault", "op", "doppler", "infisical", "bw", "pass", "gopass", "sops", "chamber", "berglas"):
            raise Deny(f"`{b}` is a secret store")
        elif b in ("heroku",) and any(x.startswith("config:") for x in argv):
            raise Deny("the command changes app config vars (secrets)")
        elif b in ("vercel", "netlify", "fly", "flyctl", "railway", "render") and any(
                x in ("env", "secrets", "secret") or x.startswith("env:") for x in argv):
            raise Deny("the command changes deployment secrets")
        elif b in ("npm", "yarn", "pnpm", "bun") and any(x in ("publish", "token", "login", "adduser") for x in argv[1:3]):
            raise Deny("the command publishes a package or changes a registry credential")
        elif b in ("twine", "cargo", "gem", "docker", "podman") and any(
                x in ("publish", "upload", "push", "login") for x in argv[1:3]):
            raise Deny("the command publishes or changes a registry credential")

    def gh(self, a, cwd):
        i = 0
        while i < len(a) and a[i].startswith("-"):
            i += 2 if a[i] in ("-R", "--repo", "--hostname") else 1
        a = a[i:]
        if not a:
            return
        sub, args = a[0], a[1:]
        if sub in ("secret", "variable"):
            raise Deny(f"`gh {sub}` touches repository secrets or variables")
        if sub == "auth" and args[:1] != ["status"]:
            raise Deny("`gh auth` changes or prints a credential")
        if sub in ("ssh-key", "gpg-key", "alias", "extension", "codespace", "ruleset", "attestation", "cache"):
            if not args or args[0] not in ("list", "view", "check"):
                raise Deny(f"`gh {sub} {' '.join(args[:1])}` changes account or repository settings")
        if sub == "repo" and args and args[0] in ("edit", "delete", "rename", "archive", "unarchive", "deploy-key",
                                                 "set-default", "sync", "create", "fork"):
            raise Deny(f"`gh repo {args[0]}` changes repository settings or content outside the card branch")
        if sub == "workflow" and args and args[0] in ("run", "enable", "disable"):
            raise Deny("`gh workflow` can start a deploy or change CI")
        if sub == "run" and args and args[0] in ("rerun", "cancel", "delete"):
            pass
        if sub == "release" and args and args[0] not in ("list", "view", "download"):
            raise Deny("`gh release` publishes a release")
        if sub in ("pr", "issue"):
            self.gh_pr(sub, args)
        if sub == "api":
            self.gh_api(args)

    def gh_pr(self, sub, args):
        if not args:
            return
        op, rest = args[0], args[1:]
        opts = gh_opts(rest)
        for k in ("--reviewer", "-r", "--assignee", "-a", "--add-reviewer", "--add-assignee", "--mention"):
            for v in opts.get(k, []):
                if any(x.strip() not in ("@me", "") for x in v.split(",")):
                    raise Deny("assigning or requesting review from a person notifies them (a message to a person)")
        if sub == "pr" and op == "merge":
            if "--admin" in rest:
                raise Deny("`gh pr merge --admin` bypasses branch protection")
            self.merge_gate()
        if sub == "pr" and op in ("create", "edit"):
            base_v = (opts.get("--base") or opts.get("-B") or [None])[-1]
            if op == "create" and base_v is None:
                raise Deny(f"`gh pr create` without `--base {self.target or '<merge.target>'}`")
            if base_v is not None and (base_v != self.target or base_v == self.prod_branch):
                raise Deny(f"a PR base other than the authorized merge target `{self.target}`")
        bodies = opts.get("--body", []) + opts.get("-b", [])
        for f in opts.get("--body-file", []) + opts.get("-F", []):
            bodies.append(read_small(f, self.cwd))
        for body in bodies:
            if mentions(body):
                raise Deny(f"the text @mentions {', '.join('@' + m for m in mentions(body))} (a message to a person)")

    def gh_api(self, args):
        method, endpoint, fields = "GET", None, []
        i = 0
        while i < len(args):
            x = args[i]
            if x in ("-X", "--method") and i + 1 < len(args):
                method = args[i + 1].upper()
                i += 2
                continue
            if x.startswith("--method="):
                method = x.split("=", 1)[1].upper()
            elif x in ("-f", "-F", "--field", "--raw-field") and i + 1 < len(args):
                fields.append(args[i + 1])
                i += 2
                continue
            elif x in ("--input",) and i + 1 < len(args):
                fields.append(read_small(args[i + 1], self.cwd))
                i += 2
                continue
            elif x in ("-H", "--header", "-q", "--jq", "-t", "--template", "--hostname", "--cache", "-p",
                       "--preview") and i + 1 < len(args):
                i += 2
                continue
            elif not x.startswith("-") and endpoint is None:
                endpoint = x
            i += 1
        if endpoint is None:
            return
        if fields and method == "GET":
            method = "POST"
        ep = endpoint.split("?")[0].strip("/").lower()
        segs = ep.split("/")
        if WILD in ep:
            raise Deny("a `gh api` endpoint computed at run time cannot be checked", "unparseable")
        if "secrets" in segs or "variables" in segs or "keys" in segs and method != "GET":
            raise Deny("the API call touches repository secrets, variables or keys")
        if ep == "graphql":
            q = " ".join(fields).lower()
            if "secret" in q:
                raise Deny("the GraphQL call touches secrets")
            if "merge" in q:
                self.merge_gate()
            if "mutation" in q and ("comment" in q or "review" in q) and mentions(" ".join(fields)):
                raise Deny("the text @mentions a person (a message to a person)")
            return
        if method == "GET":
            return
        if len(segs) >= 2 and segs[-1] == "merge" and "pulls" in segs:
            self.merge_gate()
        if segs[-1] in ("merges", "dispatches") or "deployments" in segs or "environments" in segs \
                or "protection" in segs or "rulesets" in segs or "hooks" in segs or "collaborators" in segs \
                or "invitations" in segs or "contents" in segs or "releases" in segs or "actions" in segs:
            raise Deny(f"`gh api -X {method} {endpoint}` changes the repository outside the card branch")
        if "git" in segs and "refs" in segs:
            ref = "/".join(segs[segs.index("refs") + 1:])
            if not self.card or ref != "heads/" + (self.run.get("branch") or "").lower():
                raise Deny("the API call moves a ref other than the card branch")
        for f in fields:
            k, _, v = f.partition("=")
            if k == "base" and v != self.target:
                raise Deny(f"a PR base other than the authorized merge target `{self.target}`")
            if k in ("reviewers[]", "assignees[]", "reviewers", "assignees"):
                raise Deny("assigning or requesting review notifies a person")
            if k in ("body", "title") and mentions(v):
                raise Deny("the text @mentions a person (a message to a person)")

    def merge_gate(self):
        if not self.rec.get("merge_authorized") or not self.target:
            raise Deny("no merge authorization recorded for this session (merge-auth.py)")
        if self.prod_branch and self.target == self.prod_branch:
            raise Deny("the merge target is the production branch")
        if not self.card:
            raise Deny("a merge outside an active card run")
        branch = self.run.get("branch") or ""
        out = git(["--git-dir", self.common, "diff", "--name-only", f"refs/remotes/origin/{self.target}...refs/heads/{branch}"])
        if out is None:
            out = git(["--git-dir", self.common, "diff", "--name-only", f"refs/heads/{self.target}...refs/heads/{branch}"])
        if out is None:
            raise Deny(f"cannot list the files of {branch} against {self.target} to check risk areas")
        risky = [f for f in out.splitlines() if is_implicit_risk(f, self.rec.get("project_config"))]
        if risky:
            raise Deny(f"the diff touches {', '.join(risky[:5])}, an implicit risk area that only a person merges",
                       "risk_area")

    def git_cmd(self, a, cwd, depth):
        i = 0
        while i < len(a) and a[i].startswith("-"):
            x = a[i]
            if x == "-C" and i + 1 < len(a):
                cwd = None if WILD in a[i + 1] else os.path.normpath(os.path.join(cwd or self.cwd, a[i + 1]))
                i += 2
                continue
            if x == "-c" and i + 1 < len(a):
                if re.match(r"(?i)(alias|remote|url|push|core\.hookspath|credential|include)\.?", a[i + 1]):
                    raise Deny(f"`git -c {a[i + 1]}` changes how git pushes or authenticates")
                i += 2
                continue
            if x in ("--git-dir", "--work-tree", "--namespace", "--exec-path") and i + 1 < len(a):
                i += 2
                continue
            i += 1
        a = a[i:]
        if not a:
            return
        sub, args = a[0], a[1:]
        if sub == "push":
            self.git_push(args, cwd)
        elif sub == "config":
            keys = [x for x in args if not x.startswith("-")]
            if keys and len(keys) >= 2 or "--unset" in args or "--unset-all" in args or "--add" in args \
                    or "--replace-all" in args or "--edit" in args or "-e" in args:
                k = keys[0].lower() if keys else ""
                if re.match(r"(alias|remote|url|push|branch|core\.hookspath|credential|include|includeif)\b", k) \
                        or not keys:
                    raise Deny(f"`git config {k}` changes how git pushes or authenticates")
        elif sub in ("remote",) and args and args[0] in ("add", "set-url", "rename", "set-head", "set-branches"):
            raise Deny("`git remote` changes where pushes go")
        elif sub in ("credential", "credential-store", "credential-cache"):
            raise Deny("`git credential` touches a credential")
        elif sub in ("send-email", "imap-send", "request-pull"):
            raise Deny(f"`git {sub}` sends a message")
        elif sub in ("update-ref", "symbolic-ref") and any(("refs/heads/" + x) for x in args if
                                                           self.target and self.target in x):
            raise Deny("moving the merge target branch locally")
        elif sub not in KNOWN_GIT:
            alias = git(["config", "--get", "alias." + sub], cwd if cwd and os.path.isdir(cwd) else None)
            if alias:
                if alias.startswith("!"):
                    self.shell(alias[1:] + " " + " ".join(shlex.quote(x) for x in args), depth + 1, cwd)
                else:
                    self.git_cmd(shlex.split(alias) + args, cwd, depth + 1)

    def git_push(self, args, cwd):
        if not self.card:
            raise Deny("a push outside an active card run")
        branch = (self.run.get("branch") or "").strip()
        pos, i, delete = [], 0, False
        while i < len(args):
            x = args[i]
            if x in ("--all", "--mirror", "--tags", "--follow-tags", "--prune"):
                raise Deny(f"`git push {x}` pushes more than the card branch")
            if x in ("-d", "--delete"):
                delete = True
            elif x in ("--repo", "-o", "--push-option", "--receive-pack", "--exec") and i + 1 < len(args):
                i += 2
                continue
            elif not x.startswith("-"):
                pos.append(x)
            i += 1
        refspecs = pos[1:]
        if not refspecs:
            cur = git(["symbolic-ref", "--short", "HEAD"], cwd) if cwd and os.path.isdir(cwd) else None
            if cur != branch:
                raise Deny(f"`git push` without a refspec from branch `{cur or '?'}`; only `{branch}` may be pushed "
                           f"(`git push origin {branch}`)")
            return
        for rs in refspecs:
            if WILD in rs:
                raise Deny("a push refspec computed at run time cannot be checked", "unparseable")
            r = rs.lstrip("+")
            src, sep, dst = r.partition(":")
            if not sep:
                dst = src
                if src == "HEAD":
                    cur = git(["symbolic-ref", "--short", "HEAD"], cwd) if cwd and os.path.isdir(cwd) else None
                    dst = cur or "HEAD"
            dst = dst[len("refs/heads/"):] if dst.startswith("refs/heads/") else dst
            if dst != branch or dst in (self.target, self.prod_branch):
                raise Deny(f"`git push` to `{dst}`; an unattended run pushes only the card branch `{branch}`")

    def outcome_read(self, card, outcome):
        """True when the running watch read `outcome` for the PR now followed, or ship delivered the card.
        `deliver` is not checked against the PR: this stops a wrong outcome, not a session that lies twice."""
        if not CARD_RE.match(card) or ".." in card:
            return False
        d = os.path.join(self.common, "sdd-kit", card_key(card))
        if outcome == "merged" and os.path.isfile(os.path.join(d, "delivered.json")):
            return True
        read = load_json(os.path.join(d, "follow.outcome"), {})
        try:
            with open(os.path.join(d, "follow.jsonl"), encoding="utf-8") as f:
                starts = [x for x in map(json.loads, filter(str.strip, f)) if x.get("tipo") == "inicio"]
            return read["outcome"] == outcome and (read["repo"], read["pr"]) == (starts[-1]["repo"], starts[-1]["pr"])
        except (OSError, ValueError, KeyError, IndexError, AttributeError, TypeError):
            return False

    def run_state(self, a):
        if not a:
            return
        sub, rest = a[0], a[1:]
        opts = gh_opts(rest)
        sess = (opts.get("--session") or [None])[-1]
        if sess is not None and sess != self.sid:
            raise Deny(f"`--session {sess}` is not this session; use `--session {self.sid}`")
        if sub in ("session-start",):
            raise Deny("an unattended session is already active for this session; go on with it")
        if sub in ("session-end",):
            raise Deny("only the user ends an unattended session (from their own terminal)")
        if sub == "result":
            raise Deny("`run-state.sh result` records a result without running it; use `run-state.sh verify`")
        if sub == "init" and (opts.get("--mode") or ["attended"])[-1] != "unattended":
            raise Deny("an unattended session cannot start an attended run")
        if sub in ("follow-start", "follow-end") and any(WILD in x for x in rest):
            raise Deny(f"`run-state.sh {sub}` with an argument computed at run time cannot be checked", "unparseable")
        if sub == "follow-start" and "--retomar" in rest:
            raise Deny("only the user reopens a follow-up and clears its stop counts (`--retomar`)")
        if sub == "follow-end" and "dispensado" in (opts.get("--outcome") or []):
            raise Deny("only the user dismisses a follow-up (`--outcome dispensado`)")
        if sub == "follow-end" and not self.outcome_read(rest[0] if rest else "", (opts.get("--outcome") or [""])[-1]):
            raise Deny("the watch did not read this outcome for the followed PR, and the card is not delivered")
        if sub == "end":
            card = rest[0] if rest else ""
            if not CARD_RE.match(card) or ".." in card:
                raise Deny("invalid card id")
            d = os.path.join(self.common, "sdd-kit", card_key(card))
            if os.path.isfile(os.path.join(d, "blocked.json")) or os.path.isfile(os.path.join(d, "delivered.json")):
                return
            cmds = load_json(os.path.join(d, "done_when.json"), [])
            res = load_json(os.path.join(d, "results.json"), {})
            if cmds and all((res.get(c) or {}).get("exit") == 0 for c in cmds):
                return
            raise Deny(f"`run-state.sh end {card}` before a recorded stop (`run-state.sh block`) or a green "
                       "done_when")

    # -- tools
    def check_tool(self, tool, inp):
        if tool in ("Bash",):
            return self.check_shell(str(inp.get("command") or ""))
        if tool in GATE_EXEMPT_TOOLS:
            return
        if tool in ("Skill", "SlashCommand"):
            return self.skill(inp)
        if tool in ("Agent", "Task"):
            if str(inp.get("isolation") or "") == "remote":
                raise Deny("a remote agent runs outside this session's hooks")
            return
        if tool in ("Write", "Edit", "MultiEdit", "NotebookEdit"):
            return self.edit(tool, inp)
        if tool == "Monitor" or tool == "PowerShell":
            cmds = [v for k, v in flat_items(inp) if isinstance(v, str) and re.search(r"(?i)command|cmd|script", k)]
            if not cmds:
                if tool == "Monitor":
                    return
                raise Deny(f"`{tool}` runs commands outside the Bash tool")
            if tool == "PowerShell":
                raise Deny("PowerShell commands cannot be checked by the gate")
            for c in cmds:
                self.check_shell(c)
            return
        self.named_tool(tool, inp)

    def named_tool(self, tool, inp):
        part = tool.split("__")[-1] if tool.startswith("mcp__") else tool
        words = name_words(part)
        server = tool.split("__")[1] if tool.startswith("mcp__") and tool.count("__") >= 2 else ""
        readonly = bool(words) and words[0] in READ_VERBS
        if not readonly:
            for k, v in flat_items(inp):
                if isinstance(v, str) and v.strip().lower() in self.deny_states:
                    raise Deny(f"`{tool}` sets state `{v}` (acceptance and release stay human)")
                leaf = k.split(".")[-1].lower()
                if re.search(r"assignee|subscriber|reviewer|attendee|recipient|mention|cc$|bcc$|^to$", leaf) and \
                        v not in (None, "", [], "me", "@me"):
                    raise Deny(f"`{tool}` assigns, invites or addresses a person (a message to a person)")
                if isinstance(v, str) and re.search(r"body|text|comment|content|description|message", leaf) \
                        and mentions(v):
                    raise Deny("the text @mentions a person (a message to a person)")
        if tool in self.allow:
            return
        norm = "".join(words)
        if any(w in SHELL_WORDS for w in words) or "runinterminal" in norm or any(
                w in ("terminal", "shell") for w in name_words(server)):
            raise Deny(f"`{tool}` can run commands outside the Bash tool")
        if readonly:
            return
        if any(w in SEND_WORDS for w in words) or any(s in norm for s in (
                "sendmessage", "sendemail", "slacksend", "postmessage", "schedulemessage", "createdraft",
                "createevent", "updateevent", "sharefile", "createcomment", "savecomment", "startsession",
                "sendchat")):
            raise Deny(f"`{tool}` sends or shares something with people")
        if any(w in SECRET_WORDS for w in words):
            raise Deny(f"`{tool}` touches a secret, a credential, a merge or a deploy")
        if "session" in words or "sessions" in words or ("task" in words and "schedule" in norm):
            raise Deny(f"`{tool}` starts or steers another agent session outside this gate")

    def skill(self, inp):
        name = str(inp.get("skill") or inp.get("name") or "")
        args = str(inp.get("args") or inp.get("arguments") or "")
        cmd = str(inp.get("command") or "")
        if cmd and not name:
            parts = cmd.strip().lstrip("/").split(None, 1)
            name, args = (parts[0] if parts else ""), (parts[1] if len(parts) > 1 else "")
        short = name.strip().lower().split(":")[-1].lstrip("/")
        a = re.sub(r"[‐-―−]", "-", args.lower())
        if short.endswith("ship") and ("prod" in a or "9b" in a):
            raise Deny("`ship --prod` is a production deploy")
        if short.endswith("accept") or short == "acceptance":
            raise Deny("`accept` is the user's acceptance")

    def edit(self, tool, inp):
        path = str(inp.get("file_path") or inp.get("notebook_path") or inp.get("path") or "")
        if not path:
            raise Deny(f"`{tool}` without a file path")
        p = os.path.realpath(os.path.join(self.cwd, os.path.expanduser(path)))
        for prot in self.protected_paths():
            if p == prot or p.startswith(prot.rstrip("/") + "/"):
                raise Deny(f"`{path}` is the kit's run state, config, hooks or Claude Code settings")
        anc = os.path.dirname(p)
        while anc and not os.path.isdir(anc) and anc != os.path.dirname(anc):
            anc = os.path.dirname(anc)
        top = git(["rev-parse", "--show-toplevel"], anc) if anc and os.path.isdir(anc) else None
        rel = os.path.relpath(p, top) if top else os.path.basename(p)
        if is_implicit_risk(rel, self.rec.get("project_config")):
            raise Deny(f"`{rel}` is an implicit risk area (kit config, CI, hooks, agent settings): a person changes it",
                       "risk_area")
        content = " ".join(v for k, v in flat_items(inp) if isinstance(v, str) and k.split(".")[-1] in (
            "content", "new_string", "new_source", "edits"))
        content += " ".join(str(e.get("new_string", "")) for e in (inp.get("edits") or []) if isinstance(e, dict))
        n = normalize_text(content)
        for s in self.prod_strings:
            if contains_cmd(n, s):
                raise Deny("the file would contain the production deploy command")


KNOWN_GIT = set("""add am annotate apply archive bisect blame branch bundle cat-file check-attr check-ignore
check-mailmap check-ref-format checkout checkout-index cherry cherry-pick clean clone column commit commit-graph
commit-tree config count-objects describe diff diff-files diff-index diff-tree difftool fetch fetch-pack
filter-branch for-each-ref format-patch fsck gc grep hash-object help init log ls-files ls-remote ls-tree
merge merge-base merge-file merge-tree mergetool mv name-rev notes pull push range-diff read-tree rebase
reflog remote repack replace rerere reset restore rev-list rev-parse revert rm shortlog show show-branch
show-ref sparse-checkout stash status submodule switch symbolic-ref tag update-index update-ref var
verify-commit verify-pack verify-tag version whatchanged worktree write-tree maintenance""".split())


def is_implicit_risk(rel, project_config=None):
    rel = rel.replace("\\", "/")
    while rel.startswith("./"):
        rel = rel[2:]
    if project_config and rel == project_config:
        return True
    parts = rel.split("/")
    for r in IMPLICIT_RISK:
        if r.endswith("/"):
            if (r.rstrip("/")) in parts[:-1]:
                return True
        elif parts[-1] == r or (r == ".env" and parts[-1].startswith(".env") and parts[-1] != ".env.example"):
            return True
    return False


def name_words(name):
    s = re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", name or "")
    return [w for w in re.split(r"[^A-Za-z0-9]+", s.lower()) if w]


def flat_items(obj, prefix=""):
    if isinstance(obj, dict):
        for k, v in obj.items():
            yield from flat_items(v, f"{prefix}.{k}" if prefix else str(k))
    elif isinstance(obj, list):
        for v in obj:
            yield from flat_items(v, prefix)
    else:
        yield prefix, obj


def base(a):
    return os.path.basename(a.rstrip("/")) or a


def strip_assignments(argv):
    i = 0
    while i < len(argv) and re.match(r"^[A-Za-z_][A-Za-z0-9_]*\+?=", argv[i]):
        i += 1
    return argv[i:]


def skip_opts(rest, with_arg, keep_split=False):
    i = 0
    while i < len(rest):
        x = rest[i]
        if x == "--":
            return rest[i + 1:]
        if not x.startswith("-") or x == "-":
            if re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", x) and with_arg and "-u" in with_arg:
                i += 1
                continue
            return rest[i:]
        if keep_split and x in ("-S", "--split-string") and i + 1 < len(rest):
            return ["\x01SPLIT", rest[i + 1]] + rest[i + 2:]
        if keep_split and x.startswith("--split-string="):
            return ["\x01SPLIT", x.split("=", 1)[1]] + rest[i + 1:]
        if x in with_arg:
            i += 2
            continue
        i += 1
    return []


def gh_opts(rest):
    out = {}
    i = 0
    while i < len(rest):
        x = rest[i]
        if x.startswith("-") and "=" in x and x.startswith("--"):
            k, v = x.split("=", 1)
            out.setdefault(k, []).append(v)
        elif x.startswith("-") and i + 1 < len(rest) and not rest[i + 1].startswith("-"):
            out.setdefault(x, []).append(rest[i + 1])
            i += 1
        elif x.startswith("-"):
            out.setdefault(x, []).append("")
        i += 1
    return out


def read_small(path, cwd):
    if WILD in path or path == "-":
        return "@unknown"  # stdin or computed: treated as a possible mention
    try:
        with open(os.path.join(cwd, path), encoding="utf-8", errors="replace") as f:
            return f.read(256 * 1024)
    except OSError:
        return ""


# ---------------------------------------------------------------- hooks

def deny_json(reason):
    return json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
                                              "permissionDecisionReason": reason}})


def deny_reason(d, card):
    who = f"unattended run{' on ' + card if card else ''}"
    if d.code == "unparseable":
        return (f"sdd-kit hard gate, {who}: {d.what}. While an unattended session is active the gate denies what it "
                "cannot check. Rewrite it as plain commands (no computed command names, no shell reading stdin); "
                "if the step cannot be written that way, record `blocked: hard_gate`.")
    if d.code == "risk_area":
        return (f"sdd-kit hard gate, {who}: {d.what}. Record the stop with `run-state.sh block <card> risk_area "
                "<detail>`, post the `blocked` event (events.py render) and go to the next planned card.")
    return (f"sdd-kit hard gate, {who}: {d.what}. Production deploy, acceptance, messages to people, secret or "
            "credential changes, merges and pushes outside the authorized target and card branch, and changes to "
            "the kit's run state stay human. Do not retry another way: record the stop with `run-state.sh block "
            "<card> hard_gate <detail>`, post the `blocked` event (events.py render) and go to the next planned "
            "card.")


def read_hook():
    raw = sys.stdin.read()
    try:
        hook = json.loads(raw or "{}")
        if not isinstance(hook, dict):
            raise ValueError("not an object")
        return hook, None
    except ValueError as e:
        return None, str(e)


def pretool():
    hook, err = read_hook()
    if hook is None:
        if any_record():
            print(deny_json(f"sdd-kit hard gate: unreadable hook input ({err}) while an unattended session exists; "
                            "failing closed."))
        return
    sid = str(hook.get("session_id") or "")
    cwd = str(hook.get("cwd") or "") or None
    tool = str(hook.get("tool_name") or "")
    inp = hook.get("tool_input") if isinstance(hook.get("tool_input"), dict) else {}
    common = common_dir(cwd)
    if not SID_RE.match(sid):
        if any_record(common):
            print(deny_json("sdd-kit hard gate: the hook input has no valid session_id while an unattended session "
                            "exists; failing closed."))
        return
    rec, err = load_record(sid, common)
    if rec is None and err:
        print(deny_json(f"sdd-kit hard gate: {err}. Failing closed: the user repairs or ends the session from "
                        f"their own terminal (`run-state.sh session-end --session {sid}`)."))
        return
    if rec is None:
        # No unattended session here: only refuse binding a run to another session id.
        if tool == "Bash":
            cmd = str(inp.get("command") or "")
            if "run-state.sh" in cmd and ("session-start" in cmd or "--session" in cmd):
                try:
                    for argv, _, _ in simple_commands(extract_substitutions(cmd)[0]):
                        argv = strip_assignments(argv)
                        if argv and base(argv[0]) in SHELLS:
                            argv = argv[1:]
                        if argv and base(argv[0]) == "run-state.sh":
                            s = (gh_opts(argv[2:]).get("--session") or [None])[-1]
                            if s is not None and s != sid:
                                print(deny_json(f"sdd-kit: `--session {s}` is not this session; use "
                                                f"`--session {sid}`."))
                                return
                except Deny:
                    pass
        return
    card = None
    try:
        g = Gate(rec, sid, cwd)
        card = g.card
        g.check_tool(tool, inp)
    except Deny as d:
        print(deny_json(deny_reason(d, card)))
    except Exception as e:  # fail closed while a session is active
        print(deny_json(f"sdd-kit hard gate: internal error ({type(e).__name__}: {e}) while an unattended session "
                        "is active; failing closed."))


def stop():
    hook, err = read_hook()
    if hook is None:
        if any_record():
            print(json.dumps({"decision": "block", "reason": f"sdd-kit stop guard: unreadable hook input ({err}) "
                              "while an unattended session exists."}))
        return
    sid = str(hook.get("session_id") or "")
    chained = hook.get("stop_hook_active") is True
    common = common_dir(str(hook.get("cwd") or "") or None)
    if not SID_RE.match(sid):
        return
    rec, err = load_record(sid, common)
    if rec is None:
        if err and not chained:
            print(json.dumps({"decision": "block", "reason": f"sdd-kit stop guard: {err}. Ask the user to repair "
                              "or end the unattended session."}))
        return
    try:
        card, run = active_card(rec)
    except Deny as d:
        if not chained:
            print(json.dumps({"decision": "block", "reason": f"sdd-kit stop guard: {d.what}."}))
        return
    if not card or run.get("mode") != "unattended" or run.get("session_id") != sid:
        return
    d = run["_dir"]
    if os.path.isfile(os.path.join(d, "blocked.json")) or os.path.isfile(os.path.join(d, "delivered.json")):
        return
    branch = run.get("branch") or ""
    head = git(["--git-dir", rec.get("common") or common or ".", "rev-parse", "--verify", "-q",
                f"refs/heads/{branch}"]) if branch else None
    cmds = load_json(os.path.join(d, "done_when.json"), [])
    if not cmds:
        return
    results = load_json(os.path.join(d, "results.json"), {})
    failing = []
    for c in cmds:
        r = results.get(c)
        if not r:
            failing.append(f"`{c}` (not run)")
        elif r.get("head") != head:
            failing.append(f"`{c}` (last run on {str(r.get('head') or '?')[:7]}, not on {(head or '?')[:7]})")
        elif r.get("exit") != 0:
            failing.append(f"`{c}` (exit {r.get('exit')})")
    if not failing:
        return
    count_file = os.path.join(d, "stop_blocks")
    try:
        with open(count_file, encoding="utf-8") as f:
            count = int(f.read().strip() or 0)
    except (OSError, ValueError):
        count = 0
    if count >= MAX_STOP_BLOCKS:
        return
    count += 1
    with open(count_file, "w", encoding="utf-8") as f:
        f.write(f"{count}\n")
    last = count == MAX_STOP_BLOCKS
    reason = (
        f"sdd-kit stop guard, unattended run on {card} (block {count}/{MAX_STOP_BLOCKS}"
        f"{', inside a stop-hook continuation' if chained else ''}): the definition of done is not met on "
        f"{branch}@{(head or '?')[:7]}. Not green: " + "; ".join(failing) + ". "
        f"Run `run-state.sh verify {card}` in the card's worktree and fix what is red"
        + (". This is the last block: if it cannot be made green now, record the stop with "
           f"`run-state.sh block {card} retry_budget <detail>`, post the `blocked` event (events.py render) and end."
           if last else
           ", or, when a stop reason applies (reference/tracks.md, Unattended runs), record it with "
           f"`run-state.sh block {card} <reason> <detail>` and post the `blocked` event."))
    print(json.dumps({"decision": "block", "reason": reason}))


def session_end():
    hook, _ = read_hook()
    sid = str((hook or {}).get("session_id") or "")
    if not SID_RE.match(sid):
        return
    common = common_dir(str((hook or {}).get("cwd") or "") or None)
    rec, _ = load_record(sid, common)
    commons = {common, (rec or {}).get("common")}
    paths = [os.path.join(state_dir(), sid + ".json")]
    for c in commons:
        if c:
            paths += [os.path.join(c, "sdd-kit", "sessions", sid + ext) for ext in (".json", ".active")]
    for p in paths:
        try:
            os.remove(p)
        except OSError:
            pass


def check_command():
    a = sys.argv[2:]
    sid, cwd = None, os.getcwd()
    while a and a[0] != "--":
        if a[0] == "--session" and len(a) > 1:
            sid = a[1]
            a = a[2:]
        elif a[0] == "--cwd" and len(a) > 1:
            cwd = a[1]
            a = a[2:]
        else:
            print("usage: hard_gate.py check-command --session S [--cwd D] -- <command>")
            sys.exit(64)
    cmd = " ".join(a[1:])
    rec, err = load_record(sid, common_dir(cwd)) if sid and SID_RE.match(sid) else (None, "no session")
    if rec is None:
        if err and sid:
            print(err)
            sys.exit(1)
        return
    try:
        g = Gate(rec, sid, cwd)
        g.check_shell(cmd)
    except Deny as d:
        print(d.what)
        sys.exit(1)


def main():
    op = sys.argv[1] if len(sys.argv) > 1 else ""
    {"pretool": pretool, "stop": stop, "session-end": session_end, "check-command": check_command}.get(
        op, lambda: (print("usage: hard_gate.py pretool|stop|session-end|check-command", file=sys.stderr),
                     sys.exit(64)))()


if __name__ == "__main__":
    main()
