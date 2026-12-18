#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Check a standing merge authorization (reference/tracks.md, Merge authorization).

  merge-auth.py check --repo-key <host>/<owner>/<repo> --target <branch> [--production-branch <branch>]
                      [--unattended] [--config <user config file>]

Exit 0 and print the matching entry as JSON only when ALL hold:
  - the repo key has a host and an owner/repo path (no `local/...` key: a repo without a host remote
    gets no authorization), and the user config has an entry whose `repo` equals it exactly and whose
    `target` equals --target exactly;
  - --target is not the production branch (--production-branch, from the project's
    `merge.production_branch`) and not `main`/`master` when no production branch is configured
    and the target is the default branch named so (pass --production-branch none to waive);
  - with --unattended: the user config has `autonomy: unattended`.
Exit 1 with the reason on stderr otherwise; exit 2 on a usage or config error.
User config: --config, else $SDD_KIT_CONFIG, else ${XDG_CONFIG_HOME:-~/.config}/sdd-kit/config.yml.
Only the user config is read: a project file never grants a merge. Stdlib only (a YAML subset parser
for the user-config shape: top-level scalars and a list of flat maps, block or flow style).
"""
import json, os, re, sys

KEY_RE = re.compile(r"^[a-z0-9.-]+(/[a-z0-9._-]+){2,}$")


def scalar(v):
    v = v.strip()
    if len(v) >= 2 and v[0] == v[-1] and v[0] in "'\"":
        inner = v[1:-1]
        return inner.replace("''", "'") if v[0] == "'" else bytes(inner, "utf-8").decode("unicode_escape")
    v = re.sub(r"\s+#.*$", "", v)
    return v


def split_flow(s):
    parts, depth, cur, q = [], 0, "", None
    for ch in s:
        if q:
            cur += ch
            if ch == q:
                q = None
            continue
        if ch in "'\"":
            q = ch
        elif ch in "[{":
            depth += 1
        elif ch in "]}":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(cur)
            cur = ""
            continue
        cur += ch
    if cur.strip():
        parts.append(cur)
    return parts


def flow_map(s):
    s = s.strip()
    if not (s.startswith("{") and s.endswith("}")):
        raise ValueError("expected a {k: v} map: " + s)
    out = {}
    for part in split_flow(s[1:-1]):
        k, sep, v = part.partition(":")
        if not sep:
            raise ValueError("map entry without ':' : " + part)
        out[scalar(k)] = scalar(v)
    return out


def parse_user_config(text):
    top, auths, cur, in_list = {}, None, None, False
    for raw in text.splitlines():
        line = raw.rstrip()
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        indent = len(line) - len(line.lstrip())
        s = line.strip()
        if indent == 0:
            in_list = False
            k, sep, v = s.partition(":")
            if not sep:
                raise ValueError("top-level line without ':' : " + s)
            k, v = k.strip(), v.strip()
            if k == "merge_authorizations":
                auths = []
                if v and v not in ("[]",):
                    if not (v.startswith("[") and v.endswith("]")):
                        raise ValueError("merge_authorizations must be a list")
                    auths = [flow_map(p) for p in split_flow(v[1:-1])]
                else:
                    in_list = True
            else:
                top[k] = scalar(v) if v else None
            continue
        if not in_list:
            continue
        if s.startswith("- "):
            item = s[2:].strip()
            if item.startswith("{"):
                auths.append(flow_map(item))
                cur = None
                continue
            cur = {}
            auths.append(cur)
            s = item
        elif s == "-":
            cur = {}
            auths.append(cur)
            continue
        if cur is None:
            raise ValueError("unexpected line in merge_authorizations: " + s)
        k, sep, v = s.partition(":")
        if not sep:
            raise ValueError("entry line without ':' : " + s)
        cur[k.strip()] = scalar(v)
    top["merge_authorizations"] = auths or []
    return top


def config_path(arg):
    if arg:
        return arg
    if os.environ.get("SDD_KIT_CONFIG"):
        return os.environ["SDD_KIT_CONFIG"]
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "sdd-kit", "config.yml")


def fail(msg, code=1):
    print("merge-auth: " + msg, file=sys.stderr)
    sys.exit(code)


def main(argv):
    if not argv or argv[0] != "check":
        fail("usage: merge-auth.py check --repo-key K --target T [--production-branch P] [--unattended] "
             "[--config F]", 2)
    opts, flags, i = {}, set(), 1
    while i < len(argv):
        a = argv[i]
        if a == "--unattended":
            flags.add(a)
            i += 1
            continue
        if a not in ("--repo-key", "--target", "--production-branch", "--config") or i + 1 >= len(argv):
            fail(f"unknown or incomplete option {a!r}", 2)
        opts[a] = argv[i + 1]
        i += 2
    key, target = opts.get("--repo-key", ""), opts.get("--target", "")
    prod = opts.get("--production-branch", "")
    if not key or not KEY_RE.match(key) or key.startswith("local/"):
        fail(f"repo key {key!r} has no host remote: no merge authorization is possible for this repo")
    if not target:
        fail("--target is required", 2)
    if prod and prod != "none" and target == prod:
        fail(f"target {target!r} is the production branch: never authorized")
    if not prod and target in ("main", "master", "production", "prod", "release"):
        fail(f"target {target!r} may be the production branch and merge.production_branch is not set: set it "
             "(or `none` when no branch deploys to production) in the project config")
    path = config_path(opts.get("--config"))
    try:
        with open(path, encoding="utf-8") as f:
            cfg = parse_user_config(f.read())
    except FileNotFoundError:
        fail(f"no user config at {path}: no merge authorization")
    except (OSError, ValueError, UnicodeDecodeError) as e:
        fail(f"cannot read the user config {path}: {e}", 2)
    if "--unattended" in flags and cfg.get("autonomy") != "unattended":
        fail(f"user config {path} does not set autonomy: unattended")
    for e in cfg["merge_authorizations"]:
        if isinstance(e, dict) and e.get("repo") == key and e.get("target") == target:
            if not e.get("words") or not re.match(r"^\d{4}-\d{2}-\d{2}$", str(e.get("granted") or "")):
                fail(f"the entry for {key} -> {target} lacks `granted` or `words`")
            print(json.dumps({k: e.get(k) for k in ("repo", "target", "granted", "words")}, ensure_ascii=False))
            return
    fail(f"no merge_authorizations entry for repo {key} and target {target} in {path}")


if __name__ == "__main__":
    main(sys.argv[1:])
