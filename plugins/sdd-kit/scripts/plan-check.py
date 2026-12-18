#!/usr/bin/env python3
"""Traceability check of a standard plan against its card (Spec Kit analyze style, deterministic).

Usage: plan-check.py <card-body-file> <plan-file> [--repo <dir>]
The plan file holds the plan text, or a comment with the `<!-- sdd-kit:plan v1 -->` block (the block is extracted).
Checks: every acceptance criterion of the card maps to >= 1 plan step and >= 1 named test or done_when command;
every step lists the files it touches and they are in `## Arquivos que mudam`; at most 7 steps; a `done_when`
block with >= 1 command; `## Testes de aceite` lines carry `sha256: <hex>|pendente`, or `após a review: <stage>`
(stage qa|ship|accept) for a proof run after the review; a deferred test file never appears as a word of a
`done_when` command (the stop guard needs done_when green before the review).
`--repo <dir>`: also verify that every locked acceptance test file still has its recorded hash.
Exit 0 = ok; 1 = gaps (one `plan-check: <where>: <problem>` line each); 2 = usage error. Stdlib only.
"""
import hashlib
import os
import re
import sys

MAX_STEPS = 7
CRIT_REF = re.compile(r"crit[ée]rios?\s*:?\s*((?:\d+\s*(?:,|e|and)?\s*)+)", re.IGNORECASE)
SHA = re.compile(r"sha256:\s*([0-9a-fA-F]{12,64}|pendente)\b")
DEFERRED = re.compile(r"^após a review:\s*(\S*)\s*$", re.IGNORECASE)   # a whole ` · ` field, never text inside the test name
STAGES = ("qa", "ship", "accept")
PLAN_OPEN = "<!-- sdd-kit:plan v1 -->"
PLAN_CLOSE = "<!-- /sdd-kit:plan -->"
REQUIRED = ("Objetivo", "Arquivos que mudam", "Passos", "Testes de aceite", "Como verificar")


def usage(msg):
    print(f"plan-check: usage: {msg}", file=sys.stderr)
    print("usage: plan-check.py <card-body-file> <plan-file> [--repo <dir>]", file=sys.stderr)
    sys.exit(2)


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except OSError as e:
        usage(f"cannot read {path}: {e.strerror}")


def is_fence(line):
    s = line.strip()
    return s.startswith("```") or s.startswith("~~~")


def sections(lines):
    out, cur, in_fence = {}, None, False
    for line in lines:
        if is_fence(line):
            in_fence = not in_fence
        elif not in_fence and line.startswith("## "):
            cur = line[3:].strip()
            out.setdefault(cur, [])
            continue
        if cur is not None:
            out[cur].append(line)
    return out


def card_criteria(text):
    lines = text.splitlines()
    start = None
    for i, line in enumerate(lines):
        if line.strip() == "## Critérios de aceite":
            start = i
    if start is None:
        return None
    crits = []
    for line in lines[start + 1:]:
        if line.startswith("## "):
            break
        s = line.strip()
        if s.startswith("- ["):
            proof = s.split("prova:", 1)[1].strip().strip("`").strip() if "prova:" in s else ""
            crits.append(proof)
    return crits


def extract_plan(text):
    if PLAN_OPEN in text:
        body = text.split(PLAN_OPEN, 1)[1]
        return body.split(PLAN_CLOSE, 1)[0]
    return text


def refs(text):
    nums = set()
    for m in CRIT_REF.finditer(text):
        nums.update(int(n) for n in re.findall(r"\d+", m.group(1)))
    return nums


def field(text, key):
    """Value after `<key>:` up to the next ` · ` separator."""
    low = text.lower()
    i = low.find(key + ":")
    if i < 0:
        return None
    return text[i + len(key) + 1:].split(" · ", 1)[0].strip()


def paths(value):
    return [p.strip().strip("`").strip() for p in value.split(",") if p.strip().strip("`").strip()]


def done_when(lines):
    cmds, in_block = [], False
    for line in lines:
        s = line.strip()
        if not in_block and (s.startswith("```") or s.startswith("~~~")) and s.lstrip("`~").strip() == "done_when":
            in_block = True
            continue
        if in_block and is_fence(line):
            in_block = False
            continue
        if in_block and s and not s.startswith("#"):
            cmds.append(s)
    return cmds


