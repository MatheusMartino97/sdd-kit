#!/usr/bin/env python3
"""Check that a card body is hermetic per reference/card-template.md.

Usage: ready-check.py <card-body-file> [--track <id>]
Exit 0 = ready; 1 = not ready (one `ready-check: <field>: <problem>` line per failure); 2 = usage error.
`--track trivial` exits 0 without checking (trivial cards are exempt).
Stdlib only.
"""
import re
import sys

TRACKS = ("trivial", "fix", "standard", "architecture", "investigation", "incident")
REQUIRED = (
    "Problema",
    "O que entrega",
    "Critérios de aceite",
    "Como verificar",
    "Fora de escopo",
    "Decisões",
    "Termos",
    "Áreas de risco",
    "Dados e ambiente",
    "Reversão",
    "Dependências",
)
OPTIONAL = ("Contrato",)
ORDER = (
    "Problema",
    "O que entrega",
    "Critérios de aceite",
    "Como verificar",
    "Fora de escopo",
    "Decisões",
    "Termos",
    "Contrato",
    "Áreas de risco",
    "Dados e ambiente",
    "Reversão",
    "Dependências",
)
VAGUE = ("funciona bem", "rápido", "rapidamente", "adequad", "intuitiv", "amigável", "eficiente", "robust",
         "works well", "fast", "user-friendly", "intuitive")
MAX_CRITERIA = 5
TRILHA = re.compile(r"^Trilha:\s*(\S+)(.*)$")
SIZE = re.compile(r"~\s*\d+\s*linhas")


def usage(msg):
    print(f"ready-check: usage: {msg}", file=sys.stderr)
    print("usage: ready-check.py <card-body-file> [--track <id>]", file=sys.stderr)
    sys.exit(2)


def parse_args(argv):
    path, track = None, None
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--track":
            if i + 1 >= len(argv):
                usage("--track needs a value")
            track = argv[i + 1]
            i += 2
            continue
        if a.startswith("--track="):
            track = a.split("=", 1)[1]
        elif a.startswith("-"):
            usage(f"unknown option {a}")
        elif path is None:
            path = a
        else:
            usage("one card file only")
        i += 1
    if path is None:
        usage("missing card file")
    if track is not None and track not in TRACKS:
        usage(f"unknown track {track!r} (valid: {', '.join(TRACKS)})")
    return path, track


def is_fence(line):
    s = line.strip()
    return s.startswith("```") or s.startswith("~~~")


def groomed_part(lines):
    """From the last `## Problema` heading outside fences to the end."""
    start, in_fence = None, False
    for i, line in enumerate(lines):
        if is_fence(line):
            in_fence = not in_fence
            continue
        if not in_fence and line.strip() == "## Problema":
            start = i
    return lines[start:] if start is not None else lines


def sections(lines):
    """[(heading, [content lines])] for `## ` headings outside fences, plus the loose lines (Trilha/Fonte)."""
    out, loose, cur, in_fence = [], [], None, False
    for line in lines:
        if is_fence(line):
            in_fence = not in_fence
        elif not in_fence and line.startswith("## "):
            cur = (line[3:].strip(), [])
            out.append(cur)
            continue
        if not in_fence and (line.startswith("Trilha:") or line.startswith("Fonte:")):
            loose.append(line)
            continue
        if cur is not None:
            cur[1].append(line)
    return out, loose


def has_text(content):
    return any(l.strip() for l in content)


def outside_fences(lines):
    in_fence = False
    for line in lines:
        if is_fence(line):
            in_fence = not in_fence
            continue
        if not in_fence:
            yield line


