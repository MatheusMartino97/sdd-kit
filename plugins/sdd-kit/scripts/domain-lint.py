#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 sdd-kit contributors
"""sdd-kit domain lint: mechanical checks of <domain_path> (design 14.1).

Usage: domain-lint.py [domain_path] [--level glossary|full] [--mermaid] [--require-terms]
  domain_path      default docs/domain
  --level          full (default): context map + CONTEXT.md + glossaries; glossary: glossaries only
  --mermaid        after the checks, print the context map as a Mermaid flowchart on stdout
                   (level full only; with --level glossary it is a bad argument)
  --require-terms  a domain with no glossary term at all is a violation

Exit 0 = no violation. Exit 1 = at least one violation, a parse error or a bad argument.
One line per violation on stderr: "<file>[:<line>]: <rule>: <message>".

Rules
  map-parse        context-map.yaml exists (level full), parses in the subset below, has
                   version 1 and no top-level key other than version, contexts, relations
  context-name     every context has a unique slug name ([a-z0-9][a-z0-9-]*)
  context-class    every context has classification core | supporting | generic
  context-dir      every directory under contexts/ is a context of the map
  context-doc      every non-external context has contexts/<name>/CONTEXT.md
  context-drift    CONTEXT.md frontmatter strategic_classification.domain, when set, equals the map
  relation-ends    every relation names an upstream and a downstream that are contexts of the map
  relation-pattern every relation has a pattern (string or list) from the pattern vocabulary
  relation-owner   every relation has a non-empty owner (owner of the contract)
  term-status      every glossary term has exactly one status: active | superseded -> <term>
  term-target      a superseded term points to a different term defined in some glossary
  term-duplicate   a term is defined once per glossary file
  no-terms         (--require-terms only) at least one glossary term is defined
  file-read        a file the lint reads is valid UTF-8

context-map.yaml format (the kit's own, MIT):
  version: 1
  contexts:
    - name: billing              # slug, equals the directory under contexts/
      classification: core       # core | supporting | generic
      owner: team-a              # optional
      external: false            # optional; true = system outside the repo, no CONTEXT.md
  relations:
    - upstream: billing
      downstream: shipping
      pattern: [open-host-service, anticorruption-layer]   # or one string
      owner: team-a              # owner of the contract
      contract: InvoiceIssued    # optional

YAML subset accepted (no PyYAML; anything else is a parse error, never a guess):
  block mappings and block sequences by indentation (spaces only); "- key: value" items;
  scalars plain, 'single' or "double" quoted; true/false/null/~ and integers;
  flow sequences of scalars on one line ([a, b], []); empty flow mapping {};
  full-line and trailing comments (" #"); a leading "---" line.
  Rejected: tabs in indentation, anchors (&), aliases (*), tags (!), block scalars (| >),
  non-empty flow mappings, nested flow collections, multiple documents.
  A file whose first non-space character is "{" is read as JSON instead.

Glossary format: plugins/sdd-kit/reference/glossary-format.md. A term starts at a line
"**Term**:"; its status line is "_Status_: active" or "_Status_: superseded → **New term**"
("->" accepted for "→").

Stdlib only, Python 3.8+.
"""
import argparse
import json
import os
import re
import sys

CLASSES = ("core", "supporting", "generic")
PATTERNS = (
    "open-host-service",
    "published-language",
    "anticorruption-layer",
    "conformist",
    "shared-kernel",
    "partnership",
    "customer-supplier",
    "separate-ways",
    "big-ball-of-mud",
)
SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
TOP_KEYS = ("version", "contexts", "relations")


class YamlError(Exception):
    def __init__(self, line, msg):
        super().__init__(msg)
        self.line = line
        self.msg = msg


# ---------------------------------------------------------------- YAML subset

KEY_RE = re.compile(r"""^("(?:[^"\\]|\\.)*"|'(?:[^']|'')*'|[A-Za-z_][\w.\-]*)\s*:(?:\s+(.*))?$""")
INT_RE = re.compile(r"^[-+]?[0-9]+$")


