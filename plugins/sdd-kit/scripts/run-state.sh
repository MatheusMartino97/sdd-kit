#!/usr/bin/env bash
# Local run state of sdd-kit cards and unattended sessions, kept out of the repo under
# $(git rev-parse --git-common-dir)/sdd-kit/ so it survives compaction, new sessions and worktrees.
# The card (events, PR progress block) stays the durable record; this is the machine-readable copy the hooks read.
#
# Usage (run inside any checkout or worktree of the repo; <card> = [A-Za-z0-9][A-Za-z0-9._-]*, no '..'):
#   run-state.sh session-start --session <claude session id> --merge-target <branch>
#                [--production-branch <branch|none>] [--prod-command-file <file> | --prod-command <cmd>]
#                [--allow-tool <exact tool name>]... [--deny-state <tool state name>]... [--ttl-hours <n, default 24>]
#                [--project-config <repo-relative path>]
#                                                 start an unattended session bound to that Claude session id. Checks
#                                                 the merge authorization (merge-auth.py check --unattended) for this
#                                                 repo's key and the target; exit 5 when it does not hold. The hooks
#                                                 gate that session (only) until it ends or the record expires.
#   run-state.sh session-end --session <id>       end it (the user, from their own terminal; denied inside the session)
#   run-state.sh session-show --session <id>      print the active session record (null when none)
#   run-state.sh dir <card>                       print the card's run directory
#   run-state.sh init <card> --branch <b> [--mode attended|unattended] [--session <id>] [--done-when <file>]
#                [--pin <12 hex> --pinned-text <file>]
#                                                 create or refresh the run. unattended: needs --session (an active
#                                                 session), --pin and --pinned-text: the text (card body for trivial/fix,
#                                                 the plan comment for standard) must hash (events.py plan-hash rules)
#                                                 to the pin recorded at approval, else exit 4 (blocked:
#                                                 spec_contradiction); done_when = its ```done_when block. A new pin
#                                                 resets counters and the stop-guard cap; a recorded stop is cleared
#                                                 (resume). An attended init never touches a card in an unattended run.
#   run-state.sh mark <card> <text...>            check a plan step in progress.md (with the head SHA)
#   run-state.sh result <card> <exit> <command...>  record one done_when command's run (attended runs only)
#   run-state.sh verify <card> [--pinned-text <file>]
#                                                 run every done_when command at the repo root, record each; exit 0 all
#                                                 green, 1 any red, 2 no done_when commands, 4 the pinned text or the
#                                                 done_when list changed since init (blocked: spec_contradiction).
#                                                 Unattended: each command first passes the hard gate (hard_gate.py).
#   run-state.sh counter <card> <ci_red|review_rounds|debug_attempts|resume_retries> [inc]
#                                                 print the counter (inc: add 1 first); exit 3 above the budget
#                                                 (3; resume_retries: 1, the one retry of ci_timeout/external_down)
#   run-state.sh block <card> <reason> [detail...]  record a stop (reason code from reference/tracks.md)
#   run-state.sh deliver <card> <merge sha>       record the delivery (ship 9a); the stop guard lets the session end
#   run-state.sh end <card>                       clear this card's active marker
#   run-state.sh show <card>                      print the run state as JSON (for status and resume)
#   run-state.sh loop-add <card> <loop> --line-file <file>   (or '<json line>'; the file form keeps untrusted ids out of the shell)
#                                                 append one history line (review-loop.py format) to
#                                                 <card dir>/review-loop/<loop>.jsonl; exit 2, nothing written, when
#                                                 the line is invalid. Needs no run (design's goldfish runs before init).
#   run-state.sh loop-next <card> <loop>          print the next round number (highest rodada + 1; 1 with no history)
#   run-state.sh loop-decide <card> <loop> --cap <n> --limpas <1|2>
#                                                 run review-loop.py decide on that history, print its word, pass its
#                                                 exit (2 = invalid history or options); on convergiu, churn or teto
#                                                 archive the file as <loop>.<UTC stamp>.jsonl so the next loop
#                                                 starts at round 1. <loop> = [a-z0-9-]+.
#   run-state.sh follow-start <card> --repo <o/r> --pr <n> --session <claude session id> [--retomar]
#                                                 open or resume the follow-up of the card's PR (pr_follow.py watch) and
#                                                 print <card dir>/follow.jsonl, or, with nothing written,
#                                                 `encerrado <outcome>` when it already ended and
#                                                 `ja_vigiado <session>` when another session's watch is running. --retomar (the user asked) reopens it and
#                                                 clears the stop counts.
#   run-state.sh follow-check <card> --lote <file> | --diff <base>..<head>
#                                                 stop rules: `segue`, `para mesma_pessoa <author>` (before investigating
#                                                 the round) or `para mesmo_trecho <file:line>` (before pushing a fix)
#   run-state.sh follow-round <card> --file <file>  record a round with its verdicts; print its number
#   run-state.sh follow-fix <card> --ids <id,id> --base <sha> --head <sha>     record a pushed fix
#   run-state.sh follow-stop <card> --kind <kind> --origin <origin>            record a stop of the newest round
#   run-state.sh follow-end <card> --outcome <merged|closed|dispensado> [--sha <sha>]   record the outcome
#   run-state.sh follow-retro <card> --file <retro file> [--pr <n>]            record the PR retro; nothing when
#                                                 <n> is not the PR followed now
#                                                 follow-*: exit 2, nothing written, on invalid input or history.
# Exit 64: usage error (also an invalid card or loop name).
set -euo pipefail
common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || { echo "run-state: not inside a git repository" >&2; exit 64; }
SDD_KIT_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SDD_KIT_RUN_BASE="$common/sdd-kit" SDD_KIT_COMMON="$common" SDD_KIT_SCRIPTS
exec python3 - "$@" <<'PY'
import hashlib, importlib.util, json, os, re, subprocess, sys
from datetime import datetime, timedelta, timezone

