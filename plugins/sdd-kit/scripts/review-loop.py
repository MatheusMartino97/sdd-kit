#!/usr/bin/env python3
"""Stop rule of every autonomous review loop of the kit, over an append-only history of rounds.

Usage:
  review-loop.py decide <history.jsonl> --cap <n> --limpas <1|2> [--estagnacao <n>]
  review-loop.py check-line '<json line>'      validate one history line (run-state.sh loop-add calls check_line())

History: one JSON object per line, keys rodada (int, from 1, no gaps), origem (revisor|roteamento), revisor,
revisor_status (ran|not_run), id (stable key or null), severidade (blocker|major|minor), estado
(aberto|corrigido|resolvido), sobre_correcao (bool). A line with id null (a reviewer that found nothing or did
not run) has severidade, estado and sobre_correcao null; null is valid only there.

decide prints one word and exits 0, by the first rule that holds:
  convergiu  the last --limpas rounds are clean and consecutive
  churn      the last round has a new blocker or major finding whose routing line has sobre_correcao true
  estagnou   only with --estagnacao <n>: none of the last <n> rounds beat the lowest count of serious findings (blocker
             or major, discounting resolved ids as below) of the rounds before them, and the last count is > 0
  teto       the highest rodada minus 1 is >= --cap
  continua   otherwise; also for an empty history or a path that does not exist yet
Round r is clean when every expected reviewer (the revisor names of round 1 plus those of round r) has a `ran`
line in r and none has a `not_run` line in r, and no `origem: revisor` line of r is blocker or major, discounting
ids with a `resolvido` line in a round before r or a `resolvido` routing line in r itself (refuted by V).
Exit 2: invalid input (one `review-loop: <problem>` line on stderr). Stdlib only.
"""
import json
import os
import sys

KEYS = ("rodada", "origem", "revisor", "revisor_status", "id", "severidade", "estado", "sobre_correcao")
ORIGENS = ("revisor", "roteamento")
STATUS = ("ran", "not_run")
SEVERIDADES = ("blocker", "major", "minor")
ESTADOS = ("aberto", "corrigido", "resolvido")
SERIOUS = ("blocker", "major")


class Bad(Exception):
    pass


def check_line(text, where="line"):
    def no_dup(pairs):
        keys = [k for k, _ in pairs]
        dup = sorted({k for k in keys if keys.count(k) > 1})
        if dup:
            raise Bad(f"{where}: duplicate key(s) {', '.join(dup)}")
        return dict(pairs)
    try:
        o = json.loads(text, object_pairs_hook=no_dup)
    except (ValueError, RecursionError):
        raise Bad(f"{where}: not JSON")
    if not isinstance(o, dict):
        raise Bad(f"{where}: not a JSON object")
    missing = [k for k in KEYS if k not in o]
    if missing:
        raise Bad(f"{where}: missing key(s) {', '.join(missing)}")
    extra = [k for k in o if k not in KEYS]
    if extra:
        raise Bad(f"{where}: unknown key(s) {', '.join(extra)}")
    r = o["rodada"]
    if not isinstance(r, int) or isinstance(r, bool) or r < 1:
        raise Bad(f"{where}: rodada must be an integer >= 1")
    if o["origem"] not in ORIGENS:
        raise Bad(f"{where}: origem must be one of {'|'.join(ORIGENS)}")
    if not isinstance(o["revisor"], str) or not o["revisor"].strip():
        raise Bad(f"{where}: revisor must be a non-empty string")
    if o["revisor_status"] not in STATUS:
        raise Bad(f"{where}: revisor_status must be one of {'|'.join(STATUS)}")
    if o["id"] is None:
        if o["origem"] != "revisor":
            raise Bad(f"{where}: a line with id null must have origem revisor")
        if any(o[k] is not None for k in ("severidade", "estado", "sobre_correcao")):
            raise Bad(f"{where}: a line with id null has severidade, estado and sobre_correcao null")
        return o
    if o["revisor_status"] == "not_run":
        raise Bad(f"{where}: a reviewer that did not run gets one line with id null")
    if not isinstance(o["id"], str) or not o["id"].strip():
        raise Bad(f"{where}: id must be a non-empty string or null")
    if o["severidade"] not in SEVERIDADES:
        raise Bad(f"{where}: severidade must be one of {'|'.join(SEVERIDADES)}")
    if o["estado"] not in ESTADOS:
        raise Bad(f"{where}: estado must be one of {'|'.join(ESTADOS)}")
    if not isinstance(o["sobre_correcao"], bool):
        raise Bad(f"{where}: sobre_correcao must be true or false")
    if o["origem"] == "revisor" and (o["estado"] != "aberto" or o["sobre_correcao"]):
        raise Bad(f"{where}: a revisor line has estado aberto and sobre_correcao false (the routing line carries the rest)")
    return o


