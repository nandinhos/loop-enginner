#!/usr/bin/env bash
# Caixa ENGINE do painel: modelo e esforco em uso, do implementador e do
# verificador, e o META verify_mode que o run.tsv publica para ela.
# Mock no PATH (nunca chama engine real).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap '[ -n "${KEEP_TMP:-}" ] || rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
export LC_ALL=C.UTF-8

mkdir -p "$TMP/bin"
cat > "$TMP/bin/claude" <<'MOCK'
#!/usr/bin/env bash
mode=impl
for a in "$@"; do [ "$a" != --tools ] || mode=verify; done
[ "$mode" = verify ] || printf 'ok\n' > result.txt
printf 'LOOP-TASK 1 DONE\nTASK 1: DONE\n'
printf '%s\n' '{"type":"result","is_error":false,"result":"TASK 1: DONE"}'
MOCK
chmod +x "$TMP/bin/claude"

new_repo() {
  git_init_repo "$1"
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$1/PHASES.md"
  git -C "$1" add PHASES.md
  git -C "$1" commit -qm base
}

# loop_run REPO [args do run...]
loop_run() {
  local repo="$1"; shift
  (
    cd "$repo"
    env PATH="$TMP/bin:/usr/bin:/bin" \
      bash "$ROOT/bin/loop-enginner" run --no-supervise --engine claude \
        --max-cycles 1 --debug-rounds 0 "$@" PHASES.md > "$repo.log" 2>&1
  )
}

meta() { awk -F '\t' -v k="$2" '$1 == "META" && $2 == k { print $3 }' "$1/.loop-enginner/state/run.tsv"; }

frame() {
  env LOOP_ENGINNER_WATCH_COLS=120 LOOP_ENGINNER_WATCH_LINES=40 \
    bash "$ROOT/lib/loop-watch.sh" --once --no-color "$1"
}

# --- META verify_mode no run.tsv ---------------------------------------------
for mode in always auto; do
  new_repo "$TMP/mode-$mode"
  LOOP_ENGINNER_VERIFY="$mode" loop_run "$TMP/mode-$mode" --test-cmd 'test -s result.txt' \
    || { cat "$TMP/mode-$mode.log"; fail "run com verify $mode falhou"; }
  [ "$(meta "$TMP/mode-$mode" verify_mode)" = "$mode" ] \
    || fail "META verify_mode deveria ser $mode: '$(meta "$TMP/mode-$mode" verify_mode)'"
done

new_repo "$TMP/off"
rc=0; loop_run "$TMP/off" --no-verify --test-cmd "test -e '$TMP/liberado'" || rc=$?
[ "$rc" -ne 0 ] || fail 'o primeiro run com --no-verify deveria falhar no gate 2'
[ "$(meta "$TMP/off" verify_mode)" = off ] \
  || fail "--no-verify deveria publicar off: '$(meta "$TMP/off" verify_mode)'"
first_run="$(meta "$TMP/off" run)"
: > "$TMP/liberado"
loop_run "$TMP/off" --resume || { cat "$TMP/off.log"; fail 'a retomada falhou'; }
[ "$(meta "$TMP/off" run)" != "$first_run" ] || fail 'a retomada nao publicou um run novo'
[ "$(meta "$TMP/off" verify_mode)" = off ] \
  || fail "a retomada deveria manter off: '$(meta "$TMP/off" verify_mode)'"
printf 'ok: run.tsv publica o modo efetivo do gate 3, inclusive na retomada\n'

# --- Caixa ENGINE com run.tsv de fixture -------------------------------------
FIX="$TMP/fixture"
new_repo "$FIX"
mkdir -p "$FIX/.loop-enginner/state"

# box CHAVE=valor...: grava o run.tsv e devolve o frame.
box() {
  local kv
  {
    printf 'META\t%s\t%s\n' project demo engine claude provider claude \
      status finished started 1700000000 ended 1700000001
    for kv in "$@"; do printf 'META\t%s\t%s\n' "${kv%%=*}" "${kv#*=}"; done
    printf 'PHASE\t1\tdone\t1\tpass pass pass pass\tEntrega\n'
  } > "$FIX/.loop-enginner/state/run.tsv"
  frame "$FIX"
}

# has FRAME LINHA: a linha da caixa inteira, ate a borda direita.
has() {
  grep -qE "│ $2 +│\$" <<< "$1" || { printf '%s\n' "$1" >&2; fail "painel sem a linha '$2'"; }
}

f="$(box model=sonnet reasoning_effort=medium profile=— \
  verify_mode=always verify_model=sonnet verify_effort=high)"
has "$f" 'Engine: claude'
has "$f" 'Provider: claude'
has "$f" 'Modelo: sonnet'
has "$f" 'Esforço: medium'
has "$f" 'Verificador: sonnet, esforço high'
order="$(grep -oE '│ (Engine|Provider|Modelo|Esforço|Verificador):' <<< "$f" | awk '{printf "%s ", $2}')"
[ "$order" = 'Engine: Provider: Modelo: Esforço: Verificador: ' ] || fail "ordem da caixa: $order"
! grep -qE 'Configurado:|Profile:|profile' <<< "$f" || fail 'sem profile, a caixa nao fala em profile'
printf 'ok: (a) valores preenchidos\n'

