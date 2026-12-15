#!/usr/bin/env bash
# merge-auth.py: a standing merge authorization holds only on an exact repo key (with host) and target,
# never for the production branch, never for a repo without a host remote; --unattended also needs
# autonomy: unattended. Block and flow YAML styles are read. No network.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
m="$root/plugins/sdd-kit/scripts/merge-auth.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: merge-auth: $1"; exit 1; }
cfg="$tmp/config.yml"
cat > "$cfg" <<'Y'
# user config
version: 1
autonomy: unattended
merge_authorizations:
  - repo: github.com/example/app
    target: dev
    granted: "2026-12-15"
    words: "pode mergear na dev: sem perguntar"
  - {repo: gitlab.com/example/app, target: main, granted: "2026-12-15", words: "ok"}
Y
ok() { python3 "$m" check --config "$cfg" "$@" >/dev/null 2>&1 || fail "expected authorized: $*"; }
no() { if python3 "$m" check --config "$cfg" "$@" >/dev/null 2>&1; then fail "expected refused: $*"; fi; }
ok --repo-key github.com/example/app --target dev --production-branch main --unattended
out=$(python3 "$m" check --config "$cfg" --repo-key github.com/example/app --target dev --production-branch main)
[ "$(python3 -c 'import json,sys;print(json.loads(sys.argv[1])["words"])' "$out")" = "pode mergear na dev: sem perguntar" ] || fail "entry words verbatim"
no --repo-key github.com/example/app --target Dev --production-branch main
no --repo-key github.com/example/app2 --target dev --production-branch main
no --repo-key gitlab.com/example/app --target dev --production-branch main          # host is part of the key
no --repo-key github.com/example/app --target dev --production-branch dev           # the production branch
no --repo-key gitlab.com/example/app --target main                                  # main with no production_branch set
ok --repo-key gitlab.com/example/app --target main --production-branch none          # waived: nothing deploys from it
no --repo-key local/app --target dev --production-branch main                        # no host remote, no key
no --repo-key "" --target dev
sed -i 's/autonomy: unattended/autonomy: attended/' "$cfg"
no --repo-key github.com/example/app --target dev --production-branch main --unattended
ok --repo-key github.com/example/app --target dev --production-branch main
SDD_KIT_CONFIG="$tmp/missing.yml" python3 "$m" check --repo-key github.com/example/app --target dev --production-branch main >/dev/null 2>&1 \
  && fail "no user config: refused"
echo "PASS: merge-auth"
