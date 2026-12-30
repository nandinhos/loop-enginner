#!/usr/bin/env bash
# Licao comprovada vale ja na fase seguinte do mesmo run: entra nos prompts de
# quem implementa ou corrige, nunca no do verificador.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

SECAO='## Licoes de fases anteriores deste run'
BIN="$TMP/bin"
mkdir "$BIN"
# Guarda cada prompt. No run de duas fases, a fase 1 so fica verde no 2o ciclo.
cat > "$BIN/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf 'x\n' >> "$MOCK_DIR/sessoes"
n="$(wc -l < "$MOCK_DIR/sessoes" | tr -d ' ')"
prompt="$MOCK_DIR/prompt-$n"
cat > "$prompt"
if [ "$(head -n 1 "$prompt")" = LOOP_ENGINNER_VERIFY ]; then
  mv "$prompt" "$MOCK_DIR/verify-$n"
  printf 'TASK 1: DONE\n'
  exit 0
fi
if [ "$MOCK_MODE" = duas_fases ]; then
  printf '%s\n' "$n" >> a.txt
  if grep -q 'corrigindo uma fase' "$prompt"; then
    printf 'LOOP-LESSON %s: COMPROVADA-%s\n' tipo tipo sintoma sintoma causa causa \
      correcao correcao prevencao prevencao
    touch ok.txt
  fi
  exit 0
fi
exit 1
MOCK
chmod +x "$BIN/codex"

init_case() {
  REPO="$TMP/$1"
  export MOCK_DIR="$TMP/$1.mock"
  TSV="$REPO/.loop-enginner/state/lessons.tsv"
  mkdir -p "$MOCK_DIR"
  : > "$MOCK_DIR/sessoes"
  git_init_repo "$REPO"
  bash "$CLI" install --target "$REPO" > /dev/null
  printf '## Phase 1: Primeira\n- [ ] a.txt existe\n' > "$REPO/PHASES.md"
  git -C "$REPO" add PHASES.md
  git -C "$REPO" commit -qm base
}

# run_case <modo> <opcoes...>
run_case() {
  rc=0
  (cd "$REPO" && unset LOOP_ENGINNER_VERIFY LOOP_ENGINNER_HOOK LOOP_ENGINNER_SUPERVISED LOOP_ENGINNER_DEBUG_ROUNDS &&
    export LOOP_ENGINNER_VERIFY="${VERIFICAR:-always}" &&
    MOCK_MODE="$1" LOOP_ENGINNER_FALLBACK_CHAIN='' PATH="$BIN:$PATH" \
    bash "$CLI" run --engine codex --no-supervise "${@:2}" PHASES.md) > "$REPO.log" 2>&1 || rc=$?
}

secao() { sed -n "/^$SECAO\$/,/^## [^L]\|^Ao final/p" "$1"; }
vezes() { grep -c -- "$2" "$1" || true; }

# (a) duas fases
init_case duas
printf '## Phase 2: Segunda\n- [ ] a.txt cresce\n' >> "$REPO/PHASES.md"
git -C "$REPO" commit -qam 'duas fases'
VERIFICAR=always run_case duas_fases --max-cycles 2 --debug-rounds 0 --test-cmd 'test -f ok.txt'
[ "$rc" -eq 0 ] || { cat "$REPO.log"; fail 'o run de duas fases deveria passar'; }
impl2=''
for p in "$MOCK_DIR"/prompt-*; do
  if grep -q '^## Phase 2\|a.txt cresce' "$p"; then impl2="$p"; fi
done
[ -n "$impl2" ] || { cat "$REPO.log"; fail 'prompt da fase 2 ausente'; }
assert grep -qx "$SECAO" "$impl2"
for linha in '- Fase: 1' '- Causa: COMPROVADA-causa' '- Correção: COMPROVADA-correcao' \
  '- Prevenção: COMPROVADA-prevencao'; do
  assert grep -qxF -- "$linha" "$impl2"
done
assert_contains "$(cat "$impl2")" 'nao ordem' 'aviso de que nao e ordem'
assert_not grep -qx "$SECAO" "$MOCK_DIR/prompt-1"
verificacoes=0
for p in "$MOCK_DIR"/verify-*; do
  [ -e "$p" ] || continue
  verificacoes=$((verificacoes + 1))
  assert_not grep -q "$SECAO\|COMPROVADA" "$p"
done
[ "$verificacoes" -ge 2 ] || { cat "$REPO.log"; fail 'o verificador nao rodou'; }
printf 'ok: licao da fase 1 chega a fase 2 e nao ao verificador\n'

