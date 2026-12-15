#!/usr/bin/env bash
# The kit's own gate: every check must exit 0. Run at the repo root.
set -euo pipefail
for tool in uvx claude gitleaks python3; do
  command -v "$tool" >/dev/null || { echo "gate: $tool not found on PATH (the gate needs uvx, claude, gitleaks 8.30.1 and python3)" >&2; exit 1; }
done
cj() { uvx -q check-jsonschema==0.40.0 "$@"; }
cj --check-metaschema schema/*.json
diff -r schema/ plugins/sdd-kit/schema/ -x examples
cj --schemafile schema/sdd-kit.schema.json schema/examples/sdd-kit.yml schema/examples/sdd-kit-pr-only.yml .sdd-kit.yml
cj --schemafile schema/user-config.schema.json schema/examples/user-config.yml
cj --schemafile schema/run.schema.json schema/examples/run.json
rejects() { # rejects <schema> <files...>: each file must fail with validation errors, and there must be files
  local schema=$1 f out; shift
  [ $# -gt 0 ] || { echo "gate: no invalid examples for $schema" >&2; exit 1; }
  for f; do
    if out=$(cj --schemafile "$schema" "$f" 2>&1); then echo "gate: $f should be rejected" >&2; exit 1; fi
    grep -qi "validation errors" <<<"$out" || { echo "gate: $f: check failed for another reason: $out" >&2; exit 1; }
  done
}
shopt -s nullglob
rejects schema/run.schema.json schema/examples/invalid/run-*.json
rejects schema/user-config.schema.json schema/examples/invalid/user-config-*.yml
shopt -u nullglob
for f in schema/examples/invalid/*.yml; do
  if cj --schemafile schema/sdd-kit.schema.json "$f" >/dev/null 2>&1; then echo "gate: $f should be rejected" >&2; exit 1; fi
done
shopt -s nullglob
rejects schema/user-config.schema.json schema/examples/invalid-user/*.yml
shopt -u nullglob
bash tests/run-all.sh
python3 plugins/sdd-kit/scripts/domain-lint.py docs/domain --level glossary --require-terms
files=$(git ls-files)
if grep -E '\.(mp4|webm|gif)$' <<<"$files"; then echo "gate: video or gif committed (design 10.6)" >&2; exit 1; fi
# Optional private denylist (terms that must never be committed). The file lives outside the repo;
# a hit prints file:line only, never the matched term.
denylist="${SDD_KIT_DENYLIST:-$HOME/.config/sdd-kit/denylist.txt}"
if [ -f "$denylist" ]; then
  hits=$(git ls-files -z | xargs -0 grep -n -i -I -F -f "$denylist" -- | cut -d: -f1,2 || true)
  if [ -n "$hits" ]; then echo "gate: denylisted term found at:" >&2; echo "$hits" >&2; exit 1; fi
  echo "denylist: clean"
else
  echo "denylist: skipped (no file)"
fi
claude plugin validate . >/dev/null
for p in plugins/*/; do claude plugin validate "$p" >/dev/null; done
claude plugin validate third-party >/dev/null
gitleaks git --no-banner --redact --config .gitleaks.toml . 2>&1 | tail -1
echo "gate: green"
