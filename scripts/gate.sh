#!/usr/bin/env bash
# The kit's own gate: every check must exit 0. Run at the repo root.
set -euo pipefail
cj() { uvx -q check-jsonschema==0.40.0 "$@"; }
cj --check-metaschema schema/*.json
diff -r schema/ plugins/sdd-kit/schema/ -x examples
cj --schemafile schema/sdd-kit.schema.json schema/examples/sdd-kit.yml schema/examples/sdd-kit-pr-only.yml .sdd-kit.yml
cj --schemafile schema/user-config.schema.json schema/examples/user-config.yml
for f in schema/examples/invalid/*.yml; do
  if cj --schemafile schema/sdd-kit.schema.json "$f" >/dev/null 2>&1; then echo "gate: $f should be rejected" >&2; exit 1; fi
done
bash tests/card-cleanup.sh
bash tests/calibration.sh
bash tests/domain-lint.sh
python3 scripts/sdd-kit-domain-lint.py docs/domain --level glossary
cmp -s scripts/sdd-kit-domain-lint.py plugins/sdd-kit/scripts/domain-lint.py || { echo "gate: scripts/sdd-kit-domain-lint.py differs from the plugin copy" >&2; exit 1; }
if git ls-files | grep -E '\.(mp4|webm|gif)$'; then echo "gate: video or gif committed (design 10.6)" >&2; exit 1; fi
claude plugin validate . >/dev/null
for p in plugins/*/; do claude plugin validate "$p" >/dev/null; done
gitleaks git --no-banner --redact --config .gitleaks.toml . 2>&1 | tail -1
echo "gate: green"