def _strip_comment(raw):
    quote = None
    for i, ch in enumerate(raw):
        if quote:
            if ch == quote:
                quote = None
        elif ch in "'\"":
            # a quote only opens a quoted scalar at a token start
            if i == 0 or raw[i - 1] in " \t:-[,":
                quote = ch
        elif ch == "#" and (i == 0 or raw[i - 1] in " \t"):
            return raw[:i]
    return raw


def _unquote_key(k):
    if k[0] == '"':
        return json.loads(k)
    if k[0] == "'":
        return k[1:-1].replace("''", "'")
    return k


def _scalar(s, line):
    s = s.strip()
    if not s:
        return None
    c = s[0]
    if c in "&*!|>%@`":
        raise YamlError(line, "unsupported YAML feature %r" % c)
    if c == "[":
        if not s.endswith("]"):
            raise YamlError(line, "flow sequence must close on the same line")
        inner = s[1:-1].strip()
        if not inner:
            return []
        if any(x in inner for x in "[]{}"):
            raise YamlError(line, "nested flow collections are not supported")
        return [_scalar(part, line) for part in _split_flow(inner, line)]
    if c == "{":
        if s.replace(" ", "") == "{}":
            return {}
        raise YamlError(line, "flow mappings are not supported; use a block mapping")
    if c == '"':
        if len(s) < 2 or not s.endswith('"'):
            raise YamlError(line, "unterminated double-quoted scalar")
        try:
            return json.loads(s)
        except ValueError:
            raise YamlError(line, "bad escape in double-quoted scalar")
    if c == "'":
        if len(s) < 2 or not s.endswith("'"):
            raise YamlError(line, "unterminated single-quoted scalar")
        return s[1:-1].replace("''", "'")
    if s in ("true", "True"):
        return True
    if s in ("false", "False"):
        return False
    if s in ("null", "Null", "~"):
        return None
    if INT_RE.match(s):
        return int(s)
    return s


def _split_flow(inner, line):
    parts, buf, quote = [], "", None
    for ch in inner:
        if quote:
            buf += ch
            if ch == quote:
                quote = None
        elif ch in "'\"" and not buf.strip():
            quote = ch
            buf += ch
        elif ch == ",":
            parts.append(buf)
            buf = ""
        else:
            buf += ch
    if quote:
        raise YamlError(line, "unterminated quote in flow sequence")
    parts.append(buf)
    if any(not p.strip() for p in parts):
        raise YamlError(line, "empty item in flow sequence")
    return parts


def _lines(text):
    out = []
    started = False
    for n, raw in enumerate(text.splitlines(), 1):
        body = raw.rstrip()
        lead = body[: len(body) - len(body.lstrip())]
        if "\t" in lead:
            raise YamlError(n, "tab in indentation")
        s = _strip_comment(body).rstrip()
        if not s.strip():
            continue
        t = s.strip()
        if t == "---":
            if started:
                raise YamlError(n, "multiple documents are not supported")
            started = True
            continue
        if t == "...":
            raise YamlError(n, "document end marker is not supported")
        started = True
        out.append([n, len(s) - len(s.lstrip()), t])
    return out


def _block(ls, i, indent):
    if ls[i][2] == "-" or ls[i][2].startswith("- "):
        return _seq(ls, i, indent)
    return _map(ls, i, indent)


def _seq(ls, i, indent):
    items = []
    while i < len(ls) and ls[i][1] == indent and (ls[i][2] == "-" or ls[i][2].startswith("- ")):
        n, _, text = ls[i]
        rest = text[1:].lstrip()
        if not rest:
            i += 1
            if i < len(ls) and ls[i][1] > indent:
                val, i = _block(ls, i, ls[i][1])
            else:
                val = None
        elif KEY_RE.match(rest) and not rest.startswith(("[", "{")):
            ls[i] = [n, indent + (len(text) - len(rest)), rest]
            val, i = _map(ls, i, ls[i][1])
        elif rest.startswith("- "):
            raise YamlError(n, "nested sequence on one line is not supported")
        else:
            val = _scalar(rest, n)
            i += 1
        items.append(val)
        if i < len(ls) and ls[i][1] > indent:
            raise YamlError(ls[i][0], "unexpected indentation")
    return items, i


