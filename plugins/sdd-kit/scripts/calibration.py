#!/usr/bin/env python3
"""Summarize sdd-kit event blocks into retro metrics (design 4.6, 8.3, 19).

Usage: calibration.py [COMMENTS_JSON] [--jsonl LOCAL_JSONL]

COMMENTS_JSON (a file, or stdin when omitted): JSON list of
  {"card": "<id>", "comments": [{"body": str, "created_at": ISO}]}
LOCAL_JSONL (optional): the `calibration: local` file, one JSON object per line with card, ts and
any of change, outcome, approved. Each line is merged into the event of the same card it belongs
to (the newest card event at or before its ts; a line with no such event stands alone).

Output: one JSON object with the metrics. A card counts from its classification event (the first
event whose confirmed is not none); a card without one is left out and counted in `unclassified`.
Problems with the input (malformed blocks, bad jsonl lines, changes without a known reason) go to
stderr and never stop the run. Stdlib only.
"""
import argparse, json, re, statistics, sys
from datetime import datetime

sys.dont_write_bytecode = True  # the plugin folder is not ours to write in
from events import STOP_RE

MARK = "<!-- sdd-kit:event v1 -->"
FIRST = re.compile(r"kit: (?P<kit>\S+) · cmd: (?P<cmd>.+?) · state: (?P<state>\S+) · track: (?P<track>\S+) · proposed: (?P<proposed>\S+) · confirmed: (?P<confirmed>\S+)")
KV = re.compile(r"(\w+): ([^,}]+)")
COUNT = re.compile(r"[0-9]{1,9}")
REASONS = {"size", "risk_area", "unknown", "scope_change", "user_choice"}
MERGED_KEYS = ("change", "outcome", "approved")


def warn(msg):
    print("calibration: " + msg, file=sys.stderr)


def parse_map(line):
    inner = line.split(":", 1)[1].strip().strip("{}")
    return {k: v.strip() for k, v in KV.findall(inner)}


def to_int(v, where, key, unknown=0):
    """A count: an int from 0 to 999999999, or a string of 1 to 9 ASCII digits; anything else is `unknown`."""
    if isinstance(v, int) and not isinstance(v, bool) and 0 <= v <= 999_999_999:  # same bound as COUNT
        return v
    if isinstance(v, str) and COUNT.fullmatch(v.strip()):
        return int(v)
    if not (key == "owner_inputs" and v == "unknown"):  # `unknown` is the review's typed marker
        warn(f"{where}: outcome {key} {v!r} is not a count, " + ("value unknown" if unknown is None else f"counted as {unknown}"))
    return unknown


def clean_outcome(o, where):
    if not isinstance(o, dict):
        warn(f"{where}: outcome is not a mapping, ignored")
        return {}
    # owner_inputs: unknown is not zero (its target is 0), so a bad value leaves the card unmeasured
    return {k: to_int(v, where, k, None if k == "owner_inputs" else 0) for k, v in o.items()}


def events_from_comments(cards, stats):
    out = []
    if not isinstance(cards, list):
        warn("comments JSON is not a list; no events read")
        return out
    for c in cards:
        if not isinstance(c, dict) or "card" not in c:
            warn("an entry of the comments JSON has no card; skipped")
            continue
        for cm in c.get("comments") or []:
            if not isinstance(cm, dict):
                continue
            body = cm.get("body") or ""
            created = cm.get("created_at")
            where = f"card {c['card']}, created_at {created}"
            for block in body.split(MARK)[1:]:
                lines = block.splitlines()
                if lines and not lines[0].strip():
                    lines = lines[1:]
                m = FIRST.match(lines[0].strip()) if lines else None
                if not m:
                    stats["skipped_malformed"] += 1
                    warn(f"malformed event block skipped: {where}")
                    continue
                ev = dict(m.groupdict(), card=c["card"], ts=created)
                for ln in lines[1:]:
                    ln = ln.strip()
                    if ln.startswith("change:"):
                        ev["change"] = parse_map(ln)
                    elif ln.startswith("outcome:"):
                        ev["outcome"] = clean_outcome(parse_map(ln), where)
                    elif ln.startswith("approved:"):
                        ev["approved"] = ln.split(":", 1)[1].strip()
                    elif ln.startswith("stop:"):
                        m = STOP_RE.fullmatch(ln.split(":", 1)[1].strip())
                        if m:
                            ev["stops"] = [s.split("/") for s in m.group(1).split("+")]
                        else:
                            warn(f"{where}: invalid stop line, not counted")
                out.append(ev)
    return out


