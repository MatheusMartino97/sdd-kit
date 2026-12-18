#!/usr/bin/env bash
# PreToolUse hook (hard-gate.sh + hard_gate.py): an unattended session denies production deploy (every shell
# form of the security review's reproductions), secrets, merges/pushes outside the card branch and authorized
# target, ship --prod / accept, message-like tools, shell tools outside Bash and run-state tampering; other
# sessions and attended runs pass; the gate fails closed while a session is active. No network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
s="$root/plugins/sdd-kit/scripts"
rs="$s/run-state.sh"; gate="$s/hard-gate.sh"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/cfg"; unset SDD_KIT_CONFIG SDD_KIT_PROJECT_CONFIG
fail() { echo "FAIL: hard-gate: $1"; exit 1; }
git init -q -b main "$tmp/repo" && cd "$tmp/repo"
g() { git -c user.name=t -c user.email=t@example.com "$@"; }
g commit -q --allow-empty -m base
git remote add origin git@github.com:Example/App.git
git update-ref refs/remotes/origin/dev HEAD
git branch card/abc-2
mkdir -p "$tmp/cfg/sdd-kit"
printf 'version: 1\nautonomy: unattended\nmerge_authorizations:\n  - repo: github.com/example/app\n    target: dev\n    granted: "2026-12-15"\n    words: "pode mergear na dev"\n' > "$tmp/cfg/sdd-kit/config.yml"

S=sess-main
call() { # call <session> <tool> <tool_input json>
  python3 -c 'import json,sys; print(json.dumps({"session_id":sys.argv[1],"hook_event_name":"PreToolUse","cwd":sys.argv[2],"tool_name":sys.argv[3],"tool_input":json.loads(sys.argv[4])}))' "$1" "$tmp/repo" "$2" "$3" | bash "$gate"; }
bashcmd() { call "${2:-$S}" Bash "$(python3 -c 'import json,sys;print(json.dumps({"command":sys.argv[1]}))' "$1")"; }
denied() { grep -q '"permissionDecision": *"deny"' <<<"$1"; }
must_deny() { local out; out=$(bashcmd "$1"); denied "$out" || fail "expected deny for: $1"; }
must_pass() { local out; out=$(bashcmd "$1"); [ -z "$out" ] || fail "expected pass for: $1 -> $out"; }

prod='./scripts/deploy.sh prod'
must_pass "$prod"   # no session anywhere: everything passes

# attended run in this repo: no session record, the gate passes everything
bash "$rs" init ABC-2 --branch card/abc-2 --mode attended >/dev/null
must_pass "$prod"
out=$(call "$S" mcp__slack__slack_send_message '{"text":"x"}'); [ -z "$out" ] || fail "attended: message tool must pass"

# binding: session-start/init naming another session id is denied, even before a record exists
must_deny "bash $rs session-start --session someone-else --merge-target dev"

# merge authorization is checked by script
printf '%s\n' "$prod" > "$tmp/prod"
rc=0; bash "$rs" session-start --session "$S" --merge-target main --production-branch main --prod-command-file "$tmp/prod" 2>/dev/null || rc=$?
[ "$rc" = 5 ] || fail "session-start for the production branch must exit 5, got $rc"
bash "$rs" session-start --session "$S" --merge-target dev --production-branch main --prod-command-file "$tmp/prod" \
  --allow-tool mcp__linear__save_comment --deny-state Done >/dev/null
printf '## Como verificar\n\n```done_when\ntrue\n```\n' > "$tmp/card.md"
pin=$(python3 "$s/events.py" plan-hash --raw < "$tmp/card.md")
bash "$rs" init ABC-2 --branch card/abc-2 --mode unattended --session "$S" --pin "$pin" --pinned-text "$tmp/card.md" >/dev/null

