#!/usr/bin/env python3
"""Render the sdd-kit quality page from the runs file (flow, section 4b "Run record").

Usage: quality-page.py RUNS_JSONL [-o OUT_HTML]

The main chart is owner_inputs_after_approval per run, against the target 0. Below it: stops by
cause (avoidable in the spec or not), spec rounds, review findings per commit, skills used and
skipped, hours to the draft PR with green CI, and the table of every run. One self-contained HTML
document (inline CSS, no script, no external resource), published as a private claude.ai artifact
by the artifacts adapter. Lines that are not JSON objects are skipped with a note on stderr.
Stdlib only.
"""
import argparse, json, statistics, sys
from html import escape as e
from pathlib import Path

CAUSES = {
    "fact_not_checked": "fato do código não conferido",
    "write_results_missing": "resultado de escrita sem tabela",
    "principle_asked": "princípio perguntado",
    "autonomy_undefined": "autonomia sem contrato",
    "authorization": "autorização",
    "always_ask": "sempre perguntar",
    "scope_change": "mudança de escopo",
    "environment": "ambiente",
    "kit_gap": "lacuna do kit",
    "other": "outra",
}

CSS = """
:root{color-scheme:light dark;--bg:light-dark(#ffffff,#101418);--ink:light-dark(#101418,#eef1f4);
--mute:light-dark(#5b6470,#9aa3ad);--rule:light-dark(#e3e6ea,#2a3038);--key:light-dark(#ffd84a,#ffd84a);
--keyink:#101418;--s1:light-dark(#257de0,#338ced);--s2:light-dark(#f47230,#e76624)}
:root[data-theme=light]{color-scheme:light}:root[data-theme=dark]{color-scheme:dark}
*{box-sizing:border-box;min-width:0}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.55 Manrope,system-ui,-apple-system,"Segoe UI",sans-serif;overflow-x:clip}
main{max-width:1240px;margin:0 auto;padding:24px 16px 48px}
h1{font-size:clamp(28px,4.5vw,44px);line-height:1.08;margin:8px 0 6px;font-weight:700}
h2{font-size:20px;margin:40px 0 8px}
p{max-width:70ch}.mute{color:var(--mute)}
.figs{display:flex;flex-wrap:wrap;gap:12px;margin:20px 0}
.fig{padding:12px 16px;border-inline-start:3px solid var(--rule)}
.fig b{display:block;font-size:34px;line-height:1.1}
.fig.key{background:var(--key);color:var(--keyink);border:0}
.chart{display:flex;align-items:flex-end;gap:2px;height:260px;border-bottom:1px solid var(--mute);position:relative;padding-top:24px}
.col{flex:1 1 0;max-width:72px;height:100%;display:flex;flex-direction:column;justify-content:flex-end;align-items:center;position:relative}
.bar{width:70%;background:var(--s1);border-radius:4px 4px 0 0;min-height:0}
.zero{width:70%;height:3px;background:var(--s1);border-radius:2px}
.none{width:70%;height:3px;border-top:2px dashed var(--mute)}
.val{font-size:13px;margin-bottom:4px}
.col:hover .tip,.col:focus .tip{display:block}
.tip{display:none;position:absolute;bottom:100%;left:50%;transform:translateX(-50%);background:var(--ink);color:var(--bg);padding:6px 8px;border-radius:4px;font-size:13px;white-space:nowrap;z-index:2}
.goal{position:absolute;right:0;bottom:4px;font-size:13px;color:var(--mute)}
.ticks{display:flex;gap:2px;margin-top:6px}.ticks span{flex:1 1 0;max-width:72px;font-size:13px;color:var(--mute);text-align:center;overflow-wrap:anywhere}
.row{display:grid;grid-template-columns:minmax(0,14em) minmax(0,1fr) 3em;gap:8px;align-items:center;margin:6px 0}
.track{display:flex;gap:2px;height:16px}.track i{display:block;height:100%;border-radius:0 4px 4px 0}
.a{background:var(--s1)}.n{background:var(--s2)}
.legend{display:flex;gap:16px;font-size:13px;color:var(--mute)}.legend i{display:inline-block;width:10px;height:10px;border-radius:2px;margin-inline-end:6px}
.scroll{overflow-x:auto}
table{border-collapse:collapse;width:100%;font-size:14px}
th,td{text-align:start;padding:6px 8px;border-bottom:1px solid var(--rule);vertical-align:top}
th{color:var(--mute);font-weight:600}td.n{text-align:end}
@media (prefers-reduced-motion:reduce){*{transition:none}}
"""


REQUIRED = ("run_id", "date", "title", "track", "owner_inputs_after_approval", "stops", "spec_rounds",
            "review_findings_per_commit", "skills_used", "skills_skipped", "hours_to_draft_pr_green_ci")


