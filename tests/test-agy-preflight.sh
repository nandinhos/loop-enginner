#!/usr/bin/env bash
# Preflight do AGY: a CLI confirma, com '/model', o modelo e o esforco do impl
# e do verify antes de qualquer sessao. So mock. O caso sob --isolate fica em
# test-isolate-agy-preflight.sh, na fila das suites que usam bwrap.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
cleanup() {
  if [ -f "$TMP/daemon.pid" ]; then kill "$(cat "$TMP/daemon.pid")" 2>/dev/null || true; fi
  [ -n "${KEEP_TMP:-}" ] || rm -rf "$TMP"
}
trap cleanup EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
# shellcheck source=tests/agy-preflight-lib.sh
. "$ROOT/tests/agy-preflight-lib.sh"

A='--no-supervise --engine agy'
FAMILIA=gemini-4-hydrogen

# 1. o defeito: so o verify diverge, e antes ele so falhava depois do impl
# shellcheck disable=SC2086
{
must_reject conflito-verify verify "conflicts with --effort=high" \
  LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium LOOP_ENGINNER_VERIFY_EFFORT=high -- $A
must_reject conflito-impl impl "conflicts with --effort=high" \
  LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium LOOP_ENGINNER_AGY_EFFORT=high \
  LOOP_ENGINNER_VERIFY_MODEL=$FAMILIA -- $A
must_reject verify-desconhecido verify "is not recognized" LOOP_ENGINNER_VERIFY_MODEL=nao-existe -- $A
printf 'ok: combinacao recusada pela CLI aborta antes de qualquer sessao, no impl e no verify\n'

# 2. resposta que nao prova a selecao
must_reject formato impl "Qual modelo voce quer usar" MOCK_PROBE=texto LOOP_ENGINNER_AGY_EFFORT=low -- $A
must_reject saida impl "saida 3" MOCK_PROBE=rc LOOP_ENGINNER_AGY_EFFORT=low -- $A
must_reject prazo impl "saida 137" MOCK_PROBE=trava LOOP_ENGINNER_AGY_EFFORT=low -- $A
printf 'ok: formato inesperado, saida diferente de 0 e prazo estourado recusam\n'

# 3. combinacao valida: a sonda leva os argumentos da sessao, fora do repo
must_run valida LOOP_ENGINNER_AGY_MODEL=$FAMILIA LOOP_ENGINNER_AGY_EFFORT=low LOOP_ENGINNER_VERIFY_EFFORT=high -- $A
for mode in impl verify; do
  expect_calls valida probe 1 $mode
  expect_calls valida session 1 $mode
  [ "$(awk -F '\t' -v m=$mode '$1 == "probe" && $2 == m { print $4 }' "$TMP/mock-valida/calls")" = \
    "$(awk -F '\t' -v m=$mode '$1 == "session" && $2 == m { print $4 }' "$TMP/mock-valida/calls")" ] \
    || die_log valida "a sonda do $mode nao levou os argumentos da sessao"
done
if awk -F '\t' '$1 != "session" { print $3 }' "$TMP/mock-valida/calls" | grep -qF "$TMP/repo-valida"; then
  die_log valida 'a sonda ou a leitura da versao rodou dentro do repositorio'
fi
awk -F '\t' '$1 != "session" { print $3 }' "$TMP/mock-valida/calls" | while IFS= read -r dir; do
  [ ! -e "$dir" ] || fail "diretorio temporario da sonda ficou para tras: $dir"
done
printf 'ok: sonda igual a sessao, em diretorio temporario removido\n'

# 4. quando nao ha o que conferir
must_run sem-selecao -- $A
expect_calls sem-selecao probe 0
expect_calls sem-selecao version 0
must_run sem-verify LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium LOOP_ENGINNER_VERIFY_EFFORT=high -- $A --no-verify
expect_calls sem-verify probe 1
expect_calls sem-verify probe 1 impl
printf 'ok: sem modelo nem esforco nao sonda; --no-verify confere so o impl\n'

# 5. versao: so a partir da provada, por numero e nao por texto
for v in 1.5.31 1.10.0; do
  must_run "versao-$v" MOCK_VERSION=$v LOOP_ENGINNER_AGY_EFFORT=low -- $A
  expect_calls "versao-$v" probe 2
done
for v in 1.5.30 1.5.4 ilegivel; do
  must_run "versao-$v" MOCK_VERSION=$v LOOP_ENGINNER_AGY_EFFORT=low -- $A
  expect_calls "versao-$v" probe 0
  in_log "versao-$v" 'modelo e esforco do AGY nao conferidos'
done
printf 'ok: versao anterior ou ilegivel avisa e segue sem sonda\n'
}

