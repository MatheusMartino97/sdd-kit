#!/usr/bin/env bash
# pr_follow.py watch/list and run-state.sh follow-*: rounds, who counts, outcome, same person and same stretch.
# A fake `gh` on PATH serves JSON files; no network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
pf="$root/plugins/sdd-kit/scripts/pr_follow.py"
rs="$root/plugins/sdd-kit/scripts/run-state.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/cfg"; unset SDD_KIT_CONFIG SDD_KIT_PROJECT_CONFIG
fail() { echo "FAIL: pr-follow: $1"; exit 1; }
[ -f "$pf" ] || fail "missing $pf"

# ---- fake gh: `gh api [flags] <path>` -> $FAKE_GH/<path, / as _>.json; <name>.err -> stderr, exit 1; down -> HTTP 502
mkdir -p "$tmp/bin"; export FAKE_GH="$tmp/gh" PATH="$tmp/bin:$PATH"
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env python3
import os, sys
d = os.environ["FAKE_GH"]
path = [a for a in sys.argv[2:] if not a.startswith("-")][0].split("?")[0]
name = os.path.join(d, path.replace("/", "_"))
open(os.path.join(d, "calls"), "a").write(path + "\n")
if os.path.exists(os.path.join(d, "down")):
    sys.exit("gh: Bad Gateway (HTTP 502)")
if os.path.exists(name + ".err"):
    sys.exit(open(name + ".err").read().strip())
if not os.path.exists(name + ".json"):
    sys.exit("gh: Not Found (HTTP 404)")
sys.stdout.write(open(name + ".json").read())
GH
chmod +x "$tmp/bin/gh"

repo="$tmp/repo"; git init -q -b main "$repo"; cd "$repo"
git config user.email t@example.com; git config user.name t
seq 1 60 | sed 's/^/line /' > a.txt; git add a.txt; git commit -qm base
B=repos_o_r

perm() { printf '{"permission":"%s","role_name":"%s"}' "$2" "$2" > "$FAKE_GH/${B}_collaborators_$1_permission.json"; }
pull() { # pull <n> <state> <merged_at json> <merge sha json>
  printf '{"state":"%s","merged_at":%s,"merge_commit_sha":%s,"head":{"sha":"abc1234"}}' "$2" "$3" "$4" > "$FAKE_GH/${B}_pulls_$1.json"; }
reset() { # reset <pr>
  rm -rf "$FAKE_GH"; mkdir -p "$FAKE_GH"
  echo '{"login":"owner"}' > "$FAKE_GH/user.json"
  perm ana write; perm bia admin; perm leo read
  pull "$1" open null null
  for k in "issues_$1_comments" "pulls_$1_comments" "pulls_$1_reviews"; do echo '[]' > "$FAKE_GH/${B}_$k.json"; done; }
