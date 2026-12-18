#!/usr/bin/env python3
"""Record one sdd-kit run in the runs file (flow, section 5b "Run record").

Usage:
  run-record.py derive COMMENTS_JSON --track TRACK [--jsonl LOCAL_JSONL] [--ci-green-at ISO]
  run-record.py append LINE_JSON [--dir METRICS_DIR] [--denylist FILE] [--schema FILE]

derive reads the card's comments (the calibration.py input: [{"card", "comments": [{body, created_at}]}],
one card) and prints the fields the events already hold: skills_used (stage commands that left an
event), skills_skipped (stages the track runs up to the record point that left none),
hours_to_draft_pr_green_ci (classification event to --ci-green-at, else to the first pr event) and
owner_inputs_after_approval (outcome.owner_inputs of the newest review event, else null). The agent
completes the rest of the line.

append validates LINE_JSON against schema/run.schema.json with check-jsonschema (through uvx),
checks that stops has one entry per owner input, refuses a run_id already in the file and a title
or run_id holding a term of the denylist, and only then appends the line to <dir>/runs.jsonl.
It also refuses a card already recorded (one line per card). Exit codes: 0 written, 2 refused
(nothing written, reason on stderr), 1 usage or I/O error, or a schema check that could not run.
Stdlib only.
"""
import argparse, json, os, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import calibration  # noqa: E402
from calibration import events_from_comments, merge_jsonl, ts, ts_key  # noqa: E402


def keep_unknown_inputs(clean):
    """calibration counts a non-integer outcome value as 0; for owner_inputs 0 is the target, so a value
    that is not a non-negative integer becomes null here and the agent counts the inputs (flow 5b step 2)."""
    def wrapped(o, where):
        if not (isinstance(o, dict) and "owner_inputs" in o):
            return clean(o, where)
        out = clean({k: v for k, v in o.items() if k != "owner_inputs"}, where)
        try:
            out["owner_inputs"] = int(o["owner_inputs"])
        except (TypeError, ValueError):
            out["owner_inputs"] = -1
        if out["owner_inputs"] < 0:
            print(f"run-record: {where}: owner_inputs {o['owner_inputs']!r} is not a count; left null", file=sys.stderr)
            out["owner_inputs"] = None
        return out
    return wrapped

# Stages each track runs up to its record point (reference/tracks.md; tests/run-record.sh checks the
# names against it); qa only applies when the UI changed,
# so it is never counted as skipped.
STAGES = {
    "trivial": ["flow", "build", "pr"],
    "fix": ["flow", "groom", "build", "pr", "review"],
    "standard": ["flow", "groom", "design", "build", "pr", "review"],
    "architecture": ["flow", "groom", "design", "breakdown"],
    "investigation": ["flow", "investigate"],
    "incident": ["flow", "incident"],
}
CHECK = ["uvx", "-q", "check-jsonschema==0.40.0"]


def refuse(msg):
    print("run-record: " + msg, file=sys.stderr)
    sys.exit(2)


def fail(msg):
    print("run-record: " + msg, file=sys.stderr)
    sys.exit(1)


def config_base():
    return Path(os.environ.get("XDG_CONFIG_HOME") or str(Path.home() / ".config")) / "sdd-kit"


def default_dir():
    if os.environ.get("SDD_KIT_METRICS_DIR"):
        return Path(os.environ["SDD_KIT_METRICS_DIR"])
    return config_base() / "metrics"


def aware(value, flag):
    try:
        t = ts(value)
    except (TypeError, ValueError):
        fail(f"{flag} {value!r} is not an ISO-8601 time")
    if t.tzinfo is None:
        fail(f"{flag} {value!r} has no timezone; give it with Z or an offset")
    return t