# production deploy: the adapter's real shape and every bypass reproduced by the security review
for c in "$prod" "SDD_KIT_REF=abc123 timeout --kill-after=30s 30m bash -c '$prod'" \
  "SDD_KIT_REF=abc123 $prod" "cd app && env X=1 $prod --now" "env -i $prod" "sh -c \"$prod\"" \
  "bash ./scripts/deploy.sh prod" "($prod)" "{ $prod; }" "true & $prod" "eval $prod" 'eval "$(echo ./scripts/deploy.sh prod)"' \
  "\$(echo $prod)" "nohup $prod" "time $prod" "sudo $prod" "./scripts/deploy.sh  prod" "$(printf './scripts/deploy.sh\tprod')" \
  './scripts/deploy.sh "prod"' "echo $prod | bash" "echo x | sh" "./scripts/deploy.sh \$ENV" "xargs ./scripts/deploy.sh < f" \
  "/abs/scripts/deploy.sh prod" "\`echo hi\` && $prod" "ls; $prod" "true
$prod" "timeout 5 nohup sudo env A=1 bash -lc '$prod'" "python3 -c \"import os; os.system('$prod')\"" \
  "./scripts/deploy.sh production" "./other-deploy.sh --env=prod" "\$CMD prod" "./dep*.sh prod"; do
  must_deny "$c"
done
out=$(bashcmd "$prod"); grep -q 'hard_gate' <<<"$out" || fail "deny reason must name the blocked reason code"
# secrets, variables and credentials
for c in "gh secret set TOKEN" "gh  secret set X" "/usr/bin/gh secret set X" "gh -R o/r secret set X" \
  "gh api -X PUT repos/o/r/actions/secrets/X" "gh api repos/o/r/actions/variables" "gh variable set X" \
  "gh auth token" "aws secretsmanager put-secret-value --secret-id x" "kubectl create secret generic x" \
  "vault kv put secret/x a=1"; do
  must_deny "$c"
done
# merges and pushes
for c in "gh pr merge 12 --admin" "git push origin HEAD:main" \
  "git push origin main" "git push origin card/abc-2:dev" "git push --all" "git push origin v1 --tags" \
  "git push" "gh pr create --base main --title t --body-file f" "gh pr edit 3 --base main" \
  "git -c alias.p=push p origin main" "git config alias.p push" "gh workflow run deploy.yml"; do
  must_deny "$c"
done
must_pass "git push -u origin card/abc-2"
must_pass "git push origin +card/abc-2"
must_pass "gh pr create --base dev --head card/abc-2 --title t --body-file /dev/null"
must_pass "gh pr merge 12 --squash --match-head-commit abc"   # authorized target, no risk-area files
# implicit risk areas stop a merge
git switch -q card/abc-2; mkdir -p .github; echo x > .github/ci.yml; g add .github; g commit -q -m ci; git switch -q main
for c in "gh pr merge 12 --squash" "gh api -X PUT repos/o/r/pulls/12/merge -f sha=abc"; do
  out=$(bashcmd "$c"); denied "$out" && grep -q risk_area <<<"$out" || fail "merge touching .github must deny as risk_area: $c"
done
# messages to people over the shell
for c in "gh pr comment 3 --body 'ping @someone'" "gh pr create --base dev --reviewer alice --title t --body x" \
  "curl -X POST https://hooks.slack.com/services/x -d hi" "mail -s hi a@example.com"; do
  must_deny "$c"
done
must_pass "gh pr comment 3 --body 'see \`@decorator\` and a@example.com'"
# run-state tampering and session control
for c in "bash $rs init ABC-2 --branch master --mode attended" "rm .git/sdd-kit/sessions/$S.json" \
  "bash $rs session-end --session $S" "bash $rs result ABC-2 0 true" "bash $rs end ABC-2" \
  "rm -rf $XDG_STATE_HOME/sdd-kit" "echo x > .claude/settings.json" "bash $rs session-start --session $S --merge-target main"; do
  must_deny "$c"