issue() { # issue <pr> (stdin: JSON array of {id, who, at, body})
  python3 -c 'import json,sys
print(json.dumps([{"id":c[0],"user":{"login":c[1]},"created_at":c[2],"body":c[3]} for c in json.load(sys.stdin)]))' > "$FAKE_GH/${B}_issues_$1_comments.json"; }
watch() { timeout 60 python3 "$pf" watch "$1" --poll 0.05 --quiet 0 "${@:2}"; }
jq_() { python3 -c 'import json,sys
d=json.loads(sys.stdin.read()); print(eval(sys.argv[1]))' "$1"; }
rc() { local c=0; "$@" >/dev/null 2>&1 || c=$?; echo "$c"; }
eq() { [ "$2" = "$3" ] || fail "$1: expected '$3', got '$2'"; }
rnd() { cat > "$tmp/rnd.json"; bash "$rs" follow-round "$1" --file "$tmp/rnd.json"; }
start() { bash "$rs" follow-start "$1" --repo o/r --pr "$2" --session s1 "${@:3}"; }
C() { # C <id> <autor> <criado> <pede> <veredito> [extra json]
  printf '{"id":"%s","autor":"%s","criado":"%s","pede_mudanca":%s,"veredito":"%s"%s}' "$1" "$2" "$3" "$4" "$5" "${6:-}"; }
P=',"causa":"indice errado"'
T0=2026-01-01T10:00:00Z

# ---- two comments, one round; who counts; the kit's own notes
reset 7; out=$(start ENG-12 7); eq "state dir is lowercase" "$(basename "$(dirname "$out")")" eng-12
issue 7 <<EOF
[[1,"ana","$T0","troque x"],[2,"bia","$T0","troque y"],[3,"leo","$T0","sem escrita"],[4,"ghost","$T0","conta apagada"],
 [5,"owner","$T0","<!-- sdd-kit:note -->\nnota do kit"],[6,"owner","$T0","sdd-kit:approved abc"],
 [7,"owner","$T0","rode /sdd-kit:review de novo e troque z"],[8,"ana","$T0","> <!-- sdd-kit:note -->\nainda falta"]]
EOF
r=$(watch ENG-12)
eq "one round" "$(jq_ 'd["evento"]' <<<"$r")" rodada
eq "who counts" "$(jq_ '" ".join(c["id"] for c in d["comentarios"])' <<<"$r")" "issue:1 issue:2 issue:7 issue:8"
eq "ignored" "$(jq_ '" ".join(c["author"] for c in d["ignorados"])' <<<"$r")" "leo ghost"
eq "head" "$(jq_ 'd["sha"]' <<<"$r")" abc1234
eq "list keeps kit comments" "$(python3 "$pf" list --repo o/r --pr 7 | jq_ 'str(len(d)) + " " + " ".join(c["id"] for c in d if c["kit"])')" "8 issue:5 issue:6"
eq "beat removed on exit" "$(ls .git/sdd-kit/eng-12)" follow.jsonl

# no verdict recorded: the same comments come back
eq "pending comes back" "$(watch ENG-12 | jq_ 'len(d["comentarios"])')" 4

# a write author outside code_authors counts; 403 is decided by --authors
reset 7; issue 7 <<<"[[1,\"ana\",\"$T0\",\"a\"],[2,\"rui\",\"$T0\",\"b\"],[3,\"eva\",\"$T0\",\"c\"]]"
for u in rui eva; do echo 'gh: Must have push access (HTTP 403)' > "$FAKE_GH/${B}_collaborators_${u}_permission.err"; done
start perm 7 >/dev/null; r=$(watch perm --authors rui)
eq "403 uses --authors" "$(jq_ '" ".join(c["author"] for c in d["comentarios"])' <<<"$r")" "ana rui"
eq "403 warns" "$(jq_ 'len(d["avisos"])' <<<"$r")" 1

# line comments and reviews; an empty review is dropped unless it requests changes
reset 7; start kinds 7 >/dev/null
echo "[{\"id\":1,\"user\":{\"login\":\"ana\"},\"created_at\":\"$T0\",\"body\":\"aqui\",\"path\":\"a.txt\",\"line\":3}]" > "$FAKE_GH/${B}_pulls_7_comments.json"
echo "[{\"id\":1,\"user\":{\"login\":\"ana\"},\"submitted_at\":\"$T0\",\"body\":\"\",\"state\":\"COMMENTED\"},{\"id\":2,\"user\":{\"login\":\"ana\"},\"submitted_at\":\"$T0\",\"body\":\"\",\"state\":\"CHANGES_REQUESTED\"}]" > "$FAKE_GH/${B}_pulls_7_reviews.json"
r=$(watch kinds)
eq "kinds" "$(jq_ '" ".join(c["id"] for c in d["comentarios"])' <<<"$r")" "line:1 review:2"
eq "path and line" "$(jq_ 'd["comentarios"][0]["path"] + ":" + str(d["comentarios"][0]["line"])' <<<"$r")" a.txt:3

# concatenated pages (older gh --paginate)
reset 7; start pages 7 >/dev/null; issue 7 <<<"[[1,\"ana\",\"$T0\",\"a\"]]"
f="$FAKE_GH/${B}_issues_7_comments.json"; one=$(cat "$f"); printf '%s%s' "$one" "${one/\"id\": 1/\"id\": 2}" > "$f"
eq "pages" "$(watch pages | jq_ 'len(d["comentarios"])')" 2

# only ignored comments: no round; they come out with the outcome, once
reset 7; start ign 7 >/dev/null; issue 7 <<<"[[3,\"leo\",\"$T0\",\"oi\"]]"
( sleep 1; pull 7 closed "\"$T0\"" '"feed123"' ) & r=$(watch ign); wait
eq "ignored open no round" "$(jq_ 'd["evento"] + " " + d["sha"] + " " + str(len(d["ignorados"]))' <<<"$r")" "merged feed123 1"
reset 7; start shut 7 >/dev/null; pull 7 closed null null
eq "closed" "$(watch shut | jq_ 'd["evento"]')" closed
eq "the watch records the outcome it read" "$(jq_ 'd["outcome"] + str(d["pr"])' < .git/sdd-kit/shut/follow.outcome)" closed7

# quiet time joins comments; max-wait caps it
reset 7; start quiet 7 >/dev/null; now=$(date -u +%Y-%m-%dT%H:%M:%SZ); issue 7 <<<"[[1,\"ana\",\"$now\",\"a\"]]"
( sleep 1; issue 7 <<<"[[1,\"ana\",\"$now\",\"a\"],[2,\"ana\",\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\",\"b\"]]" ) &
r=$(timeout 60 python3 "$pf" watch quiet --poll 0.1 --quiet 3 --max-wait 30); wait; eq "quiet joins" "$(jq_ 'len(d["comentarios"])' <<<"$r")" 2

# GitHub down 10 reads in a row
reset 7; start down 7 >/dev/null; touch "$FAKE_GH/down"
eq "erro" "$(watch down | jq_ 'd["evento"]')" erro
eq "erro after 10 reads" "$(wc -l < "$FAKE_GH/calls" | tr -d ' ')" 10

# ---- state per comment: fixed, waiting, pending
reset 7; start mix 7 >/dev/null
issue 7 <<<"[[1,\"ana\",\"$T0\",\"a\"],[2,\"bia\",\"$T0\",\"b\"],[3,\"bia\",\"$T0\",\"c\"],[4,\"leo\",\"$T0\",\"d\"]]"
eq "round number" "$(rnd mix <<<"{\"comentarios\":[$(C issue:1 ana $T0 true pontual "$P"),$(C issue:2 bia $T0 true estrutural "$P,\"espera\":true"),$(C issue:3 bia $T0 true pontual "$P")],\"ignorados\":[{\"id\":\"issue:4\",\"autor\":\"leo\"}]}")" 1
h=$(git rev-parse HEAD); bash "$rs" follow-fix mix --ids issue:1 --base "$h" --head "$h"
r=$(watch mix)
eq "only the unfixed local one is pending" "$(jq_ '" ".join(c["id"] for c in d["comentarios"])' <<<"$r")" issue:3
eq "an ignored one is shown once" "$(jq_ 'len(d["ignorados"])' <<<"$r")" 0
eq "waiting released by a new line" "$(rnd mix <<<"{\"comentarios\":[$(C issue:2 bia $T0 true pontual "$P")]}")" 2
eq "released is pending" "$(watch mix | jq_ '" ".join(c["id"] for c in d["comentarios"])')" "issue:2 issue:3"