f="$(box model=— reasoning_effort=— profile=— verify_mode=auto verify_model=sonnet verify_effort=—)"
has "$f" 'Modelo: padrão'
has "$f" 'Esforço: padrão'
has "$f" 'Verificador: sonnet, esforço padrão'
f="$(box verify_mode=always verify_model=— verify_effort=high)"
has "$f" 'Verificador: padrão, esforço high'
printf 'ok: (b) — vira padrão\n'

f="$(box model=sonnet verify_mode=off verify_model=sonnet verify_effort=high)"
has "$f" 'Verificador: desligado'
printf 'ok: (c) verificador desligado\n'

f="$(box model=m1 profile=p1)"
has "$f" 'Modelo: m1 · profile p1'
f="$(box model=— profile=p1)"
has "$f" 'Modelo: padrão · profile p1'
printf 'ok: (d) profile acompanha o modelo\n'

f="$(box)"
has "$f" 'Verificador: —'
has "$f" 'Modelo: —'
has "$f" 'Esforço: —'
printf 'ok: (e) run antigo, sem as chaves\n'

# --- (f) ponta a ponta -------------------------------------------------------
new_repo "$TMP/e2e"
LOOP_ENGINNER_VERIFY_EFFORT=high loop_run "$TMP/e2e" --model sonnet --effort medium \
  --test-cmd 'test -s result.txt' || { cat "$TMP/e2e.log"; fail 'run ponta a ponta falhou'; }
f="$(frame "$TMP/e2e")"
has "$f" 'Modelo: sonnet'
has "$f" 'Esforço: medium'
has "$f" 'Verificador: sonnet, esforço high'
printf 'ok: (f) o painel mostra o que o run usou\n'

# --- (g) modelo observado: o que a CLI anunciou no log do ciclo atual ---------
LOGS="$FIX/.loop-enginner/logs/l1/r1"
mkdir -p "$LOGS"
obs() { box schema_version=2 logical_run=l1 run=r1 log_dir=.loop-enginner/logs/l1/r1 \
  phase_cur=1 cycle=1 "$@"; }
printf '\033[0m\n> build · minimax-m4\n\033[0m\n' > "$LOGS/phase-01.cycle-1.log"
printf '\033[0m\n> plan · modelo-do-verify\n\033[0m\n' > "$LOGS/phase-01.verify-1.log"
f="$(obs provider=opencode model=—)"
has "$f" 'Modelo: padrão → minimax-m4'
f="$(obs provider=opencode model=opencode-go/minimax-m4)"
has "$f" 'Modelo: opencode-go/minimax-m4'
f="$(obs provider=opencode model=minimax-m4)"
has "$f" 'Modelo: minimax-m4'
f="$(obs provider=opencode model=— profile=p1)"
has "$f" 'Modelo: padrão → minimax-m4 · profile p1'
f="$(obs provider=opencode model=outro/m9)"
has "$f" 'Modelo: outro/m9 → minimax-m4'
printf '{"type":"system","subtype":"init","model":"claude-sonnet-5-5"}\n' > "$LOGS/phase-01.cycle-1.log"
f="$(obs model=sonnet)"
has "$f" 'Modelo: sonnet → claude-sonnet-5-5'
printf 'texto sem cabecalho\n> build · falso\n' > "$LOGS/phase-01.cycle-1.log"
f="$(obs provider=agy model=—)"
has "$f" 'Modelo: padrão'
rm "$LOGS/phase-01.cycle-1.log"
f="$(obs provider=opencode model=—)"
has "$f" 'Modelo: padrão'
printf 'ok: (g) modelo observado so quando difere do configurado, e nunca o do verify\n'

# --- (h) durante um run da CLI, desenhado de dentro da sessao -----------------
cat > "$TMP/bin/opencode" <<'MOCK'
#!/usr/bin/env bash
cat > /dev/null
case " $* " in *' plan '*) printf '\033[0m\n> plan · m-verify\n\033[0m\nTASK 1: DONE\n'; exit 0 ;; esac
printf 'ok\n' > result.txt
printf '\033[0m\n> build · minimax-m4\n\033[0m\n'
for _ in $(seq 50); do
  grep -qs minimax-m4 .loop-enginner/logs/*/*/phase-01.cycle-1.log && break
  sleep 0.1
done
LOOP_ENGINNER_WATCH_COLS=120 LOOP_ENGINNER_WATCH_LINES=40 \
  bash "$LOOP_WATCH" --once --no-color "$PWD" > "$FRAME_VIVO"
MOCK
chmod +x "$TMP/bin/opencode"
new_repo "$TMP/vivo"
(
  cd "$TMP/vivo"
  env PATH="$TMP/bin:/usr/bin:/bin" LOOP_WATCH="$ROOT/lib/loop-watch.sh" FRAME_VIVO="$TMP/frame-vivo" \
    bash "$ROOT/bin/loop-enginner" run --no-supervise --engine opencode \
      --max-cycles 1 --debug-rounds 0 --test-cmd 'test -s result.txt' PHASES.md > "$TMP/vivo.log" 2>&1
) || { cat "$TMP/vivo.log"; fail 'run com o mock do opencode falhou'; }
has "$(cat "$TMP/frame-vivo")" 'Modelo: padrão → minimax-m4'
has "$(frame "$TMP/vivo")" 'Modelo: padrão → minimax-m4'
printf 'ok: (h) o painel mostra o modelo durante a sessao e depois do run\n'
