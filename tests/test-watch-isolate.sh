#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/repo/.loop-enginner/state"
cat > "$TMP/bin/git" <<'EOF'
#!/usr/bin/env bash
printf 'executou\n' >> "$GIT_PROBE"
printf ' M arquivo\n'
EOF
chmod +x "$TMP/bin/git"
export PATH="$TMP/bin:$PATH" GIT_PROBE="$TMP/git-executou"
export LOOP_ENGINNER_LIB_ONLY=1
source "$ROOT/lib/loop-watch.sh"
REPO="$TMP/repo"
declare -A META=([isolate]=bwrap)
got="$(watch_dirty_count)"
if [ -e "$GIT_PROBE" ] || [ "$got" != '—' ]; then
  printf 'FAIL: painel isolado executou git ou informou contagem como conhecida\n' >&2
  exit 1
fi
META[isolate]=off
STATE_DIR="$REPO/.loop-enginner/state"
printf 'pendente\n' > "$STATE_DIR/isolate.alert"
got="$(watch_dirty_count)"
if [ -e "$GIT_PROBE" ] || [ "$got" != '—' ]; then
  printf 'FAIL: painel com alerta executou git ou informou contagem como conhecida\n' >&2
  exit 1
fi
rm "$STATE_DIR/isolate.alert"
got="$(watch_dirty_count)"
[ -e "$GIT_PROBE" ] && [ "$got" = 1 ] || { printf 'FAIL: contagem normal indisponivel\n' >&2; exit 1; }
printf 'ok: painel isolado nao executa git; painel normal mantem contagem\n'