# ---- same person: per round, only after a fix
T9=2099-01-01T10:00:00Z
lote() { cat > "$tmp/lote.json"; bash "$rs" follow-check "$1" --lote "$tmp/lote.json"; }
L() { printf '{"id":"%s","autor":"%s","criado":"%s","pede_mudanca":%s}' "$@"; }
reset 7; start who 7 >/dev/null
eq "two in one round go on" "$(lote who <<<"[$(L issue:1 ana $T0 true),$(L issue:2 ana $T0 true)]")" segue
rnd who <<<"{\"comentarios\":[$(C issue:1 ana $T0 true pontual "$P"),$(C issue:2 ana $T0 true sem_pedido)]}" >/dev/null
eq "no fix yet" "$(lote who <<<"[$(L issue:9 ana $T9 true)]")" segue
bash "$rs" follow-fix who --ids issue:1 --base "$h" --head "$h"
eq "written before the push" "$(lote who <<<"[$(L issue:9 ana $T0 true)]")" segue
eq "not a request" "$(lote who <<<"[$(L issue:9 ana $T9 false)]")" segue
eq "another person" "$(lote who <<<"[$(L issue:9 bia $T9 true)]")" segue
eq "same person again" "$(lote who <<<"[$(L issue:8 bia $T9 true),$(L issue:9 Ana $T9 true)]")" "para mesma_pessoa Ana"
rnd who <<<"{\"comentarios\":[$(C issue:9 ana $T9 true entregue)]}" >/dev/null
bash "$rs" follow-stop who --kind mesma_pessoa --origin revisao
issue 7 <<<"[[9,\"ana\",\"$T9\",\"x\"],[10,\"bia\",\"$T0\",\"novo\"]]"
( sleep 1; pull 7 closed "\"$T0\"" '"feed123"' ) &
eq "after the safety net only the outcome" "$(watch who | jq_ 'd["evento"]')" merged; wait
pull 7 open null null; start who 7 --retomar >/dev/null
eq "retomar clears the count" "$(lote who <<<"[$(L issue:11 ana $T9 true)]")" segue
eq "handed over stays handed over" "$(watch who | jq_ '" ".join(c["id"] for c in d["comentarios"])')" issue:10