def load(path):
    runs = []
    if not Path(path).is_file():
        print(f"quality-page: {path} not found; nothing rendered (an empty file renders the empty page)", file=sys.stderr)
        sys.exit(1)
    try:
        text = Path(path).read_text()
    except (OSError, UnicodeDecodeError) as e:
        print(f"quality-page: {path} is not readable ({e.__class__.__name__})", file=sys.stderr)
        sys.exit(1)
    for n, raw in enumerate(text.splitlines(), 1):
        if not raw.strip():
            continue
        try:
            r = json.loads(raw)
        except json.JSONDecodeError:
            print(f"quality-page: line {n} is not JSON; skipped", file=sys.stderr)
            continue
        if isinstance(r, dict):
            if not isinstance(r.get("owner_inputs_after_approval"), int):
                print(f"quality-page: line {n} ({r.get('run_id')}) has no owner_inputs_after_approval; "
                      "shown as — and left out of the figures", file=sys.stderr)
            missing = [k for k in REQUIRED if k not in r]
            if missing:
                print(f"quality-page: line {n} ({r.get('run_id')}) lacks {', '.join(missing)}; shown as —",
                      file=sys.stderr)
            if not isinstance(r.get("spec_rounds"), int):
                print(f"quality-page: line {n} ({r.get('run_id')}) has no spec_rounds; left out of its median",
                      file=sys.stderr)
            runs.append(normalize(r, n))
        else:
            print(f"quality-page: line {n} is not an object; skipped", file=sys.stderr)
    return runs


def normalize(r, n):
    """Coerce what the renderers read, so a hand-edited line is drawn with a note instead of a crash."""
    bad = []
    for k in ("run_id", "date", "title", "track"):
        if k in r and not isinstance(r[k], str):
            r[k] = "" if r[k] is None else str(r[k])
    stops = r.get("stops") if isinstance(r.get("stops"), list) else []
    if any(not isinstance(s, dict) or "cause" not in s for s in stops):
        bad.append("a stop that is not an object with a cause (dropped, or counted as other)")
    r["stops"] = [dict(s, cause=s.get("cause") or "other") for s in stops if isinstance(s, dict)]
    finds = r.get("review_findings_per_commit") if isinstance(r.get("review_findings_per_commit"), list) else []
    if any(not isinstance(x, int) or isinstance(x, bool) for x in finds):
        bad.append("a findings value that is not an integer (dropped)")
    r["review_findings_per_commit"] = [x for x in finds if isinstance(x, int) and not isinstance(x, bool)]
    h = r.get("hours_to_draft_pr_green_ci")
    if h is not None and (not isinstance(h, (int, float)) or isinstance(h, bool)):
        bad.append("hours that are not a number (shown as —)")
        r["hours_to_draft_pr_green_ci"] = None
    for k in ("skills_used", "skills_skipped"):
        v = r.get(k)
        r[k] = [str(x) for x in v] if isinstance(v, list) else []
    if bad:
        print(f"quality-page: line {n} ({r.get('run_id')}) has {'; '.join(bad)}", file=sys.stderr)
    return r


def inputs(r):
    v = r.get("owner_inputs_after_approval")
    return v if isinstance(v, int) else None


def num(v):
    return "—" if v is None else (f"{v:g}" if isinstance(v, float) else str(v))


def inputs_chart(runs):
    top = max([inputs(r) or 0 for r in runs] + [1])
    cols, ticks = [], []
    for r in runs:
        v = inputs(r)
        mark = ('<div class="none" title="sem dado"></div>' if v is None else
                f'<div class="bar" style="height:{v / top * 100:.1f}%"></div>' if v else '<div class="zero"></div>')
        tip = f'{e(r.get("title", ""))} · {e(r.get("date", ""))} · {num(v)} input(s)'
        cols.append(f'<div class="col" tabindex="0" aria-label="{tip}"><span class="val">{num(v)}</span>{mark}'
                    f'<span class="tip">{tip}</span></div>')
        ticks.append(f'<span title="{e(r.get("run_id", ""))}">{e(str(r.get("date", ""))[5:])}</span>')
    return (f'<div class="chart" role="img" aria-label="inputs do dono por rodada">{"".join(cols)}'
            f'<span class="goal">meta: 0</span></div><div class="ticks">{"".join(ticks)}</div>')


def stops_chart(runs):
    counts = {}
    for r in runs:
        for s in r.get("stops") or []:
            c = counts.setdefault(s["cause"], [0, 0])
            c[0 if s.get("avoidable_in_spec") else 1] += 1
    if not counts:
        return '<p class="mute">Nenhuma parada registrada.</p>'
    top = max(a + b for a, b in counts.values())
    rows = []
    for cause, (a, b) in sorted(counts.items(), key=lambda kv: -sum(kv[1])):
        seg = (f'<i class="a" style="width:{a / top * 100:.1f}%" title="evitável na spec: {a}"></i>' if a else "") + \
              (f'<i class="n" style="width:{b / top * 100:.1f}%" title="não evitável: {b}"></i>' if b else "")
        rows.append(f'<div class="row"><span>{e(CAUSES.get(cause, cause))}</span><div class="track">{seg}</div>'
                    f'<span>{a + b}</span></div>')
    legend = ('<div class="legend"><span><i class="a"></i>evitável na spec</span>'
              '<span><i class="n"></i>não evitável</span></div>')
    return legend + "".join(rows)


