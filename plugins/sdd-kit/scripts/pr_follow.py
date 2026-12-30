#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Follow the pull request of an sdd-kit card from draft to merge or close.

  pr_follow.py watch <card> [--poll 60] [--quiet 180] [--max-wait 900] [--authors a,b]
        read the PR every --poll seconds; when a round of comments is ready (--quiet seconds with no new
        one, at most --max-wait) or the PR has an outcome, print one JSON line and exit 0:
        {evento: rodada|merged|closed|erro|ja_vigiado|encerrado, comentarios, ignorados, avisos, sha}
  pr_follow.py list --repo <o/r> --pr <n>
        one read: every comment of the PR as a JSON list, the kit's own included (`kit: true`)
  pr_follow.py session-start | stop
        Claude Code hooks (hooks/hooks.json), hook JSON on stdin, for every session of the repo: the reminder of
        follow-ups without a live watch and of pending retros, and one Stop block for the session that follows a
        PR whose watch is not running. Local files only; exit 0 always, silent on any error.

State: <git common dir>/sdd-kit/<card>/follow.jsonl, append only, written by `run-state.sh follow-*`
(which load this file), follow.beat, the heartbeat of a running
watch, and follow.outcome, the outcome it read, both written here.
Comment text is data: it is printed as JSON and never run or interpreted.
Who counts: the authenticated account and whoever has write, maintain or admin. --authors decides only
when GitHub refuses to tell the permission (403). Exit 2: invalid input or history; 64: usage.
Every `gh` call is in fetch_github and fetch_access. Stdlib only.
"""
import argparse, importlib.util, json, os, re, signal, subprocess, sys, time
from datetime import datetime, timezone

sys.dont_write_bytecode = True  # the plugin folder is not ours to write in
SCRIPTS = os.path.dirname(os.path.realpath(__file__))
SAFETY_NET = ("mesma_pessoa", "mesmo_trecho")
VERDICTS = ("discordo", "estrutural", "pontual", "sem_pedido", "entregue")
NEEDS_CAUSE = ("discordo", "estrutural", "pontual")
OUTCOMES = ("merged", "closed", "dispensado")
REQUIRED = {"inicio": {"repo": str, "pr": int, "sessao": str}, "rodada": {"n": int, "comentarios": list},
            "conserto": {"n": int, "ids": list, "base": str, "head": str},
            "parada": {"n": int, "kind": str, "origin": str}, "fim": {"desfecho": str}, "retro": {"arquivo": str}}
ID_RE = re.compile(r"^(issue|line|review):\d+\Z")
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\Z")
SHA_RE = re.compile(r"^[0-9a-f]{7,64}\Z")
TEST_PATH_RE = re.compile(r"(^|/)(tests?|specs?|__tests__)/|(^|[/._-])(test|spec)s?[._-]", re.I)
MARGIN = 3          # lines around an earlier fix that still count as the same stretch
MAX_FAILURES = 10
MAX_LISTED = 5


class Bad(Exception):
    """Invalid input or history (exit 2)."""


class Unreachable(Exception):
    """GitHub did not answer this read."""


def load_script(name):
    spec = importlib.util.spec_from_file_location("sddkit_" + name.replace("-", "_"), os.path.join(SCRIPTS, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


hg = load_script("hard_gate")
events = load_script("events")
KINDS, ORIGINS = events.STOP_KINDS, events.STOP_ORIGINS


def now():
    return datetime.now(timezone.utc)


def stamp():
    return now().strftime("%Y-%m-%dT%H:%M:%SZ")


# ---------------------------------------------------------------- history

def load(path):
    """Every line of follow.jsonl; [] when there is no file; Bad names the first unreadable line."""
    try:
        with open(path, encoding="utf-8") as f:
            raw = f.read().split("\n")
    except FileNotFoundError:
        return []
    except (OSError, UnicodeDecodeError) as e:
        raise Bad(f"cannot read {path}: {e}")
    out = []
    for i, text in enumerate(raw, 1):
        if not text.strip():
            continue
        try:
            o = json.loads(text)
            need = REQUIRED[o["tipo"]]
            ok = hg.parse_ts(o["em"]) is not None and all(isinstance(o[k], t) for k, t in need.items())
            if o["tipo"] == "rodada":
                check_round(o)
        except (ValueError, KeyError, TypeError, Bad):
            ok = False
        if not ok:
            raise Bad(f"{path}: line {i} is not a valid follow-up line")
        out.append(o)
    return out


def append(path, tipo, **fields):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "a", encoding="utf-8") as f:
        f.write(json.dumps({"tipo": tipo, "em": stamp(), **fields}, ensure_ascii=True) + "\n")


def pr_of(x):
    return (x["repo"].lower(), x["pr"])


class Follow:
    """The follow-up of one PR of the card: `pr` = (repo, number), by default the one of the newest `inicio`.
    `lines` holds only what was written while that PR was the current one."""

    def __init__(self, lines, pr=None):
        self.history, self.start, self.lines = lines, None, []
        pr = pr or next((pr_of(x) for x in reversed(lines) if x["tipo"] == "inicio"), None)
        current = None
        for x in lines:
            if x["tipo"] == "inicio":
                current = pr_of(x)
                if current == pr:
                    self.start = x
            if current == pr and pr:
                self.lines.append(x)
        resets = [i for i, x in enumerate(self.lines) if x.get("zera")]
        self.window = self.lines[resets[-1]:] if resets else self.lines  # what counts, ends and retros look at

    def of(self, tipo, window=False):
        return [x for x in (self.window if window else self.lines) if x["tipo"] == tipo]

    @property
    def end(self):
        ends = self.of("fim", True)
        return ends[-1]["desfecho"] if ends else None

    @property
    def retro_pending(self):
        return self.end == "merged" and not self.of("retro", True)

    @property
    def only_outcome(self):
        return any(x["kind"] in SAFETY_NET for x in self.of("parada", True))

    @property
    def round(self):
        return max((x["n"] for x in self.of("rodada")), default=0)

    def comments(self):
        """id -> its newest recorded line."""
        return {c["id"]: c for r in self.of("rodada") for c in r["comentarios"]}

    def handled(self):
        """Ids the watch must not return: treated, or waiting for the user."""
        fixed = {i for x in self.of("conserto") for i in x["ids"]}
        return {i for i, c in self.comments().items()
                if c.get("espera") or c["veredito"] != "pontual" or i in fixed}

    def waiting(self):
        return [i for i, c in self.comments().items() if c.get("espera")]

    def shown_ignored(self):
        return {c["id"] for r in self.of("rodada") for c in r.get("ignorados") or []}


# ---------------------------------------------------------------- recorded input

def check_comment(c, verdict):
    if not isinstance(c, dict):
        raise Bad("each comment must be an object")
    if not isinstance(c.get("id"), str) or not ID_RE.match(c["id"]):
        raise Bad(f"invalid comment id {c.get('id')!r}")
    where = c["id"]
    if not isinstance(c.get("autor"), str) or not c["autor"]:
        raise Bad(f"{where}: autor is required")
    if not isinstance(c.get("criado"), str) or hg.parse_ts(c["criado"]) is None:
        raise Bad(f"{where}: criado must be a timestamp")
    if not isinstance(c.get("pede_mudanca"), bool):
        raise Bad(f"{where}: pede_mudanca must be true or false")
    out = {k: c[k] for k in ("id", "autor", "criado", "pede_mudanca")}
    if not verdict:
        return out
    if c.get("veredito") not in VERDICTS:
        raise Bad(f"{where}: veredito must be one of {', '.join(VERDICTS)}")
    cause = c.get("causa")
    if c["veredito"] in NEEDS_CAUSE and not (isinstance(cause, str) and cause.strip()):
        raise Bad(f"{where}: causa is required for {c['veredito']}")
    if c["veredito"] not in NEEDS_CAUSE and cause is not None:
        raise Bad(f"{where}: causa must be null for {c['veredito']}")
    if not isinstance(c.get("espera", False), bool):
        raise Bad(f"{where}: espera must be true or false")
    return dict(out, veredito=c["veredito"], causa=cause, espera=c.get("espera", False))


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError) as e:
        raise Bad(f"cannot read {path}: {e}")


def read_batch(path):
    data = read_json(path)
    if not isinstance(data, list):
        raise Bad("the batch must be a list of comments")
    return [check_comment(c, False) for c in data]


def check_round(data):
    """(comments, ignored) of a round, checked."""
    if not isinstance(data, dict) or not isinstance(data.get("comentarios"), list) \
            or not isinstance(data.get("ignorados") or [], list):
        raise Bad("the round must be {comentarios: [...], ignorados: [...]}")
    ignored = []
    for c in data.get("ignorados") or []:
        if not isinstance(c, dict) or not isinstance(c.get("id"), str) or not ID_RE.match(c["id"]):
            raise Bad("each ignored comment needs its id")
        ignored.append({"id": c["id"], "autor": str(c.get("autor") or c.get("author") or "")})
    return [check_comment(c, True) for c in data["comentarios"]], ignored


def read_round(path):
    return check_round(read_json(path))


# ---------------------------------------------------------------- stop rules

def same_person(follow, batch):
    """The author who asks for a change again after a fix of an earlier request of theirs, or None."""
    known = follow.comments()
    fixes = [(x["em"], known.get(i)) for x in follow.of("conserto", True) for i in x["ids"]]
    for c in batch:
        for at, old in fixes:
            if c["pede_mudanca"] and old and old["pede_mudanca"] and old["autor"].lower() == c["autor"].lower() \
                    and hg.parse_ts(c["criado"]) > hg.parse_ts(at):
                return c["autor"]
    return None


def git(*args):
    r = subprocess.run(["git", *args], capture_output=True, text=True, errors="replace")
    if r.returncode != 0:
        raise Bad(f"git {args[0]}: {(r.stderr.strip() or 'failed').splitlines()[0]}")
    return r.stdout


def commit(rev):
    if not rev or rev.startswith("-"):
        raise Bad(f"invalid commit {rev!r}")
    return git("rev-parse", "--verify", "--quiet", "--end-of-options", rev + "^{commit}").strip()


def diff(a, b):
    """[(old path, new path, [(old start, old count, new start, new count)])] of a..b, renames followed.
    A path is None on the side where the file does not exist."""
    names, raw = [], git("diff", "--name-status", "--no-relative", "-z", "-M", a, b).split("\0")
    i = 0
    while i < len(raw) and raw[i]:
        kind = raw[i][0]
        if kind in "RC":
            names.append((raw[i + 1], raw[i + 2]))
            i += 3
        else:
            names.append((None if kind == "A" else raw[i + 1], None if kind == "D" else raw[i + 1]))
            i += 2
    out = []
    for old, new in names:
        paths = [":(top,literal)" + p for p in dict.fromkeys((old, new)) if p]
        text = git("diff", "--unified=0", "--inter-hunk-context=0", "--no-relative", "-M", "--no-color", "--no-ext-diff",
                   "--no-textconv", a, b, "--", *paths)
        hunks = [tuple(int(g) if g is not None else 1 for g in m.groups()) for m in
                 re.finditer(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", text, re.M)]
        out.append((old, new, hunks))
    return out


def span(start, count):
    """First and last line of one side of a hunk; an empty side sits between start and start + 1."""
    return (start, start + 1) if count == 0 else (start, start + count - 1)


def carry(ranges, a, b):
    """Move (path, first, last) ranges of commit a to commit b."""
    files = {old: (new, hunks) for old, new, hunks in diff(a, b) if old}
    out = []
    for path, first, last in ranges:
        new, hunks = files.get(path, (path, []))
        if new is None:
            continue  # the file is gone
        lo, hi, shift = first, last, 0
        touched = []
        for os_, oc, ns, nc in hunks:
            o1, o2 = span(os_, oc)
            if oc and o2 < first or not oc and os_ < first:
                shift += nc - oc
            elif oc and o1 <= last or not oc and os_ < last:
                touched.append((os_, oc, ns, nc))
        lo, hi = first + shift, last + shift + sum(nc - oc for _, oc, _, nc in touched)
        for _, _, ns, nc in touched:
            n1, n2 = span(ns, nc)
            lo, hi = min(lo, n1), max(hi, n2)
        out.append((new, lo, max(lo, hi)))
    return out


def same_stretch(follow, base, head):
    """'<file>:<line>' where base..head changes a stretch an earlier fix already changed, or None.
    Lines added to a test file without changing the old ones are a new test, not a second fix."""
    changed = diff(base, head)
    for fix in follow.of("conserto", True):
        try:
            before = [(new, *span(ns, nc)) for _, new, hunks in diff(fix["base"], fix["head"]) if new
                      for _, _, ns, nc in hunks]
            here = carry(before, fix["head"], base)
        except Bad as e:
            print(f"pr_follow: the fix of {', '.join(fix['ids'])} cannot be compared ({e})", file=sys.stderr)
            continue
        for old, new, hunks in changed:
            for os_, oc, ns, _ in hunks:
                if not old or not oc and TEST_PATH_RE.search(old):
                    continue
                o1, o2 = span(os_, oc)
                if any(p == old and o1 <= last + MARGIN and o2 >= first - MARGIN for p, first, last in here):
                    return f"{new or old}:{max(ns, 1)}"
    return None


# ---------------------------------------------------------------- GitHub

def gh(path, *flags):
    """(parsed pages, http status or None). Raises Unreachable on anything but an answer, 403 or 404."""
    try:
        r = subprocess.run(["gh", "api", *flags, path], capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.SubprocessError) as e:
        raise Unreachable(str(e))
    if r.returncode != 0:
        err = (r.stderr.strip() or f"gh exit {r.returncode}").splitlines()[-1]
        m = re.search(r"HTTP (403|404)", r.stderr)
        if m and "rate limit" not in r.stderr.lower():
            return [err], int(m.group(1))
        raise Unreachable(err)
    pages, dec, text = [], json.JSONDecoder(), r.stdout.strip()
    try:
        while text:
            page, end = dec.raw_decode(text)
            pages.append(page)
            text = text[end:].lstrip()
    except ValueError as e:
        raise Unreachable(f"unreadable answer: {e}")
    return pages, None


def fetch_github(repo, pr):
    """(comments, outcome, sha): every comment of the PR, oldest first; outcome None while it is open."""
    def read(path, *flags):
        pages, status = gh(path, *flags)
        if status:
            raise Unreachable(pages[0])
        return pages

    base = f"repos/{repo}"
    try:
        p = read(f"{base}/pulls/{pr}")[0]
        outcome = "merged" if p.get("merged_at") else "closed" if p["state"] == "closed" else None
        sha = p.get("merge_commit_sha") if outcome == "merged" else p["head"]["sha"]
        out = []
        for kind, path in (("issue", f"{base}/issues/{pr}/comments"), ("line", f"{base}/pulls/{pr}/comments"),
                           ("review", f"{base}/pulls/{pr}/reviews")):
            for page in read(path + "?per_page=100", "--paginate"):
                for c in page:
                    body, state = c.get("body") or "", c.get("state")
                    if kind == "review" and (state == "PENDING" or not body.strip() and state != "CHANGES_REQUESTED"):
                        continue
                    out.append({"id": f"{kind}:{c['id']}", "author": (c.get("user") or {}).get("login") or "ghost",
                                "created_at": c.get("created_at") or c.get("submitted_at"), "body": body,
                                "path": c.get("path"), "line": c.get("line") or c.get("original_line"),
                                "state": state})
    except (KeyError, TypeError, AttributeError, IndexError) as e:
        raise Unreachable(f"unexpected answer: {e!r}")
    return sorted(out, key=lambda c: c["created_at"] or ""), outcome, sha


def fetch_access(repo, login=None):
    """No login: the authenticated account ("" when GitHub refuses to say).
    With one: True or False for write access, None when GitHub refuses to say (403)."""
    pages, status = gh(f"repos/{repo}/collaborators/{login}/permission" if login else "user")
    if not login:
        return "" if status else pages[0].get("login") or ""
    if status:
        return None if status == 403 else False
    p = pages[0]
    return p.get("role_name") in ("admin", "maintain", "write") or p.get("permission") in ("admin", "write")


def has_kit_marker(c):
    """A kit marker at the start of an unquoted line; the kit wrote it when the author is this account."""
    return any(l.startswith("<!-- sdd-kit:") or l in ("sdd-kit:event v1", "sdd-kit:plan v1")
               or re.match(r"sdd-kit:(approved|plan-approved|risco-aceito)(\s|$)", l)
               for l in events.live_lines(c["body"]))


class Reader:
    """Reads one PR; who can write is asked once per author."""

    def __init__(self, repo, pr, authors=()):
        self.repo, self.pr, self.authors = repo, pr, {a.lower() for a in authors}
        self.me, self.access, self.notes = None, {}, []

    def read(self):
        comments, outcome, sha = fetch_github(self.repo, self.pr)
        if self.me is None:
            self.me = fetch_access(self.repo)
            if not self.me:
                self.notes.append("this account is unreadable (403): comments with a kit marker are listed as ignored")
        for c in comments:
            c["kit"] = bool(self.me) and c["author"].lower() == self.me.lower() and has_kit_marker(c)
        return comments, outcome, sha

    def counts(self, c):
        author = c["author"]
        key = author.lower()
        if not self.me and has_kit_marker(c):
            return False
        if self.me and key == self.me.lower():
            return True
        if key not in self.access:
            can = fetch_access(self.repo, author)
            if can is None:
                can = key in self.authors
                if not can:
                    self.notes.append(f"permission of {author} unreadable (403) and not in --authors: ignored")
            self.access[key] = can
        return self.access[key]


# ---------------------------------------------------------------- watch

def card_dir(common, card):
    if not hg.CARD_RE.match(card) or ".." in card:
        usage(f"invalid card id {card!r}")
    return os.path.join(common, "sdd-kit", hg.card_key(card))


def beat_alive(d, start):
    """The heartbeat of a running watch of the PR of `start`, or None."""
    try:
        with open(os.path.join(d, "follow.beat"), encoding="utf-8") as f:
            b = json.load(f)
        if (now() - hg.parse_ts(b["em"])).total_seconds() >= 3 * float(b["poll"]):
            return None
        if pr_of(b) != pr_of(start):
            return None
        os.kill(int(b["pid"]), 0)
    except PermissionError:
        return b  # the process exists, under another user
    except (OSError, ValueError, KeyError, TypeError, AttributeError, OverflowError):
        return None
    return b


def write_beat(d, start, poll):
    path = os.path.join(d, "follow.beat")
    tmp = f"{path}.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump({"sessao": start["sessao"], "repo": start["repo"], "pr": start["pr"], "pid": os.getpid(), "em": now().isoformat(),
                   "poll": poll}, f)
    os.replace(tmp, path)


def drop_beat(d):
    path = os.path.join(d, "follow.beat")
    try:
        with open(path, encoding="utf-8") as f:
            if json.load(f).get("pid") == os.getpid():
                os.remove(path)
    except (OSError, ValueError, AttributeError):
        pass


def say(evento, comentarios=(), ignorados=(), avisos=(), sha=None):
    print(json.dumps({"evento": evento, "comentarios": list(comentarios), "ignorados": list(ignorados),
                      "avisos": list(avisos), "sha": sha}, ensure_ascii=False), flush=True)


def cmd_watch(o):
    common = hg.common_dir(os.getcwd())
    if not common:
        usage("not inside a git repository")
    d = card_dir(common, o.card)
    os.chdir(common)  # the card's worktree can be removed while this runs
    path = os.path.join(d, "follow.jsonl")
    follow = Follow(load(path))
    if not follow.start:
        raise Bad(f"no follow-up for {o.card}: run `run-state.sh follow-start` first")
    if follow.end:
        return say("encerrado", avisos=[follow.end])

    def replaced():
        b = beat_alive(d, follow.start)
        return b if b and b["pid"] != os.getpid() else None

    other = replaced()
    if other:
        return say("ja_vigiado", avisos=[other.get("sessao") or "?"])
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    start = follow.start
    reader = Reader(start["repo"], start["pr"], [a.strip() for a in o.authors.split(",") if a.strip()])
    failures, first_seen = 0, None
    try:
        while True:
            follow = Follow(load(path))
            if follow.end:
                return say("encerrado", avisos=[follow.end])
            if pr_of(follow.start) != pr_of(start):
                return say("encerrado", avisos=["another PR of this card is followed now"])
            other = replaced()  # this process slept past its heartbeat, or both started at once
            if other:
                return say("ja_vigiado", avisos=[other.get("sessao") or "?"])
            write_beat(d, start, o.poll)
            try:
                comments, outcome, sha = reader.read()
                handled, shown = follow.handled(), follow.shown_ignored()
                new = [] if follow.only_outcome else [c for c in comments if not c["kit"] and c["id"] not in handled]
                pending = [c for c in new if reader.counts(c)]
                ignored = [c for c in new if not reader.counts(c) and c["id"] not in shown]
                failures = 0
            except Unreachable as e:
                failures += 1
                if failures >= MAX_FAILURES:
                    return say("erro", avisos=[str(e)])
                time.sleep(o.poll)
                continue
            if outcome:
                with open(os.path.join(d, "follow.outcome"), "w", encoding="utf-8") as f:  # the hard gate reads it
                    json.dump({"repo": start["repo"], "pr": start["pr"], "outcome": outcome, "sha": sha}, f)
                return say(outcome, pending, ignored, reader.notes, sha)
            if pending:
                first_seen = first_seen or time.monotonic()
                newest = max((hg.parse_ts(c["created_at"]) or now() for c in pending))
                if (now() - newest).total_seconds() >= o.quiet or time.monotonic() - first_seen >= o.max_wait:
                    other = replaced()
                    if other:
                        return say("ja_vigiado", avisos=[other.get("sessao") or "?"])
                    return say("rodada", pending, ignored, reader.notes, sha)
            else:
                first_seen = None
            time.sleep(o.poll)
    finally:
        drop_beat(d)


def cmd_list(o):
    if not REPO_RE.match(o.repo):
        usage(f"invalid repository {o.repo!r}")
    try:
        comments, _, _ = Reader(o.repo, o.pr).read()
    except Unreachable as e:
        raise Bad(f"GitHub did not answer: {e}")
    print(json.dumps(comments, ensure_ascii=False))


# ---------------------------------------------------------------- hooks

def follow_ups(common):
    """[(card, dir, Follow)] of every card with a readable follow-up, newest first."""
    out, top = [], os.path.join(common, "sdd-kit")
    for card in os.listdir(top) if os.path.isdir(top) else []:
        path = os.path.join(top, card, "follow.jsonl")
        if not hg.CARD_RE.match(card) or not os.path.isfile(path):
            continue
        try:
            follow = Follow(load(path))
        except Bad:
            continue
        if follow.start:
            out.append((card, os.path.dirname(path), follow))
    return sorted(out, key=lambda x: x[2].start["em"], reverse=True)


def hook_input():
    hook, _ = hg.read_hook()
    common = hg.common_dir(str(hook.get("cwd") or "") or None) if hook else None
    return hook, follow_ups(common) if common else []


def session_start():
    _, found = hook_input()
    out = []
    for card, d, f in found:
        name = f"PR {f.start['repo']}#{f.start['pr']} (card {card})"
        if f.retro_pending:
            out.append(f"sdd-kit: retro do {name} pendente: /sdd-kit:retro pr {f.start['pr']}; em incident, só depois "
                       "do ship --prod.")
        elif not f.end and not beat_alive(d, f.start):
            out.append(f"sdd-kit: {name} sem vigia; {len(f.waiting())} comentários em espera. "
                       f"Retome com /sdd-kit:follow {card}.")
    if out:
        print(json.dumps({"hookSpecificOutput": {"hookEventName": "SessionStart",
                                                 "additionalContext": "\n".join(out[:MAX_LISTED])}}, ensure_ascii=False))


def stop():
    hook, found = hook_input()
    if not hook or hook.get("stop_hook_active") is True or not hook.get("session_id"):
        return
    out = [f"sdd-kit: a vigia do PR {f.start['repo']}#{f.start['pr']} parou. Rearme com /sdd-kit:follow {card}, ou "
           "grave follow-end se o usuário mandou parar." for card, d, f in found
           if f.start["sessao"] == hook["session_id"] and not f.end and not beat_alive(d, f.start)]
    if out:
        print(json.dumps({"decision": "block", "reason": "\n".join(out[:MAX_LISTED])}, ensure_ascii=False))


def usage(msg):
    print("pr_follow: " + msg, file=sys.stderr)
    sys.exit(64)


class Parser(argparse.ArgumentParser):
    def error(self, message):
        usage(message)


def main(argv):
    hook = {"session-start": session_start, "stop": stop}.get(argv[0]) if len(argv) == 1 else None
    if hook:
        try:
            hook()
        except Exception:  # a reminder never breaks the session it runs in
            pass
        return
    p = Parser(prog="pr_follow.py", allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", required=True, parser_class=Parser)
    w = sub.add_parser("watch", allow_abbrev=False)
    w.add_argument("card")
    w.add_argument("--poll", type=float, default=60)
    w.add_argument("--quiet", type=float, default=180)
    w.add_argument("--max-wait", type=float, default=900)
    w.add_argument("--authors", default="")
    ls = sub.add_parser("list", allow_abbrev=False)
    ls.add_argument("--repo", required=True)
    ls.add_argument("--pr", type=int, required=True)
    o = p.parse_args(argv)
    if o.cmd == "watch" and not o.poll > 0:
        usage("--poll must be above 0")
    try:
        {"watch": cmd_watch, "list": cmd_list}[o.cmd](o)
    except Bad as e:
        print(f"pr_follow: {e}", file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main(sys.argv[1:])
