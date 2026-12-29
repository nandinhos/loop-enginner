#!/usr/bin/env bash
# LOOP_ENGINNER_FAST_TEST_CMD: o que os prompts de implementacao, correcao,
# retomada e debug mandam rodar; o loop nunca executa o comando rapido e o gate 2
# continua com o completo.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

mkdir -p "$TMP/bin"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
prompt="$(cat)"
printf 'x\n' >> "$MOCK_DIR/chamadas"
n="$(wc -l < "$MOCK_DIR/chamadas" | tr -d ' ')"
case "$prompt" in
  LOOP_ENGINNER_VERIFY*) printf '%s\n' "$prompt" > "$MOCK_DIR/verify-$n"; printf 'TASK 1: DONE\n' ;;
  *) printf '%s\n' "$prompt" > "$MOCK_DIR/prompt-$n"; printf 'x\n' >> a.txt ;;
esac
MOCK
chmod +x "$TMP/bin/codex"
# Suite completa falsa: registra a execucao fora do repo e sai como mandado.
cat > "$TMP/completo.sh" <<'SUITE'
#!/usr/bin/env bash
printf 'x\n' >> "$MOCK_DIR/completo"
exit "$SUITE_RC"
SUITE

FULL="bash $TMP/completo.sh"
FAST="touch $TMP/nunca-criado"
COMPLETA_UMA_VEZ='uma unica vez, no fim'
NAO_RODE='NAO rode o comando de teste completo'

novo_caso() {
  repo="$TMP/$1"; export MOCK_DIR="$TMP/$1.mock"
  rm -rf "$repo" "$MOCK_DIR"
  mkdir -p "$MOCK_DIR"; : > "$MOCK_DIR/chamadas"; : > "$MOCK_DIR/completo"
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] a.txt existe\n' > "$repo/PHASES.md"
  git -C "$repo" add -A && git -C "$repo" commit -qm base
}

# roda <rc da suite> <valor da variavel, ou "-" para ausente> [args do run]
roda() {
  local suite_rc="$1" fast="$2"; shift 2
  rc=0
  (
    cd "$repo"
    unset LOOP_ENGINNER_FAST_TEST_CMD
    [ "$fast" = - ] || export LOOP_ENGINNER_FAST_TEST_CMD="$fast"
    SUITE_RC="$suite_rc" LOOP_ENGINNER_FALLBACK_CHAIN='' PATH="$TMP/bin:$PATH" \
      bash "$ROOT/bin/loop-enginner" run --engine codex --no-supervise "$@" PHASES.md
  ) > "$repo.log" 2>&1 || rc=$?
}

# Vale para todo prompt de sessao, com ou sem a variavel.
comum() {
  local p trecho
  for p in "$@"; do
    assert grep -Fq '## Validacao nesta sessao' "$p"
    assert grep -Fq 'Nao edite arquivos enquanto uma validacao roda' "$p"
    assert grep -Fq 'segundo plano ao terminar' "$p"
    for trecho in 'Rode a suite SEMPRE' 'com o comando de teste do projeto' \
      'Rode a suite de testes do projeto ao final' 'Rode a suíte do projeto' \
      'rodando a suite de testes do projeto' 'toda a suite de testes da fase' \
      'nem rode os testes por fora dele'; do
      assert_not grep -Fq "$trecho" "$p"
    done
  done
}