# handed over and still unanswered: waits for the user, and the watch does not return it
start hand 7 >/dev/null; issue 7 <<<"[[10,\"bia\",\"$T0\",\"novo\"]]"; rnd hand <<<"{\"comentarios\":[$(C issue:10 bia $T0 true entregue ',"espera":true')]}" >/dev/null
( sleep 0.6; pull 7 closed null null ) & eq "handed over waits" "$(watch hand | jq_ 'len(d["comentarios"])')" 0; wait; pull 7 open null null

# ---- same stretch
edit() { sed -i.bak "$1" a.txt; rm -f a.txt.bak; git commit -qam "$2"; }
fix() { # fix <card> <id> <base>
  rnd "$1" <<<"{\"comentarios\":[$(C "$2" ana $T0 true pontual "$P")]}" >/dev/null
  bash "$rs" follow-fix "$1" --ids "$2" --base "$3" --head HEAD; }
chk() { bash "$rs" follow-check "$1" --diff "$2..HEAD"; }
reset 7; start hunk 7 >/dev/null
b=$(git rev-parse HEAD); edit '20s/.*/fixed 20/' f1; fix hunk issue:1 "$b"
edit '1i\
new top 1\
new top 2' shift
b=$(git rev-parse HEAD); edit '22s/.*/again/' again
eq "same line, shifted" "$(chk hunk "$b")" "para mesmo_trecho a.txt:22"
git reset -q --hard "$b"; edit '25s/.*/near/' near; eq "3 lines away" "$(chk hunk "$b")" "para mesmo_trecho a.txt:25"
git reset -q --hard "$b"; edit '26s/.*/far/' far; eq "4 lines away" "$(chk hunk "$b")" segue
git reset -q --hard "$b"; git mv a.txt b.txt; git commit -qm mv; b=$(git rev-parse HEAD); sed -i.bak '22s/.*/moved/' b.txt; rm -f b.txt.bak; git commit -qam moved
eq "renamed file" "$(chk hunk "$b")" "para mesmo_trecho b.txt:22"
git mv b.txt a.txt; git commit -qm back
start del 7 >/dev/null; b=$(git rev-parse HEAD); edit '40,41d' del; fix del issue:1 "$b"
b=$(git rev-parse HEAD); edit '40s/.*/after the cut/' cut; eq "a fix that only deleted" "$(chk del "$b")" "para mesmo_trecho a.txt:40"
# a new test next to the last one is not a second fix; editing that test is
mkdir -p tests; seq 1 5 > tests/t.sh; git add tests; git commit -qm t
start tst 7 >/dev/null; b=$(git rev-parse HEAD); echo case1 >> tests/t.sh; git commit -qam c1; fix tst issue:1 "$b"
b=$(git rev-parse HEAD); echo case2 >> tests/t.sh; git commit -qam c2; eq "a test appended" "$(chk tst "$b")" segue
sed -i.bak 's/case1/case1b/' tests/t.sh; rm -f tests/t.sh.bak; git commit -qam c3; eq "a fixed test edited" "$(chk tst "$b")" "para mesmo_trecho tests/t.sh:6"

# the user's git config does not change the answer
seq 1 60 > c.txt; mkdir -p sub; git add c.txt; git commit -qm c
start cfg 7 >/dev/null; b=$(git rev-parse HEAD); sed -i.bak '10s/.*/x/;30s/.*/x/' c.txt; rm -f c.txt.bak; git commit -qam f; fix cfg issue:1 "$b"
b=$(git rev-parse HEAD); sed -i.bak '20s/.*/y/' c.txt; rm -f c.txt.bak; git commit -qam g
git config diff.interHunkContext 25; eq "interHunkContext" "$(chk cfg "$b")" segue; git config --unset diff.interHunkContext
b=$(git rev-parse HEAD); sed -i.bak '10s/.*/z/' c.txt; rm -f c.txt.bak; git commit -qam h; git config diff.relative true
eq "diff.relative" "$(cd sub && chk cfg "$b")" "para mesmo_trecho c.txt:10"; git config --unset diff.relative

