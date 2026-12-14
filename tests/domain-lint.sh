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
# ---- helper: <dir> must exit 1 with a <rule> violation and no traceback
expect() { # expect <name> <dir> <rule> [args...]
  local name="$1" dir="$2" rule="$3"; shift 3
  local rc=0; python3 "$lint" "$dir" "$@" 2>"$tmp/x.err" >/dev/null || rc=$?
  [ "$rc" = 1 ] || { cat "$tmp/x.err"; fail "$name: expected exit 1, got $rc"; }
  ! grep -q Traceback "$tmp/x.err" || { cat "$tmp/x.err"; fail "$name: traceback"; }
  grep -q ": $rule: " "$tmp/x.err" || { cat "$tmp/x.err"; fail "$name: no '$rule' violation"; }
}
mapdir() { # mapdir <name>; the map text on stdin
  mkdir -p "$tmp/$1"; cat > "$tmp/$1/context-map.yaml"; echo "$tmp/$1"
}

# ---- context-name: bad slug, duplicate, non-mapping entry
d="$(mapdir names <<'EOF'
version: 1
contexts:
  - name: Billing_Core
    classification: core
    external: true
  - name: ok
    classification: core
    external: true
  - name: ok
    classification: core
    external: true
  - just-a-string
EOF
)"
expect names "$d" context-name
[ "$(grep -c ': context-name: ' "$tmp/x.err")" = 3 ] || { cat "$tmp/x.err"; fail "names: expected 3 context-name violations"; }

# ---- term-target: a term superseded by itself
mkdir -p "$tmp/self/contexts/a"
printf '**Bill**:\n_Status_: superseded → **Bill**\n' > "$tmp/self/contexts/a/glossary.md"
expect self-supersede "$tmp/self" term-target --level glossary
grep -q 'superseded by itself' "$tmp/x.err" || fail "self-supersede: wrong message"

# ---- YAML subset rejections
d="$(mapdir tab <<EOF
version: 1
contexts:
$(printf '\t')- name: a
EOF
)"
expect tab-indent "$d" map-parse
grep -q 'tab in indentation' "$tmp/x.err" || fail "tab-indent: wrong message"
d="$(mapdir dupkey <<'EOF'
version: 1
version: 1
EOF
)"
expect duplicate-key "$d" map-parse
grep -q 'duplicate key' "$tmp/x.err" || fail "duplicate-key: wrong message"
d="$(mapdir docs <<'EOF'
---
version: 1
---
version: 1
EOF
)"
expect multiple-documents "$d" map-parse
grep -q 'multiple documents' "$tmp/x.err" || fail "multiple-documents: wrong message"
d="$(mapdir flowmap <<'EOF'
version: 1
contexts:
  - {name: a, classification: core}
EOF
)"
expect flow-mapping "$d" map-parse
grep -q 'flow mappings' "$tmp/x.err" || fail "flow-mapping: wrong message"

# ---- top-level keys and version
d="$(mapdir topkey <<'EOF'
version: 1
contexts: []
relations: []
teams: []
EOF
)"
expect unknown-key "$d" map-parse
grep -q "unknown top-level key 'teams'" "$tmp/x.err" || fail "unknown-key: wrong message"
d="$(mapdir v2 <<'EOF'
version: 2
contexts: []
EOF
)"
expect version-2 "$d" map-parse
grep -q 'version must be 1' "$tmp/x.err" || fail "version-2: wrong message"
d="$(mapdir vtrue <<'EOF'
version: true
EOF
)"
expect version-true "$d" map-parse

# ---- a non-scalar relation end is a violation, never a traceback (also with --mermaid)
d="$(mapdir listend <<'EOF'
version: 1
contexts:
  - name: a
    classification: core
    external: true
  - name: b
    classification: core
    external: true
relations:
  - upstream: [a, b]
    downstream: b
    pattern: [conformist, [x]]
    owner: [team]
EOF
)"
expect list-end-parse "$d" map-parse
sed -i 's/pattern: \[conformist, \[x\]\]/pattern: conformist/' "$d/context-map.yaml"
expect list-end "$d" relation-ends
grep -q 'not a single context name' "$tmp/x.err" || fail "list-end: wrong message"
expect list-end-owner "$d" relation-owner
expect list-end-mermaid "$d" relation-ends --mermaid

# ---- --require-terms and --mermaid with --level glossary
expect no-terms "$tmp/empty" no-terms --level glossary --require-terms
python3 "$lint" "$good" --level glossary --require-terms 2>/dev/null || fail "good fixture, --require-terms: expected exit 0"
rc=0; python3 "$lint" "$good" --level glossary --mermaid 2>"$tmp/x.err" || rc=$?
[ "$rc" = 1 ] && grep -q -- '--mermaid needs --level full' "$tmp/x.err" || fail "--mermaid with --level glossary: expected exit 1 and a message"
echo "PASS: domain-lint"
