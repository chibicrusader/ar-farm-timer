#!/usr/bin/env bash
# Prune the push server's delivery log (deliveries table) on the REMOTE
# production D1 database while the Worker is PAUSED (crons=[]), so the
# privacy-page promise "delivery logs are deleted after 7 days" keeps holding.
# Same rule as pruneLog() in src/index.js: DELETE rows with sent_at older
# than 7 days (sent_at is epoch ms). Touches no other table, deploys nothing.
#
# Usage:  bash scripts/prune-logs-while-paused.sh
# Auth:   uses the `wrangler login` (OAuth) session, like scripts/deploy.sh.
#         CLOUDFLARE_API_TOKEN is ignored by default. Set USE_API_TOKEN=1 to use it.
# Node:   wrangler needs Node 22+. If the system node is older this re-runs
#         itself under `npx -y -p node@22`.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

if ! node -e 'process.exit(+process.versions.node.split(".")[0] >= 22 ? 0 : 1)'; then
  [[ -z "${_PRUNE_REEXEC:-}" ]] || { echo "Node.js 22+ is needed (wrangler)" >&2; exit 1; }
  # Run npx outside this dir: .npmrc engine-strict would refuse under old Node.
  N22=$(cd /tmp && npx -y -p node@22 node -e 'console.log(require("path").dirname(process.execPath))')
  PATH="$N22:$PATH" _PRUNE_REEXEC=1 exec bash "$0" "$@"
fi
[[ -x node_modules/.bin/wrangler ]] || npm ci --no-fund >/dev/null

wrangler() {
  if [[ "${USE_API_TOKEN:-0}" == 1 ]]; then npx --no-install wrangler "$@"
  else env -u CLOUDFLARE_API_TOKEN npx --no-install wrangler "$@"; fi
}
# Run one SQL statement remotely; print the first result row as JSON.
q() {
  local out
  out=$(wrangler d1 execute DB --remote --json --command "$1" 2>&1) \
    || { echo "wrangler d1 execute failed:" >&2; echo "$out" >&2; exit 1; }
  node -e '
    const s = require("fs").readFileSync(0, "utf8"); const j = JSON.parse(s.slice(s.indexOf("[")));
    if (!j[0] || !j[0].success) { console.error(s); process.exit(1); }
    console.log(JSON.stringify({ row: (j[0].results || [])[0] || {}, changes: j[0].meta.changes }));' <<<"$out"
}
field() { node -e 'const o=JSON.parse(process.argv[1]); const v=process.argv[2].split(".").reduce((a,k)=>a?.[k],o); console.log(v ?? "")' "$1" "$2"; }
fmt_ms() { [[ -n "$1" ]] && TZ=UTC date -d "@$(( $1 / 1000 ))" '+%Y-%m-%d %H:%M:%S %Z' || echo "none"; }

CUT=$(node -e 'console.log(Date.now() - 7 * 24 * 3600 * 1000)')
BEFORE=$(q "SELECT COUNT(*) AS total, SUM(sent_at < $CUT) AS expired FROM deliveries")
DEL=$(q "DELETE FROM deliveries WHERE sent_at < $CUT")
AFTER=$(q "SELECT COUNT(*) AS total, MIN(sent_at) AS oldest FROM deliveries")

echo "deliveries prune: total_before=$(field "$BEFORE" row.total) deleted=$(field "$DEL" changes)" \
     "remaining=$(field "$AFTER" row.total) oldest_remaining=$(fmt_ms "$(field "$AFTER" row.oldest)")" \
     "cutoff=$(fmt_ms "$CUT")"
