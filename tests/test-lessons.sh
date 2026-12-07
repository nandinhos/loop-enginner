#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

[ -f "$ROOT/lib/lessons.sh" ] || fail 'a biblioteca de lições da rodada está ausente'
# shellcheck source=lib/lessons.sh
. "$ROOT/lib/lessons.sh"

printf '%s\n' 'sem marcador' > "$TMP/log"
[ -z "$(lessons_extract "$TMP/log")" ] || fail 'extração sem marcador'
printf 'LOOP-LESSON tipo:  lógica \nLOOP-LESSON   causa: erro antigo\nprefixo LOOP-LESSON causa:  condição\tincorreta  "ignorado"\n' > "$TMP/log"
expected=$'tipo\tlógica\ncausa\tcondição incorreta'
[ "$(lessons_extract "$TMP/log")" = "$expected" ] || fail 'extração do log de texto'
cat > "$TMP/log" <<'JSON'
{"type":"assistant","text":"LOOP-LESSON sintoma: saída inválida\nLOOP-LESSON causa: configuração ausente\nLOOP-LESSON prevencao: checar configuração"}
JSON
expected=$'sintoma\tsaída inválida\ncausa\tconfiguração ausente\nprevencao\tchecar configuração'
[ "$(lessons_extract "$TMP/log")" = "$expected" ] || fail 'extração do log JSON por linha'

BIN="$TMP/bin"
mkdir "$BIN"
cat > "$BIN/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
prompt="$(cat)"
if [[ "$prompt" != *'## Protocolo da rodada'* ]]; then exit 1; fi
printf '%s\n' "$prompt" > "$MOCK_PROMPT"
if [ "$MOCK_MODE" != sem_marcador ]; then
  cat <<'LESSON'
LOOP-LESSON tipo: config
LOOP-LESSON sintoma: saída inválida
LOOP-LESSON causa: configuração ausente
LOOP-LESSON correcao: criar configuração
LOOP-LESSON prevencao: checar configuração
LESSON
fi
if [ "$MOCK_MODE" != vermelha ]; then printf 'corrigido\n' > ok.txt; fi
MOCK
chmod +x "$BIN/codex"

init_case() {
  REPO="$TMP/$1"
  TSV="$REPO/.loop-enginner/state/lessons.tsv"
  MD="$REPO/.loop-enginner/lessons.md"
  REPORT="$REPO/.loop-enginner/state/report.md"
  git_init_repo "$REPO"
  bash "$CLI" install --target "$REPO" > /dev/null
  printf '## Phase 1: Corrigir configuração\n- [ ] Criar ok.txt\n' > "$REPO/PHASES.md"
  git -C "$REPO" add PHASES.md
  git -C "$REPO" commit -qm 'plano inicial'
}

run_case() (
  cd "$REPO"
  unset LOOP_ENGINNER_REPORT_SKIP LOOP_ENGINNER_HOOK LOOP_ENGINNER_SUPERVISED
  PATH="$BIN:$PATH" MOCK_MODE="$1" MOCK_PROMPT="$REPO.prompt" \
    bash "$CLI" run --engine codex --fallback-chain= --max-cycles 1 --debug-rounds 1 \
    --no-supervise --no-verify --test-cmd "$2" "${@:3}" PHASES.md > "$REPO.out" 2>&1
)

curate() { bash "$CLI" lessons --target "$REPO" "$@"; }

assert_row() {
  assert awk -F '\t' -v status="$1" -v validada="$2" '
    NF == 12 && $1 == 1 && $2 ~ /^[0-9]+$/ && $3 == status && $4 == validada &&
    $5 == 1 && $6 == "Corrigir configuração" && $7 == "codex" && $8 == "config" &&
    $9 == "saída inválida" && $10 == "configuração ausente" &&
    $11 == "criar configuração" && $12 == "checar configuração" { ok = 1 }
    END { exit !(NR == 1 && ok) }' "$TSV"
}

heading='Licoes aprendidas (curadoria pendente)'
decision='Decida cada uma: loop-enginner lessons keep <id> | loop-enginner lessons discard <id>'
init_case verde
assert_contains "$(curate --help)" 'list | keep ID... | discard ID...' 'ajuda de lessons'
assert_contains "$(curate)" 'Nao ha licoes' 'lista sem estado'
run_case verde 'test -f ok.txt' || { cat "$REPO.out"; fail 'rodada deveria passar'; }
assert_row pendente sim
for output in "$REPORT" "$REPO.out"; do
  assert grep -Fq "$heading" "$output"
  assert grep -Fq "$decision" "$output"
  assert grep -Fq 'configuração ausente' "$output"
