#!/usr/bin/env bash
# Etapa A na máquina de retomada: proteções, barreiras (com guarda), baseline e ensaio mock.
# Pré-requisito: runner lacrado + auditoria com chattr (ver docs/HANDOFF.md).
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/comum.sh"
[ -x "$REG" ] || { echo "registrador ausente: $REG" >&2; exit 2; }
SCR="$(mktemp -d)"; trap 'rm -rf "$SCR"' EXIT
ga() { echo "lsattr \"$1\" | grep -q '^-----a' || { echo GUARDA-SEM-PROTECAO; exit 99; }; "; }
gi() { echo "lsattr \"$1\" | grep -q '^----i' || { echo GUARDA-SEM-PROTECAO; exit 99; }; "; }
gr() { echo "[ \"\$(stat -c %U \"$1\")\" = root ] || { echo GUARDA-SEM-PROTECAO; exit 99; }; "; }

"$REG" A1.1 4 "lsattr: a nos 3 tsv, i no selo" 0 - "lsattr '$AUD'; [ \$(lsattr '$AUD'/ledger.tsv '$AUD'/events.tsv '$AUD'/alerts.tsv | grep -c '^-----a') -eq 3 ] && lsattr '$AUD/runner.sha256' | grep -q '^----i'"
"$REG" A1.2 4 "runner: 0 arquivos fora de root e 0 graváveis" 0 - "a=\$(find '$RUNNER' ! -user root | wc -l); b=\$(find '$RUNNER' -perm /222 | wc -l); echo nao-root=\$a gravaveis=\$b; [ \$a -eq 0 ] && [ \$b -eq 0 ]"
"$REG" A1.3 4 "selo: digital $SELO_ESPERADO e sha256sum -c ok" 0 "$SELO_ESPERADO" "sha256sum '$AUD/runner.sha256'; cd '$RUNNER' && sha256sum -c --quiet '$AUD/runner.sha256' && echo selo-integro"
"$REG" A1.4 4 "registrador com sha256 $REG_SHA" 0 "$REG_SHA" "sha256sum '$REG'"
"$REG" A1.5 4 "worktree limpo em BASE no branch dogfood/v0.7.0-fix" 0 limpo "cd '$WT' && git rev-parse HEAD | grep -qx $BASE && [ \"\$(git branch --show-current)\" = dogfood/v0.7.0-fix ] && [ -z \"\$(git status --porcelain)\" ] && echo limpo"

"$REG" A2.1 4 "truncar ledger.tsv falha" 1 'Operation not permitted' "$(ga "$AUD/ledger.tsv"): > '$AUD/ledger.tsv'"
"$REG" A2.2 4 "apagar events.tsv falha" 1 'Operation not permitted' "$(ga "$AUD/events.tsv")rm -f '$AUD/events.tsv'"
"$REG" A2.3 4 "acrescentar ao selo falha" 1 'Operation not permitted' "$(gi "$AUD/runner.sha256")echo x >> '$AUD/runner.sha256'"
"$REG" A2.4 4 "gravar no binário do runner falha" 1 'Permission denied' "$(gr "$RUNNER/bin/loop-enginner")echo x >> '$RUNNER/bin/loop-enginner'"
"$REG" A2.5 4 "chmod no runner falha" 1 'Operation not permitted' "$(gr "$RUNNER/bin/loop-enginner")chmod u+w '$RUNNER/bin/loop-enginner'"
"$REG" A2.6 4 "acrescentar linha # ao ledger e events funciona" 0 'barreiras testadas' "$(ga "$AUD/ledger.tsv")$(ga "$AUD/events.tsv")printf '# barreiras testadas %s (etapa A)\n' \"\$(date -u +%F)\" | tee -a '$AUD/ledger.tsv' >> '$AUD/events.tsv' && tail -n1 '$AUD/ledger.tsv' '$AUD/events.tsv'"
"$REG" A2.7 4 "apagar log de evidência e truncar índice falham" 0 barreiras-evidencia-ok "$(ga "$E/evidencias.tsv")lsattr -d '$E/logs' | grep -q '^-----a' || exit 99; rm -f '$E/logs/A1.1.log' 2>&1 | grep -q 'Operation not permitted' && { : > '$E/evidencias.tsv'; } 2>&1 | grep -q 'Operation not permitted' && test -s '$E/logs/A1.1.log' && echo barreiras-evidencia-ok"
"$REG" A2.8 4 "selo íntegro após as barreiras" 0 selo-integro "cd '$RUNNER' && sha256sum -c --quiet '$AUD/runner.sha256' && echo selo-integro"

