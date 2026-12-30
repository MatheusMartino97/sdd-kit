#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Check the retro of a merged PR and list the lessons already written (sdd-kit:retro, `pr <n>` mode).

  pr-retro.py check <file> --track <track> [--dir <lessons dir>]
        The five sections exist; each item of `## O que o kit dificultou ou deixou passar` is
        `- [<key>] <text> · causa raiz: <...> · evidência: <...>[ · repetida: <file>]` (or `- nada`); each
        proposal is `- [<key>] <change> · resposta: pendente|sim|não` (or `- nenhuma`); non-empty lines fit the
        track (trivial 15, fix and incident 40, others 80); a key another retro already has carries
        `repetida:`, naming a file of the lessons dir. Prints `ok` (exit 0) or one line per problem (exit 1).
  pr-retro.py lessons [--dir <lessons dir>]
        One line per lesson: `<key or -> · <title> · <file>`, from the dir and its pr/ folder.

Default dir: ~/.local/share/sdd-kit/kit-lessons, outside any repository. Exit 2: unreadable file or unknown
track; 64: usage. Stdlib only.
"""
import argparse, os, re, sys

LIMITS = {"trivial": 15, "fix": 40, "incident": 40, "standard": 80, "architecture": 80, "investigation": 80}
TROUBLE, PROPOSALS = "## O que o kit dificultou ou deixou passar", "## Propostas para o kit"
SECTIONS = ("## O que acertamos", "## O que o kit facilitou", TROUBLE, PROPOSALS, "## O que não deu para medir")
NONE = {"- nada", "- nenhum", "- nenhuma"}
ITEM = re.compile(r"- \[([a-z0-9][a-z0-9-]*)\] (.+)$")
OLD_LESSON = re.compile(r"#{2,3} \d+\. (.+)$")
DEFAULT_DIR = os.path.join(os.path.expanduser("~"), ".local", "share", "sdd-kit", "kit-lessons")


def die(msg, code=2):
    print("pr-retro: " + msg, file=sys.stderr)
    sys.exit(code)


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return [ln.strip() for ln in f if ln.strip()]
    except (OSError, UnicodeDecodeError) as e:
        die(f"cannot read {path}: {e}")


def section(lines, title):
    out, on = [], False
    for ln in lines:
        if ln.startswith("## "):
            on = ln == title
        elif on:
            out.append(ln)
    return out


def item(line):
    """(key, title, {field: value}) of an item line, or None."""
    m = ITEM.match(line)
    if not m:
        return None
    title, *rest = m.group(2).split(" · ")
    return m.group(1), title.strip(), {k.strip(): v.strip() for k, _, v in (r.partition(":") for r in rest)}


def files(folder):
    """Lesson files, relative to the lessons dir."""
    out = []
    for sub in ("", "pr"):
        d = os.path.join(folder, sub)
        out += [os.path.join(sub, n) for n in sorted(os.listdir(d)) if n.endswith(".md")] if os.path.isdir(d) else []
    return out


def lessons(folder, name):
    """[(key or None, title, file named by `repetida:` or None)] of one file."""
    lines = read(os.path.join(folder, name))
    if name.startswith("pr" + os.sep):
        found = [item(ln) for ln in section(lines, TROUBLE)]
        return [(i[0], i[1], i[2].get("repetida")) for i in found if i]
    return [(None, m.group(1).strip(), None) for m in map(OLD_LESSON.match, lines) if m]


def cmd_check(o):
    limit = LIMITS.get(o.track)
    if not limit:
        die(f"unknown track {o.track!r}")
    lines, bad = read(o.file), []
    bad += [f"missing section `{s}`" for s in SECTIONS if s not in lines]
    bad += [f"empty section `{s}`: write `- nada`" for s in SECTIONS if s in lines and not section(lines, s)]
    if len(lines) > limit:
        bad.append(f"{len(lines)} lines, the limit of {o.track} is {limit}")
    known = files(o.dir)
    others = [n for n in known if os.path.realpath(os.path.join(o.dir, n)) != os.path.realpath(o.file)]
    seen = [(key, n, mark) for n in others for key, _, mark in lessons(o.dir, n) if key]
    me = os.path.relpath(os.path.realpath(o.file), os.path.realpath(o.dir))
    first = {key: n for key, n, mark in seen if mark is not None and (key, me) not in {(k, m) for k, _, m in seen}}
    first.update({key: n for key, n, mark in seen if mark is None})
    for ln in section(lines, TROUBLE):
        if ln in NONE:
            continue
        found = item(ln)
        if not found:
            bad.append(f"item without a [chave] (a-z, 0-9 and hyphens, sem acento): {ln}")
            continue
        key, _, fields = found
        bad += [f"[{key}] without {f}" for f in ("causa raiz", "evidência") if not fields.get(f)]
        if "repetida" in fields:
            if fields["repetida"] not in others:
                bad.append(f"[{key}] repetida points to {fields['repetida'] or 'nothing'}, which is not another retro in {o.dir}")
        elif key in first:
            bad.append(f"[{key}] is already in {first[key]}: add ` · repetida: {first[key]}`")
    for ln in section(lines, PROPOSALS):
        found = item(ln)
        if ln not in NONE and not (found and found[2].get("resposta") in ("pendente", "sim", "não")):
            bad.append(f"proposal must be `- [<chave sem acento>] <mudança> · resposta: pendente|sim|não`: {ln}")
    print("\n".join("pr-retro: " + b for b in bad) or "ok")
    sys.exit(1 if bad else 0)


def cmd_lessons(o):
    for n in files(o.dir):
        found = lessons(o.dir, n)
        if not found and not (n.startswith("pr" + os.sep) and set(section(read(os.path.join(o.dir, n)), TROUBLE)) & NONE):
            print(f"pr-retro: no lesson recognized in {n}", file=sys.stderr)
        for key, title, _ in found:
            print(f"{key or '-'} · {title} · {n}")


class Parser(argparse.ArgumentParser):
    def error(self, message):
        die(message, 64)


def main():
    p = Parser(prog="pr-retro.py", allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", required=True, parser_class=Parser)
    c = sub.add_parser("check", allow_abbrev=False)
    c.add_argument("file")
    c.add_argument("--track", required=True)
    for s in (c, sub.add_parser("lessons", allow_abbrev=False)):
        s.add_argument("--dir", default=DEFAULT_DIR)
    o = p.parse_args()
    {"check": cmd_check, "lessons": cmd_lessons}[o.cmd](o)


if __name__ == "__main__":
    main()