def _map(ls, i, indent):
    d = {}
    while i < len(ls) and ls[i][1] == indent:
        n, _, text = ls[i]
        if text == "-" or text.startswith("- "):
            break
        m = KEY_RE.match(text)
        if not m:
            raise YamlError(n, "expected 'key: value'")
        key = _unquote_key(m.group(1))
        if key in d:
            raise YamlError(n, "duplicate key %r" % key)
        rest = m.group(2)
        i += 1
        if rest is not None and rest.strip():
            d[key] = _scalar(rest, n)
        elif i < len(ls) and ls[i][1] > indent:
            d[key], i = _block(ls, i, ls[i][1])
        elif i < len(ls) and ls[i][1] == indent and (ls[i][2] == "-" or ls[i][2].startswith("- ")):
            d[key], i = _seq(ls, i, indent)
        else:
            d[key] = None
    if i < len(ls) and ls[i][1] > indent:
        raise YamlError(ls[i][0], "unexpected indentation")
    return d, i


def parse_yaml_subset(text):
    if text.lstrip().startswith("{"):
        try:
            return json.loads(text)
        except ValueError as e:
            raise YamlError(getattr(e, "lineno", 0), "invalid JSON: %s" % e)
    ls = _lines(text)
    if not ls:
        return None
    if ls[0][1] != 0:
        raise YamlError(ls[0][0], "top level must not be indented")
    val, i = _block(ls, 0, 0)
    if i != len(ls):
        raise YamlError(ls[i][0], "unexpected content")
    return val


# ---------------------------------------------------------------- checks


def read_text(path, rep):
    """Return the file text, or None after a file-read violation when it is not UTF-8."""
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except UnicodeDecodeError as e:
        rep.add(path, 0, "file-read", "not valid UTF-8 (%s)" % e.reason)
        return None


class Report:
    def __init__(self, root):
        self.root = root
        self.items = []

    def add(self, path, line, rule, msg):
        rel = os.path.relpath(path, self.root) if path else "."
        loc = "%s:%d" % (rel, line) if line else rel
        self.items.append("%s: %s: %s" % (loc, rule, msg))


def frontmatter_domain(text):
    """Return (strategic_classification.domain, line) from a CONTEXT.md frontmatter, or (None, 0)."""
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return None, 0
    in_sc, sc_indent = False, 0
    for n, raw in enumerate(lines[1:], 2):
        if raw.strip() == "---":
            break
        s = _strip_comment(raw).rstrip()
        if not s.strip():
            continue
        ind = len(s) - len(s.lstrip())
        t = s.strip()
        if t.startswith("strategic_classification:"):
            in_sc, sc_indent = True, ind
            continue
        if in_sc:
            if ind <= sc_indent:
                in_sc = False
                continue
            m = re.match(r"^domain:\s*(.*)$", t)
            if m:
                v = _scalar(m.group(1), n) if m.group(1).strip() else None
                return v, n
    return None, 0