def ts(s):
    return datetime.fromisoformat(s.replace("Z", "+00:00"))


def ts_key(s):
    try:
        return ts(s).timestamp() if s else float("-inf")
    except (AttributeError, TypeError, ValueError):
        return float("-inf")


def merge_jsonl(events, raw):
    by_card = {}
    for e in events:
        by_card.setdefault(e["card"], []).append(e)
    for n, line in enumerate(raw.splitlines(), 1):
        if not line.strip():
            continue
        where = f"jsonl line {n}"
        try:
            rec = json.loads(line)
        except json.JSONDecodeError:
            warn(f"{where}: not JSON; skipped")
            continue
        if not isinstance(rec, dict):
            warn(f"{where}: not an object; skipped")
            continue
        missing = [k for k in ("card", "ts") if not rec.get(k)]
        if missing:
            warn(f"{where}: missing {', '.join(missing)}; skipped")
            continue
        if not any(k in rec for k in MERGED_KEYS):
            warn(f"{where}: no change, outcome or approved; skipped")
            continue
        frag = {}
        has_count = False  # this local line carries owner_inputs
        if "change" in rec:
            ch = rec["change"]
            if not isinstance(ch, dict):
                warn(f"{where}: change is not a mapping; kept without a reason")
            frag["change"] = {k: str(v) for k, v in ch.items()} if isinstance(ch, dict) else {}
        if "outcome" in rec:
            frag["outcome"] = clean_outcome(rec["outcome"], where)
            has_count = "owner_inputs" in frag["outcome"]
        if "approved" in rec:
            frag["approved"] = rec["approved"]
        card = str(rec["card"])
        t = ts_key(rec["ts"])
        before = [e for e in by_card.get(card, []) if "state" in e and ts_key(e.get("ts")) <= t]
        target = max(before, key=lambda e: ts_key(e.get("ts"))) if before else None
        # a count from a local line: keep the line's ts and the ts of the event it landed after
        local = {"_local": t, "_local_prev": ts_key(target.get("ts")) if target else t} if has_count else {}
        if target:
            if not any(k in target for k in frag):
                target.update(frag, **local)
                continue
            warn(f"{where}: the matching event of card {card} already has these lines; kept as a separate event")
        ev = dict(frag, card=card, ts=rec["ts"], **local)
        events.append(ev)
        by_card.setdefault(card, []).append(ev)
    return events