BASE = os.environ["SDD_KIT_RUN_BASE"]
COMMON = os.environ["SDD_KIT_COMMON"]
SCRIPTS = os.environ["SDD_KIT_SCRIPTS"]
_spec = importlib.util.spec_from_file_location("sddkit_events", os.path.join(SCRIPTS, "events.py"))
events = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(events)

REASONS = {"hard_gate", "retry_budget", "spec_contradiction", "missing_requirement", "scope_change",
           "risk_area", "needs_decision", "ci_timeout", "merge_conflict", "external_down"}
BUDGETS = {"ci_red": 3, "review_rounds": 3, "debug_attempts": 3, "resume_retries": 1}
CARD_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$")
SID_RE = re.compile(r"^[A-Za-z0-9_-]{1,128}$")


def die(msg, code=64):
    print("run-state: " + msg, file=sys.stderr)
    sys.exit(code)


def now_dt():
    return datetime.now(timezone.utc)


def now():
    return now_dt().strftime("%Y-%m-%dT%H:%M:%SZ")


def check_card(card):
    if not CARD_RE.match(card or "") or ".." in card:
        die(f"invalid card id {card!r}: use letters, digits, '.', '_', '-' (no '..', no '/')")
    return card


def cdir(card):
    d = os.path.join(BASE, check_card(card).lower())
    if os.path.dirname(os.path.abspath(d)) != os.path.abspath(BASE):
        die(f"card id {card!r} escapes the run directory")
    return d


def state_dir():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, "sdd-kit", "sessions")


