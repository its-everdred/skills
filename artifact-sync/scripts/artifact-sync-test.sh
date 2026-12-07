#!/usr/bin/env bash
# Self-check: each artifact-sync subcommand routes its bridge call to the right account, with a stub bridge.
set -euo pipefail
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
cat > "$T/stub.sh" <<'STUB'
#!/usr/bin/env bash
echo "${ARTIFACT_BRIDGE_CONFIG_DIR:-default}|$*" >> "$STUB_LOG"
if [ "$1" = "-o" ]; then printf '<!DOCTYPE html><html></html>\n' > "$2"; else echo "https://claude.ai/artifact/new"; fi
STUB
chmod +x "$T/stub.sh"
export STUB_LOG="$T/log" ARTIFACT_BRIDGE_SCRIPT="$T/stub.sh"
S="$(dirname "$0")/artifact-sync.sh"
fail() { echo "FAIL $1"; exit 1; }

"$S" read --account /acct/y --out "$T/p.html" https://claude.ai/artifact/abc >/dev/null
grep -q '^/acct/y|-o .* read https://claude.ai/artifact/abc' "$T/log" || fail "read account"
grep -q 'DOCTYPE' "$T/p.html" || fail "read file"
[ "$(wc -l < "$T/log" | tr -d " ")" = 1 ] || fail "read must make exactly one bridge call"

: > "$T/log"
out="$("$S" write --account default --update https://claude.ai/artifact/dest "$T/p.html")"
[ "$out" = "https://claude.ai/artifact/new" ] || fail "write url: $out"
grep -q '^default|-f .*p.html first read https://claude.ai/artifact/dest' "$T/log" || fail "write update"

: > "$T/log"
"$S" copy --from default --to /acct/z https://claude.ai/artifact/abc >/dev/null
grep -q '^default|-o' "$T/log" && grep -q '^/acct/z|-f .* publish page.html as a new artifact' "$T/log" || fail "copy routing"

"$S" copy --from /a --to /a https://x 2>/dev/null && fail "same account accepted"
echo "ok"