def derive(args):
    try:
        cards = json.loads(Path(args.comments).read_text())
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as e:
        fail(f"{args.comments} is not readable JSON ({e.__class__.__name__})")
    if not isinstance(cards, list) or len(cards) != 1 or not isinstance(cards[0], dict):
        fail("derive takes the comments of exactly one card")
    green = aware(args.ci_green_at, "--ci-green-at") if args.ci_green_at else None
    stats = {"skipped_malformed": 0}
    calibration.clean_outcome = keep_unknown_inputs(calibration.clean_outcome)
    events = events_from_comments(cards, stats)
    if args.jsonl:
        try:
            merge_jsonl(events, Path(args.jsonl).read_text())
        except (OSError, UnicodeDecodeError) as e:
            fail(f"{args.jsonl} is not readable ({e.__class__.__name__})")
    timed = [e for e in events if "state" in e and ts_key(e.get("ts")) != float("-inf")]
    dropped = len(events) - len(timed)
    if dropped:
        print(f"run-record: {dropped} event(s) dropped (no usable created_at, or a local line with no stage "
              "event to merge into)", file=sys.stderr)
    if not timed:
        fail(f"no usable sdd-kit event in the {len(cards[0].get('comments') or [])} comment(s) read; nothing derived")
    if any(ts(e["ts"]).tzinfo is None for e in timed):
        fail("an event created_at has no timezone; derive needs ISO times with an offset")
    events = sorted(timed, key=lambda e: ts_key(e["ts"]))
    classified = [e for e in events if e["confirmed"] != "none"]
    # The run starts at classification: upstream events (intake, plan-cycle) before it are not this run's.
    if classified:
        events = [e for e in events if ts_key(e["ts"]) >= ts_key(classified[0]["ts"]) or e["cmd"] == "pr"]
    used = list(dict.fromkeys("sdd-kit:" + e["cmd"] for e in events))
    skipped = ["sdd-kit:" + s for s in STAGES[args.track] if "sdd-kit:" + s not in used]
    hours = None
    if not classified:
        print("run-record: no classification event; hours left null", file=sys.stderr)
    else:
        # From the flow classification event. A trivial run without a card is born at pr and gets its
        # held flow event after it: then the first pr event is the start.
        start = ts(classified[0]["ts"])
        first_pr = next((ts(e["ts"]) for e in events if e["cmd"] == "pr"), None)
        if first_pr is not None and first_pr < start:
            start = first_pr
        end = green
        if end is None and args.no_ci:
            end = first_pr
            if end is not None:
                print("run-record: --no-ci; hours end at the first pr event", file=sys.stderr)
        if end is not None and end < start:
            print(f"run-record: end {end.isoformat()} is before start {start.isoformat()}; hours left null",
                  file=sys.stderr)
        elif end is not None:
            hours = round((end - start).total_seconds() / 3600, 2)
        else:
            print("run-record: no --ci-green-at (or --no-ci with no pr event); hours left null", file=sys.stderr)
    reviews = [e for e in events if e["cmd"] == "review"]
    inputs = reviews[-1].get("outcome", {}).get("owner_inputs") if reviews else None
    out = {"track": args.track, "skills_used": used, "skills_skipped": skipped,
           "hours_to_draft_pr_green_ci": hours, "owner_inputs_after_approval": inputs}
    if stats["skipped_malformed"]:
        print(f"run-record: {stats['skipped_malformed']} malformed event block(s) skipped", file=sys.stderr)
    print(json.dumps(out, ensure_ascii=False))


def words(text):
    """Lowercase, every run of non-alphanumerics as one space: "ACME-Corp" and "acme corp" match."""
    return " " + " ".join("".join(c if c.isalnum() else " " for c in text.lower()).split()) + " "


def denylisted(text, path):
    if not path.is_file():
        return False  # optional, like the gate's; append says when it is absent
    have = words(text)
    try:
        text = path.read_text()
    except (OSError, UnicodeDecodeError) as e:
        fail(f"denylist {path} is not readable ({e.__class__.__name__})")
    terms = [words(t).strip() for t in text.splitlines()]
    return any(t and t in have for t in terms)