def table(runs):
    head = ["Rodada", "Data", "Título", "Trilha", "Inputs", "Paradas", "Rodadas da spec",
            "Achados por commit", "Horas até PR com CI verde", "Skills usadas", "Skills puladas"]
    body = []
    for r in reversed(runs):
        stops = ", ".join(f'{CAUSES.get(s.get("cause"), s.get("cause"))}{" (evitável)" if s.get("avoidable_in_spec") else ""}'
                          for s in r.get("stops") or []) or "—"
        cells = [r.get("run_id"), r.get("date"), r.get("title"), r.get("track"),
                 num(r.get("owner_inputs_after_approval")), stops, num(r.get("spec_rounds")),
                 " · ".join(str(x) for x in r.get("review_findings_per_commit") or []) or "—",
                 num(r.get("hours_to_draft_pr_green_ci")),
                 ", ".join(r.get("skills_used") or []) or "—", ", ".join(r.get("skills_skipped") or []) or "—"]
        body.append("<tr>" + "".join(f"<td>{e(str(c))}</td>" for c in cells) + "</tr>")
    return ('<div class="scroll"><table><thead><tr>' + "".join(f"<th>{h}</th>" for h in head) +
            "</tr></thead><tbody>" + "".join(body) + "</tbody></table></div>")


def render(runs):
    if not runs:
        main = ('<h1>Qualidade do sdd-kit</h1><p class="mute">Nenhuma rodada registrada ainda. '
                'A primeira entra quando o <code>flow</code> chega ao ponto de registro.</p>')
    else:
        last = runs[-1]
        ins = [inputs(r) for r in runs if inputs(r) is not None]
        stops = [s for r in runs for s in r.get("stops") or []]
        avoid = sum(1 for s in stops if s.get("avoidable_in_spec"))
        hours = [r["hours_to_draft_pr_green_ci"] for r in runs if r.get("hours_to_draft_pr_green_ci") is not None]
        rounds = [r["spec_rounds"] for r in runs if isinstance(r.get("spec_rounds"), int)]
        finds = [x for r in runs for x in r.get("review_findings_per_commit") or []]
        skipped = sorted({s for r in runs for s in r.get("skills_skipped") or []})
        v = num(inputs(last))  # the headline figure
        main = f"""<p class="mute">Qualidade do sdd-kit · {len(runs)} rodada(s) · última em {e(str(last.get("date", "")))}</p>
<h1>{v} input(s) do dono depois da aprovação na última rodada. Meta: 0</h1>
<p>Cada barra é uma rodada do kit: quantas vezes o agente parou esperando o dono entre a aprovação do plano e o fim da review. Quanto menos, melhor.</p>
<div class="figs">
<div class="fig key"><b>{v}</b>inputs na última rodada</div>
<div class="fig"><b>{num(statistics.median(ins)) if ins else "—"}</b>mediana de inputs</div>
<div class="fig"><b>{avoid} de {len(stops)}</b>paradas evitáveis na spec</div>
<div class="fig"><b>{num(round(statistics.median(hours), 2)) if hours else "—"}</b>horas até o PR com CI verde (mediana)</div>
</div>
<h2>Inputs do dono depois da aprovação, por rodada</h2>
{inputs_chart(runs)}
<h2>Paradas por causa</h2>
{stops_chart(runs)}
<h2>Spec, review e skills</h2>
<p>Rodadas da spec: mediana {num(statistics.median(rounds)) if rounds else "—"}, última {num(last.get("spec_rounds"))}.
Achados da review por commit: {len(finds)} commit(s) revisado(s), {sum(finds)} achado(s) mantido(s), última rodada {e(" · ".join(str(x) for x in last.get("review_findings_per_commit") or []) or "—")}.
Etapas puladas em alguma rodada: {e(", ".join(skipped)) or "nenhuma"}.</p>
<h2>Todas as rodadas</h2>
{table(runs)}"""
    return f"""<!DOCTYPE html>
<html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Qualidade do sdd-kit</title>
<meta name="claude:search" content="Painel de qualidade do sdd-kit, um kit de fluxo de trabalho com agentes. Mostra, por rodada, quantas vezes o agente precisou do dono depois da spec aprovada, com a meta zero, e as paradas por causa, rodadas da spec, achados da revisão, skills usadas e puladas e horas até o PR. Um relatório de métricas com gráfico de barras e tabela.">
<style>{CSS}</style></head><body><main>
{main}
</main></body></html>
"""


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("runs")
    p.add_argument("-o", "--out")
    a = p.parse_args()
    html = render(load(a.runs))
    if a.out:
        try:
            Path(a.out).write_text(html)
        except OSError as e:
            print(f"quality-page: {a.out} could not be written ({e.__class__.__name__})", file=sys.stderr)
            sys.exit(1)
    else:
        sys.stdout.write(html)


if __name__ == "__main__":
    main()
