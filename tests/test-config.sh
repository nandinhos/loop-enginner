#!/usr/bin/env bash
# Testes do comando 'loop-enginner config' e integracao com run/status.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
assert() { "$@" >/dev/null 2>&1 || fail "assert falhou: $*"; }
assert_not() { ! "$@" >/dev/null 2>&1 || fail "assert_not falhou: $*"; }

mkdir -p "$REPO"
git -C "$REPO" init -q
git -C "$REPO" config user.email "test@example.invalid"
git -C "$REPO" config user.name "Loop Test"
printf 'base\n' > "$REPO/base.txt"
git -C "$REPO" add base.txt
git -C "$REPO" commit -qm "base"

bash "$CLI" install --target "$REPO" >/dev/null

# 1. loop-enginner config gera .loop-enginner/config.env com os parametros
bash "$CLI" config --target "$REPO" \
  --engine agy \
  --model gemini-3.8-flash-high \
  --effort high \
  --fallback-chain "agy opencode" \
  --test-cmd "test -s configured.txt" >/dev/null

CFG="$REPO/.loop-enginner/config.env"
assert test -f "$CFG"
actual="$(bash -c 'source "$1"; printf "%s|%s|%s|%s|%s" "$LOOP_ENGINNER_ENGINE" "$LOOP_ENGINNER_AGY_MODEL" "$LOOP_ENGINNER_AGY_EFFORT" "$LOOP_ENGINNER_FALLBACK_CHAIN" "$LOOP_ENGINNER_TEST_CMD"' _ "$CFG")"
[ "$actual" = 'agy|gemini-3.8-flash-high|high|agy opencode|test -s configured.txt' ] || fail "config gerada nao corresponde aos parametros"
printf 'ok: config grava .loop-enginner/config.env com variaveis esperadas\n'

# 2. loop-enginner status reflete a configuracao persistida
status_out="$(bash "$CLI" status --target "$REPO")"
assert grep -q 'config:   engine=agy modelo=gemini-3.8-flash-high esforço=high fallback=agy opencode' <<< "$status_out"
printf 'ok: status exibe configuracao persistida\n'

# 3. loop-enginner run carrega o config.env automaticamente sem flags de CLI
BIN_MOCK="$TMP/bin"
mkdir -p "$BIN_MOCK"
cat > "$BIN_MOCK/agy" <<'EOF'
#!/usr/bin/env bash
# Mock do agy capturando parametros recebidos
printf 'MOCK_AGY: args=%s\n' "$*" >> "$MOCK_LOG"
printf '%s\n' "$*" > configured.txt
printf 'ok\n'
exit 0
EOF
chmod +x "$BIN_MOCK/agy"
# A cadeia "agy opencode" faz o preflight exigir os dois providers no PATH;
# o mock falha se o fallback for invocado sem necessidade.
cat > "$BIN_MOCK/opencode" <<'EOF'
#!/usr/bin/env bash
printf 'provider de fallback invocado inesperadamente\n' >&2
exit 99
EOF
chmod +x "$BIN_MOCK/opencode"

cat > "$REPO/.loop-enginner/PHASES.md" <<'EOF'
# Test Phases

## Phase 1: Test Phase Config
- [ ] Implementar algo
EOF

export MOCK_LOG="$TMP/mock_agy.log"
PATH="$BIN_MOCK:/usr/bin:/bin" bash "$CLI" run --target "$REPO" --no-supervise --no-verify > "$TMP/run.log" 2>&1 \
  || { cat "$TMP/run.log"; fail 'run configurado falhou'; }

assert test -f "$MOCK_LOG"
mock_content="$(cat "$MOCK_LOG")"
assert grep -q -- '--model gemini-3.8-flash-high' <<< "$mock_content"
assert grep -q -- '--effort high' <<< "$mock_content"
assert grep -q $'META\tstatus\tfinished' "$REPO/.loop-enginner/state/run.tsv"
[ "$(git -C "$REPO" rev-list --count HEAD)" -eq 2 ] || fail 'run configurado sem commit de fase'
printf 'ok: run carrega config.env e repassa modelo/esforco ao provider\n'

# 4. CLI flags tem precedencia sobre config.env
rm -f "$MOCK_LOG"
PATH="$BIN_MOCK:/usr/bin:/bin" bash "$CLI" run --target "$REPO" --no-supervise --no-verify \
  --from 1 --model "gemini-3.8-flash-low" --effort "low" > "$TMP/override.log" 2>&1 \
  || { cat "$TMP/override.log"; fail 'run com override falhou'; }

assert test -f "$MOCK_LOG"
mock_content="$(cat "$MOCK_LOG")"
assert grep -q -- '--model gemini-3.8-flash-low' <<< "$mock_content"
assert grep -q -- '--effort low' <<< "$mock_content"
assert grep -q $'META\tstatus\tfinished' "$REPO/.loop-enginner/state/run.tsv"
[ "$(git -C "$REPO" rev-list --count HEAD)" -eq 3 ] || fail 'override nao produziu segundo commit'
printf 'ok: flags de CLI sobrepoem modelo e esforco do config.env\n'

# Falha de teste nao pode produzir commit ou estado de sucesso.
if PATH="$BIN_MOCK:/usr/bin:/bin" bash "$CLI" run --target "$REPO" --no-supervise --no-verify \
  --from 1 --max-cycles 1 --test-cmd false > "$TMP/negative.log" 2>&1; then
  fail 'run com teste vermelho retornou sucesso'
fi
assert_not grep -q $'META\tstatus\tfinished' "$REPO/.loop-enginner/state/run.tsv"
[ "$(git -C "$REPO" rev-list --count HEAD)" -eq 3 ] || fail 'falha criou commit'
printf 'ok: teste vermelho nao conclui nem cria commit\n'

# 5. uninstall preserva config.env por padrao, --purge remove
bash "$CLI" uninstall --target "$REPO" >/dev/null
assert test -f "$CFG"
bash "$CLI" uninstall --target "$REPO" --purge >/dev/null
assert_not test -f "$CFG"
printf 'ok: uninstall preserva config.env e --purge remove\n'