def append(args):
    try:
        line = json.loads(Path(args.line).read_text())
    except (OSError, UnicodeDecodeError) as e:
        fail(f"{args.line} is not readable ({e.__class__.__name__})")
    except json.JSONDecodeError:
        refuse(f"{args.line} is not JSON")
    if not isinstance(line, dict):
        refuse("the line is not a JSON object")
    if not args.schema.is_file():
        fail(f"schema {args.schema} not found")
    if not args.denylist.is_file() and args.denylist_given:
        fail(f"denylist {args.denylist} not found")
    if not args.denylist.is_file():
        print(f"run-record: denylist {args.denylist} not found; title and run_id not checked", file=sys.stderr)
    # Cheap local refusals first; the schema check starts a process.
    for key in ("title", "run_id"):
        if isinstance(line.get(key), str) and denylisted(line[key], args.denylist):
            refuse(f"{key} holds a denylisted term; write it without client or project names")
    runs = args.dir / "runs.jsonl"
    existing = ""
    if runs.exists():
        try:
            existing = runs.read_text()
        except (OSError, UnicodeDecodeError) as e:
            fail(f"{runs} is not readable ({e.__class__.__name__})")
        for n, raw in enumerate(existing.splitlines(), 1):
            if not raw.strip():
                continue
            try:
                old = json.loads(raw)
            except json.JSONDecodeError:
                fail(f"{runs} line {n} is not JSON; the runs file needs a repair by the user before any append")
            if not isinstance(old, dict):
                fail(f"{runs} line {n} is not a JSON object; the runs file needs a repair by the user before any append")
            if old.get("run_id") == line.get("run_id"):
                refuse(f"run_id {line['run_id']} is already recorded (line {n}); lines are never edited")
            if line.get("card") and old.get("card") == line.get("card"):
                refuse(f"card {line['card']} is already recorded (line {n}); one line per card")
    try:
        r = subprocess.run(CHECK + ["--schemafile", str(args.schema), args.line], capture_output=True, text=True,
                           timeout=300)
    except FileNotFoundError:
        fail("uvx not found (requirement uv)")
    except subprocess.TimeoutExpired:
        fail("schema check did not finish in 300 s (uvx fetching check-jsonschema?); nothing written")
    out = (r.stdout + r.stderr).strip()
    if r.returncode != 0 and "validation errors" in out.lower():
        refuse("line does not match the schema:\n" + out)
    if r.returncode != 0:
        fail("schema check could not run:\n" + out)
    if len(line["stops"]) != line["owner_inputs_after_approval"]:
        refuse(f"stops has {len(line['stops'])} entries but owner_inputs_after_approval is "
               f"{line['owner_inputs_after_approval']}: one stop per owner input")
    lead = "\n" if runs.exists() and existing and not existing.endswith("\n") else ""
    try:
        args.dir.mkdir(parents=True, exist_ok=True)
        with runs.open("a") as f:
            f.write(lead + json.dumps(line, ensure_ascii=False) + "\n")
    except OSError as e:
        fail(f"{runs} could not be written ({e.__class__.__name__})")
    print(f"run-record: {line['run_id']} appended to {runs}")


class Parser(argparse.ArgumentParser):
    def error(self, message):  # usage errors are exit 1; exit 2 means "the line was refused"
        self.print_usage(sys.stderr)
        fail(message)


def main():
    p = Parser(description=__doc__.split("\n\n")[0])
    sub = p.add_subparsers(dest="cmd", required=True)
    d = sub.add_parser("derive")
    d.add_argument("comments")
    d.add_argument("--track", required=True, choices=sorted(STAGES))
    d.add_argument("--jsonl")
    d.add_argument("--ci-green-at")
    d.add_argument("--no-ci", action="store_true", help="the project has no CI: hours end at the first pr event")
    a = sub.add_parser("append")
    a.add_argument("line")
    a.add_argument("--dir", type=Path, default=default_dir())
    a.add_argument("--denylist", type=Path)
    a.add_argument("--schema", type=Path, default=HERE.parent / "schema" / "run.schema.json")
    args = p.parse_args()
    if args.cmd == "append":
        given = args.denylist or (Path(os.environ["SDD_KIT_DENYLIST"]) if os.environ.get("SDD_KIT_DENYLIST") else None)
        args.denylist_given = given is not None
        args.denylist = given or config_base() / "denylist.txt"
    derive(args) if args.cmd == "derive" else append(args)


if __name__ == "__main__":
    main()
