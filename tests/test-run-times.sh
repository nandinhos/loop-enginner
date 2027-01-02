#!/usr/bin/env bash
# Tempo por etapa (lib/run-times.sh) e comparacao entre runs (history): o que e
# retrabalho, espera por cota, execucao interrompida e run sem diario. Sem engine.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=lib/run-times.sh
. "$ROOT/lib/run-times.sh"

EXEC=e1
ev() { printf '%s.000\tloop\t%s\t%s\t%s\t%s\t%s\t—\n' "$1" "$EXEC" "$2" "$3" "$4" "$5"; } # t fase ciclo evento detalhe
sessao() { ev "$1" "$3" "$4" sessao_inicio "$5 · claude"; ev "$2" "$3" "$4" sessao_fim "$5 · claude · saída 0"; } # ini fim fase ciclo modo
suite() { ev "$1" "$3" "$4" log 'Gate 2 — rodando a suite do projeto: x'; ev "$2" "$3" "$4" gate2_fim 'saída 0'; }
igual() { [ "$1" = "$2" ] || fail "$3: obtido '$1', esperado '$2'"; }
campos() { run_times "$1" | awk -F '\t' -v k="$2" '$1 == k || $1 " " $2 == k' | cut -f"$3" | tr '\t' ' '; }

L="$TMP/alvo/.loop-enginner/logs"
mkdir -p "$L/r1/r1" "$L/r2" "$L/antigo"
D="$L/r1/diario.tsv"
{
  # execucao 1: fase 1 passa direto; fase 2 reprova no gate 3, corrige e o processo morre
  ev 1000 — — execucao_inicio 'runner x · plano PLANO-A.md@sha256:abc · engine claude'
  sessao 1000 1100 1 1 impl; suite 1100 1130 1 1; sessao 1130 1140 1 1 verify
  ev 1140 1 1 historico:phase_commit 'abc|x|claude|140|1'
  sessao 1140 1200 2 1 impl; suite 1200 1230 2 1; sessao 1230 1240 2 1 verify
  ev 1240 2 1 gate 'G3 fail'
  ev 1240 2 2 sessao_inicio 'impl · claude'
  # execucao 2, depois de uma pausa: o ciclo volta a 1, mas a fase ja tinha reprovado
  EXEC=e2
  ev 5000 2 1 log 'retomada'
  sessao 5000 5050 2 1 impl; ev 5090 2 1 historico:limit_wait 40
  suite 5090 5110 2 1
  ev 5110 2 1 gate2_repeticao 'motivo: ambiente'; suite 5110 5130 2 1
  ev 5130 2 1 historico:phase_commit 'def|x|claude|130|1'
  # fase 3: a suite repetida por ambiente nao faz da proxima sessao uma correcao
  sessao 5130 5140 3 1 impl; suite 5140 5150 3 1
  ev 5150 3 1 gate2_repeticao 'motivo: ambiente'; suite 5150 5165 3 1
  sessao 5165 5170 3 1 impl
  ev 5170 — — log 'Conferencia final — houve fase que passou so na repeticao; x'
  ev 5200 — — gate2_fim 'saída 0'
  ev 5205 — — execucao_fim 'código 0'
} > "$D"
igual "$(campos "$D" 'FASE 1' 3-8)" '100 0 30 0 10 0' 'fase limpa'
igual "$(campos "$D" 'FASE 2' 3-8)" '60 50 30 40 10 40' 'fase reprovada e retomada'
igual "$(campos "$D" 'FASE 3' 3-8)" '15 0 10 15 0 0' 'suite repetida sem gate vermelho'
igual "$(campos "$D" TOTAL 3-8)" '175 50 70 85 20 40' 'soma com a conferencia final'
igual "$(campos "$D" TOTAL 9-16)" '5 445 7 1 2 1000 1 PLANO-A.md' 'outros, relogio, suites, abertas, commits, inicio, fim e plano'
printf 'ok: cada etapa no seu lugar, e a pausa entre execucoes fica de fora\n'

# linha que nao e do diario do loop, diario vazio, ausente ou link: nada e inventado
printf 'lixo\n1.0\tsupervisor\t—\t1\t1\tlog\tx\t—\n' > "$TMP/lixo.tsv"
ln -s "$D" "$TMP/link.tsv"
for f in "$TMP/lixo.tsv" "$TMP/link.tsv" "$TMP/ausente.tsv"; do igual "$(run_times "$f")" '' "${f##*/}"; done
igual "$(run_pct 0 0) $(run_pct 1 3) $(run_pct 2 3) $(run_pct 5 5)" '0 33 67 100' porcentagem
printf 'ok: sem dado, sem numero\n'

# history: ordem pelo inicio, custo do ultimo resultado de cada sessao, run antigo a parte
{ EXEC=z; ev 500 — — execucao_inicio 'x · plano PLANO-B.md@sha256:a · y'; sessao 500 560 1 1 impl
  ev 560 1 1 historico:phase_commit 'a|b'; ev 560 — — execucao_fim x; } > "$L/r2/diario.tsv"
printf '{"type":"result","total_cost_usd":1.25}\n' > "$L/r1/r1/phase-01.cycle-1.log"
printf '{"type":"result","total_cost_usd":9}\n{"type":"result","total_cost_usd":0.5}\n  {"type":"result","total_cost_usd":70}\n' > "$L/r1/r1/phase-01.verify-1.log"
printf '{"type":"result","total_cost_usd":80}\n' > "$L/r1/r1/phase-01.test-1.log"
hist() { bash "$ROOT/bin/loop-enginner" history "$@"; }
saida="$(hist --target "$TMP/alvo")"
tem() { grep -qE -- "$1" <<< "$saida" || { printf '%s\n' "$saida"; fail "history sem '$1'"; }; }
igual "$(grep -oE 'PLANO-[AB]' <<< "$saida" | tr '\n' ' ')" 'PLANO-B PLANO-A ' ordem
tem ' 2 +7m 25s! +3m 42s +30% +22s +US\$ 1\.75 +PLANO-A'
tem ' 1 +1m 00s +1m 00s +0% +— +— +PLANO-B'
tem '^2 run\(s\), 3 fase\(s\) com commit, 8m 25s, 2m 48s por fase, 27% de retrabalho$'
tem '^1 run\(s\) sem diario'
tem '^! em andamento, ou interrompido'
! grep -q '^\*' <<< "$saida" || fail 'custo completo marcado como parcial'
printf 'codex\ntokens used\n10\n' > "$L/r1/r1/phase-02.cycle-1.log"
saida="$(hist --target "$TMP/alvo")"
tem 'US\$ 1\.75\* '
tem '^\* parte das sessoes'
mkdir "$TMP/nada"
! hist --target "$TMP/nada" > "$TMP/nada.log" 2>&1 || fail 'alvo sem logs deveria falhar'
! hist --xis > /dev/null 2>&1 || fail 'opcao desconhecida deveria falhar'
printf 'ok: history compara os runs e diz o que esta incompleto\n'