# 6. cadeia: explicita recusa antes do engine principal; auto deixa o AGY fora
must_reject cadeia verify "conflicts with --effort=high" LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium \
  LOOP_ENGINNER_VERIFY_EFFORT=high -- --no-supervise --engine codex --fallback-chain 'codex agy'
must_run auto LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium LOOP_ENGINNER_VERIFY_EFFORT=high \
  -- --no-supervise --engine codex --fallback-chain auto
in_log auto "'agy' fora da cadeia auto"
expect_calls auto codex 2
grep -F 'Pre-checks OK' "$TMP/run-auto.log" | grep -qF 'codex claude' || die_log auto 'a cadeia deveria seguir com o claude'
! grep -F 'Pre-checks OK' "$TMP/run-auto.log" | grep -qw agy || die_log auto 'o AGY continuou na cadeia'
# o modelo padrao do verify do claude (sonnet) nao e do AGY
must_run padrao-claude LOOP_ENGINNER_AGY_MODEL=$FAMILIA -- --no-supervise --engine claude --fallback-chain 'claude agy'
expect_calls padrao-claude probe 2
printf 'ok: cadeia explicita recusa, auto segue sem o AGY e o verify usa o modelo do proprio provider\n'

# 7. processo deixado pela CLI nao segura o preflight nem a trava do repo
must_run daemon MOCK_DAEMON="$TMP/daemon.pid" LOOP_ENGINNER_AGY_EFFORT=low -- --no-supervise --engine agy --no-verify
kill -0 "$(cat "$TMP/daemon.pid")" 2>/dev/null || fail 'daemon: o processo do mock deveria seguir vivo'
printf '\n## Phase 2: Outra\n- [ ] Criar resultado\n' >> "$TMP/repo-daemon/PHASES.md"
git -C "$TMP/repo-daemon" commit -qam 'mais uma fase'
must_run daemon -- --no-supervise --engine agy --no-verify
printf 'ok: processo deixado pela sonda nao herda a trava do run\n'

# 8. executavel informado por caminho relativo ao projeto
new_repo "$TMP/repo-relativo"
mkdir "$TMP/repo-relativo/tools"
cp "$TMP/bin/agy" "$TMP/repo-relativo/tools/agy"
git -C "$TMP/repo-relativo" add tools
git -C "$TMP/repo-relativo" commit -qm agy
must_run relativo LOOP_ENGINNER_AGY_BIN=tools/agy LOOP_ENGINNER_AGY_EFFORT=low -- --no-supervise --engine agy
expect_calls relativo probe 2
printf 'ok: caminho relativo do executavel continua valendo\n'

# 9. a retomada automatica repete a selecao ja confirmada: uma queda de rede
# nessa hora nao pode virar recusa do preflight
must_run retomada MOCK_PROBE=depois LOOP_ENGINNER_AGY_EFFORT=low LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT=6 \
  LOOP_ENGINNER_SUPERVISOR_INTERVAL=1 -- --engine agy
in_log retomada 'Acionando retomada automatica 1/'
expect_calls retomada probe 2
expect_calls retomada session 2 impl
# na cadeia auto a recusa so exclui, e a retomada refaz a cadeia: sem a sonda,
# o AGY recusado na primeira tentativa voltaria
must_run retomada-auto MOCK_CODEX_TRAVA=1 LOOP_ENGINNER_AGY_MODEL=$FAMILIA-medium LOOP_ENGINNER_VERIFY_EFFORT=high \
  LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT=6 LOOP_ENGINNER_SUPERVISOR_INTERVAL=1 -- --engine codex --fallback-chain auto
in_log retomada-auto 'Acionando retomada automatica 1/'
[ "$(grep -c 'Pre-checks OK' "$TMP/run-retomada-auto.log")" -eq 2 ] || die_log retomada-auto 'esperava dois preflights'
! grep -F 'Pre-checks OK' "$TMP/run-retomada-auto.log" | grep -qw agy || die_log retomada-auto 'o AGY recusado voltou a cadeia'
printf 'ok: retomada automatica nao repete a sonda obrigatoria nem devolve o AGY recusado a cadeia auto\n'