def check_map(root, rep):
    path = os.path.join(root, "context-map.yaml")
    if not os.path.isfile(path):
        rep.add(path, 0, "map-parse", "context-map.yaml missing")
        return None
    text = read_text(path, rep)
    if text is None:
        return None
    try:
        data = parse_yaml_subset(text)
    except YamlError as e:
        rep.add(path, e.line, "map-parse", e.msg)
        return None
    if data is None:
        data = {}
    if not isinstance(data, dict):
        rep.add(path, 0, "map-parse", "top level must be a mapping")
        return None
    for k in data:
        if k not in TOP_KEYS:
            rep.add(path, 0, "map-parse", "unknown top-level key %r (allowed: %s)" % (k, ", ".join(TOP_KEYS)))
    version = data.get("version")
    if type(version) is not int or version != 1:
        rep.add(path, 0, "map-parse", "version must be 1, found %r" % (version,))
    contexts = data.get("contexts") or []
    relations = data.get("relations") or []
    if not isinstance(contexts, list) or not isinstance(relations, list):
        rep.add(path, 0, "map-parse", "'contexts' and 'relations' must be lists")
        return None

    names = {}
    for idx, c in enumerate(contexts):
        where = "contexts[%d]" % idx
        if not isinstance(c, dict):
            rep.add(path, 0, "context-name", "%s is not a mapping" % where)
            continue
        name = c.get("name")
        if not isinstance(name, str) or not SLUG_RE.match(name):
            rep.add(path, 0, "context-name", "%s: name %r is not a slug" % (where, name))
            continue
        if name in names:
            rep.add(path, 0, "context-name", "context %r listed twice" % name)
            continue
        names[name] = c
        cls = c.get("classification")
        if not isinstance(cls, str) or cls not in CLASSES:
            rep.add(path, 0, "context-class",
                    "context %r: classification %r is not one of %s" % (name, cls, "|".join(CLASSES)))
        ext = c.get("external")
        if ext is not None and not isinstance(ext, bool):
            rep.add(path, 0, "map-parse", "context %r: external %r is not true or false" % (name, ext))
        if ext is True:
            continue
        doc = os.path.join(root, "contexts", name, "CONTEXT.md")
        if not os.path.isfile(doc):
            rep.add(doc, 0, "context-doc", "context %r has no CONTEXT.md" % name)
            continue
        text = read_text(doc, rep)
        if text is None:
            continue
        try:
            fm, line = frontmatter_domain(text)
        except YamlError as e:
            rep.add(doc, e.line, "context-drift", e.msg)
            continue
        if fm is not None and (not isinstance(fm, str) or fm != cls):
            rep.add(doc, line, "context-drift",
                    "strategic_classification.domain %r differs from the map (%r)" % (fm, cls))

    cdir = os.path.join(root, "contexts")
    if os.path.isdir(cdir):
        for d in sorted(os.listdir(cdir)):
            if os.path.isdir(os.path.join(cdir, d)) and d not in names:
                rep.add(os.path.join(cdir, d), 0, "context-dir",
                        "directory %r is not a context of context-map.yaml (unclassified)" % d)

    for idx, r in enumerate(relations):
        where = "relations[%d]" % idx
        if not isinstance(r, dict):
            rep.add(path, 0, "relation-ends", "%s is not a mapping" % where)
            continue
        up, down = r.get("upstream"), r.get("downstream")
        label = "%s (%r -> %r)" % (where, up, down)
        for side, v in (("upstream", up), ("downstream", down)):
            if not isinstance(v, str):
                rep.add(path, 0, "relation-ends", "%s: %s %r is not a single context name" % (label, side, v))
            elif v not in names:
                rep.add(path, 0, "relation-ends", "%s: %s %r is not a context of the map" % (label, side, v))
        pat = r.get("pattern")
        pats = pat if isinstance(pat, list) else ([pat] if pat else [])
        if not pats:
            rep.add(path, 0, "relation-pattern", "%s: no pattern" % label)
        for p in pats:
            if not isinstance(p, str) or p not in PATTERNS:
                rep.add(path, 0, "relation-pattern",
                        "%s: pattern %r is not one of %s" % (label, p, "|".join(PATTERNS)))
        owner = r.get("owner")
        if not isinstance(owner, str) or not owner.strip():
            rep.add(path, 0, "relation-owner", "%s: no owner of the contract" % label)
    good = [r for r in relations if isinstance(r, dict)
            and isinstance(r.get("upstream"), str) and r.get("upstream") in names
            and isinstance(r.get("downstream"), str) and r.get("downstream") in names]
    return {"contexts": names, "relations": good, "relation_count": len(relations)}


TERM_RE = re.compile(r"^\*\*([^*]+)\*\*:(.*)$")
STATUS_RE = re.compile(r"^_Status_:\s*(.*?)\s*$")
SUPERSEDED_RE = re.compile(r"^superseded\s*(?:→|->)\s*\**\s*([^*]+?)\s*\**\s*$")