def load(path, default):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def save(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    os.replace(tmp, path)


def rm(path):
    try:
        os.remove(path)
    except FileNotFoundError:
        pass


def git(*args):
    r = subprocess.run(["git", *args], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def opts_of(rest, single, multi=()):
    out = {k: None for k in single}
    out.update({k: [] for k in multi})
    i = 0
    while i < len(rest):
        k = rest[i]
        if (k not in single and k not in multi) or i + 1 >= len(rest):
            die(f"unknown or incomplete option {k!r}")
        if k in multi:
            out[k].append(rest[i + 1])
        else:
            out[k] = rest[i + 1]
        i += 2
    return out


def session_paths(sid):
    return [os.path.join(state_dir(), sid + ".json"), os.path.join(BASE, "sessions", sid + ".json")]


def session(sid):
    """The active (unexpired) unattended session record of sid, or None."""
    if not sid:
        return None
    for p in session_paths(sid):
        rec = load(p, None)
        if isinstance(rec, dict) and rec.get("session_id") == sid:
            try:
                exp = datetime.fromisoformat(str(rec.get("expires")).replace("Z", "+00:00"))
            except ValueError:
                continue
            if exp > now_dt():
                return rec
    return None


def active_marker(sid):
    return os.path.join(BASE, "sessions", sid + ".active")


def need_sid(sid):
    if not sid or not SID_RE.match(sid):
        die("--session <claude session id> is required (letters, digits, '_', '-')")
    return sid


def text_hash(text):
    body = events.plan_text(text) if events.PLAN_OPEN in events.unescape(text) else text
    return events.plan_hash(body), body


def done_when_of(text):
    lines, inside = [], False
    for raw in text.replace("\r\n", "\n").split("\n"):
        s = events.unescape(raw).strip()
        if not inside and re.match(r"^(```|~~~)\s*done_when\s*$", s):
            inside = True
            continue
        if inside and re.match(r"^(```|~~~)\s*$", s):
            return lines
        if inside and s and not s.startswith("#"):
            lines.append(s)
    return lines if not inside else None


def sha(data):
    return hashlib.sha256(json.dumps(data, ensure_ascii=False).encode("utf-8")).hexdigest()[:16]


# ---------------------------------------------------------------- sessions

def cmd_session_start(rest):
    o = opts_of(rest, ("--session", "--merge-target", "--production-branch", "--prod-command-file",
                       "--prod-command", "--ttl-hours", "--project-config"), ("--allow-tool", "--deny-state"))
    sid = need_sid(o["--session"])
    if session(sid):
        print(f"run-state: unattended session {sid} already active", file=sys.stderr)
        return
    target = o["--merge-target"]
    if not target:
        die("session-start: --merge-target is required")
    prod_branch = o["--production-branch"] or ""
    r = subprocess.run(["bash", os.path.join(SCRIPTS, "project-config.sh"), "--repo-key"],
                       capture_output=True, text=True)
    key = r.stdout.strip()
    if r.returncode != 0 or not key:
        die("session-start: no repo key, so no merge authorization is possible "
            f"({r.stderr.strip()})", 5)
    a = ["python3", os.path.join(SCRIPTS, "merge-auth.py"), "check", "--unattended", "--repo-key", key,
         "--target", target]
    if prod_branch:
        a += ["--production-branch", prod_branch]
    auth = subprocess.run(a, capture_output=True, text=True)
    if auth.returncode != 0:
        die("session-start: " + (auth.stderr.strip() or "merge authorization refused"), 5)
    prods = []
    if o["--prod-command-file"]:
        try:
            with open(o["--prod-command-file"], encoding="utf-8") as f:
                prods = [ln.strip() for ln in f if ln.strip()]
        except OSError as e:
            die(f"session-start: cannot read {o['--prod-command-file']}: {e}")
    if o["--prod-command"]:
        prods.append(o["--prod-command"].strip())
    try:
        ttl = float(o["--ttl-hours"] or 24)
    except ValueError:
        die("session-start: --ttl-hours must be a number")
    if not 0 < ttl <= 72:
        die("session-start: --ttl-hours must be in (0, 72]")
    rec = {"session_id": sid, "mode": "unattended", "common": COMMON, "repo_key": key, "merge_target": target,
           "production_branch": "" if prod_branch == "none" else prod_branch, "merge_authorized": True,
           "merge_entry": json.loads(auth.stdout), "prod_commands": prods, "allow_tools": o["--allow-tool"],
           "deny_states": o["--deny-state"], "project_config": o["--project-config"] or "",
           "started": now(), "expires": (now_dt() + timedelta(hours=ttl)).strftime("%Y-%m-%dT%H:%M:%SZ")}
    for p in session_paths(sid):
        save(p, rec)
    print(session_paths(sid)[0])


def cmd_session_end(rest):
    sid = need_sid(opts_of(rest, ("--session",))["--session"])
    for p in session_paths(sid) + [active_marker(sid)]:
        rm(p)


def cmd_session_show(rest):
    sid = need_sid(opts_of(rest, ("--session",))["--session"])
    print(json.dumps(session(sid), ensure_ascii=False, indent=2))


# ---------------------------------------------------------------- cards

def need_run(card):
    d = cdir(card)
    if not os.path.isfile(os.path.join(d, "run.json")):
        die(f"no run for {card}: run `run-state.sh init {card} --branch <branch>` first", 1)
    return d


def cmd_init(card, rest):
    o = opts_of(rest, ("--branch", "--mode", "--session", "--done-when", "--pin", "--pinned-text",
                       "--prod-command"))
    mode = o["--mode"] or "attended"
    if not o["--branch"]:
        die("init: --branch is required")
    if mode not in ("attended", "unattended"):
        die("init: --mode must be attended or unattended")
    d = cdir(card)
    run = load(os.path.join(d, "run.json"), {})
    if mode == "attended":
        owner = run.get("session_id")
        if run.get("mode") == "unattended" and session(owner) and not os.path.isfile(os.path.join(d, "blocked.json")):
            die(f"init: {card} is in an unattended run of session {owner}; it ends with a recorded stop, a delivery "
                "or the session's end", 1)
    cmds = None
    if mode == "unattended":
        sid = need_sid(o["--session"])
        rec = session(sid)
        if not rec:
            die(f"init: no active unattended session {sid}: run `run-state.sh session-start` first", 1)
        if o["--branch"] in (rec.get("merge_target"), rec.get("production_branch")):
            die("init: the card branch cannot be the merge target or the production branch")
        if not o["--pin"] or not o["--pinned-text"]:
            die("init: unattended needs --pin <hash from the approval event> and --pinned-text <file>", 4)
        try:
            with open(o["--pinned-text"], encoding="utf-8") as f:
                text = f.read()
        except OSError as e:
            die(f"init: cannot read {o['--pinned-text']}: {e}")
        try:
            h, body = text_hash(text)
        except events.Bad as e:
            die(f"init: {e}", 4)
        if h != o["--pin"].lower():
            die(f"init: blocked: spec_contradiction: the approved text hashed {o['--pin']}, it now hashes {h} "
                "(the card or plan changed after approval)", 4)
        cmds = done_when_of(body)
        if cmds is None:
            die("init: the pinned text has an unclosed ```done_when block", 4)
        os.makedirs(d, exist_ok=True)
        if run.get("pin") != h:
            save(os.path.join(d, "counters.json"), {c: 0 for c in BUDGETS})
            rm(os.path.join(d, "stop_blocks"))
        run.update(session_id=sid, pin=h)
    elif o["--done-when"]:
        try:
            with open(o["--done-when"], encoding="utf-8") as f:
                cmds = [ln.strip() for ln in f if ln.strip() and not ln.strip().startswith("#")]
        except OSError as e:
            die(f"init: cannot read {o['--done-when']}: {e}")
    os.makedirs(d, exist_ok=True)
    run.update(card=card, branch=o["--branch"], mode=mode, updated=now())
    if mode == "attended":
        run.pop("session_id", None)
    run.setdefault("started", run["updated"])
    if o["--prod-command"] is not None:
        run["prod_command"] = o["--prod-command"]
    if cmds is not None:
        save(os.path.join(d, "done_when.json"), cmds)
        run["done_when_sha"] = sha(cmds)
    save(os.path.join(d, "run.json"), run)
    if not os.path.isfile(os.path.join(d, "counters.json")):
        save(os.path.join(d, "counters.json"), {c: 0 for c in BUDGETS})
    prog = os.path.join(d, "progress.md")
    if not os.path.isfile(prog):
        with open(prog, "w", encoding="utf-8") as f:
            f.write(f"# {card}\nbranch: {o['--branch']}\n\n")
    if os.path.isfile(os.path.join(d, "blocked.json")):  # resume after a stop: a fresh stop-guard cap
        rm(os.path.join(d, "blocked.json"))
        rm(os.path.join(d, "stop_blocks"))
    rm(os.path.join(d, "delivered.json"))
    if mode == "unattended":
        os.makedirs(os.path.join(BASE, "sessions"), exist_ok=True)
        with open(active_marker(run["session_id"]), "w", encoding="utf-8") as f:
            f.write(card + "\n")
    print(d)


def cmd_mark(card, rest):
    d = need_run(card)
    if not rest:
        die("mark: text required")
    head = git("rev-parse", "--short", "HEAD") or "nohead"
    with open(os.path.join(d, "progress.md"), "a", encoding="utf-8") as f:
        f.write(f"- [x] {' '.join(rest)} · {head} · {now()}\n")


def record(d, command, code):
    head = git("rev-parse", "HEAD")
    res = load(os.path.join(d, "results.json"), {})
    res[command] = {"head": head, "exit": code, "at": now()}
    save(os.path.join(d, "results.json"), res)
    if code == 0:
        with open(os.path.join(d, "progress.md"), "a", encoding="utf-8") as f:
            f.write(f"last green: `{command}` · {head[:12]} · {now()}\n")


def cmd_result(card, rest):
    d = need_run(card)
    if load(os.path.join(d, "run.json"), {}).get("mode") == "unattended":
        die("result: an unattended run records results only through `verify`", 1)
    if len(rest) < 2 or not re.fullmatch(r"-?\d+", rest[0]):
        die("result: usage result <card> <exit> <command...>")
    record(d, " ".join(rest[1:]), int(rest[0]))


def cmd_verify(card, rest):
    d = need_run(card)
    o = opts_of(rest, ("--pinned-text",))
    run = load(os.path.join(d, "run.json"), {})
    cmds = load(os.path.join(d, "done_when.json"), [])
    if run.get("done_when_sha") and sha(cmds) != run["done_when_sha"]:
        die("verify: blocked: spec_contradiction: done_when.json changed since init", 4)
    if o["--pinned-text"]:
        try:
            with open(o["--pinned-text"], encoding="utf-8") as f:
                h, _ = text_hash(f.read())
        except (OSError, events.Bad) as e:
            die(f"verify: cannot hash {o['--pinned-text']}: {e}", 4)
        if run.get("pin") and h != run["pin"]:
            die(f"verify: blocked: spec_contradiction: the card or plan changed after approval ({run['pin']} -> {h})", 4)
    if not cmds:
        print(f"run-state: {card} has no done_when commands", file=sys.stderr)
        sys.exit(2)
    root = git("rev-parse", "--show-toplevel") or os.getcwd()
    unattended = run.get("mode") == "unattended"
    red = 0
    for c in cmds:
        if unattended:
            g = subprocess.run(["python3", os.path.join(SCRIPTS, "hard_gate.py"), "check-command", "--session",
                                run.get("session_id") or "", "--cwd", root, "--", c], capture_output=True, text=True)
            if g.returncode != 0:
                record(d, c, 126)
                print(f"DENY 126 {c} ({g.stdout.strip()})")
                red += 1
                continue
        code = subprocess.run(["bash", "-c", c], cwd=root, stdin=subprocess.DEVNULL).returncode
        record(d, c, code)
        print(f"{'PASS' if code == 0 else 'FAIL'} {code} {c}")
        red += code != 0
    sys.exit(1 if red else 0)


def cmd_counter(card, rest):
    d = need_run(card)
    if not rest or rest[0] not in BUDGETS or (len(rest) > 1 and rest[1] != "inc"):
        die(f"counter: usage counter <card> <{'|'.join(BUDGETS)}> [inc]")
    path = os.path.join(d, "counters.json")
    cnt = load(path, {c: 0 for c in BUDGETS})
    if len(rest) > 1:
        cnt[rest[0]] = int(cnt.get(rest[0], 0)) + 1
        save(path, cnt)
    v = int(cnt.get(rest[0], 0))
    print(v)
    sys.exit(3 if v > BUDGETS[rest[0]] else 0)


def cmd_block(card, rest):
    d = need_run(card)
    if not rest or rest[0] not in REASONS:
        die(f"block: reason must be one of {', '.join(sorted(REASONS))}")
    save(os.path.join(d, "blocked.json"), {"reason": rest[0], "detail": " ".join(rest[1:]), "at": now()})


def cmd_deliver(card, rest):
    d = need_run(card)
    if len(rest) != 1 or not re.fullmatch(r"[0-9a-f]{7,64}", rest[0]):
        die("deliver: usage deliver <card> <merge sha>")
    save(os.path.join(d, "delivered.json"), {"merge": rest[0], "at": now()})


def cmd_end(card, rest):
    cdir(card)
    sdir = os.path.join(BASE, "sessions")
    try:
        names = [n for n in os.listdir(sdir) if n.endswith(".active")]
    except OSError:
        names = []
    for n in names:
        m = os.path.join(sdir, n)
        try:
            with open(m, encoding="utf-8") as f:
                if f.read().strip() == card:
                    os.remove(m)
        except FileNotFoundError:
            pass


def cmd_show(card, rest):
    d = need_run(card)
    out = {n: load(os.path.join(d, n + ".json"), None)
           for n in ("run", "counters", "done_when", "results", "blocked", "delivered")}
    sid = (out["run"] or {}).get("session_id")
    out["active"] = False
    if sid:
        try:
            with open(active_marker(sid), encoding="utf-8") as f:
                out["active"] = f.read().strip() == card
        except FileNotFoundError:
            pass
    print(json.dumps(out, ensure_ascii=False, indent=2))


LOOP_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,63}\Z")


def loop_file(card, rest, nargs):
    if len(rest) < 1 or not LOOP_RE.match(rest[0]):
        die(f"invalid loop name {(rest[0] if rest else '')!r}: use [a-z0-9-]+")
    if nargs is not None and len(rest) != nargs:
        die(f"wrong number of arguments: {' '.join(rest)!r}")
    d = os.path.join(cdir(card), "review-loop")
    return d, os.path.join(d, rest[0] + ".jsonl")


def load_rl(sub):
    """review-loop.py, loaded only by the loop-* subcommands, so a broken install never takes block or verify down."""
    try:
        spec = importlib.util.spec_from_file_location("sddkit_review_loop", os.path.join(SCRIPTS, "review-loop.py"))
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        return mod
    except Exception as e:
        die(f"{sub}: cannot load review-loop.py: {e}", 2)


def cmd_loop_add(card, rest):
    rl = load_rl("loop-add")
    if len(rest) >= 2 and rest[1] == "--line-file" and len(rest) != 3:
        die("loop-add: --line-file needs one <file>", 2)
    if len(rest) == 3 and rest[1] == "--line-file":
        d, path = loop_file(card, rest[:1], 1)
        try:
            with open(rest[2], encoding="utf-8") as f:
                text = f.read().strip()
        except (OSError, UnicodeDecodeError) as e:
            die(f"loop-add: cannot read {rest[2]!r}: {e}", 2)
        n = sum(1 for x in text.split("\n") if x.strip())
        if n > 1:
            die(f"loop-add: --line-file holds {n} lines; one line per call", 2)
    else:
        d, path = loop_file(card, rest, 2)
        text = rest[1]
    try:
        o = rl.check_line(text)
    except rl.Bad as e:
        die(f"loop-add: {e}", 2)
    try:
        lines = rl.load(path)
    except rl.Bad as e:
        die(f"loop-add: history {path}: {e}", 2)
    last = max((x["rodada"] for x in lines), default=0)
    if o["rodada"] not in (last, last + 1) or o["rodada"] < 1:
        die(f"loop-add: rodada {o['rodada']} after {last} (use loop-next; nothing written)", 2)
    if o["rodada"] == last + 1 and o["origem"] != "revisor":
        die(f"loop-add: a new rodada starts with an `origem: revisor` line (nothing written)", 2)
    try:
        os.makedirs(d, exist_ok=True)
        with open(path, "a", encoding="utf-8") as f:
            f.write(json.dumps(o, ensure_ascii=True) + "\n")
    except OSError as e:
        die(f"loop-add: cannot write {path}: {e.strerror}", 2)


def cmd_loop_next(card, rest):
    rl = load_rl("loop-next")
    _, path = loop_file(card, rest, 1)
    try:
        lines = rl.load(path)
    except rl.Bad as e:
        die(f"loop-next: history {path}: {e}", 2)
    print(max((o["rodada"] for o in lines), default=0) + 1)


def cmd_loop_decide(card, rest):
    rl = load_rl("loop-decide")
    _, path = loop_file(card, rest, None)
    if any(not rest[j].startswith("-") and rest[j - 1] not in ("--cap", "--limpas") for j in range(1, len(rest))):
        die("loop-decide takes <card> <loop> --cap <n> --limpas <1|2>", 2)
    try:
        _, cap, limpas = rl.parse_decide([path] + rest[1:])
        if not os.path.exists(path):
            raise rl.Bad(f"no history for loop {rest[0]!r} (loop-add the round's lines first)")
        word = rl.decide(rl.load(path), cap, limpas)
    except rl.Bad as e:
        die(f"loop-decide: {e}", 2)
    if word in ("convergiu", "churn", "teto"):
        stem, k = path[:-len(".jsonl")] + "." + now_dt().strftime("%Y%m%dT%H%M%SZ"), 0
        dest = stem + ".jsonl"
        while os.path.exists(dest):
            k += 1
            dest = f"{stem}-{k}.jsonl"
        try:
            os.replace(path, dest)
        except OSError as e:
            die(f"loop-decide: decided {word} but cannot archive {path}: {e.strerror}", 2)
    print(word)


def follow_state(card, sub):
    """(pr_follow module, history path, Follow); the module loads only here, like review-loop.py above."""
    try:
        spec = importlib.util.spec_from_file_location("sddkit_pr_follow", os.path.join(SCRIPTS, "pr_follow.py"))
        pf = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(pf)
    except Exception as e:
        die(f"{sub}: cannot load pr_follow.py: {e}", 2)
    path = os.path.join(cdir(card), "follow.jsonl")
    try:
        return pf, path, pf.Follow(pf.load(path))
    except pf.Bad as e:
        die(f"{sub}: {e}", 2)


def need_opts(o, sub, *names):
    for n in names:
        if not o[n]:
            die(f"{sub}: {n} is required")


def need_follow(follow, card, sub):
    if not follow.start:
        die(f"{sub}: no follow-up for {card}: run `run-state.sh follow-start` first", 2)


def cmd_follow_start(card, rest):
    resume = "--retomar" in rest
    o = opts_of([x for x in rest if x != "--retomar"], ("--repo", "--pr", "--session"))
    need_opts(o, "follow-start", "--repo", "--pr")
    sid = need_sid(o["--session"])
    pf, path, follow = follow_state(card, "follow-start")
    if not pf.REPO_RE.match(o["--repo"]) or not re.fullmatch(r"[1-9]\d*", o["--pr"]):
        die("follow-start: --repo <owner/name> and --pr <number>")
    repo, pr = o["--repo"].lower(), int(o["--pr"])
    if not resume:
        asked = pf.Follow(follow.history, (repo, pr))
        if asked.end:
            print(f"encerrado {asked.end}")
            return
        beat = pf.beat_alive(os.path.dirname(path), {"repo": repo, "pr": pr})
        if beat and beat.get("sessao") != sid:
            print(f"ja_vigiado {beat.get('sessao')}")
            return
        if follow.start and pf.pr_of(follow.start) == (repo, pr) and follow.start["sessao"] == sid:
            print(path)
            return
    stale = os.path.join(os.path.dirname(path), "follow.outcome")
    if os.path.exists(stale):  # read before this start: it no longer confirms an outcome
        os.remove(stale)
    pf.append(path, "inicio", repo=repo, pr=pr, sessao=sid, zera=resume)
    print(path)


def cmd_follow_check(card, rest):
    o = opts_of(rest, ("--lote", "--diff"))
    if bool(o["--lote"]) == bool(o["--diff"]):
        die("follow-check: one of --lote <file> or --diff <base>..<head>")
    pf, _, follow = follow_state(card, "follow-check")
    need_follow(follow, card, "follow-check")
    try:
        if o["--lote"]:
            who = pf.same_person(follow, pf.read_batch(o["--lote"]))
            print(f"para mesma_pessoa {who}" if who else "segue")
            return
        base, sep, head = o["--diff"].partition("..")
        if not sep:
            die("follow-check: --diff <base>..<head>")
        where = pf.same_stretch(follow, pf.commit(base), pf.commit(head))
        print(f"para mesmo_trecho {where}" if where else "segue")
    except pf.Bad as e:
        die(f"follow-check: {e}", 2)


def cmd_follow_round(card, rest):
    o = opts_of(rest, ("--file",))
    need_opts(o, "follow-round", "--file")
    pf, path, follow = follow_state(card, "follow-round")
    need_follow(follow, card, "follow-round")
    try:
        comments, ignored = pf.read_round(o["--file"])
    except pf.Bad as e:
        die(f"follow-round: {e}", 2)
    n = follow.round + 1
    pf.append(path, "rodada", n=n, comentarios=comments, ignorados=ignored)
    print(n)


def cmd_follow_fix(card, rest):
    o = opts_of(rest, ("--ids", "--base", "--head"))
    need_opts(o, "follow-fix", "--ids", "--base", "--head")
    pf, path, follow = follow_state(card, "follow-fix")
    need_follow(follow, card, "follow-fix")
    ids = [x.strip() for x in o["--ids"].split(",") if x.strip()]
    unknown = [x for x in ids if x not in follow.comments()]
    if unknown or not ids:
        die(f"follow-fix: not in any recorded round: {', '.join(unknown) or '(none given)'}", 2)
    try:
        base, head = pf.commit(o["--base"]), pf.commit(o["--head"])
    except pf.Bad as e:
        die(f"follow-fix: {e}", 2)
    pf.append(path, "conserto", n=follow.round, ids=ids, base=base, head=head)


def cmd_follow_stop(card, rest):
    o = opts_of(rest, ("--kind", "--origin"))
    need_opts(o, "follow-stop", "--kind", "--origin")
    pf, path, follow = follow_state(card, "follow-stop")
    need_follow(follow, card, "follow-stop")
    if o["--kind"] not in pf.KINDS or o["--origin"] not in pf.ORIGINS:
        die(f"follow-stop: --kind {'|'.join(pf.KINDS)} and --origin {'|'.join(pf.ORIGINS)}", 2)
    if o["--kind"] == "discordo" and o["--origin"] != "comentario":
        die("follow-stop: the origin of discordo is always comentario", 2)
    if not follow.round:
        die("follow-stop: record the round first (follow-round)", 2)
    pf.append(path, "parada", n=follow.round, kind=o["--kind"], origin=o["--origin"])


def cmd_follow_end(card, rest):
    o = opts_of(rest, ("--outcome", "--sha"))
    need_opts(o, "follow-end", "--outcome")
    pf, path, follow = follow_state(card, "follow-end")
    if o["--outcome"] not in pf.OUTCOMES or (o["--sha"] and not pf.SHA_RE.match(o["--sha"])):
        die(f"follow-end: --outcome {'|'.join(pf.OUTCOMES)} [--sha <sha>]", 2)
    if not follow.start:
        print("run-state: follow-end: sem acompanhamento", file=sys.stderr)
    elif follow.end != o["--outcome"]:
        pf.append(path, "fim", desfecho=o["--outcome"], sha=o["--sha"])


def cmd_follow_retro(card, rest):
    o = opts_of(rest, ("--file", "--pr"))
    need_opts(o, "follow-retro", "--file")
    pf, path, follow = follow_state(card, "follow-retro")
    if not follow.start:
        print("run-state: follow-retro: sem acompanhamento", file=sys.stderr)
    elif not os.path.isfile(o["--file"]):
        die(f"follow-retro: no file {o['--file']}", 2)
    elif o["--pr"] and o["--pr"] != str(follow.start["pr"]):
        print(f"run-state: follow-retro: PR {o['--pr']} is not the one followed now", file=sys.stderr)
    elif not follow.of("retro", True):
        pf.append(path, "retro", arquivo=os.path.abspath(o["--file"]))


def main(argv):
    if not argv:
        die("usage: run-state.sh <session-start|session-end|session-show|dir|init|mark|result|verify|counter|block|"
            "deliver|end|show|loop-add|loop-next|loop-decide|follow-start|follow-check|follow-round|follow-fix|"
            "follow-stop|follow-end|follow-retro> ...")
    sub = argv[0]
    sess = {"session-start": cmd_session_start, "session-end": cmd_session_end, "session-show": cmd_session_show}
    if sub in sess:
        return sess[sub](argv[1:])
    if len(argv) < 2:
        die(f"{sub}: card required")
    card, rest = argv[1], argv[2:]
    if sub == "dir":
        print(cdir(card))
        return
    fn = {"init": cmd_init, "mark": cmd_mark, "result": cmd_result, "verify": cmd_verify, "counter": cmd_counter,
          "block": cmd_block, "deliver": cmd_deliver, "end": cmd_end, "show": cmd_show,
          "loop-add": cmd_loop_add, "loop-next": cmd_loop_next, "loop-decide": cmd_loop_decide,
          "follow-start": cmd_follow_start, "follow-check": cmd_follow_check, "follow-round": cmd_follow_round,
          "follow-fix": cmd_follow_fix, "follow-stop": cmd_follow_stop, "follow-end": cmd_follow_end,
          "follow-retro": cmd_follow_retro}.get(sub)
    if not fn:
        die(f"unknown subcommand {sub!r}")
    fn(card, rest)


main(sys.argv[1:])
PY
