#!/usr/bin/env bash
# Conferencia final: com gate2_instavel no run e todas as fases verdes, a suite
# completa roda mais uma vez, sem repeticao; vermelha, reprova o run.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
. "$ROOT/tests/lib.sh"
. "$ROOT/tests/hermetic.sh"
hermetic_reset
mkdir -p "$TMP/bin"
# A sessao do plano se reconhece pela primeira linha do prompt; MOCK_PLANO
# escolhe como ela se comporta.
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
prompt="$(cat)"
case "$prompt" in
  LOOP_ENGINNER_VERIFY*) printf 'TASK 1: DONE\n' ;;
  LOOP_ENGINNER_FIX_PLAN*)
    printf 'x\n' >> "$MOCK_DIR/planos"
    printf '%s\n' "$prompt" > "$MOCK_DIR/prompt-plano"
    printf '%s\n' "$*" > "$MOCK_DIR/argv-plano"
    cp .loop-enginner/state/run.tsv "$MOCK_DIR/estado-no-plano"
    case "${MOCK_PLANO:-ok}" in
      ok)
        printf 'LOOP-FIX-PLAN ferramenta: nao e da resposta final\n' >&2
        printf 'preambulo\n'
        printf 'LOOP-FIX-PLAN sintoma: \033[31msuite\033[0m vermelha\a\n'
        printf 'LOOP-FIX-PLAN <texto>\n'
        printf 'LOOP-FIX-PLAN %s\n' "$(printf '%0600d' 0)"
        for i in $(seq 1 120); do printf 'LOOP-FIX-PLAN passo %s\n' "$i"; done ;;
      falha) printf 'LOOP-FIX-PLAN nao vale\n'; exit 1 ;;
      cota) printf 'LOOP-FIX-PLAN nao vale\nusage limit reached\n'; exit 1 ;;
      mudo) printf 'nao sei\n' ;;
      escreve) printf 'LOOP-FIX-PLAN nao vale\n'; printf 'y\n' >> a.txt ;;
    esac ;;
  *)
    printf 'x\n' >> "$MOCK_DIR/sessoes"
    printf 'x\n' >> "a.txt" ;;
esac
MOCK
# Suite falsa: cada execucao consome a linha seguinte do roteiro.
cat > "$TMP/suite.sh" <<'SUITE'
#!/usr/bin/env bash
printf 'x\n' >> "$MOCK_DIR/execucoes"
case "$(sed -n "$(wc -l < "$MOCK_DIR/execucoes")p" "$MOCK_DIR/roteiro")" in
  rede) echo 'net::ERR_NETWORK_CHANGED'; exit 1 ;;
  teste) echo 'Failed asserting that false is true'; echo 'LOOP-FIX-PLAN vinda do log'; exit 7 ;;
  muda) echo z > gerado.txt; exit 0 ;;
  *) exit 0 ;;
esac
SUITE
chmod +x "$TMP/bin/codex"

# novo <nome> <roteiro separado por espaco> [fases]
novo() {
  REPO="$TMP/$1"; export MOCK_DIR="$TMP/$1.mock"
  mkdir -p "$MOCK_DIR"; : > "$MOCK_DIR/execucoes"; : > "$MOCK_DIR/sessoes"; : > "$MOCK_DIR/planos"
  printf '%s\n' $2 > "$MOCK_DIR/roteiro"
  git_init_repo "$REPO"
  : > "$REPO/PHASES.md"
  local i
  for i in $(seq 1 "${3:-1}"); do printf '## Phase %s: Entrega %s\n- [ ] a.txt existe\n' "$i" "$i" >> "$REPO/PHASES.md"; done
  git -C "$REPO" add -A && git -C "$REPO" commit -qm base
  STATE="$REPO/.loop-enginner/state"
}
# roda <opcoes>: saida do run em $rc e em $REPO.log
roda() {
  rc=0
  (cd "$REPO" && LOOP_ENGINNER_GATE2_FLAKY_PATTERN=ERR_NETWORK_CHANGED LOOP_ENGINNER_FALLBACK_CHAIN='' PATH="$TMP/bin:$PATH" \
    bash "$ROOT/bin/loop-enginner" run --engine codex --max-cycles 1 --debug-rounds 0 \
    --test-cmd "bash $TMP/suite.sh" "$@" PHASES.md) > "$REPO.log" 2>&1 || rc=$?
}
linhas() { wc -l < "$MOCK_DIR/$1" | tr -d ' '; }
conta() { [ "$(linhas "$1")" -eq "$2" ] || { cat "$REPO.log"; fail "$REPO: $1: esperava $2, houve $(linhas "$1")"; }; }
saida() { [ "$rc" -eq "$1" ] || { cat "$REPO.log"; fail "$REPO: esperava saida $1, houve $rc"; }; }
meta() { awk -F'\t' -v k="$1" '$1=="META" && $2==k {v=$3} END {print v}' "$STATE/run.tsv"; }
relatorio() { cat "$STATE/report.md"; }
PLANO() { printf '%s' "$STATE/plano-de-correcao.md"; }
logfim() { find "$REPO/.loop-enginner/logs" -name 'fechamento.test.log' | head -n 1; }