# (a) (b) (c) (d): 1o e 2o ciclo, rodada de debug e retomada.
for modo in definida ausente vazia; do
  case "$modo" in definida) valor="$FAST" ;; ausente) valor=- ;; vazia) valor='' ;; esac
  novo_caso "$modo"
  roda 1 "$valor" --no-verify --max-cycles 2 --debug-rounds 1 --test-cmd "$FULL"
  [ "$rc" -ne 0 ] || fail "$modo: suite vermelha deveria reprovar o run"
  ciclos=("$MOCK_DIR/prompt-1" "$MOCK_DIR/prompt-2" "$MOCK_DIR/prompt-3")
  assert grep -Fq '## Protocolo da rodada' "${ciclos[2]}"
  roda 0 "$valor" --no-verify --resume --test-cmd "$FULL"
  [ "$rc" -eq 0 ] || { cat "$repo.log"; fail "$modo: retomada com suite verde deveria concluir"; }
  retomada="$MOCK_DIR/prompt-4"
  assert grep -Fq '## Protocolo de Debug Sistematico' "$retomada"
  comum "${ciclos[@]}" "$retomada"
  for p in "${ciclos[@]}" "$retomada"; do
    if [ "$modo" = definida ]; then
      assert grep -Fxq "    $FAST" "$p"
      assert grep -Fxq "    $FULL" "$p"
      assert grep -Fq "$NAO_RODE" "$p"
      assert_not grep -Fq "$COMPLETA_UMA_VEZ" "$p"
    else
      assert grep -Fq 'testes ligados a mudanca' "$p"
      assert grep -Fq "$COMPLETA_UMA_VEZ" "$p"
      assert_not grep -Fq "$NAO_RODE" "$p"
    fi
  done
  for trecho in 'levante no codigo TODAS as ocorrencias' 'que as tasks da fase cobrem' \
    'que cubra o conjunto' 'relate-a na mensagem final'; do
    assert grep -Fq "$trecho" "${ciclos[1]}"
    assert_not grep -Fq "$trecho" "${ciclos[0]}"
  done
  [ ! -e "$TMP/nunca-criado" ] || fail "$modo: o loop executou o comando rapido"
  [ "$(wc -l < "$MOCK_DIR/completo")" -ge 4 ] || fail "$modo: o gate 2 nao executou o comando completo"
  printf 'ok: prompts com a variavel %s\n' "$modo"
done

# Sem gate 2 ninguem roda a suite depois: a sessao continua obrigada a roda-la.
novo_caso sem-gate2
roda 0 "$FAST" --no-verify --max-cycles 1
[ "$rc" -eq 0 ] || { cat "$repo.log"; fail 'run sem gate 2 deveria concluir'; }
assert grep -Fq "$COMPLETA_UMA_VEZ" "$MOCK_DIR/prompt-1"
assert_not grep -Fq 'o runner o roda logo depois' "$MOCK_DIR/prompt-1"
[ ! -e "$TMP/nunca-criado" ] || fail 'o loop executou o comando rapido sem gate 2'
printf 'ok: sem gate 2 a sessao roda a suite completa\n'

# (e) valores invalidos param no preflight.
longo="$(printf '%301s' '' | tr ' ' a)"
i=0
for valor in $'npm test\nnpm run lint' 'npm test `id`' $'npm\ttest' $'npm test\r' \
  $'npm test \x1b[0m' $'npm test \x7f' $'npm test \xc2\x85' "$longo"; do
  i=$((i + 1))
  novo_caso "invalido-$i"
  roda 0 "$valor" --test-cmd "$FULL"
  [ "$rc" -eq 1 ] || { cat "$repo.log"; fail "invalido $i: saida $rc, esperava 1"; }
  assert grep -Fq 'LOOP_ENGINNER_FAST_TEST_CMD' "$repo.log"
  [ ! -s "$MOCK_DIR/chamadas" ] || fail "invalido $i: o engine foi chamado"
  [ ! -s "$MOCK_DIR/completo" ] || fail "invalido $i: o gate 2 rodou"
done
# O limite e de caracteres, nao de bytes, em qualquer locale.
novo_caso limite
acentos="$(printf '%300s' '' | sed 's/ /é/g')"
LC_ALL=C roda 0 "$acentos" --no-verify --test-cmd "$FULL"
[ "$rc" -eq 0 ] || { cat "$repo.log"; fail '300 caracteres acentuados deveriam ser aceitos'; }
assert grep -Fxq "    $acentos" "$MOCK_DIR/prompt-1"
printf 'ok: valor invalido para no preflight e o limite e de 300 caracteres\n'

# (f) o verificador nao muda com a variavel. Mesmo caminho nos dois runs; so o
# carimbo de data da pasta de logs e normalizado.
for modo in - "$FAST"; do
  novo_caso verificador
  roda 0 "$modo" --max-cycles 1 --test-cmd "$FULL"
  [ "$rc" -eq 0 ] || { cat "$repo.log"; fail 'run com verificador deveria concluir'; }
  sed -E 's/run-[0-9]{4}-[0-9]{6}-[0-9]+/run-CARIMBO/g' "$MOCK_DIR"/verify-* > "$TMP/verify-${modo%% *}"
done
assert test -s "$TMP/verify--"
diff "$TMP/verify--" "$TMP/verify-touch" || fail "prompt do verificador mudou com a variavel"
printf 'ok: prompt do verificador nao muda com a variavel\n'