# ---- a second PR of the same card starts from zero; fim in force
start hunk 8 >/dev/null; b=$(git rev-parse HEAD); edit '22s/.*/pr 8/' pr8
eq "second PR has no count" "$(chk hunk "$b")" segue
reset 7; start fim 7 >/dev/null; bash "$rs" follow-end fim --outcome dispensado
n=$(wc -l < .git/sdd-kit/fim/follow.jsonl)
eq "start with fim" "$(start fim 7)" "encerrado dispensado"
eq "start with fim writes nothing" "$(wc -l < .git/sdd-kit/fim/follow.jsonl)" "$n"
eq "watch with fim" "$(watch fim | jq_ 'd["evento"]')" encerrado
bash "$rs" follow-end fim --outcome dispensado; eq "same end twice" "$(wc -l < .git/sdd-kit/fim/follow.jsonl)" "$n"
start fim 8 >/dev/null; pull 8 closed "\"$T0\"" '"feed123"'; for k in issues_8_comments pulls_8_comments pulls_8_reviews; do echo '[]' > "$FAKE_GH/${B}_$k.json"; done
eq "fim of the first PR does not hold for the second" "$(watch fim | jq_ 'd["evento"]')" merged

# ---- heartbeat: before the first read; a live watch blocks, a dead process does not
reset 7; start beat 7 >/dev/null; bt=.git/sdd-kit/beat/follow.beat
timeout 60 python3 "$pf" watch beat --poll 1 >"$tmp/w" & wp=$!
for _ in $(seq 50); do [ -f "$bt" ] && break; sleep 0.1; done; [ -f "$bt" ] || fail "no heartbeat"
r=$(watch beat); eq "live watch blocks" "$(jq_ 'd["evento"] + " " + d["avisos"][0]' <<<"$r")" "ja_vigiado s1"
eq "another session does not take a watched PR" "$(bash "$rs" follow-start beat --repo o/r --pr 7 --session s2)" "ja_vigiado s1"
eq "the same session goes on" "$(basename "$(start beat 7)")" follow.jsonl
bash "$rs" follow-end beat --outcome dispensado; wait "$wp" || true
eq "a running watch sees the end" "$(jq_ 'd["evento"]' < "$tmp/w")" encerrado
start beat 7 --retomar >/dev/null; pull 7 closed null null
printf '{"sessao":"s0","pid":999999999,"em":"%s","poll":60}' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$bt"
eq "dead process does not block" "$(watch beat | jq_ 'd["evento"]')" closed

# another PR of the same card: its live heartbeat does not hold this one, and its lines are not inherited
reset 8; for k in "issues_7_comments" "pulls_7_comments" "pulls_7_reviews"; do echo '[]' > "$FAKE_GH/${B}_$k.json"; done
start two 7 >/dev/null; start two 8 >/dev/null; issue 8 <<<"[[1,\"ana\",\"$T0\",\"a\"]]"
python3 - "$$" <<'PY'
import json, sys
from datetime import datetime, timezone
json.dump({"sessao": "s1", "repo": "o/r", "pr": 7, "pid": int(sys.argv[1]), "em": datetime.now(timezone.utc).isoformat(), "poll": 60},
          open(".git/sdd-kit/two/follow.beat", "w"))
PY
eq "a watch of another PR does not block" "$(watch two | jq_ 'd["evento"]')" rodada
rnd two <<<"{\"comentarios\":[$(C issue:1 ana $T0 true entregue)]}" >/dev/null; bash "$rs" follow-stop two --kind mesma_pessoa --origin plano
bash "$rs" follow-end two --outcome merged
pull 7 open null null; issue 7 <<<"[[2,\"ana\",\"$T0\",\"b\"]]"
start two 7 >/dev/null; eq "back to the first PR" "$(watch two | jq_ 'd["evento"] + " " + d["comentarios"][0]["id"]')" "rodada issue:2"
eq "a PR that ended stays ended" "$(start two 8)" "encerrado merged"
eq "the repository name ignores case" "$(bash "$rs" follow-start two --repo O/R --pr 8 --session s1)" "encerrado merged"

