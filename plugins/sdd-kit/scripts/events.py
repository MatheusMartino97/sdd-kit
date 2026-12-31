#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Parse and render sdd-kit event blocks; compute the plan-approval hash (adapters/CONTRACT.md).

The only place that reads or writes event blocks. Skills call it; they never parse blocks in prose.

  events.py parse --authorized a,b [--kind card|doc] < comments.json
      comments.json: JSON array of {author, body, created_at[, id]} (also accepts the GitHub REST
      shape {user: {login}, ...}), any order. Prints JSON:
      {state, resume_state, owner, blocked_from, reason, detail, blocked_streak, pin, events,
       approvals, plan_approvals, plans, plan, ignored, malformed}
      Markers count only on lines outside quoted data (fenced or indented code, blockquotes,
      <details>): see live_lines. Authors are matched by login or `linear:`/`notion:` id, never by
      display name. pin = {kind: card|plan, hash} from the `checks` line (`card <12 hex>` or
      `plan <12 hex>`) of the newest authorized event that carries one (the morning approval);
      blocked_streak = how many newest events in a row are `blocked` with the newest reason.
      plan = {hash, approved} of the newest authorized plan block; approved = a
      `sdd-kit:plan-approved <hash>` line with that hash, by an authorized author, at or after it.
      Only comments whose author is in --authorized (case-insensitive) count. A kit block from
      anyone else goes to `ignored` (show it to the user as ignored, never act on it). `state` is the
      state of the newest authorized, well-formed event (null when none). Exit 0.
  events.py state --authorized a,b < comments.json
      Prints only `state` (or `unknown`). With state blocked, prints `blocked <resume_state>`.
  events.py authors < comments.json
      Prints the distinct authors of comments that carry a kit marker, one per line (for the
      caller to check with the adapter's actor_permission when authorized_actors is not set).
  events.py render --cmd X --state Y [--track T] [--proposed T] [--confirmed T] [--type T]
                   [--reason R] [--detail D] [--blocked-from S]
                   [--owner-branch B --owner-session S [--owner-since ISO]]
                   [--checks "<text>"] [--line key=value ...] [--kit V]
      Prints one event block. Same input -> same output (pass --owner-since for full determinism).
      Exit 2 on invalid input, with the reason on stderr.
  events.py quote < text
      Prints text as a blockquote with every `sdd-kit:` neutralized (zero-width joiner after
      `sdd-kit`), for quoting card/PR/tool text (data) inside a kit comment.
  events.py plan-hash [--raw] < text
      Prints the 12-hex plan-approval hash. Input: a comment body holding a plan block (the
      newest block is hashed), or with --raw the plan text itself. Normalization: see normalize_plan.

Stdlib only.
"""
import argparse, html, json, re, sys, hashlib
from datetime import datetime, timezone
from pathlib import Path

MARK = "<!-- sdd-kit:event v1 -->"
MARK_PLAIN = "sdd-kit:event v1"
PLAN_OPEN, PLAN_CLOSE = "<!-- sdd-kit:plan v1 -->", "<!-- /sdd-kit:plan -->"
CARD_STATES = ["captured", "ready", "in_cycle", "planned", "in_progress", "in_review", "in_qa",
               "delivered", "accepted", "released", "blocked", "canceled"]
DOC_STATES = ["intake", "triaged", "discovering", "shaped", "go", "parked", "killed", "duplicate",
              "broken_down", "measured"]
BLOCKED_REASONS = ["hard_gate", "retry_budget", "spec_contradiction", "missing_requirement",
                   "scope_change", "risk_area", "needs_decision", "ci_timeout", "merge_conflict",
                   "external_down"]
CANCEL_REASONS = ["size", "risk_area", "unknown", "scope_change", "user_choice", "moved_upstream",
                  "children_canceled"]
EXTRA_KEYS = ["change", "outcome", "approved", "merged", "phase", "head", "counters", "config",
              "verdict", "decision", "metric", "cards", "stop"]
STOP_KINDS = ("discordo", "estrutural", "escopo", "mesma_pessoa", "mesmo_trecho")
STOP_ORIGINS = ("plano", "revisao", "comentario", "desconhecida")
_STOP = "(?:%s)/(?:%s)" % ("|".join(STOP_KINDS), "|".join(STOP_ORIGINS))
STOP_RE = re.compile(r"\{round: [1-9]\d*, stops: (%s(?:\+%s)*)\}" % (_STOP, _STOP))
TRACK_KEYS = ["track", "proposed", "confirmed"]
DETAIL_MAX = 200
HEX = re.compile(r"^[0-9a-f]{7,64}$")


class Bad(Exception):
    pass


def unescape(s):
    """Undo what trackers do to Markdown text: HTML entities and backslash escapes."""
    return re.sub(r"\\([\\`*_{}\[\]()#+\-.!<>|~])", r"\1", html.unescape(s))


def ts(value):
    if not isinstance(value, str) or not value:
        raise Bad("created_at missing")
    try:
        t = datetime.fromisoformat(value.strip().replace("Z", "+00:00"))
    except ValueError:
        raise Bad("created_at not ISO-8601: " + value)
    return t if t.tzinfo else t.replace(tzinfo=timezone.utc)


def author_of(c):
    """The comment author's identity: a code-host login, or a `linear:`/`notion:` prefixed user id.
    Never a display name (not unique, so a lookalike name could match an authorized entry)."""
    a = c.get("author")
    if isinstance(a, dict):
        login = a.get("login")
        uid = a.get("id")
        a = login if isinstance(login, str) and login else (
            uid if isinstance(uid, str) and uid.startswith(("linear:", "notion:")) else "")
    if not a and isinstance(c.get("user"), dict):
        a = c["user"].get("login")
    return a if isinstance(a, str) else ""


def live_lines(body):
    """The lines of body that are not quoted data, unescaped and stripped; quoted lines become "".

    Quoted data = fenced code (``` or ~~~), indented code (4+ spaces or a tab), blockquotes ('>')
    and <details> ... </details>. Markers there are never kit markers: a comment that quotes a
    planted `sdd-kit:approved` line or event block does not launder it into state."""
    out, fence, details = [], None, 0
    for raw in body.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
        u = unescape(raw)
        s = u.strip()
        if fence:
            if s.startswith(fence) and not s[len(fence):].strip():
                fence = None
            out.append("")
            continue
        m = re.match(r"^ {0,3}(`{3,}|~{3,})", u)
        if m:
            fence = m.group(1)
            out.append("")
            continue
        low = s.lower()
        if low.startswith("<details"):
            details += 1
        if details:
            details -= low.count("</details>")
            details = max(details, 0)
            out.append("")
            continue
        if u.startswith("    ") or u.startswith("\t") or re.match(r"^ {0,3}>", u):
            out.append("")
            continue
        out.append(s)
    return out


def has_marker(body):
    return any(l == MARK or l == MARK_PLAIN for l in live_lines(body))


def kit_lines(body):
    """Kit marker lines other than event blocks: approvals (outside quoted data)."""
    out = []
    for l in live_lines(body):
        for key in ("sdd-kit:plan-approved", "sdd-kit:approved"):
            if l == key or l.startswith(key + " "):
                out.append((key, l[len(key):].strip()))
                break
    return out


def parse_block(body):
    """Return the fields of the single event block in body. Raise Bad when malformed."""
    lines = live_lines(body)
    starts = [i for i, l in enumerate(lines) if l == MARK or l == MARK_PLAIN]
    if len(starts) != 1:
        raise Bad("%d event blocks in one comment (exactly one allowed)" % len(starts))
    rest = [l for l in lines[starts[0] + 1:]]
    while rest and not rest[0]:
        rest.pop(0)
    if not rest:
        raise Bad("marker without a first line")
    fields = {}
    for part in rest[0].split("·"):
        k, sep, v = part.strip().partition(":")
        if not sep or not k.strip() or not v.strip():
            raise Bad("first line part is not 'key: value': " + part.strip())
        fields[k.strip()] = v.strip()
    for need in ("kit", "cmd", "state"):
        if need not in fields:
            raise Bad("first line has no " + need)
    for l in rest[1:]:
        if not l:
            break
        k, sep, v = l.partition(":")
        k = k.strip()
        if not sep or not v.strip() or " " in k:
            break  # end of block: anything after is not part of it
        if k in fields:
            raise Bad("duplicate key " + k)
        fields[k] = v.strip()
    st = fields["state"]
    if st not in CARD_STATES and st not in DOC_STATES:
        raise Bad("unknown state " + st)
    if st == "blocked":
        if fields.get("reason") not in BLOCKED_REASONS:
            raise Bad("blocked event needs reason: one of " + "|".join(BLOCKED_REASONS))
        if "blocked_from" in fields and fields["blocked_from"] not in CARD_STATES:
            raise Bad("unknown blocked_from " + fields["blocked_from"])
    if "owner" in fields:
        fields["owner"] = parse_map(fields["owner"])
        if not fields["owner"].get("branch") or not fields["owner"].get("session"):
            raise Bad("owner needs branch and session")
    return fields


def parse_map(v):
    v = v.strip()
    if not (v.startswith("{") and v.endswith("}")):
        raise Bad("not a {k: v} map: " + v)
    out = {}
    for part in v[1:-1].split(","):
        k, sep, val = part.partition(":")
        if not sep:
            raise Bad("map entry is not 'k: v': " + part.strip())
        out[k.strip()] = val.strip()
    return out


def load(stream):
    try:
        data = json.load(stream)
    except json.JSONDecodeError as e:
        print("events: input is not JSON: %s" % e, file=sys.stderr)
        sys.exit(2)
    if not isinstance(data, list):
        print("events: input must be a JSON array of comments", file=sys.stderr)
        sys.exit(2)
    return data


def parse(comments, authorized):
    allowed = {a.strip().lower() for a in authorized if a.strip()}
    res = {"state": None, "resume_state": None, "owner": None, "blocked_from": None, "reason": None,
           "detail": None, "events": [], "approvals": [], "plan_approvals": [], "blocked_streak": 0,
           "pin": None, "plans": [], "plan": None, "ignored": [], "malformed": []}
    rows = []
    for n, c in enumerate(comments):
        if not isinstance(c, dict) or not isinstance(c.get("body"), str):
            res["malformed"].append({"index": n, "error": "comment is not {author, body, created_at}"})
            continue
        body, who = c["body"], author_of(c)
        marker, extra = has_marker(body), kit_lines(body)
        plan = PLAN_OPEN in live_lines(body)
        if not marker and not extra and not plan:
            continue
        ref = {"index": n, "id": c.get("id"), "author": who, "created_at": c.get("created_at")}
        if who.lower() not in allowed:
            res["ignored"].append(dict(ref, reason="author not authorized"))
            continue
        try:
            when = ts(c.get("created_at"))
            fields = parse_block(body) if marker else None
            phash = plan_hash(plan_text(body)) if plan else None
        except Bad as e:
            res["malformed"].append(dict(ref, error=str(e)))
            continue
        rows.append((when, n, ref, fields, extra, phash))
    rows.sort(key=lambda r: (r[0], r[1]))
    for when, n, ref, fields, extra, phash in rows:
        if fields is not None:
            res["events"].append(dict(ref, fields=fields))
        if phash is not None:
            res["plans"].append(dict(ref, hash=phash))
        for key, val in extra:
            word = val.split()[0] if val.split() else ""
            if not HEX.match(word):
                res["malformed"].append(dict(ref, error="%s needs a hex value" % key))
                continue
            (res["approvals"] if key == "sdd-kit:approved" else res["plan_approvals"]).append(
                dict(ref, **({"sha": word} if key == "sdd-kit:approved" else {"hash": word})))
    if res["plans"]:
        newest = res["plans"][-1]
        later = [p["hash"] for p in res["plan_approvals"]
                 if (ts(p["created_at"]), p["index"]) >= (ts(newest["created_at"]), newest["index"])]
        res["plan"] = {"hash": newest["hash"], "approved": newest["hash"] in later}
    events = [e["fields"] for e in res["events"]]
    if events:
        last = events[-1]
        res["state"] = last["state"]
        res["resume_state"] = last["state"]
        if last["state"] == "blocked":
            res["reason"], res["detail"] = last.get("reason"), last.get("detail")
            prev = [e["state"] for e in events[:-1] if e["state"] != "blocked"]
            res["blocked_from"] = last.get("blocked_from") or (prev[-1] if prev else None)
            res["resume_state"] = res["blocked_from"]
        owners = [e["owner"] for e in events if "owner" in e]
        res["owner"] = owners[-1] if owners else None
        if last["state"] == "blocked":
            for e in reversed(events):
                if e["state"] != "blocked" or e.get("reason") != last.get("reason"):
                    break
                res["blocked_streak"] += 1
        for e in reversed(events):
            m = re.search(r"(?:^|·)\s*(card|plan)\s+([0-9a-f]{12})\s*(?:·|$)", e.get("checks", ""))
            if m:
                res["pin"] = {"kind": m.group(1), "hash": m.group(2)}
                break
    return res


def one_line(name, v):
    if v is None:
        return None
    v = str(v).strip()
    if not v or "\n" in v or "\r" in v or "·" in v:
        raise Bad("%s must be one non-empty line without '·'" % name)
    return v


def kit_version():
    p = Path(__file__).resolve().parent.parent / ".claude-plugin" / "plugin.json"
    try:
        return json.loads(p.read_text())["version"]
    except (OSError, ValueError, KeyError):
        raise Bad("kit version unknown: pass --kit")


def render(a):
    kit = one_line("kit", a.kit) or kit_version()
    cmd, state = one_line("cmd", a.cmd), one_line("state", a.state)
    if state not in CARD_STATES and state not in DOC_STATES:
        raise Bad("unknown state " + state)
    first = ["kit: " + kit, "cmd: " + cmd, "state: " + state]
    if a.type:
        if state not in DOC_STATES:
            raise Bad("--type is for doc events; state %s is not a doc state" % state)
        first.append("type: " + one_line("type", a.type))
    else:
        if state not in CARD_STATES:
            raise Bad("doc state %s needs --type" % state)
        for k in TRACK_KEYS:
            first.append("%s: %s" % (k, one_line(k, getattr(a, k)) or "none"))
    lines = [MARK, " · ".join(first)]
    if state == "blocked":
        if a.reason not in BLOCKED_REASONS:
            raise Bad("blocked needs --reason, one of " + "|".join(BLOCKED_REASONS))
        if a.blocked_from not in CARD_STATES or a.blocked_from == "blocked":
            raise Bad("blocked needs --blocked-from <state before it>")
        if not a.detail:
            raise Bad("blocked needs --detail (one line)")
        lines.append("blocked_from: " + a.blocked_from)
        lines.append("reason: " + a.reason)
        detail = one_line("detail", a.detail)
        if len(detail) > DETAIL_MAX:
            raise Bad("--detail longer than %d chars" % DETAIL_MAX)
        lines.append("detail: " + detail)
    elif a.reason is not None:
        if state != "canceled" or a.reason not in CANCEL_REASONS:
            raise Bad("--reason applies to blocked (%s) or canceled (%s)"
                      % ("|".join(BLOCKED_REASONS), "|".join(CANCEL_REASONS)))
        lines.append("reason: " + a.reason)
    elif a.detail or a.blocked_from:
        raise Bad("--detail and --blocked-from apply only to state blocked")
    if a.owner_branch or a.owner_session:
        b, s = one_line("owner-branch", a.owner_branch), one_line("owner-session", a.owner_session)
        if not b or not s or "," in b + s or "}" in b + s:
            raise Bad("owner needs --owner-branch and --owner-session, without ',' or '}'")
        since = a.owner_since or datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        ts(since)
        lines.append("owner: {branch: %s, session: %s, since: %s}" % (b, s, since))
    if a.checks is not None:
        c = str(a.checks).strip()
        if not c or "\n" in c or "\r" in c:
            raise Bad("--checks must be one non-empty line")
        lines.append("checks: " + c)
    seen = set()
    for item in a.line or []:
        k, sep, v = item.partition("=")
        if not sep or k not in EXTRA_KEYS:
            raise Bad("--line key must be one of " + "|".join(EXTRA_KEYS))
        if k in seen:
            raise Bad("--line %s given twice" % k)
        if k == "stop" and not STOP_RE.fullmatch(v.strip()):
            raise Bad("stop must be {round: <n>, stops: <kind>/<origin>[+<kind>/<origin>...]}, kind %s, origin %s"
                      % ("|".join(STOP_KINDS), "|".join(STOP_ORIGINS)))
        seen.add(k)
        lines.append("%s: %s" % (k, one_line(k, v)))
    return "\n".join(lines) + "\n"


def normalize_plan(text):
    """Text normalization for the plan-approval hash, applied at approval and at check.

    Removes what trackers change when they store or re-render Markdown, keeps the words:
    CRLF/CR -> LF; HTML entities and backslash escapes undone; per line: leading '#' heading
    marks, '>' quote marks, list markers ('-', '*', '+', '1.', '1)') and checkbox state
    ('[ ]', '[x]') removed; the characters * _ ` ~ removed; whitespace runs -> one space;
    trimmed; empty lines dropped. Lines joined with LF, no trailing LF."""
    out = []
    for line in text.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
        line = unescape(line).strip()
        line = re.sub(r"^(?:>\s*)+", "", line)
        line = re.sub(r"^#{1,6}\s+", "", line)
        line = re.sub(r"^(?:[-*+]|\d+[.)])\s+", "", line)
        line = re.sub(r"^\[[ xX]\]\s+", "", line)
        line = re.sub(r"[*_`~]", "", line)
        line = re.sub(r"\s+", " ", line).strip()
        if line:
            out.append(line)
    return "\n".join(out)


def plan_text(body):
    """Text between the newest pair of plan marker lines that are outside quoted data."""
    raw = [unescape(l) for l in body.replace("\r\n", "\n").replace("\r", "\n").split("\n")]
    live = live_lines(body)
    ends = [i for i, l in enumerate(live) if l == PLAN_CLOSE]
    end = ends[-1] if ends else -1
    starts = [i for i, l in enumerate(live[:end] if end >= 0 else []) if l == PLAN_OPEN]
    if not starts or end < 0:
        raise Bad("no plan block (%s ... %s)" % (PLAN_OPEN, PLAN_CLOSE))
    return "\n".join(raw[starts[-1] + 1:end])


def quote(text):
    t = text.rstrip("\n").replace("sdd-kit", "sdd-kit\u200d")
    return "\n".join("> " + l if l.strip() else ">" for l in t.replace("\r\n", "\n").split("\n")) + "\n"


def plan_hash(text):
    return hashlib.sha256(normalize_plan(text).encode("utf-8")).hexdigest()[:12]


def main():
    ap = argparse.ArgumentParser(prog="events.py")
    sub = ap.add_subparsers(dest="op", required=True)
    for name in ("parse", "state"):
        p = sub.add_parser(name)
        p.add_argument("--authorized", required=True,
                       help="comma-separated logins whose kit comments count")
    sub.add_parser("authors")
    r = sub.add_parser("render")
    r.add_argument("--cmd", required=True)
    r.add_argument("--state", required=True)
    for k in TRACK_KEYS + ["type", "reason", "detail", "kit"]:
        r.add_argument("--" + k)
    r.add_argument("--blocked-from")
    r.add_argument("--checks", help="one line, '·' allowed: e.g. 'ready-check pass · goldfish card pass r1'")
    r.add_argument("--owner-branch")
    r.add_argument("--owner-session")
    r.add_argument("--owner-since")
    r.add_argument("--line", action="append", help="extra line key=value (%s)" % "|".join(EXTRA_KEYS))
    sub.add_parser("quote")
    h = sub.add_parser("plan-hash")
    h.add_argument("--raw", action="store_true", help="stdin is the plan text, not a comment body")
    a = ap.parse_args()
    try:
        if a.op == "render":
            sys.stdout.write(render(a))
        elif a.op == "quote":
            sys.stdout.write(quote(sys.stdin.read()))
        elif a.op == "plan-hash":
            text = sys.stdin.read()
            print(plan_hash(text if a.raw else plan_text(text)))
        elif a.op == "authors":
            seen = []
            for c in load(sys.stdin):
                if isinstance(c, dict) and isinstance(c.get("body"), str) and \
                        (has_marker(c["body"]) or kit_lines(c["body"])):
                    w = author_of(c)
                    if w and w.lower() not in [s.lower() for s in seen]:
                        seen.append(w)
            print("\n".join(seen))
        else:
            res = parse(load(sys.stdin), a.authorized.split(","))
            if a.op == "parse":
                print(json.dumps(res, ensure_ascii=False, indent=1))
            elif res["state"] == "blocked":
                print("blocked %s" % (res["resume_state"] or "unknown"))
            else:
                print(res["state"] or "unknown")
    except Bad as e:
        print("events: " + str(e), file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
