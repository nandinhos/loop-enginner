#!/usr/bin/env bash
# Licoes dos ciclos de correcao e da fase retomada: quais prompts pedem a licao,
# o que vai para lessons.tsv e o aviso quando a sessao nao a escreve.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

mkdir -p "$TMP/bin"
# Sessao N: aprova a suite a partir de MOCK_OK; escreve a licao se MOCK_LESSON=1.
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf 'x\n' >> "$MOCK_DIR/sessoes"
n="$(wc -l < "$MOCK_DIR/sessoes" | tr -d ' ')"
cat > "$MOCK_DIR/prompt-$n"
printf 'x\n' >> a.txt
if [ "$n" -ge "$MOCK_OK" ]; then : > ok.txt; fi
if [ "$MOCK_LESSON" = 1 ]; then
  for campo in tipo sintoma causa correcao prevencao; do
    printf 'LOOP-LESSON %s: %s-%s\n' "$campo" "$campo" "$n"
  done
fi
MOCK
# A suite reprovada escreve um marcador de licao, que nao pode chegar ao prompt.
cat > "$TMP/suite.sh" <<'SUITE'
#!/usr/bin/env bash
[ -f ok.txt ] && exit 0
printf 'MARCA-DA-SUITE\nLOOP-LESSON causa: licao-da-suite\n'
exit 1
SUITE
chmod +x "$TMP/bin/codex"

init_case() {
  REPO="$TMP/$1"
  TSV="$REPO/.loop-enginner/state/lessons.tsv"
  export MOCK_DIR="$TMP/$1.mock" MOCK_OK="$2" MOCK_LESSON="$3"
  mkdir -p "$MOCK_DIR"
  : > "$MOCK_DIR/sessoes"
  git_init_repo "$REPO"
  printf '## Phase 1: Entrega\n- [ ] ok.txt existe\n' > "$REPO/PHASES.md"
  git -C "$REPO" add PHASES.md
  git -C "$REPO" commit -qm base
}

# run_case <ciclos> <rodadas de debug> [opcoes]; a saida do run fica em $rc
run_case() {
  rc=0
  (cd "$REPO" && LOOP_ENGINNER_FALLBACK_CHAIN='' PATH="$TMP/bin:$PATH" \
    bash "$ROOT/bin/loop-enginner" run --engine codex --no-supervise --no-verify \
    --max-cycles "$1" --debug-rounds "$2" --test-cmd "bash $TMP/suite.sh" "${@:3}" PHASES.md) \
    > "$REPO.log" 2>&1 || rc=$?
}

aprovado() {
  [ "$rc" -eq 0 ] || { cat "$REPO.log"; fail "$REPO: a fase deveria concluir"; }
  assert git -C "$REPO" cat-file -e HEAD:ok.txt
  [ "$(wc -l < "$MOCK_DIR/sessoes")" -eq "$1" ] || { cat "$REPO.log"; fail "$REPO: esperadas $1 sessoes"; }
}

pede() {
  assert grep -q 'emita cinco linhas' "$MOCK_DIR/prompt-$1"
  assert grep -Fq 'LOOP-LESSON <campo>: <texto>' "$MOCK_DIR/prompt-$1"
}
nao_pede() { assert_not grep -q 'LOOP-LESSON <campo>' "$MOCK_DIR/prompt-$1"; }
sem_marcador() {
  assert_not grep -Eq '^LOOP-LESSON[[:blank:]]+(tipo|sintoma|causa|correcao|prevencao):' "$MOCK_DIR"/prompt-*
}
# licoes <validada:causa>...: o conteudo de lessons.tsv, na ordem.
licoes() {
  local obtido=""
  if [ -f "$TSV" ]; then obtido="$(awk -F '\t' '{ printf "%s%s:%s", sep, $4, $10; sep = " " }' "$TSV")"; fi
  [ "$obtido" = "$*" ] || { cat "$REPO.log"; fail "$REPO: licoes '$obtido' (esperado '$*')"; }
}
sem_aviso() { assert_not grep -q 'sem licao (LOOP-LESSON)' "$REPO.log"; }

init_case primeiro 1 1
run_case 3 0
aprovado 1
nao_pede 1
licoes ''
sem_aviso
printf 'ok: 1o ciclo aprovado nao pede nem grava licao\n'

init_case segundo 2 1
run_case 3 0
aprovado 2
nao_pede 1
pede 2
assert grep -q 'MARCA-DA-SUITE' "$MOCK_DIR/prompt-2"
sem_marcador
licoes sim:causa-2
sem_aviso
printf 'ok: correcao aprovada no 2o ciclo grava a licao validada\n'

init_case terceiro 3 1
run_case 3 0
aprovado 3
pede 2
pede 3
sem_marcador
licoes nao:causa-2 sim:causa-3
printf 'ok: licao do ciclo reprovado continua nao validada\n'

init_case sem-licao 3 0
run_case 3 0
aprovado 3
licoes ''
for ciclo in 2 3; do
  assert grep -Fq "Ciclo $ciclo/3 sem licao (LOOP-LESSON) no log da sessao" "$REPO.log"
done
assert_not grep -Fq 'Ciclo 1/3 sem licao' "$REPO.log"
printf 'ok: correcao sem licao avisa e a fase conclui\n'

init_case retomada 2 1
run_case 1 0
[ "$rc" -ne 0 ] || fail 'suite vermelha liberou a fase'
licoes ''
run_case 1 0 --resume
aprovado 2
pede 2
assert grep -q 'MARCA-DA-SUITE' "$MOCK_DIR/prompt-2"
sem_marcador
licoes sim:causa-2
printf 'ok: fase retomada depois de uma reprovacao pede e grava\n'

init_case debug 2 1
run_case 1 1
aprovado 2
pede 2
sem_marcador
licoes sim:causa-2
printf 'ok: rodada de debug usa o mesmo pedido e grava\n'

init_case debug-sem-licao 2 0
run_case 1 1
aprovado 2
assert grep -Fq 'Rodada de debug 1/1 sem licao (LOOP-LESSON) no log da sessao' "$REPO.log"
printf 'ok: aviso da rodada de debug sem mudanca\n'