def check(card_text, plan_text, repo=None):
    fails = []
    crits = card_criteria(card_text)
    if crits is None:
        return [("card", "no `## Critérios de aceite` section")]
    if not crits:
        return [("card", "no acceptance criterion")]
    n = len(crits)
    sec = sections(extract_plan(plan_text).splitlines())
    for h in REQUIRED:
        if h not in sec:
            fails.append((h, "missing heading `## " + h + "`"))

    listed = set()
    for line in sec.get("Arquivos que mudam", []):
        s = line.strip()
        if s.startswith("- "):
            listed.add(s[2:].split(" · ", 1)[0].strip().strip("`").strip())

    steps = [l.strip() for l in sec.get("Passos", []) if re.match(r"^\s*\d+[.)]\s", l)]
    if "Passos" in sec and not steps:
        fails.append(("Passos", "no numbered step"))
    if len(steps) > MAX_STEPS:
        fails.append(("Passos", f"{len(steps)} steps (max {MAX_STEPS}): propose track architecture"))
    covered = set()
    for k, step in enumerate(steps, 1):
        c = field(step, "critérios") or field(step, "critério")
        nums = set(int(x) for x in re.findall(r"\d+", c)) if c else set()
        if not nums:
            fails.append((f"passo {k}", "no `critérios: <n>` (which acceptance criteria it serves)"))
        covered |= nums
        files = field(step, "arquivos")
        if not files or not paths(files):
            fails.append((f"passo {k}", "no `arquivos: <path>, ...` (files it touches)"))
        else:
            for p in paths(files):
                if p not in listed:
                    fails.append((f"passo {k}", f"file `{p}` is not in `## Arquivos que mudam`"))
        for x in nums:
            if x < 1 or x > n:
                fails.append((f"passo {k}", f"criterion {x} does not exist (card has {n})"))

    test_lines = [l.strip() for h in ("Testes novos", "Testes de aceite") for l in sec.get(h, []) if l.strip().startswith("- ")]
    tested = set()
    for t in test_lines:
        tested |= refs(t)
    cmds = done_when(sec.get("Como verificar", []))
    if "Como verificar" in sec and not cmds:
        fails.append(("Como verificar", "no fenced `done_when` block with a command"))
    haystack = "\n".join(test_lines + cmds)
    for k in range(1, n + 1):
        if k not in covered:
            fails.append((f"critério {k}", "no plan step serves it"))
        proof = crits[k - 1]
        if k not in tested and not (proof and proof in haystack):
            fails.append((f"critério {k}", "no named test or done_when command proves it"))

    for t in [l.strip() for l in sec.get("Testes de aceite", []) if l.strip().startswith("- ")]:
        if t[2:].strip().lower().startswith("nenhum"):
            continue
        rel = t[2:].split(" · ", 1)[0].strip().strip("`").strip().removeprefix("./")
        d = next((m for m in (DEFERRED.match(f.strip()) for f in t[2:].split(" · ")) if m), None)
        if d:
            if SHA.search(t):
                fails.append(("Testes de aceite", f"both `sha256:` and `após a review:` (pick one): {t[:80]}"))
            stage = d.group(1).strip("`").lower()
            if stage not in STAGES:
                fails.append(("Testes de aceite", f"unknown stage `{stage}` in `após a review:` ({'|'.join(STAGES)}): {t[:80]}"))
            if any(rel in [w.strip("'\";&|()").removeprefix("./") for w in c.split()] for c in cmds):
                fails.append(("Testes de aceite", f"deferred test `{rel}` is in done_when (a proof after the review never runs there)"))
            continue
        m = SHA.search(t)
        if not m:
            fails.append(("Testes de aceite", f"no `sha256: <hex>|pendente` or `após a review: <stage>` in: {t[:80]}"))
            continue
        if repo and m.group(1) != "pendente":
            full = os.path.join(repo, rel)
            try:
                with open(full, "rb") as f:
                    digest = hashlib.sha256(f.read()).hexdigest()
            except OSError:
                fails.append(("Testes de aceite", f"locked test file `{rel}` not found"))
                continue
            if not digest.startswith(m.group(1).lower()):
                fails.append(("Testes de aceite",
                              f"locked test `{rel}` changed since plan approval (never edit it to pass: blocked: spec_contradiction)"))
    return fails


def main(argv):
    pos, repo, i = [], None, 0
    while i < len(argv):
        a = argv[i]
        if a == "--repo":
            if i + 1 >= len(argv):
                usage("--repo needs a directory")
            repo = argv[i + 1]
            i += 2
            continue
        if a.startswith("-"):
            usage(f"unknown option {a}")
        pos.append(a)
        i += 1
    if len(pos) != 2:
        usage("need <card-body-file> <plan-file>")
    fails = check(read(pos[0]), read(pos[1]), repo)
    if fails:
        for where, problem in fails:
            print(f"plan-check: {where}: {problem}")
        print(f"plan-check: {len(fails)} gap(s); fix the plan (skills/design) or the card and rerun")
        return 1
    print("plan-check: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