def load(path):
    if not os.path.exists(path):
        return []
    try:
        with open(path, encoding="utf-8") as f:
            text = f.read()
    except OSError as e:
        raise Bad(f"cannot read {path}: {e.strerror}")
    except UnicodeDecodeError:
        raise Bad(f"{path} is not UTF-8 text")
    lines, prev = [], 0
    for n, raw in enumerate(text.split("\n"), 1):
        if not raw.strip():
            continue
        o = check_line(raw, f"line {n}")
        r = o["rodada"]
        if prev == 0 and r != 1:
            raise Bad(f"line {n}: rodada must start at 1, got {r}")
        if r < prev or r > prev + 1:
            raise Bad(f"line {n}: rodada {r} after {prev} (rounds go 1, 2, 3... without gaps)")
        prev = r
        lines.append(o)
    return lines


def clean(lines, r):
    first = {o["revisor"] for o in lines if o["rodada"] == 1 and o["origem"] == "revisor"}
    here = [o for o in lines if o["rodada"] == r]
    expected = first | {o["revisor"] for o in here if o["origem"] == "revisor"}
    for name in expected:
        rows = [o for o in here if o["origem"] == "revisor" and o["revisor"] == name]
        if not rows or any(o["revisor_status"] == "not_run" for o in rows):
            return False
    resolved = {o["id"] for o in lines if o["origem"] == "roteamento" and o["estado"] == "resolvido"
                and o["rodada"] <= r}
    return not any(o["origem"] == "revisor" and o["severidade"] in SERIOUS and o["id"] not in resolved
                   for o in here)


def serious(lines, r):
    resolved = {o["id"] for o in lines if o["origem"] == "roteamento" and o["estado"] == "resolvido"
                and o["rodada"] <= r}
    return len({o["id"] for o in lines if o["rodada"] == r and o["origem"] == "revisor"
                and o["severidade"] in SERIOUS and o["id"] not in resolved})


def decide(lines, cap, limpas, estagnacao=0):
    if not lines:
        return "continua"
    last = max(o["rodada"] for o in lines)
    for r in range(1, last + 1):
        if not any(o["rodada"] == r and o["origem"] == "revisor" for o in lines):
            raise Bad(f"rodada {r} has no `origem: revisor` line (a round nobody reviewed is never clean)")
    if last >= limpas and all(clean(lines, r) for r in range(last - limpas + 1, last + 1)):
        return "convergiu"
    before = {o["id"] for o in lines if o["rodada"] < last and o["id"] is not None}
    if any(o["rodada"] == last and o["origem"] == "roteamento" and o["sobre_correcao"] is True
           and o["estado"] != "resolvido" and o["severidade"] in SERIOUS and o["id"] not in before for o in lines):
        return "churn"
    if estagnacao and last > estagnacao:
        best = min(serious(lines, r) for r in range(1, last - estagnacao + 1))
        window = [serious(lines, r) for r in range(last - estagnacao + 1, last + 1)]
        if window[-1] > 0 and min(window) >= best:
            return "estagnou"
    if last - 1 >= cap:
        return "teto"
    return "continua"


def parse_decide(argv):
    pos, opts, i = [], {}, 0
    while i < len(argv):
        a = argv[i]
        if a in ("--cap", "--limpas", "--estagnacao"):
            if i + 1 >= len(argv) or a in opts:
                raise Bad(f"{a} needs one value")
            opts[a] = argv[i + 1]
            i += 2
            continue
        if a.startswith("-") and a != "-":
            raise Bad(f"unknown option {a}")
        pos.append(a)
        i += 1
    if len(pos) != 1:
        raise Bad("decide needs exactly one <history.jsonl>")
    if "--cap" not in opts or "--limpas" not in opts:
        raise Bad("decide needs --cap <n> and --limpas <1|2>")
    try:
        cap = int(opts["--cap"])
    except ValueError:
        raise Bad("--cap must be an integer")
    if cap < 0:
        raise Bad("--cap must be >= 0")
    if opts["--limpas"] not in ("1", "2"):
        raise Bad("--limpas must be 1 or 2")
    estagnacao = 0
    if "--estagnacao" in opts:
        try:
            estagnacao = int(opts["--estagnacao"])
        except ValueError:
            raise Bad("--estagnacao must be an integer")
        if estagnacao < 1:
            raise Bad("--estagnacao must be >= 1")
    return pos[0], cap, int(opts["--limpas"]), estagnacao


def main(argv):
    try:
        if not argv:
            raise Bad("need a subcommand: decide | check-line")
        if argv[0] == "decide":
            path, cap, limpas, estagnacao = parse_decide(argv[1:])
            print(decide(load(path), cap, limpas, estagnacao))
            return 0
        if argv[0] == "check-line":
            if len(argv) != 2:
                raise Bad("check-line needs exactly one '<json line>'")
            check_line(argv[1])
            return 0
        raise Bad(f"unknown subcommand {argv[0]!r}: decide | check-line")
    except Bad as e:
        print(f"review-loop: {e}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
