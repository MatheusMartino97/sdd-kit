#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Check that every deviation and every promised card of a PR is written where the reviewer will look.

  record-check.py items --card <file> [--plan <file>] [--pr-body <file>]
        JSON [{id, item, fonte: card|plano|pr}]: each line that starts with `Assumido:` or `Cortado:` (list
        marker or not) and each line that promises a card. Code blocks and titles never count; a table row
        counts only when it promises a card; the section `table` writes is skipped. The same text is one item.
  record-check.py check <answers.json> --card <file> [--plan <file>] [--pr-body <file>] --repo <dir>
                        [--fonte <url>=<file>]...
        answers = [{id, item, tipo: desvio|card|nenhum, link, trecho, motivo}], id null for a deviation that is
        not in `items`. nenhum needs a motivo; desvio and card need a link and a trecho (12+ characters) found
        there. A link is a path, path:line, path#L<n> or a blob url of this repo, read at HEAD, or any other url
        whose text was saved by the adapter and given with --fonte. An item keeps the text `items` gave it. One line per problem, exit 1; ok: exit 0.
  record-check.py table <answers.json>
        the `## Decisões registradas` section of the PR body.

Exit 2: unreadable input; 64: usage. No network. Stdlib only.
"""
import argparse, importlib.util, json, os, posixpath, re, subprocess, sys
from urllib.parse import unquote

sys.dont_write_bytecode = True  # the plugin folder is not ours to write in
SCRIPTS = os.path.dirname(os.path.realpath(__file__))
SECTION = "## Decisões registradas"
NOTED = re.compile(r"[*_]*(Assumido|Cortado)[*_]*:", re.I)
FENCE = re.compile(r"\s*(`{3,}|~{3,})(.*)$")
TITLE = re.compile(r"#{1,6}(\s|$)")
PROMISE = re.compile(r"\bcard (próprio|novo|separado)\b|\b(novo|vira|abrir|new) card\b|\bfollow-up\b", re.I)
LIST_MARK = re.compile(r"^(?:[-*+]|\d+[.)])\s+(?:\[[ xX]\]\s+)?")
URL = re.compile(r"\w+://")
MIN_QUOTE = 12


def load_script(name):
    spec = importlib.util.spec_from_file_location("sddkit_" + name.replace("-", "_"), os.path.join(SCRIPTS, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


events = load_script("events")


def die(msg, code=2):
    print("record-check: " + msg, file=sys.stderr)
    sys.exit(code)


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except (OSError, UnicodeDecodeError) as e:
        die(f"cannot read {path}: {e}")


def read_answers(path):
    try:
        data = json.loads(read(path))
    except ValueError as e:
        die(f"{path} is not JSON: {e}")
    if not isinstance(data, list) or not all(isinstance(x, dict) for x in data):
        die(f"{path} must be a list of objects")
    if not all(x.get("id") is None or isinstance(x["id"], str) for x in data):
        die(f"{path}: id must be a text or null")
    return data


def items(o):
    out = {}
    for source, path in (("card", o.card), ("plano", o.plan), ("pr", o.pr_body)):
        fence, generated = "", False
        for line in read(path).splitlines() if path else []:
            mark = FENCE.match(line)
            if fence:  # closed only by the same character, at least as long, alone on the line
                if mark and mark.group(1).startswith(fence) and not mark.group(2).strip():
                    fence = ""
                continue
            if mark:
                fence = mark.group(1)
                continue
            if TITLE.match(line):
                generated = source == "pr" and line.strip() == SECTION
                continue
            text = LIST_MARK.sub("", line.strip())
            if generated or not (PROMISE.search(text) or NOTED.match(text)):
                continue
            key = events.plan_hash(text)
            out.setdefault(key, {"id": key, "item": text, "fonte": source})
    return list(out.values())


def git(repo, *args):
    r = subprocess.run(["git", "-C", repo, *args], capture_output=True, text=True, errors="replace")
    return r.stdout if r.returncode == 0 else None


def origin(repo):
    """host/owner/name of the origin remote, lower case, or None."""
    m = re.match(r"(?:\w+://)?(?:[^@/]+@)?([^/:]+)(?::\d+/|[:/])(.+?)(?:\.git)?/?\s*$", git(repo, "remote", "get-url", "origin") or "")
    return f"{m.group(1)}/{m.group(2)}".lower() if m else None


def own_blob(link, repo):
    """The match (repo, ref and path, line) when the link is a file page of this repo, or None."""
    m = re.match(r"https?://([^/]+/[^/]+/[^/]+)/(?:-/)?blob/([^?#]+)(?:\?[^#]*)?(?:#L(\d+).*)?$", link)
    return m if m and m.group(1).lower() == origin(repo) else None


def at_head(repo, path):
    """Text of a file at HEAD, through symlinks that stay in the repo, or None."""
    r = subprocess.run(["git", "-C", repo, "cat-file", "--batch-check", "--follow-symlinks"],
                       input=f"HEAD:{path}\n", capture_output=True, text=True)
    m = re.match(r"([0-9a-f]{40,64}) blob ", r.stdout)
    return git(repo, "cat-file", "blob", m.group(1)) if m else None


def linked_text(link, repo, sources):
    """(text, None) of what the link points to, or (None, problem)."""
    if link in sources:
        return read(sources[link]), None
    if URL.match(link):
        m = own_blob(link, repo)
        if not m:
            return None, f"no text for {link}: read it with the adapter and pass --fonte"
        parts, line = unquote(m.group(2)).split("/"), m.group(3)
        # the ref is one segment, or a branch this clone knows whose name holds slashes
        paths = ["/".join(parts[i:]) for i in range(1, len(parts)) if i == 1 or any(
            git(repo, "rev-parse", "-q", "--verify", f"{where}/{'/'.join(parts[:i])}") for where in ("refs/heads", "refs/remotes/origin"))]
    else:
        m = re.match(r"(.+?)(?::(\d+)(?:-\d+)?|#L(\d+)(?:-L?\d+)?)?$", link)
        paths, line = [m.group(1)], m.group(2) or m.group(3)
    for p in paths:
        clean = posixpath.normpath(p)
        if clean.startswith(("/", "..")):
            return None, f"{link} is outside the repository"
        text = at_head(repo, clean)
        if text is not None:
            if line and not 1 <= int(line) <= len(text.splitlines()):
                return None, f"{link}: the file has no line {line}"
            return text, None
    return None, f"{link} is not a file at HEAD"


def squash(s):
    return " ".join(s.split())


def problem(a, known, repo, sources):
    kind = a.get("tipo")
    text = lambda k: a[k].strip() if isinstance(a.get(k), str) else ""
    if not text("item"):
        return "the answer has no item text"
    if a.get("id") is not None and a["id"] not in known:
        return f"id {a['id']} is not in `items`: list them again, or use null for an extra answer"
    if a.get("id") is not None and text("item") != known[a["id"]]:
        return f"the item is `{known[a['id']]}`: keep its text"
    if kind == "nenhum":
        return None if text("motivo") else "nenhum needs a motivo"
    if kind not in ("desvio", "card"):
        return "tipo must be desvio, card or nenhum"
    if not text("link"):
        return f"{kind} without a link"
    quote = squash(text("trecho"))
    if len(quote) < MIN_QUOTE:
        return f"{kind} needs a trecho of {MIN_QUOTE} characters or more"
    if kind == "card" and squash(text("item")) in quote:
        return "the trecho is the promise itself: quote the card it became"
    found, why = linked_text(text("link"), repo, sources)
    if why:
        return why
    return None if quote in squash(found) else f"the trecho is not in {text('link')}"


def cmd_check(o):
    sources = {}
    for f in o.fonte:
        url, sep, path = f.rpartition("=")
        if not sep:
            die("--fonte <url>=<file>", 64)
        if not URL.match(url) or own_blob(url, o.repo):
            die(f"--fonte is not for a file of this repo, which is read at HEAD: {url}", 64)
        sources[url] = path
    if git(o.repo, "rev-parse", "HEAD") is None:
        die(f"{o.repo} is not a git repository with a commit")
    answers, bad = read_answers(o.answers), []
    given = {a.get("id") for a in answers}
    known = {x["id"]: x["item"] for x in items(o)}
    for x in items(o):
        if x["id"] not in given:
            bad.append(f"{x['item']}: no answer ({x['id']}, {x['fonte']})")
    for a in answers:
        why = problem(a, known, o.repo, sources)
        if why:
            bad.append(f"{a.get('item') or a.get('id')}: {why}")
    for b in bad:
        print("record-check: " + b)
    if bad:
        sys.exit(1)
    print("record-check: ok")


def cmd_table(o):
    cell = lambda v: squash(str(v or "")).replace("|", "\\|")
    rows = [a for a in read_answers(o.answers) if a.get("tipo") in ("desvio", "card")]
    print(SECTION)
    if not rows:
        print("Nenhum desvio nem card prometido.")
        return
    print("| Tipo | O que | Onde está |\n|---|---|---|")
    for a in rows:
        print(f"| {a['tipo']} | {cell(a.get('item'))} | {cell(a.get('link'))}: \"{cell(a.get('trecho'))}\" |")


class Parser(argparse.ArgumentParser):
    def error(self, message):
        die(message, 64)


def main():
    p = Parser(prog="record-check.py", allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", required=True, parser_class=Parser)
    for name in ("items", "check"):
        s = sub.add_parser(name, allow_abbrev=False)
        if name == "check":
            s.add_argument("answers")
            s.add_argument("--repo", required=True)
            s.add_argument("--fonte", action="append", default=[])
        s.add_argument("--card", required=True)
        s.add_argument("--plan")
        s.add_argument("--pr-body")
    sub.add_parser("table", allow_abbrev=False).add_argument("answers")
    o = p.parse_args()
    if o.cmd == "items":
        print(json.dumps(items(o), ensure_ascii=False))
    else:
        {"check": cmd_check, "table": cmd_table}[o.cmd](o)


if __name__ == "__main__":
    main()
