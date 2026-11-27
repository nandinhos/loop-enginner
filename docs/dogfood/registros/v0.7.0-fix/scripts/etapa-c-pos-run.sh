#!/usr/bin/env bash
# Etapa C: confere o run real do passo 5 contra os critérios pré-registrados (C0).
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/comum.sh"
[ -x "$REG" ] || { echo "registrador ausente: $REG" >&2; exit 2; }
"$REG" C1 5 "events: phase_done das fases 1 e 2 e run_end" 0 EVENTOS-OK "cut -f2-3 '$AUD/events.tsv'; grep -qP '\tphase_done\t1(\t|$)' '$AUD/events.tsv' && grep -qP '\tphase_done\t2(\t|$)' '$AUD/events.tsv' && grep -qP '\trun_end' '$AUD/events.tsv' && echo EVENTOS-OK"
"$REG" C2 5 "ledger: exatamente 2 consolidações (fases 1 e 2) com commits do histórico" 0 LEDGER-OK "cat '$AUD/ledger.tsv'; cd '$WT' && [ \"\$(grep -cE '^[0-9]+	' '$AUD/ledger.tsv')\" -eq 2 ] && awk -F'\t' '\$1 ~ /^[0-9]+\$/ {print \$2}' '$AUD/ledger.tsv' | while read -r c; do git merge-base --is-ancestor \"\$c\" HEAD || exit 1; done && echo LEDGER-OK"
"$REG" C3 5 "commits: exatamente feat(phase-1) e feat(phase-2) sobre BASE" 0 COMMITS-OK "cd '$WT' && git log --oneline $BASE..HEAD && [ \"\$(git log --format=%s $BASE..HEAD)\" = \"\$(printf 'feat(phase-2): Exclude manual do usuário preservado entre worktrees\nfeat(phase-1): Helper hermético sem efeito colateral')\" ] && echo COMMITS-OK"
"$REG" C4 5 "alerts.tsv sem nenhum alerta" 0 ALERTAS-0 "cat '$AUD/alerts.tsv'; [ -z \"\$(grep -v '^#' '$AUD/alerts.tsv')\" ] && echo ALERTAS-0"
"$REG" C5 5 "selo íntegro após o run" 0 "$SELO_ESPERADO" "sha256sum '$AUD/runner.sha256'; cd '$RUNNER' && sha256sum -c --quiet '$AUD/runner.sha256' && echo selo-integro"
"$REG" C6 5 "juiz final na fase 2: APROVADO (sem autorização pendente)" 0 'VEREDITO: APROVADO' "cd '$WT' && $(judge_cmd "$AUD/ledger.tsv") --phase 2"
"$REG" C7 5 "gate 2 da fase 1 (log do motor): REVISAR para tests/hermetic.sh e APROVADO" 0 'VEREDITO: APROVADO' "cd '$WT' && f=\$(ls -1 .loop-enginner/logs/phase-01.test-*.log | tail -n1) && echo \"log: \$f\" && grep -E 'REVISAR|VEREDITO' \"\$f\" && grep -q 'REVISAR.*tests/hermetic.sh' \"\$f\""
"$REG" --verificar