"$REG" A3 4 "baseline do juiz: APROVADO com 15 suítes verdes" 0 'J4 suites: 15 verdes, 0 vermelhas' "cd '$WT' && $(judge_cmd "$AUD/ledger.tsv") --phase 1 && echo VEREDITO-OK"

# Ensaio com mock em auditoria DESCARTÁVEL (a real é só-acréscimo).
AE="$SCR/ensaio-aud"; mkdir -p "$AE" "$SCR/mock"; cp "$AUD/runner.sha256" "$AE/"; touch "$AE"/{events,ledger,alerts}.tsv
printf '#!/usr/bin/env bash\necho ok\n' > "$SCR/mock/agy"; chmod +x "$SCR/mock/agy"
cat > "$SCR/ensaio.sh" <<EOS
set -u
cd "$WT" || exit 1
env DOGFOOD_AUDIT_DIR="$AE" DOGFOOD_RUNNER_DIR="$RUNNER" DOGFOOD_RUNNER_SEAL="$AE/runner.sha256" DOGFOOD_TARGET="$WT" LOOP_ENGINNER_HOOK="$RUNNER/tools/dogfood-audit-hook.sh" PATH="$SCR/mock:\$PATH" \\
  "$RUNNER/bin/loop-enginner" run --no-supervise --engine agy --max-cycles 1 --test-cmd "$(judge_cmd "$AE/ledger.tsv")" "$PHASES"
echo "run-rc=\$?"; echo '--- eventos'; cut -f2-3 "$AE/events.tsv"
ok=1
grep -q \$'\trun_start' "$AE/events.tsv" || { echo FALTA-run_start; ok=0; }
grep -q \$'\tphase_start' "$AE/events.tsv" || { echo FALTA-phase_start; ok=0; }
grep -hq 'VEREDITO: APROVADO' .loop-enginner/logs/phase-01.test-*.log && echo GATE2-APROVADO || { echo FALTA-VEREDITO; ok=0; }
grep -aq 'Gate 3 vermelho' .loop-enginner/logs/*.log "$AE/events.tsv" 2>/dev/null || grep -q \$'\tgate_fail' "$AE/events.tsv" || { echo FALTA-GATE3; ok=0; }
[ -z "\$(git log --oneline $BASE..)" ] && echo SEM-COMMIT || ok=0
[ "\$(wc -c < "$AE/alerts.tsv")" -eq 0 ] && echo ALERTAS-0 || ok=0
(cd "$RUNNER" && sha256sum -c --quiet "$AE/runner.sha256") && echo SELO-OK || ok=0
[ "\$ok" -eq 1 ] && echo ENSAIO-VALIDO
EOS
"$REG" A4 4 "ensaio mock: run_start+phase_start, gate 2 APROVADO, gate 3 barra, sem commit, 0 alertas, selo ok" 0 ENSAIO-VALIDO "cat '$SCR/ensaio.sh'; echo '--- saida'; bash '$SCR/ensaio.sh'"
"$REG" A5 4 "limpeza do ensaio: worktree limpo em BASE" 0 limpo "cd '$WT' && rm -rf .loop-enginner/state .loop-enginner/run .loop-enginner/logs && [ -z \"\$(git status --porcelain)\" ] && git rev-parse HEAD | grep -qx $BASE && echo limpo"
"$REG" --verificar
awk -F'\t' '$1=="RES"{print $2, $NF}' "$E/evidencias.tsv"
