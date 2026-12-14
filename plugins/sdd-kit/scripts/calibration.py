#!/usr/bin/env python3
"""Summarize sdd-kit event blocks into retro metrics (design 4.6, 8.3, 19).

Input (stdin or file): JSON list of {"card": "<id>", "comments": [{"body": str, "created_at": ISO}]}
or, with --jsonl, the local calibration file (one JSON object per event with card, ts, kit, cmd,
state, track, proposed, confirmed, change?, outcome?). Output: one JSON object with the metrics.
Stdlib only.
"""
import json, re, sys
from datetime import datetime

MARK = "<!-- sdd-kit:event v1 -->"
FIRST = re.compile(r"kit: (?P<kit>\S+) · cmd: (?P<cmd>.+?) · state: (?P<state>\S+) · track: (?P<track>\S+) · proposed: (?P<proposed>\S+) · confirmed: (?P<confirmed>\S+)")
KV = re.compile(r"(\w+): ([^,}]+)")


def parse_map(line):
    inner = line.split(":", 1)[1].strip().strip("{}")
    return {k: v.strip() for k, v in KV.findall(inner)}


def events_from_comments(cards):
    out = []
    for c in cards:
        for cm in c.get("comments", []):
            body = cm.get("body", "")
            if not body.startswith(MARK):
                continue
            lines = body.splitlines()[1:]
            m = FIRST.match(lines[0].strip()) if lines else None
            if not m:
                continue
            ev = dict(m.groupdict(), card=c["card"], ts=cm.get("created_at"))
            for ln in lines[1:]:
                ln = ln.strip()
                if ln.startswith("change:"):
                    ev["change"] = parse_map(ln)
                elif ln.startswith("outcome:"):
                    ev["outcome"] = {k: int(v) for k, v in parse_map(ln).items()}
            out.append(ev)
    return out


def ts(s):
    return datetime.fromisoformat(s.replace("Z", "+00:00"))


def summarize(events):
    by_card = {}
    for e in events:
        by_card.setdefault(e["card"], []).append(e)
    cards, changed, mid_work, reasons = 0, 0, 0, {}
    blockers, rework, bugs, lead = {}, 0, 0, {}
    for card, evs in by_card.items():
        evs.sort(key=lambda e: e.get("ts") or "")
        cards += 1
        track = evs[-1]["track"]
        first = evs[0]
        if first["proposed"] != first["confirmed"] or any("change" in e for e in evs):
            changed += 1
        for e in evs:
            ch = e.get("change")
            if ch:
                reasons[ch.get("reason", "?")] = reasons.get(ch.get("reason", "?"), 0) + 1
                if ch.get("reason") != "user_choice":
                    mid_work += 1
            o = e.get("outcome") or {}
            blockers[track] = blockers.get(track, 0) + o.get("review_blocker", 0)
            rework += o.get("rework", 0)
            bugs += o.get("test_env_bug", 0)
        start = next((e for e in evs if e["state"] == "in_progress" and e.get("ts")), None)
        end = next((e for e in evs if e["state"] == "released" and e.get("ts")), None)
        if start and end:
            lead.setdefault(track, []).append((ts(end["ts"]) - ts(start["ts"])).total_seconds() / 3600)
    med = {t: sorted(v)[len(v) // 2] for t, v in lead.items()}
    pct = lambda n: round(100 * n / cards, 1) if cards else None
    return {
        "cards": cards,
        "confirmed_without_change_pct": pct(cards - changed),
        "reclassified_mid_work_pct": pct(mid_work),
        "changes_by_reason": reasons,
        "review_blockers_by_track": blockers,
        "rework": rework,
        "test_env_bugs": bugs,
        "bug_rate_pct": pct(bugs),
        "median_lead_time_hours_by_track": {t: round(v, 1) for t, v in med.items()},
        "targets": {"confirmed_without_change_pct": ">= 80", "reclassified_mid_work_pct": "<= 15", "bug_rate_pct": "<= 10"},
    }


def main(argv):
    jsonl = "--jsonl" in argv
    paths = [a for a in argv if not a.startswith("--")]
    raw = open(paths[0]).read() if paths else sys.stdin.read()
    if jsonl:
        events = [json.loads(l) for l in raw.splitlines() if l.strip()]
    else:
        events = events_from_comments(json.loads(raw))
    print(json.dumps(summarize(events), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main(sys.argv[1:])
