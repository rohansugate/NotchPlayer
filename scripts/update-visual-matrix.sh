#!/bin/bash
# Rebuild the lyric style visual-matrix fingerprints after an intentional
# visual change. The matrix itself lives in NotchPlayerChecks/VisualMatrix.swift;
# this script only records the new hashes in VisualMatrixBaselines.swift.
set -euo pipefail

# A capture run must cover every case; never inherit a debugging filter
# from the caller and write a partial baseline.
unset NP_VISUAL_MATRIX_FILTER

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

LOG="$(mktemp -t np-visual-matrix.XXXXXX)"
STUB_LOG="$(mktemp -t np-visual-stub.XXXXXX)"
STUB_PID=""
cleanup() {
    if [ -n "$STUB_PID" ]; then
        kill "$STUB_PID" 2>/dev/null || true
    fi
    rm -f "$LOG" "$STUB_LOG"
}
trap cleanup EXIT

if ! curl -fsS http://127.0.0.1:8787/update.json >/dev/null 2>&1; then
    node server/stub-api.mjs >"$STUB_LOG" 2>&1 &
    STUB_PID=$!
    for _ in $(seq 1 20); do
        curl -fsS http://127.0.0.1:8787/update.json >/dev/null 2>&1 && break
        sleep 0.1
    done
fi

swift build -c debug --product NotchPlayerChecks
NP_PRINT_VISUAL_MATRIX=1 ./.build/debug/NotchPlayerChecks >"$LOG"

COUNT="$(grep -c '^matrix ' "$LOG" || true)"
if [ "$COUNT" -eq 0 ]; then
    echo "visual matrix: no cases were recorded" >&2
    exit 1
fi

{
    echo 'import Foundation'
    echo ''
    echo '/// Stable fingerprints for the lyric style visual matrix.'
    echo '///'
    echo '/// `SelfTest.checkVisualMatrix` renders every case and compares its downsampled'
    echo '/// ink fingerprint with this table. Regenerate it after an intentional visual'
    echo '/// change with `scripts/update-visual-matrix.sh`; unintentional movement,'
    echo '/// clipping, missing styles or blank renders then fail the normal selftest.'
    echo 'enum VisualMatrixBaselines {'
    echo '    static let fingerprints: [String: UInt64] = ['
    awk '/^matrix / { printf "        \"%s\": %s,\n", $2, $3 }' "$LOG"
    echo '    ]'
    echo '}'
} >Sources/NotchPlayerChecks/VisualMatrixBaselines.swift

# Rebuild so the next selftest uses the table that was just written.
swift build -c debug --product NotchPlayerChecks

echo "visual matrix: recorded $COUNT fingerprints"
