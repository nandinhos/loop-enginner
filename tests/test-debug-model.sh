#!/usr/bin/env bash
# LOOP_ENGINNER_DEBUG_MODEL/_EFFORT: so a rodada de debug usa o reforco; os
# ciclos e a fase seguinte rodam com o modelo base. Mock no PATH, sem engine real.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset

mkdir -p "$TMP/bin"
# Na fase 1, so o modelo de reforco entrega; na fase 2, qualquer um.
cat > "$TMP/bin/claude" <<'MOCK'
#!/usr/bin/env bash
model=- effort=- mode=impl prev=
for a in "$@"; do
  case "$prev" in --model) model="$a" ;; --effort) effort="$a" ;; esac
  [ "$a" != --tools ] || mode=verify
  prev="$a"
done
printf '%s %s %s %s\n' "$LOOP_ENGINNER_PHASE_NUM" "$mode" "$model" "$effort" >> "$MOCK_DIR/args"
if [ "$mode" = verify ]; then printf 'TASK 1: DONE\n'; exit 0; fi
[ "$LOOP_ENGINNER_PHASE_NUM" = 1 ] && [ "$model" != "${MOCK_FIXER:-forte}" ] || printf 'ok\n' > "r$LOOP_ENGINNER_PHASE_NUM.txt"
printf '%s\n' '{"type":"result","is_error":false,"result":"LOOP-TASK 1 DONE"}'
MOCK
chmod +x "$TMP/bin/claude"

run_case() {
  local name="$1"; shift
  local repo="$TMP/repo-$name"
  mkdir -p "$TMP/mock-$name"
  git_init_repo "$repo"
  printf '## Phase 1: A\n- [ ] Criar r1\n\n## Phase 2: B\n- [ ] Criar r2\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
  (
    cd "$repo"
    env MOCK_DIR="$TMP/mock-$name" PATH="$TMP/bin:$PATH" LOOP_ENGINNER_VERIFY_MODEL=juiz "$@" \
      bash "$ROOT/bin/loop-enginner" run --no-supervise --engine claude \
        --max-cycles 1 --debug-rounds 1 --test-cmd 'test -s r1.txt' PHASES.md > "$TMP/$name.log" 2>&1
  )
}
check() { [ "$(cat "$TMP/mock-$1/args")" = "$2" ] || { cat "$TMP/$1.log"; fail "$1: sessoes: $(cat "$TMP/mock-$1/args")"; }; }

run_case reforco CLAUDE_MODEL=base LOOP_ENGINNER_CLAUDE_EFFORT=medium \
  LOOP_ENGINNER_DEBUG_MODEL=forte LOOP_ENGINNER_DEBUG_EFFORT=high || { cat "$TMP/reforco.log"; fail 'run com reforco falhou'; }
check reforco '1 impl base medium
1 impl forte high
1 verify juiz -
2 impl base medium
2 verify juiz -'
printf 'ok: reforco so na rodada de debug; a fase seguinte volta ao modelo base\n'

run_case sem-base LOOP_ENGINNER_DEBUG_MODEL=forte || { cat "$TMP/sem-base.log"; fail 'run sem modelo base falhou'; }
check sem-base '1 impl - -
1 impl forte -
1 verify juiz -
2 impl - -
2 verify juiz -'
printf 'ok: sem modelo base, a fase seguinte volta ao padrao da CLI\n'

run_case sem-reforco CLAUDE_MODEL=base MOCK_FIXER=nenhum && fail 'fase 1 deveria reprovar'
check sem-reforco '1 impl base -
1 impl base -'
printf 'ok: sem a variavel, o debug usa o modelo base\n'

run_case invalido LOOP_ENGINNER_DEBUG_EFFORT=turbo && fail 'esforco invalido aceito'
[ ! -e "$TMP/mock-invalido/args" ] || fail 'sessao aberta com esforco invalido'
grep -qF LOOP_ENGINNER_DEBUG_EFFORT "$TMP/invalido.log" || fail 'a recusa nao cita a variavel'
printf 'ok: esforco invalido recusado antes de qualquer sessao\n'