def check(text):
    fails = []
    lines = text.splitlines()
    part = groomed_part(lines)
    secs, loose = sections(part)
    names = [n for n, _ in secs]
    content = {}
    for n, c in secs:
        if n in content and n in ORDER:
            fails.append((n, "heading appears twice in the groomed part"))
        content.setdefault(n, c)

    for n in REQUIRED:
        if n not in content:
            fails.append((n, "missing heading `## " + n + "`"))
        elif not has_text(content[n]):
            fails.append((n, "empty (write the value, or `nenhum`/`nenhuma` where the template allows)"))
    for n in OPTIONAL:
        if n in content and not has_text(content[n]):
            fails.append((n, "empty (omit the heading when the card does not cross contexts)"))

    known = [n for n in names if n in ORDER]
    ranks = [ORDER.index(n) for n in known]
    for i in range(1, len(ranks)):
        if ranks[i] < ranks[i - 1]:
            fails.append((known[i], f"out of order (must come before `{known[i - 1]}`)"))

    crit = content.get("Critérios de aceite")
    if crit is not None:
        items = [l.strip() for l in outside_fences(crit) if l.strip().startswith("- [")]
        if not items and has_text(crit):
            fails.append(("Critérios de aceite", "no `- [ ] <criterion> · prova: <proof>` line"))
        if len(items) > MAX_CRITERIA:
            fails.append(("Critérios de aceite", f"{len(items)} criteria (max {MAX_CRITERIA}): split the card"))
        for k, item in enumerate(items, 1):
            if "prova:" not in item:
                fails.append(("Critérios de aceite", f"criterion {k} has no `prova:`"))
            elif not item.split("prova:", 1)[1].strip():
                fails.append(("Critérios de aceite", f"criterion {k} has an empty `prova:`"))
            claim = item.split("prova:", 1)[0].lower()
            vague = [w for w in VAGUE if w in claim]
            if vague and not any(ch.isdigit() for ch in claim):
                fails.append(("Critérios de aceite",
                              f"criterion {k} is vague ({vague[0]!r} without a number or observable condition)"))

    ver = content.get("Como verificar")
    if ver is not None:
        cmds, in_block, found = [], False, False
        for line in ver:
            s = line.strip()
            if not in_block and (s.startswith("```") or s.startswith("~~~")) and s.lstrip("`~").strip() == "done_when":
                in_block, found = True, True
                continue
            if in_block and is_fence(line):
                in_block = False
                continue
            if in_block and s and not s.startswith("#"):
                cmds.append(s)
        if not found:
            fails.append(("Como verificar", "no fenced block tagged `done_when`"))
        elif not cmds:
            fails.append(("Como verificar", "`done_when` block has no command"))

    for line in outside_fences(part):
        s = line.strip()
        for marker in ("[NEEDS CLARIFICATION", "???"):
            if marker in s:
                fails.append(("marcador", f"`{marker}` in: {s[:80]}"))
        if re.search(r"\bTBD\b", s) or re.search(r"\bTODO\b", s):
            fails.append(("marcador", f"`TBD`/`TODO` in: {s[:80]}"))
        if "a definir" in s.lower():
            fails.append(("marcador", f"`a definir` in: {s[:80]}"))
        if "?" in s.split():
            fails.append(("marcador", f"lone `?` in: {s[:80]}"))

    trilha = [l for l in loose if l.startswith("Trilha:")]
    if not trilha:
        fails.append(("Trilha", "missing line `Trilha: <track> · ~<n> linhas`"))
    else:
        m = TRILHA.match(trilha[-1].strip())
        track = m.group(1).strip("·").strip() if m else ""
        if track not in TRACKS:
            fails.append(("Trilha", f"track {track!r} is not one of {', '.join(TRACKS)}"))
        if not m or not SIZE.search(m.group(2)):
            fails.append(("Trilha", "missing size estimate `~<n> linhas`"))
    return fails


def main(argv):
    path, track = parse_args(argv)
    if track == "trivial":
        print("ready-check: ok (trivial: exempt)")
        return 0
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    except OSError as e:
        usage(f"cannot read {path}: {e.strerror}")
    fails = check(text)
    if fails:
        for field, problem in fails:
            print(f"ready-check: {field}: {problem}")
        print(f"ready-check: {len(fails)} failure(s); fix the card body (reference/card-template.md) and rerun")
        return 1
    print("ready-check: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