# a watch replaced by another one leaves without returning the round
reset 7; start dup 7 >/dev/null; timeout 60 python3 "$pf" watch dup --poll 1 --quiet 0 > "$tmp/w3" & wp=$!
sleep 0.9; sleep 60 & sp=$!
python3 - "$sp" <<'PY'
import json, sys
from datetime import datetime, timezone
json.dump({"sessao": "s2", "repo": "o/r", "pr": 7, "pid": int(sys.argv[1]), "em": datetime.now(timezone.utc).isoformat(), "poll": 60},
          open(".git/sdd-kit/dup/follow.beat", "w"))
PY
issue 7 <<<"[[1,\"ana\",\"$T0\",\"a\"]]"; wait "$wp"; kill "$sp"
eq "replaced watch" "$(jq_ 'd["evento"]' < "$tmp/w3")" ja_vigiado

# the account is unreadable: a comment that looks like a kit note is shown, never dropped
reset 7; start nome 7 >/dev/null; rm "$FAKE_GH/user.json"; echo 'gh: Forbidden (HTTP 403)' > "$FAKE_GH/user.err"
issue 7 <<<"[[1,\"ana\",\"$T0\",\"sdd-kit:approved was too early, revert x\"],[2,\"bia\",\"$T0\",\"b\"]]"; r=$(watch nome)
eq "account unreadable" "$(jq_ 'd["comentarios"][0]["id"] + " " + d["ignorados"][0]["id"] + " " + str(len(d["avisos"]))' <<<"$r")" "issue:2 issue:1 1"

# ---- the watch outlives the folder it was started in
reset 7; start gone 7 >/dev/null; git worktree add -q "$tmp/wt" -b wt
( cd "$tmp/wt" && timeout 60 python3 "$pf" watch gone --poll 0.2 --quiet 0 > "$tmp/w2" ) & wp=$!
sleep 1; git worktree remove --force "$tmp/wt"; pull 7 closed "\"$T0\"" '"feed123"'; wait "$wp"
eq "folder removed" "$(jq_ 'd["evento"]' < "$tmp/w2")" merged

# ---- invalid input: exit 2, nothing written; usage: 64
reset 7; start bad 7 >/dev/null; s=.git/sdd-kit/bad/follow.jsonl; before=$(cat "$s")
bad() { printf '%s' "$2" > "$tmp/bad.json"; eq "$1" "$(rc bash "$rs" "$3" bad "$4" "$tmp/bad.json")" 2; }
bad "round not JSON" '{' follow-round --file
bad "round without verdict" "{\"comentarios\":[$(L issue:1 ana $T0 true)]}" follow-round --file
bad "round with unknown verdict" "{\"comentarios\":[$(C issue:1 ana $T0 true talvez)]}" follow-round --file
bad "round without causa" "{\"comentarios\":[$(C issue:1 ana $T0 true pontual)]}" follow-round --file
bad "lote without criado" '[{"id":"issue:1","autor":"ana","pede_mudanca":true}]' follow-check --lote
bad "lote not a list" '{}' follow-check --lote
eq "bad stop kind" "$(rc bash "$rs" follow-stop bad --kind x --origin plano)" 2
eq "discordo is always comentario" "$(rc bash "$rs" follow-stop bad --kind discordo --origin plano)" 2
eq "fix with unknown sha" "$(rc bash "$rs" follow-fix bad --ids issue:1 --base deadbeef --head deadbeef)" 2
eq "nothing written" "$(cat "$s")" "$before"
eq "usage" "$(rc bash "$rs" follow-start bad --repo o/r)" 64
eq "no follow-up yet" "$(rc bash "$rs" follow-check none --lote "$tmp/bad.json")" 2
echo 'not json' >> "$s"
for c in "follow-start bad --repo o/r --pr 7 --session s2" "follow-end bad --outcome closed"; do
  eq "broken history: $c" "$(rc bash "$rs" $c)" 2; done
err=$(python3 "$pf" watch bad 2>&1 || true); grep -q 'line 2' <<<"$err" || fail "broken history not named: $err"
eq "watch on broken history" "$(rc python3 "$pf" watch bad)" 2
start mal 7 >/dev/null; echo "{\"tipo\":\"rodada\",\"em\":\"$T0\",\"n\":1,\"comentarios\":[{}]}" >> .git/sdd-kit/mal/follow.jsonl
eq "malformed comment in the history" "$(rc python3 "$pf" watch mal) $(rc bash "$rs" follow-end mal --outcome closed)" "2 2"
echo "pr-follow: green"