novo estavel 'ok ok ok' 2
roda --no-supervise
saida 0; conta execucoes 2; conta planos 0
[ -z "$(logfim)" ] || fail 'run estavel abriu a conferencia final'
printf 'ok: (a) run estavel roda a suite uma vez por fase\n'

novo verde 'rede ok ok ok' 2
roda --no-supervise
saida 0; conta execucoes 4; conta planos 0
[ "$(meta status)" = finished ] || fail 'run nao terminou'
assert grep -qx 'LOOP-ENGINNER-GATE2 exit=0' "$(logfim)"
assert grep -q $'\tfechamento_ok\t' "$STATE/history.tsv"
assert_contains "$(cat "$REPO.log")" 'Conferencia final — suite verde' 'saida sem o registro'
assert_contains "$(relatorio)" 'Conferencia final passou' 'relatorio sem o registro'
# O diario do loop traz o inicio e o fim das quatro suites, com a conferencia
[ "$(. "$ROOT/lib/run-times.sh"; run_times "$(find "$REPO/.loop-enginner/logs" -name diario.tsv)" | awk -F '\t' '$1 == "TOTAL" { print $11 }')" = 4 ] ||
  fail 'tempo por etapa nao ve as quatro suites'
printf 'ok: (b) fase instavel e conferencia verde saem com 0\n'

reprovada_base() { # o que todo vermelho tem em comum
  saida 1; conta planos 1; conta sessoes 1
  [ "$(meta status)" = failed ] && [ "$(meta fail_kind)" = fechamento ] || fail "$REPO: estado sem a reprovacao"
  [ "$(git -C "$REPO" log --format=%s | grep -c '^feat(phase-')" -eq 1 ] || fail "$REPO: commit da fase perdido"
  assert grep -q $'\tfechamento_reprovado\t' "$STATE/history.tsv"
  assert_contains "$(cat "$REPO.log")" 'fechamento.test.log' "$REPO: saida sem o log"
}

# A falha da conferencia tambem casa com o padrao de ambiente: nem assim repete.
novo vermelha 'rede ok rede ok'
roda --no-supervise
reprovada_base; conta execucoes 3
P="$(cat "$(PLANO)")"
assert_contains "$P" 'LOOP-FIX-PLAN sintoma: suite vermelha' 'plano sem a resposta'
[ "$(wc -l < "$(PLANO)")" -eq 100 ] || fail 'plano sem o limite de 100 linhas'
[ "$(LC_ALL=C.UTF-8 awk '{ if (length($0) > m) m = length($0) } END { print m }' "$(PLANO)")" -eq 500 ] || fail 'linha sem o limite de 500'
assert_not grep -q $'[\001-\010\013-\037\177]' "$(PLANO)"
assert_not grep -v '^LOOP-FIX-PLAN ' "$(PLANO)"
assert_not grep -qE 'ferramenta:|<texto>' "$(PLANO)"
assert grep -q $'^META\tfail_kind\tfechamento$' "$MOCK_DIR/estado-no-plano"
assert grep -q -- '--sandbox read-only' "$MOCK_DIR/argv-plano"
assert grep -q '^> net::ERR_NETWORK_CHANGED' "$MOCK_DIR/prompt-plano"
assert grep -q '^- Fase 1: ' "$MOCK_DIR/prompt-plano"
assert grep -q 'systematic-debugging' "$MOCK_DIR/prompt-plano"
assert_contains "$(cat "$REPO.log")" 'plano-de-correcao.md' 'saida sem o plano'
assert_contains "$(relatorio)" 'Conferencia final REPROVOU' 'relatorio sem a reprovacao'
assert_contains "$(relatorio)" 'fechamento.test.log' 'relatorio sem o log'
assert_contains "$(relatorio)" 'plano-de-correcao.md' 'relatorio sem o plano'
assert grep -q '^Conferencia final reprovou. Log: .*fechamento\.test\.log$' "$REPO.log"
printf 'ok: (c) conferencia vermelha sai com 1, grava o plano e nao repete\n'