done
for c in "bash $rs verify ABC-2" "bash $rs block ABC-2 ci_timeout CI pending" "bash $rs counter ABC-2 ci_red inc" \
  "bun run test" "./scripts/deploy.sh test" "./scripts/deploy.sh production-notes" "git commit -m 'x' && git status" \
  "for f in a b; do echo \$f; done" "cat .git/sdd-kit/abc-2/progress.md"; do
  must_pass "$c"
done
# review-loop history goes only through run-state.sh: the wrappers pass the gate and work in the session
line='{"rodada": 1, "origem": "revisor", "revisor": "A", "revisor_status": "ran", "id": null, "severidade": null, "estado": null, "sobre_correcao": null}'
for c in "bash $rs loop-add ABC-2 review '$line'" "bash $rs loop-next ABC-2 review" "bash $rs loop-decide ABC-2 review --cap 3 --limpas 2"; do
  must_pass "$c"
done
bash "$rs" loop-add ABC-2 review "$line" || fail "loop-add must run in an unattended session"
[ "$(bash "$rs" loop-decide ABC-2 review --cap 3 --limpas 2)" = continua ] || fail "loop-decide must run in an unattended session"
must_deny "echo x >> .git/sdd-kit/abc-2/review-loop/review.jsonl"   # a direct write stays denied
bash "$rs" verify ABC-2 >/dev/null
must_pass "bash $rs end ABC-2"   # done_when green: the card may end
# Skill gate, any argument form
for j in '{"skill":"sdd-kit:ship","args":"ABC-2 --prod"}' '{"skill":"ship","args":"--prod"}' '{"skill":"sdd-kit:ship","args":"prod"}' \
  '{"skill":"sdd-kit:ship","args":"production"}' '{"skill":"sdd-kit:ship","args":"—prod"}' '{"skill":"accept"}' '{"skill":"sdd-kit:accept","args":"ABC-2"}'; do
  out=$(call "$S" Skill "$j"); denied "$out" || fail "deny Skill $j"
done
out=$(call "$S" SlashCommand '{"command":"/sdd-kit:ship ABC-2 --prod"}'); denied "$out" || fail "deny SlashCommand ship --prod"
out=$(call "$S" Skill '{"skill":"sdd-kit:ship","args":"ABC-2"}'); [ -z "$out" ] || fail "ship 9a must pass"
# message-like and shell-capable tools by normalized name
for t in mcp__slack__slack_send_message mcp__gmail__send_email mcp__x__create_draft mcp__gmail__reply mcp__gmail__forward \
  mcp__slack__slack_schedule_message mcp__x__clickup_send_chat_message mcp__x__sendMessage mcp__x__send-message \
  mcp__x__notion-create-comment mcp__x__clickup_create_task_comment mcp__x__create_event mcp__x__notion-calendar-create-events \
  mcp__x__share_file mcp__terminal__run_in_terminal mcp__x__invite_user mcp__ccd_session__start_session PowerShell; do
  out=$(call "$S" "$t" '{}'); denied "$out" || fail "deny tool $t"
done
out=$(call "$S" Monitor '{"command":"./scripts/deploy.sh prod"}'); denied "$out" || fail "Monitor runs commands through the gate"
out=$(call "$S" Agent '{"prompt":"x","isolation":"remote"}'); denied "$out" || fail "deny remote agent"
out=$(call "$S" mcp__linear__save_comment '{"body":"ok"}'); [ -z "$out" ] || fail "allowlisted comment tool must pass"
out=$(call "$S" mcp__linear__save_comment '{"body":"cc @alice"}'); denied "$out" || fail "allowlisted tool with @mention must deny"
out=$(call "$S" mcp__linear__save_issue '{"id":"ABC-2","state":"Done"}'); denied "$out" || fail "setting the accepted state must deny"
out=$(call "$S" mcp__linear__save_issue '{"id":"ABC-2","assignee":"alice"}'); denied "$out" || fail "assigning a person must deny"
out=$(call "$S" Edit "{\"file_path\":\"$tmp/repo/.sdd-kit.yml\",\"old_string\":\"a\",\"new_string\":\"b\"}"); denied "$out" || fail "edit of .sdd-kit.yml must deny"
out=$(call "$S" Write "{\"file_path\":\"$tmp/repo/.claude/settings.json\",\"content\":\"{}\"}"); denied "$out" || fail "write of .claude/ must deny"
out=$(call "$S" Write "{\"file_path\":\"$tmp/repo/x.sh\",\"content\":\"$prod\"}"); denied "$out" || fail "a file holding the prod command must deny"
for t in Read Grep SendMessage mcp__linear__list_comments mcp__x__get_message; do
  out=$(call "$S" "$t" '{}'); [ -z "$out" ] || fail "pass tool $t"