done
assert_contains "$(curate list)" "$heading" 'lista pendente'
cp "$TSV" "$TMP/original.tsv"
for id in 9 x; do
  rc=0
  curate keep "$id" > "$TMP/erro" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || fail "keep $id deveria sair 1"
  assert grep -Fq "$id" "$TMP/erro"
  assert cmp "$TSV" "$TMP/original.tsv"
  assert_not test -e "$MD"
done
rc=0
curate keep 1 9 > "$TMP/erro" 2>&1 || rc=$?
[ "$rc" -eq 1 ] || fail 'keep 1 9 deveria sair 1'
assert grep -Fq 9 "$TMP/erro"
assert cmp "$TSV" "$TMP/original.tsv"
assert_not test -e "$MD"

curate keep 1
assert_row mantida sim
assert grep -Eq '^## Licao 1 — [^ ]+ — Fase 1: Corrigir configuração$' "$MD"
assert grep -Fq 'configuração ausente' "$MD"
assert grep -Fq 'Validada: sim' "$MD"
cp "$MD" "$TMP/original.md"
cp "$TSV" "$TMP/mantida.tsv"
rc=0
curate keep 1 > "$TMP/erro" 2>&1 || rc=$?
[ "$rc" -eq 1 ] || fail 'keep de lição mantida deveria sair 1'
assert cmp "$TSV" "$TMP/mantida.tsv"
assert cmp "$MD" "$TMP/original.md"

# O ciclo normal falha no gate 0 e a nova rodada passa com o arquivo da primeira fase.
printf '## Phase 2: Checar configuração\n- [ ] Validar ok.txt\n' >> "$REPO/PHASES.md"
git -C "$REPO" add PHASES.md
git -C "$REPO" commit -qm 'segunda fase'
run_case verde 'test -f ok.txt' --from 2 || { cat "$REPO.out"; fail 'segunda rodada deveria passar'; }
assert grep -Fq '## Licoes mantidas pelo usuario' "$REPO.prompt"
assert grep -Fq 'configuração ausente' "$REPO.prompt"
if ! awk -F '\t' 'NR == 2 { ok = ($1 == 2 && $3 == "pendente" && $5 == 2) } END { exit !(NR == 2 && ok) }' "$TSV"; then
  cat "$TSV"
  fail 'esperada uma segunda lição pendente, da fase 2'
fi
cp "$TSV" "$TMP/duas.tsv"
for id in 9 x; do
  rc=0
  curate keep "$id" > "$TMP/erro" 2>&1 || rc=$?
  [ "$rc" -eq 1 ] || fail "keep $id deveria sair 1 com lição mantida"
  assert cmp "$TSV" "$TMP/duas.tsv"
  assert cmp "$MD" "$TMP/original.md"
done
curate discard all
assert awk -F '\t' 'NR == 1 { a = $3 } NR == 2 { b = $3 } END { exit !(a == "mantida" && b == "descartada") }' "$TSV"
assert cmp "$MD" "$TMP/original.md"
bash "$CLI" report --target "$REPO" --md > "$TMP/report"
assert_not grep -Fq "$heading" "$TMP/report"
bash "$CLI" uninstall --target "$REPO" > /dev/null
assert cmp "$MD" "$TMP/original.md"
bash "$CLI" uninstall --target "$REPO" --purge > /dev/null
assert_not test -e "$MD"

init_case vermelha
if run_case vermelha 'test -f ok.txt'; then fail 'rodada deveria reprovar no gate 2'; fi
assert_row pendente nao
curate discard 1
assert_row descartada nao
assert_not test -e "$MD"

init_case sem_marcador
run_case sem_marcador 'test -f ok.txt' || { cat "$REPO.out"; fail 'aviso não deveria reprovar a rodada'; }
assert grep -Fq 'Rodada de debug 1/1 sem licao (LOOP-LESSON) no log da sessao' "$REPO.out"
assert_not test -e "$TSV"
assert_not grep -Fq "$heading" "$REPORT"
printf 'ok: extração, registro, relatório, prompt e curadoria de lições\n'
