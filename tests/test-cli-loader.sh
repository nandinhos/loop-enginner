#!/usr/bin/env bash
# A CLI resolve configuracao antes de escolher supervisor, sem provider real.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
mkdir -p "$TMP/repo/.loop-enginner" "$TMP/home/lib"
git -C "$TMP/repo" init -q
cp "$ROOT/lib/config.sh" "$TMP/home/lib/config.sh"
cat > "$TMP/home/lib/loop.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
source "$LOOP_ENGINNER_HOME/lib/config.sh"
loop_config_load "$PWD/.loop-enginner/config.env"
printf 'loop|%s|%s|%s\n' "$LOOP_ENGINNER_ENGINE" "$LOOP_ENGINNER_MAX_RECOVERIES" "$LOOP_ENGINNER_TEST_CMD" >> "$CALL_LOG"
EOF
cat > "$TMP/home/lib/supervisor.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
source "$LOOP_ENGINNER_HOME/lib/config.sh"
loop_config_load "$PWD/.loop-enginner/config.env"
printf 'supervisor|%s|%s|%s\n' "$LOOP_ENGINNER_ENGINE" "$LOOP_ENGINNER_MAX_RECOVERIES" "$LOOP_ENGINNER_TEST_CMD" >> "$CALL_LOG"
EOF
chmod +x "$TMP/home/lib/loop.sh" "$TMP/home/lib/supervisor.sh"
cat > "$TMP/repo/.loop-enginner/config.env" <<'EOF'
LOOP_ENGINNER_ENGINE=agy
LOOP_ENGINNER_SUPERVISE=off
LOOP_ENGINNER_MAX_RECOVERIES=0
LOOP_ENGINNER_TEST_CMD='valor literal $HOME'
printf 'load\n' >> "$LOAD_LOG"
EOF
export LOOP_ENGINNER_HOME="$TMP/home" CALL_LOG="$TMP/calls" LOAD_LOG="$TMP/loads"
bash "$CLI" run --target "$TMP/repo"
grep -qxF 'loop|agy|0|valor literal $HOME' "$CALL_LOG" || fail 'arquivo nao configurou dispatch/valores'
[ "$(wc -l < "$LOAD_LOG")" -eq 1 ] || fail 'config foi executada novamente pelo filho'
LOOP_ENGINNER_SUPERVISE=on LOOP_ENGINNER_ENGINE=codex LOOP_ENGINNER_MAX_RECOVERIES=2 \
  LOOP_ENGINNER_TEST_CMD='' bash "$CLI" run --target "$TMP/repo"
grep -qxF 'supervisor|codex|2|' "$CALL_LOG" || fail 'ambiente nao prevaleceu ou vazio ignorado'
LOOP_ENGINNER_SUPERVISE=on bash "$CLI" run --target "$TMP/repo" --no-supervise
[ "$(tail -n 1 "$CALL_LOG")" = 'loop|agy|0|valor literal $HOME' ] || fail 'flag nao prevaleceu sobre ambiente'
before="$(wc -l < "$CALL_LOG")"
printf 'if broken\n' > "$TMP/repo/.loop-enginner/config.env"
if bash "$CLI" run --target "$TMP/repo" > "$TMP/malformed.log" 2>&1; then fail 'config sintaticamente invalida aceita'; fi
[ "$(wc -l < "$CALL_LOG")" -eq "$before" ] || fail 'dispatch executou com config invalida'
printf 'ok: arquivo configura supervisor; flags > ambiente > arquivo; source unico; malformed recusado\n'