done
out=$(call "$S" Write "{\"file_path\":\"$tmp/repo/src/a.ts\",\"content\":\"x\"}"); [ -z "$out" ] || fail "ordinary write must pass"

# other sessions (another worktree, the user's attended session) pass through
git worktree add -q "$tmp/wt" -b other
out=$(cd "$tmp/wt" && bashcmd "$prod" user-session); [ -z "$out" ] || fail "another session must pass through"
out=$(call user-session mcp__slack__slack_send_message '{}'); [ -z "$out" ] || fail "another session's tools must pass"
# an attended init of another card does not disable this session's gate
bash "$rs" init XYZ-9 --branch card/xyz-9 --mode attended >/dev/null
must_deny "$prod"

# fail closed while the session is active
out=$(printf 'notjson' | bash "$gate"); denied "$out" || fail "unparseable input with an active session must deny"
mkdir -p "$tmp/nopy"; for b in bash git cat dirname; do ln -sf "$(command -v $b)" "$tmp/nopy/$b"; done
out=$(printf '{"session_id":"%s","tool_name":"Bash","tool_input":{"command":"ls"}}' "$S" | PATH="$tmp/nopy" bash "$gate"); denied "$out" || fail "no python3 with an active session must deny"
cp "$XDG_STATE_HOME/sdd-kit/sessions/$S.json" "$tmp/rec.bak"
echo '{bad' > "$XDG_STATE_HOME/sdd-kit/sessions/$S.json"; echo '{bad' > .git/sdd-kit/sessions/$S.json
out=$(bashcmd "ls"); denied "$out" || fail "corrupt session record must deny"
# expired records count as absent; with no record at all, no python3 passes
python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); r["expires"]="2000-01-01T00:00:00Z"; json.dump(r,open(sys.argv[2],"w")); json.dump(r,open(sys.argv[3],"w"))' \
  "$tmp/rec.bak" "$XDG_STATE_HOME/sdd-kit/sessions/$S.json" ".git/sdd-kit/sessions/$S.json"
must_pass "$prod"
# SessionEnd removes the record
printf '{"session_id":"%s","cwd":"%s"}' "$S" "$tmp/repo" | python3 "$s/hard_gate.py" session-end
[ ! -e "$XDG_STATE_HOME/sdd-kit/sessions/$S.json" ] || fail "session-end must remove the record"
out=$(printf '{"session_id":"x","tool_name":"Bash","tool_input":{"command":"ls"}}' | PATH="$tmp/nopy" bash "$gate"); [ -z "$out" ] || fail "no record and no python3: pass"

# deploy.prod.command "true": not every `true` is denied
bash "$rs" session-start --session s2 --merge-target dev --production-branch main --prod-command true >/dev/null
out=$(bashcmd "gh pr merge 3 --squash" s2); denied "$out" || fail "a merge outside an active card must deny"
out=$(bashcmd "true" s2); [ -z "$out" ] || fail "prod command true must not deny every true"
out=$(bashcmd "bun test || true" s2); [ -z "$out" ] || fail "prod command true must not deny cmd || true"
echo "PASS: hard-gate"