def check_glossaries(root, rep):
    files = []
    cdir = os.path.join(root, "contexts")
    if os.path.isdir(cdir):
        for d in sorted(os.listdir(cdir)):
            g = os.path.join(cdir, d, "glossary.md")
            if os.path.isfile(g):
                files.append(g)
    defined = set()
    targets = []
    count = 0
    for g in files:
        text = read_text(g, rep)
        if text is None:
            continue
        lines = text.splitlines()
        seen = {}
        cur = None  # [term, line, statuses]
        terms = []
        in_fence = False
        for n, raw in enumerate(lines, 1):
            t = raw.strip()
            if t.startswith("```"):
                in_fence = not in_fence
                continue
            if in_fence:
                continue
            m = TERM_RE.match(t)
            if m:
                cur = [m.group(1).strip(), n, []]
                terms.append(cur)
                continue
            if t.startswith("#"):
                cur = None
                continue
            s = STATUS_RE.match(t)
            if s and cur is not None:
                cur[2].append((n, s.group(1)))
        for term, line, statuses in terms:
            count += 1
            key = term.lower()
            if key in seen:
                rep.add(g, line, "term-duplicate", "term %r already defined at line %d" % (term, seen[key]))
            else:
                seen[key] = line
            defined.add(key)
            if len(statuses) != 1:
                rep.add(g, line, "term-status",
                        "term %r has %d status lines (needs exactly one)" % (term, len(statuses)))
                continue
            sline, value = statuses[0]
            if value == "active":
                continue
            sm = SUPERSEDED_RE.match(value)
            if sm:
                targets.append((g, sline, term, sm.group(1).strip()))
            elif value.startswith("superseded"):
                rep.add(g, sline, "term-status", "term %r is superseded without '→ <term>'" % term)
            else:
                rep.add(g, sline, "term-status", "term %r: status %r is not active | superseded" % (term, value))
    for g, sline, term, target in targets:
        if target.lower() == term.lower():
            rep.add(g, sline, "term-target", "term %r is superseded by itself" % term)
        elif target.lower() not in defined:
            rep.add(g, sline, "term-target", "term %r is superseded by %r, which no glossary defines" % (term, target))
    return count


def mermaid(model):
    out = ["flowchart LR"]
    for name, c in model["contexts"].items():
        out.append('  %s["%s (%s)"]' % (name.replace("-", "_"), name, c.get("classification")))
    for r in model["relations"]:
        pat = r.get("pattern")
        pats = pat if isinstance(pat, list) else [pat]
        up, down = str(r.get("upstream")), str(r.get("downstream"))
        out.append('  %s -->|"%s"| %s' % (up.replace("-", "_"), ", ".join(str(p) for p in pats),
                                           down.replace("-", "_")))
    return "\n".join(out)


class Parser(argparse.ArgumentParser):
    def error(self, message):
        self.print_usage(sys.stderr)
        sys.stderr.write("domain-lint: %s\n" % message)
        sys.exit(1)


def main(argv=None):
    ap = Parser(prog="domain-lint.py", description="sdd-kit domain lint (design 14.1)")
    ap.add_argument("domain_path", nargs="?", default="docs/domain")
    ap.add_argument("--level", choices=("glossary", "full"), default="full")
    ap.add_argument("--mermaid", action="store_true")
    ap.add_argument("--require-terms", action="store_true")
    a = ap.parse_args(argv)
    if a.mermaid and a.level != "full":
        ap.error("--mermaid needs --level full (the glossary level reads no context map)")
    root = os.path.abspath(a.domain_path)
    if not os.path.isdir(root):
        sys.stderr.write("domain-lint: %s: directory not found\n" % a.domain_path)
        return 1
    rep = Report(root)
    model = check_map(root, rep) if a.level == "full" else None
    terms = check_glossaries(root, rep)
    if a.require_terms and terms == 0:
        rep.add(root, 0, "no-terms", "no glossary term defined (contexts/<name>/glossary.md)")
    for line in rep.items:
        sys.stderr.write(line + "\n")
    if a.mermaid and model is not None:
        print(mermaid(model))
    if rep.items:
        sys.stderr.write("domain-lint: %d violation(s)\n" % len(rep.items))
        return 1
    summary = "domain-lint: ok (level %s, %d term(s)" % (a.level, terms)
    if model is not None:
        summary += ", %d context(s), %d relation(s)" % (len(model["contexts"]), model["relation_count"])
    sys.stderr.write(summary + ")\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
