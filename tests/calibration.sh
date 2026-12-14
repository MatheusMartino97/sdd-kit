#!/usr/bin/env bash
# calibration.py turns event blocks into retro metrics.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
ev() { printf '<!-- sdd-kit:event v1 -->\\nkit: 0.3.0 · cmd: %s · state: %s · track: %s · proposed: %s · confirmed: %s%s' "$@"; }
cat > "$tmp/in.json" <<JSON
[{"card":"pr-1","comments":[
 {"body":"$(ev flow captured fix fix fix '')","created_at":"2026-12-14T10:00:00Z"},
 {"body":"$(ev build in_progress fix fix fix '')","created_at":"2026-12-14T10:05:00Z"},
 {"body":"$(ev review in_review fix fix fix '\noutcome: {review_blocker: 1, rework: 0, test_env_bug: 0}')","created_at":"2026-12-14T11:00:00Z"},
 {"body":"$(ev 'ship --prod' released fix fix fix '')","created_at":"2026-12-14T12:05:00Z"},
 {"body":"plain comment","created_at":"2026-12-14T12:06:00Z"}]},
 {"card":"pr-2","comments":[
 {"body":"$(ev flow captured standard fix standard '\nchange: {from: fix, to: standard, reason: user_choice}')","created_at":"2026-12-14T10:00:00Z"},
 {"body":"$(ev build in_progress standard fix standard '\nchange: {from: standard, to: architecture, reason: size}')","created_at":"2026-12-14T10:30:00Z"}]}]
JSON
out="$(python3 "$root/plugins/sdd-kit/scripts/calibration.py" "$tmp/in.json")"
echo "$out" | python3 -c '
import json,sys; d=json.load(sys.stdin)
assert d["cards"]==2, d
assert d["confirmed_without_change_pct"]==50.0, d
assert d["changes_by_reason"]=={"user_choice":1,"size":1}, d
assert d["reclassified_mid_work_pct"]==50.0, d
assert d["review_blockers_by_track"]["fix"]==1, d
assert d["median_lead_time_hours_by_track"]=={"fix":2.0}, d
' || fail "metrics: $out"
echo "PASS: calibration"
