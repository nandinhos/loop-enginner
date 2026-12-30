#!/usr/bin/env bash
# Gate 2: repeticao unica so para falha com cara de ambiente, com os dois logs
# guardados, e resultado anulado quando o codigo muda durante a validacao.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
mkdir -p "$TMP/bin"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
prompt="$(cat)"
case "$prompt" in
  LOOP_ENGINNER_VERIFY*) printf 'TASK 1: DONE\n' ;;
  *) printf 'sessao\n' >> "$MOCK_DIR/sessoes"; printf 'x\n' >> a.txt ;;
esac
MOCK
# Suite falsa: cada execucao consome a primeira linha do roteiro.
cat > "$TMP/suite.sh" <<'SUITE'
#!/usr/bin/env bash
printf 'x\n' >> "$MOCK_DIR/execucoes"
passo="$(sed -n "$(wc -l < "$MOCK_DIR/execucoes")p" "$MOCK_DIR/roteiro")"
printf '%s' "$passo" > "$LOOP_ENGINNER_EVIDENCE_DIR/captura.png"
cat .loop-enginner/state/*.tsv > "$MOCK_DIR/estado-$(wc -l < "$MOCK_DIR/execucoes" | tr -d ' ')"
case "$passo" in
  rede) echo 'page.goto: net::ERR_NETWORK_CHANGED'; exit 1 ;;
  teste) echo 'Failed asserting that false is true'; exit 7 ;;
  muda) date +%s%N > gerado.txt; exit 0 ;;
  estavel) echo fixo > gerado.txt; exit 0 ;;
  link) ln -sfn "v$(wc -l < "$MOCK_DIR/execucoes")" atual; exit 0 ;;
  modo) echo x > novo.sh; chmod +x novo.sh; exit 0 ;;
  muda-rede) date +%s%N > gerado.txt; echo 'net::ERR_NETWORK_CHANGED'; exit 1 ;;
  *) exit 0 ;;
esac
SUITE
chmod +x "$TMP/bin/codex"

# caso <nome> <padrao> <roteiro separado por espaco>; saida do run em $rc
caso() {
  repo="$TMP/$1"; export MOCK_DIR="$TMP/$1.mock"
  mkdir -p "$MOCK_DIR"; : > "$MOCK_DIR/execucoes"; : > "$MOCK_DIR/sessoes"
  printf '%s\n' $3 > "$MOCK_DIR/roteiro"
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] a.txt existe\n' > "$repo/PHASES.md"
  git -C "$repo" add -A && git -C "$repo" commit -qm base
  rc=0
  (cd "$repo" && LOOP_ENGINNER_GATE2_FLAKY_PATTERN="$2" LOOP_ENGINNER_FALLBACK_CHAIN='' PATH="$TMP/bin:$PATH" \
    bash "$ROOT/bin/loop-enginner" run --engine codex --no-supervise --max-cycles 1 --debug-rounds 0 \
    --test-cmd "bash $TMP/suite.sh" PHASES.md) > "$repo.log" 2>&1 || rc=$?
  logs="$(dirname "$(find "$repo/.loop-enginner/logs" -name 'phase-01.test-1.log' | head -n 1)")"
}
execucoes() { [ "$(wc -l < "$MOCK_DIR/execucoes")" -eq "$1" ] || { cat "$repo.log"; fail "$repo: esperava $1 execucoes, houve $(wc -l < "$MOCK_DIR/execucoes")"; }; }
relatorio() { cat "$repo/.loop-enginner/state/report.md"; }
P='ERR_NETWORK_CHANGED|recurso sem resposta'

caso instavel "$P" 'rede ok'
[ "$rc" -eq 0 ] || { cat "$repo.log"; fail 'falha de ambiente que passou na repeticao nao liberou a fase'; }
execucoes 3
[ "$(wc -l < "$MOCK_DIR/sessoes")" -eq 1 ] || fail 'a repeticao gastou uma sessao do engine'
assert grep -q ERR_NETWORK_CHANGED "$logs/phase-01.test-1.tentativa-1.log"
assert grep -qx 'LOOP-ENGINNER-GATE2 exit=1' "$logs/phase-01.test-1.tentativa-1.log"
assert grep -qx 'LOOP-ENGINNER-GATE2 exit=0' "$logs/phase-01.test-1.log"
[ "$(cat "$logs/phase-01.test-1.evidencias/captura.png")" = ok ] || fail 'capturas das duas tentativas se misturaram'
[ "$(cat "$logs/phase-01.test-1.tentativa-1.evidencias/captura.png")" = rede ] || fail 'captura da primeira tentativa se perdeu'
assert_contains "$(relatorio)" 'gate 2 instavel' 'relatorio nao avisa a instabilidade'
assert grep -q $'\tgate2_instavel\t' "$repo/.loop-enginner/state/history.tsv"
bash "$ROOT/bin/loop-enginner" trace --target "$repo" > /dev/null
rota="$(cat "$repo"/.loop-enginner/logs/run-*/CAIXA-PRETA.md)"
assert_contains "$rota" 'gate 2 instável' 'caixa-preta sem a instabilidade'
case "$rota" in *'log do gate 2 sem registro'*) fail 'a repeticao abriu lacuna na caixa-preta' ;; esac
# Durante a segunda execucao, o painel ja mostra que e repeticao.
! grep -q 'repetindo a suite' "$TMP/instavel.mock/estado-1" || fail 'primeira execucao anunciada como repeticao'
assert grep -q 'gate 2: repetindo a suite (tentativa 2, motivo: ambiente)' "$TMP/instavel.mock/estado-2"
printf 'ok: falha de ambiente repete uma vez, libera a fase e fica registrada\n'