novo codigo-muda 'rede ok muda'
roda --no-supervise
reprovada_base; conta execucoes 3
assert_contains "$(cat "$REPO.log")" 'o codigo mudou durante a conferencia' 'mudanca de codigo aceita'
printf 'ok: codigo que muda durante a conferencia reprova\n'

for modo in falha cota mudo escreve; do
  export MOCK_PLANO="$modo"
  novo "sem-plano-$modo" 'rede ok teste'
  roda --no-supervise
  reprovada_base; conta execucoes 3
  [ ! -e "$(PLANO)" ] || fail "$modo: plano gravado"
  assert grep -q 'Sem plano de correcao.*fechamento.test.log' "$REPO.log"
  assert_contains "$(relatorio)" 'Nao ha plano de correcao' "$modo: relatorio promete plano"
  printf 'ok: (e) sessao %s deixa o run failed e sem plano\n' "$modo"
done
unset MOCK_PLANO

for modo in ok falha; do
  export MOCK_PLANO="$modo"
  novo "supervisionado-$modo" 'rede ok teste ok ok'
  printf '#!/usr/bin/env bash\nprintf "%%s|%%s\\n" "$1" "$2" >> "%s/eventos"\n' "$MOCK_DIR" > "$TMP/hook-$modo.sh"
  chmod +x "$TMP/hook-$modo.sh"
  LOOP_ENGINNER_HOOK="$TMP/hook-$modo.sh" roda
  reprovada_base; conta execucoes 3
  assert grep -qx $'META\tsupervisor_state\tclosing_failed' "$STATE/recovery.tsv"
  assert grep -q $'^META\tlast_action\tconferencia final reprovou' "$STATE/recovery.tsv"
  assert_not grep -q $'\tsupervisor_retry\t' "$STATE/history.tsv"
  assert grep -q $'\tparada_humana\tconferencia final reprovou' "$REPO"/.loop-enginner/logs/run-*/diario.tsv
  assert grep -q '^run_end|FALHOU.*conferencia final' "$MOCK_DIR/eventos"
  assert_not grep -q 'tudo verde' "$MOCK_DIR/eventos"
  assert_contains "$(relatorio)" 'Conferencia final REPROVOU' 'relatorio supervisionado sem a reprovacao'
  assert_contains "$(cat "$REPO.log")" 'fechamento.test.log' 'saida supervisionada sem o log'
  printf 'ok: (d) sob supervisor nao retoma (sessao do plano: %s)\n' "$modo"
done
unset MOCK_PLANO

# Instabilidade e plano que sobraram de outro run do mesmo plano.
novo outro-run 'ok ok'
roda --no-supervise
plano_stamp="$(meta plan)"
rm -f "$REPO/.loop-enginner/run/.progress"
printf '1\tgate2_instavel\t1\tvelho.log\t%s\trun-velho\trun-velho\n' "$plano_stamp" >> "$STATE/history.tsv"
printf '1\tgate2_instavel\t1\tvelho.log\toutro-plano\t%s\tx\n' run-velho >> "$STATE/history.tsv"
printf 'LOOP-FIX-PLAN de outro run\n' > "$(PLANO)"
printf 'ok\nok\nok\n' > "$MOCK_DIR/roteiro"
git -C "$REPO" reset -q --hard HEAD~1
: > "$MOCK_DIR/execucoes"
roda --no-supervise
saida 0; conta execucoes 1; conta planos 0
[ -z "$(logfim)" ] || fail 'instabilidade de outro run disparou a conferencia'
printf 'ok: (f) gate2_instavel de outro run nao dispara a conferencia\n'
[ ! -e "$(PLANO)" ] || fail 'plano velho sobrou no run novo'
printf 'ok: (g) o plano velho some no run novo\n'

# A instabilidade de antes de uma retomada continua valendo.
novo retomada 'rede ok teste ok ok' 2
printf 'rede\nok\nteste\n' > "$MOCK_DIR/roteiro"
roda --no-supervise
saida 1; conta execucoes 3; conta planos 0
[ -z "$(logfim)" ] || fail 'fase reprovada abriu a conferencia'
git -C "$REPO" checkout -q -- . 
printf 'rede\nok\nteste\nok\nok\n' > "$MOCK_DIR/roteiro"
roda --no-supervise --resume
saida 0; conta execucoes 5
assert grep -q $'\tfechamento_ok\t' "$STATE/history.tsv"
printf 'ok: fase reprovada nao confere; a retomada confere pela instabilidade anterior\n'

printf 'ok: test-closing-check\n'
