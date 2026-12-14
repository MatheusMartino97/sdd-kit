#!/usr/bin/env bash
# domain-lint exits 0 on a good <domain_path> and 1 on a bad one, with one message per violation.
set -euo pipefail
lint="$(cd "$(dirname "$0")/.." && pwd)/plugins/sdd-kit/scripts/domain-lint.py"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1"; exit 1; }

# ---- good fixture
good="$tmp/good"; mkdir -p "$good/contexts/billing" "$good/contexts/shipping"
cat > "$good/context-map.yaml" <<'EOF'
---
# contexts and relations
version: 1
contexts:
  - name: billing
    classification: core
    owner: team-a
  - name: shipping
    classification: supporting
  - name: payment-provider
    classification: generic
    external: true
relations:
  - upstream: billing
    downstream: shipping
    pattern: [open-host-service, anticorruption-layer]
    owner: team-a
    contract: "InvoiceIssued: event"   # quoted colon
  - upstream: payment-provider
    downstream: billing
    pattern: conformist
    owner: 'team-a'
EOF
cat > "$good/contexts/billing/CONTEXT.md" <<'EOF'
---
name: billing
strategic_classification:
  domain: core
  evolution: custom built
---
# billing
EOF
printf -- '---\nname: shipping\n---\n# shipping\n' > "$good/contexts/shipping/CONTEXT.md"
cat > "$good/contexts/billing/glossary.md" <<'EOF'
# Billing

## Language

**Invoice**:
A request for payment for an **Order**.
_Avoid_: Bill
_Status_: active

**Bill**:
Old name of **Invoice**.
_Status_: superseded → **Invoice**
EOF
python3 "$lint" "$good" 2>"$tmp/good.err" || { cat "$tmp/good.err"; fail "good fixture: expected exit 0"; }
python3 "$lint" "$good" --level glossary 2>/dev/null || fail "good fixture, level glossary: expected exit 0"
python3 "$lint" "$good" --mermaid 2>/dev/null | grep -q 'billing -->|"open-host-service, anticorruption-layer"| shipping' \
  || fail "mermaid output missing the relation"
printf '{"version": 1, "contexts": [{"name": "billing", "classification": "core"}, {"name": "shipping", "classification": "supporting"}], "relations": []}\n' > "$tmp/map.json"
cp -r "$good" "$tmp/json" && cp "$tmp/map.json" "$tmp/json/context-map.yaml"
python3 "$lint" "$tmp/json" 2>/dev/null || fail "JSON context map: expected exit 0"

# ---- bad fixture: one violation per rule
bad="$tmp/bad"; mkdir -p "$bad/contexts/billing" "$bad/contexts/orphan" "$bad/contexts/shipping"
cat > "$bad/context-map.yaml" <<'EOF'
version: 1
contexts:
  - name: billing
    classification: core
  - name: shipping
    classification: important
  - name: notes
    classification: supporting
relations:
  - upstream: billing
    downstream: shipping
    owner: team-a
  - upstream: billing
    downstream: ghost
    pattern: rest-api
    owner: ""
EOF
printf -- '---\nstrategic_classification:\n  domain: generic\n---\n' > "$bad/contexts/billing/CONTEXT.md"
printf -- '---\nname: shipping\n---\n' > "$bad/contexts/shipping/CONTEXT.md"
cat > "$bad/contexts/billing/glossary.md" <<'EOF'
**Invoice**:
No status.

**Bill**:
_Status_: superseded

**Charge**:
_Status_: superseded → **Fee**

**Credit**:
_Status_: retired

**Credit**:
_Status_: active
EOF
rc=0; python3 "$lint" "$bad" 2>"$tmp/bad.err" || rc=$?
[ "$rc" = 1 ] || fail "bad fixture: expected exit 1, got $rc"
for rule in context-class context-dir context-doc context-drift relation-ends relation-pattern relation-owner \
            term-status term-target term-duplicate; do
  grep -q ": $rule: " "$tmp/bad.err" || { cat "$tmp/bad.err"; fail "bad fixture: no '$rule' violation"; }
done
[ "$(grep -c ': term-status: ' "$tmp/bad.err")" = 3 ] || fail "bad fixture: expected 3 term-status violations"

# ---- parse errors and usage
printf 'contexts:\n  - name: a\n    classification: &x core\n' > "$tmp/anchor.yaml"
mkdir -p "$tmp/anchor" && mv "$tmp/anchor.yaml" "$tmp/anchor/context-map.yaml"
rc=0; python3 "$lint" "$tmp/anchor" 2>"$tmp/anchor.err" || rc=$?
[ "$rc" = 1 ] && grep -q 'map-parse' "$tmp/anchor.err" || fail "anchor: expected map-parse and exit 1"
mkdir -p "$tmp/empty"
rc=0; python3 "$lint" "$tmp/empty" 2>/dev/null || rc=$?
[ "$rc" = 1 ] || fail "missing context-map.yaml at level full: expected exit 1"
python3 "$lint" "$tmp/empty" --level glossary 2>/dev/null || fail "empty dir at level glossary: expected exit 0"
rc=0; python3 "$lint" "$tmp/nope" 2>/dev/null || rc=$?
[ "$rc" = 1 ] || fail "missing directory: expected exit 1"
rc=0; python3 "$lint" "$good" --level bogus 2>/dev/null || rc=$?
[ "$rc" = 1 ] || fail "bad argument: expected exit 1"
echo "PASS: domain-lint"