# Fixture: o hook de inicio da fase grava o TSV ja com o run comecado.
linha() { # id epoch curadoria validada causa [correcao]
  printf '%s\t%s\t%s\t%s\t7\tTitulo\tcodex\tconfig\tsintoma\t%s\t%s\tPREV-%s\n' \
    "$1" "$2" "$3" "$4" "$5" "${6:-COR-$1}" "$1"
}
# run_fixture <caso> <funcao que imprime o TSV> [md das mantidas]
# Um run pausado fixa o inicio; o TSV entra depois e a retomada o preserva.
run_fixture() {
  init_case "$1"
  run_case falha --max-cycles 1 --debug-rounds 0 --no-verify --test-cmd false
  local inicio
  inicio="$(awk -F '\t' '$1 == "META" && $2 == "started" { print $3 }' "$REPO/.loop-enginner/state/run.tsv")"
  [ -n "$inicio" ] || { cat "$REPO.log"; fail 'run sem inicio registrado'; }
  "$2" "$inicio" > "$TSV"
  [ -z "${3:-}" ] || printf '%s\n' "$3" > "$REPO/.loop-enginner/lessons.md"
  : > "$MOCK_DIR/sessoes"
  rm -f "$MOCK_DIR"/prompt-*
  run_case falha --resume --max-cycles 2 --debug-rounds 1 --no-verify --test-cmd false
}
prompts_do_run() { # implementacao (retomada), correcao e debug
  [ "$(wc -l < "$MOCK_DIR/sessoes")" -eq 3 ] || { cat "$REPO.log"; fail "$REPO: esperadas 3 sessoes"; }
}

# (b) uma linha de cada caso
casos() {
  linha 1 "$1" pendente sim ENTRA-pendente
  linha 2 "$(($1 + 1))" mantida sim ENTRA-mantida
  linha 3 "$1" pendente nao FORA-nao-validada
  linha 4 "$1" descartada sim FORA-descartada
  linha 5 "$(($1 - 1))" pendente sim FORA-anterior
  linha 6 abc pendente sim FORA-sem-epoch
}
run_fixture casos casos '- Causa: ENTRA-mantida'
prompts_do_run
for n in 1 2; do
  p="$MOCK_DIR/prompt-$n"
  assert grep -qxF -- '- Causa: ENTRA-pendente' "$p"
  assert grep -qxF -- '- Causa: ENTRA-mantida' "$p"
  assert_not grep -q 'FORA-' "$p"
done
assert grep -q 'corrigindo uma fase' "$MOCK_DIR/prompt-2"
printf 'ok: so as licoes comprovadas deste run entram\n'

# (e) no debug a mantida aparece so na secao que ja existia
debug="$MOCK_DIR/prompt-3"
assert grep -q '## Protocolo da rodada' "$debug"
[ "$(vezes "$debug" ENTRA-mantida)" -eq 1 ] || { cat "$debug"; fail 'mantida repetida no debug'; }
assert grep -qx '## Licoes mantidas pelo usuario' "$debug"
assert grep -qxF -- '- Causa: ENTRA-pendente' "$debug"
assert_not grep -q 'FORA-' "$debug"
printf 'ok: mantida aparece uma unica vez no debug\n'

# (c) as 5 mais novas, na ordem
sete() {
  local i
  for i in 3 7 1 5 2 6 4; do linha "$i" "$(($1 + i))" pendente sim "NOVA-$i"; done
}
run_fixture sete sete
prompts_do_run
for n in 1 2 3; do
  obtido="$(grep -o 'NOVA-[0-9]' "$MOCK_DIR/prompt-$n" | tr '\n' ' ')"
  [ "$obtido" = 'NOVA-7 NOVA-6 NOVA-5 NOVA-4 NOVA-3 ' ] || fail "prompt $n: ordem $obtido"
done
printf 'ok: entram as 5 mais novas, na ordem\n'

# (d) crase, controle e campo longo
longo="$(printf 'é%.0s' $(seq 1 400))"
sujo() { linha 1 "$1" pendente sim $'CR`AS\001E\r\033FIM' "$longo"; }
run_fixture sujo sujo
prompts_do_run
p="$MOCK_DIR/prompt-1"
assert grep -qxF -- '- Causa: CRASEFIM' "$p"
assert grep -qxF -- "- Correção: ${longo:0:$((${#longo} * 300 / 400))}" "$p"
assert_not grep -q '`\|[[:cntrl:]]' <(secao "$p" | grep '^- ')
printf 'ok: campos saem sem crase, sem controle e com ate 300 caracteres\n'

# (f) arquivo invalido: avisa e segue
for tipo in link diretorio ilegivel; do
  [ "$tipo" != ilegivel ] || [ "$(id -u)" -ne 0 ] || continue
  init_case "invalido-$tipo"
  mkdir -p "$(dirname "$TSV")"
  linha 1 9999999999 pendente sim FORA-invalido > "$TMP/alvo-$tipo"
  case "$tipo" in
    link)      ln -s "$TMP/alvo-$tipo" "$TSV" ;;
    diretorio) mkdir "$TSV" ;;
    ilegivel)  cp "$TMP/alvo-$tipo" "$TSV"; chmod 000 "$TSV" ;;
  esac
  run_case falha --max-cycles 2 --debug-rounds 0 --no-verify --test-cmd false
  [ "$(wc -l < "$MOCK_DIR/sessoes")" -eq 2 ] || { cat "$REPO.log"; fail "$tipo: o run nao seguiu"; }
  grep -Rq 'Arquivo de licoes invalido: .loop-enginner/state/lessons.tsv; o prompt segue' \
    "$REPO.log" "$REPO/.loop-enginner/logs" || { cat "$REPO.log"; fail "$tipo: sem aviso"; }
  assert_not grep -q "$SECAO\|FORA-invalido" "$MOCK_DIR"/prompt-*
  printf 'ok: lessons.tsv %s avisa e o run segue sem a secao\n' "$tipo"
done