caso persistente "$P" 'rede rede ok'
[ "$rc" -ne 0 ] || fail 'duas falhas seguidas liberaram a fase'
execucoes 2
assert_not grep -q gate2_instavel "$repo/.loop-enginner/state/history.tsv"
printf 'ok: falha de ambiente que se repete reprova\n'

caso teste "$P" 'teste ok'
[ "$rc" -ne 0 ] || fail 'falha de teste foi repetida e liberada'
execucoes 1
caso sem-padrao '' 'rede ok'
[ "$rc" -ne 0 ] || fail 'sem padrao configurado houve repeticao'
execucoes 1
printf 'ok: falha de teste, ou sem padrao, nao repete\n'

caso muda '' 'muda ok'
[ "$rc" -eq 0 ] || { cat "$repo.log"; fail 'codigo estavel na segunda validacao deveria passar'; }
execucoes 2
assert_not grep -q gate2_instavel "$repo/.loop-enginner/state/history.tsv"
caso muda-sempre '' 'muda muda ok'
[ "$rc" -ne 0 ] || fail 'validacao sobre codigo que mudou foi aceita'
execucoes 2
assert grep -rq 'gerado.txt' "$logs/phase-01.causa-1.txt"
# Cada motivo tem a sua repeticao: um nao gasta a do outro.
caso rede-estavel "$P" 'rede estavel ok'
[ "$rc" -eq 0 ] || { cat "$repo.log"; fail 'rede e depois arquivo estavel gastou um ciclo a toa'; }
execucoes 4
assert grep -q $'\tgate2_instavel\t.*tentativa-1.log' "$repo/.loop-enginner/state/history.tsv"
caso estavel-rede "$P" 'estavel rede ok'
[ "$rc" -eq 0 ] || { cat "$repo.log"; fail 'arquivo estavel e depois rede gastou um ciclo a toa'; }
execucoes 4
assert grep -q $'\tgate2_instavel\t.*tentativa-2.log' "$repo/.loop-enginner/state/history.tsv"
caso link '' 'link link ok'
[ "$rc" -ne 0 ] || fail 'link nao rastreado trocado durante a validacao passou'
caso muda-rede "$P" 'muda-rede ok'
[ "$rc" -ne 0 ] || fail 'repetiu falha de ambiente sobre codigo diferente'
execucoes 1
printf 'ok: codigo que muda durante a validacao anula o resultado\n'

for ruim in '(' 'a|' ; do
  caso "ruim-${#ruim}" "$ruim" 'ok ok' || true
  [ "$rc" -ne 0 ] || fail "padrao invalido aceito: $ruim"
  execucoes 0
  assert_contains "$(cat "$repo.log")" LOOP_ENGINNER_GATE2_FLAKY_PATTERN 'recusa sem dizer a variavel'
done
printf 'ok: padrao invalido, ou que casa com tudo, para no preflight\n'