def summarize(events, stats):
    by_card = {}
    for e in events:
        by_card.setdefault(e["card"], []).append(e)
    cards, changed, mid_work, unclassified, reasons = 0, 0, 0, 0, {}
    blockers, rework, bugs, lead = {}, 0, 0, {}
    stops_by_kind, stops_by_origin = {}, {}  # stops of the PR follow-up
    unmeasured = {}  # track -> cards whose newest review has owner_inputs unknown, invalid or missing, or shipped standard cards with no review
    owner_inputs = {}  # track -> per-card value, only cards with an owner_inputs key (unknown is not zero)
    for card, evs in by_card.items():
        evs.sort(key=lambda e: ts_key(e.get("ts")))
        ci = next((i for i, e in enumerate(evs) if e.get("confirmed", "none") != "none"), None)
        if ci is None:
            unclassified += 1
            continue
        cards += 1
        cls = evs[ci]
        track = next((e["track"] for e in reversed(evs) if e.get("track")), cls["confirmed"])
        if cls["proposed"] != cls["confirmed"] or any(e.get("change") is not None for e in evs):
            changed += 1
        moved = False
        for i, e in enumerate(evs):
            ch = e.get("change")
            if ch is not None:
                reason = ch.get("reason")
                if reason not in REASONS:
                    warn(f"card {card}, ts {e.get('ts')}: change with missing or unknown reason {reason!r}; not counted")
                else:
                    reasons[reason] = reasons.get(reason, 0) + 1
                    if i > ci and reason != "user_choice":
                        moved = True
            o = e.get("outcome") or {}
            blockers[track] = blockers.get(track, 0) + o.get("review_blocker", 0)
            rework += o.get("rework", 0)
            bugs += o.get("test_env_bug", 0)
            for kind, origin in e.get("stops") or []:
                stops_by_kind[kind] = stops_by_kind.get(kind, 0) + 1
                stops_by_origin[origin] = stops_by_origin.get(origin, 0) + 1
        mid_work += moved
        # cumulative since plan approval: the newest review event (or event carrying the key) wins;
        # in standard, where the full review must write it, a newest review without the key is unknown, never an older count
        keyed = lambda e: "owner_inputs" in (e.get("outcome") or {})
        src = [e for e in evs if keyed(e) or (track == "standard" and e.get("cmd") == "review")]
        # a key-less review right after an event keyed by a local jsonl line keeps that value when the line is closer
        # in time to that review than to the event it was merged into (written just before the comment)
        while (len(src) > 1 and not keyed(src[-1]) and keyed(src[-2]) and "_local" in src[-2]
               and ts_key(src[-1].get("ts")) - src[-2]["_local"] < src[-2]["_local"] - src[-2]["_local_prev"]):
            src.pop()
        last = src[-1] if src else {}
        newest = (last.get("outcome") or {}).get("owner_inputs")
        shipped = any(e.get("state") in ("delivered", "accepted", "released") or "approved" in e for e in evs)
        if newest is not None:
            owner_inputs.setdefault(track, []).append(newest)
        elif src or (track == "standard" and shipped):
            unmeasured[track] = unmeasured.get(track, 0) + 1
            cause = "no review event" if not src else "key missing" if not keyed(last) else "unknown or invalid"
            at = f" (event {last.get('cmd', 'jsonl')} at {last.get('ts')})" if src else ""
            warn(f"card {card}: owner_inputs {cause}{at}; card not measured")
        start = next((e for e in evs if e.get("state") == "in_progress" and e.get("ts")), None)
        end = next((e for e in evs if e.get("state") == "released" and e.get("ts")), None)
        if start and end:
            try:
                hours = (ts(end["ts"]) - ts(start["ts"])).total_seconds() / 3600
            except (TypeError, ValueError):
                warn(f"card {card}: unparsable created_at, lead time skipped")
            else:
                lead.setdefault(track, []).append(hours)
    pct = lambda n: round(100 * n / cards, 1) if cards else None
    return {
        "cards": cards,
        "unclassified": unclassified,
        "skipped_malformed": stats["skipped_malformed"],
        "confirmed_without_change_pct": pct(cards - changed),
        "reclassified_mid_work_pct": pct(mid_work),
        "changes_by_reason": reasons,
        "review_blockers_by_track": blockers,
        "rework": rework,
        "test_env_bugs": bugs,
        "bug_rate_pct": pct(bugs),
        "follow_stops_by_kind": stops_by_kind,
        "follow_stops_by_origin": stops_by_origin,
        "median_lead_time_hours_by_track": {t: round(statistics.median(v), 1) for t, v in lead.items()},
        "owner_inputs_by_track": {t: sum(v) for t, v in owner_inputs.items()},
        "median_owner_inputs_by_track": {t: statistics.median(v) for t, v in owner_inputs.items()},
        "owner_inputs_measured_cards": sum(len(v) for v in owner_inputs.values()),
        "owner_inputs_unmeasured_by_track": unmeasured,
        "targets": {"confirmed_without_change_pct": ">= 80", "reclassified_mid_work_pct": "<= 15", "bug_rate_pct": "<= 10", "median_owner_inputs_by_track": "== 0"},
    }


def main(argv):
    ap = argparse.ArgumentParser(prog="calibration.py", description="Retro metrics from sdd-kit event blocks.")
    ap.add_argument("comments", nargs="?", metavar="COMMENTS_JSON", help="comments JSON file (default: stdin)")
    ap.add_argument("--jsonl", metavar="LOCAL_JSONL", help="local calibration JSONL to merge")
    args = ap.parse_args(argv)
    raw = open(args.comments, encoding="utf-8").read() if args.comments else sys.stdin.read()
    stats = {"skipped_malformed": 0}
    try:
        cards = json.loads(raw) if raw.strip() else []
    except json.JSONDecodeError as e:
        warn(f"comments JSON is invalid: {e}")
        return 1
    events = events_from_comments(cards, stats)
    if args.jsonl:
        with open(args.jsonl, encoding="utf-8") as f:
            events = merge_jsonl(events, f.read())
    print(json.dumps(summarize(events, stats), ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
