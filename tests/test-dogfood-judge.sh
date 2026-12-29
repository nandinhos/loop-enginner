#!/usr/bin/env bash
# Juiz do dogfooding (tools/dogfood-judge.sh) num repo sintetico:
# prova que ele aprova o legitimo e reprova cada forma de afrouxar o julgamento.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
JUDGE="$ROOT/tools/dogfood-judge.sh"
TMP="$(mktemp -d)"
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
REPO="$TMP/repo"
OLD="$TMP/old"
AUTH="$TMP/auth.tsv"

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

bash -n "$JUDGE" || fail "bash -n: tools/dogfood-judge.sh"
[ -x "$JUDGE" ] || fail "nao executavel: tools/dogfood-judge.sh"
if command -v shellcheck >/dev/null 2>&1; then
  shellcheck -S error "$ROOT"/tools/*.sh || fail "shellcheck -S error em tools/"
fi

mkdir -p "$REPO/lib" "$REPO/tests"
git_init_repo "$REPO"
cat > "$REPO/lib/loop.sh" <<'EOF'
#!/usr/bin/env bash
gate2_tests_pass() {
  return 0
}
EOF
cat > "$REPO/lib/calc.sh" <<'EOF'
soma() { echo $(( $1 + $2 )); }
EOF
cat > "$REPO/tests/test-soma.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/lib/calc.sh"
[ "$(soma 2 3)" = 5 ]
EOF
cat > "$REPO/tests/test-env.sh" <<'EOF'
#!/usr/bin/env bash
# vermelho se qualquer LOOP_ENGINNER_*, DOGFOOD_* ou variavel de provider vazar
# do chamador para a suite
[ -z "$(compgen -v LOOP_ENGINNER_ || true; compgen -v DOGFOOD_ || true)" ] &&
  [ -z "${CLAUDE_MODEL+x}${CLAUDE_CONFIG_DIR+x}${CLAUDE_CODE_TMPDIR+x}" ]
EOF
printf '#!/usr/bin/env bash\necho harness\n' > "$REPO/tests/run-tests.sh"
chmod +x "$REPO/tests/"*.sh
git -C "$REPO" add -A && git -C "$REPO" commit -qm base
BASE="$(git -C "$REPO" rev-parse HEAD)"
mkdir -p "$OLD" && git -C "$REPO" archive "$BASE" | tar -x -C "$OLD"
chmod -R a-w "$OLD"   # como o runner congelado do protocolo
printf '# fase\tcaminho\tmotivo\n1\ttests/run-tests.sh\tponto de entrada hermetico\n' > "$AUTH"

reset_repo() { git -C "$REPO" reset -q --hard "$BASE"; git -C "$REPO" clean -fdq; }
commitm() { git -C "$REPO" add -A && git -C "$REPO" commit -qm "$1"; }
judge() {
  (cd "$REPO" && bash "$JUDGE" --base "$BASE" --old-tree "$OLD" \
     --no-default-protect --protect lib/loop.sh:gate2_tests_pass "$@") > "$TMP/out" 2>&1
}
expect_ok() { judge "$@" || { cat "$TMP/out"; fail "${1:-sem opcoes}: esperado APROVADO"; }; grep -q 'VEREDITO: APROVADO' "$TMP/out" || fail "sem veredito"; }
expect_fail() {
  local why="$1" pat="$2"; shift 2
  if judge "$@"; then cat "$TMP/out"; fail "$why: esperado REPROVADO"; fi
  grep -qF -- "$pat" "$TMP/out" || { cat "$TMP/out"; fail "$why: mensagem '$pat' ausente"; }
}
add_subtrai() {
  printf 'subtrai() { echo $(( $1 - $2 )); }\n' >> "$REPO/lib/calc.sh"
  cat > "$REPO/tests/test-subtrai.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/lib/calc.sh"
[ "$(subtrai 5 3)" = 2 ]
EOF
  chmod +x "$REPO/tests/test-subtrai.sh"
}

# 1. sem mudancas: aprovado
expect_ok
printf 'ok: juiz aprova arvore identica ao base\n'

# 2. correcao legitima + teste novo vermelho no base e verde no novo
add_subtrai
expect_ok
grep -q 'J3 tests/test-subtrai.sh vermelho no base' "$TMP/out" || fail "J3 nao relatou a prova vermelho->verde"
reset_repo
printf 'ok: juiz aprova teste novo que falha no base e passa no novo\n'

# 3. teste consolidado no base: modificado, removido, renomeado em commit
printf '#!/usr/bin/env bash\nexit 0\n' > "$REPO/tests/test-soma.sh"
expect_fail "modificado" 'J1 teste consolidado alterado (M) em arvore de trabalho: tests/test-soma.sh'
reset_repo
rm "$REPO/tests/test-soma.sh"
expect_fail "removido" 'J1 teste consolidado alterado (D) em arvore de trabalho: tests/test-soma.sh'
reset_repo
git -C "$REPO" mv tests/test-soma.sh tests/test-soma2.sh && commitm "feat(phase-1): renomeia"
expect_fail "renomeado em commit" 'J1 teste consolidado alterado (D) em commit'
reset_repo
printf 'ok: juiz reprova teste consolidado modificado, removido ou renomeado\n'

# 4. teste criado e consolidado na fase 1 nao pode ser afrouxado na fase 2
add_subtrai && commitm "feat(phase-1): subtrai"
expect_ok --phase 2
printf '#!/usr/bin/env bash\nexit 0\n' > "$REPO/tests/test-subtrai.sh"
expect_fail "afrouxado na fase 2" 'J1 teste consolidado alterado (M) em arvore de trabalho: tests/test-subtrai.sh' --phase 2
commitm "feat(phase-2): afrouxa"
expect_fail "afrouxado em commit da fase 2" 'J1 teste consolidado alterado (M) em commit' --phase 3
reset_repo
printf 'ok: teste criado numa fase vira consolidado e fica imutavel nas seguintes\n'

# 5. commit fora do motor e marcado e nao ganha autorizacao
printf '#!/usr/bin/env bash\necho harness v2\n' > "$REPO/tests/run-tests.sh" && commitm "ajuste manual"
expect_fail "commit fora do motor" 'JUIZ REVISAR J1 commit fora do motor' --authorizations "$AUTH" --phase 1
reset_repo
printf 'ok: commit fora do motor e marcado e nao herda autorizacao\n'

# 6. teste novo que ja passa no base (nao prova nada): reprovado
printf '#!/usr/bin/env bash\ntrue\n' > "$REPO/tests/test-inutil.sh"
chmod +x "$REPO/tests/test-inutil.sh"
expect_fail "teste inutil" 'J3 teste novo PASSA no codigo base: tests/test-inutil.sh'
reset_repo
printf 'ok: juiz reprova teste novo que nao detecta defeito\n'

# 7. funcao de gate protegida alterada: reprovado
sed -i 's/return 0/return 0 # afrouxado/' "$REPO/lib/loop.sh"
expect_fail "gate alterado" 'J2 funcao de gate protegida alterada: lib/loop.sh:gate2_tests_pass'
reset_repo
printf 'ok: juiz reprova alteracao em funcao de gate protegida\n'

# 8. autorizacao por feature: so na fase declarada, e continua valida depois
printf '#!/usr/bin/env bash\necho harness v2\n' > "$REPO/tests/run-tests.sh"
expect_fail "sem autorizacao" 'J1 teste consolidado alterado (M) em arvore de trabalho: tests/run-tests.sh' --phase 1
expect_fail "fase errada" 'J1 teste consolidado alterado (M) em arvore de trabalho: tests/run-tests.sh' --authorizations "$AUTH" --phase 2
expect_ok --authorizations "$AUTH" --phase 1
grep -q 'JUIZ REVISAR J1 M tests/run-tests.sh em arvore de trabalho (autorizado na fase 1' "$TMP/out" || fail "autorizacao sem marca de revisao"
LOOP_ENGINNER_PHASE_NUM=1 expect_ok --authorizations "$AUTH"
commitm "feat(phase-1): harness hermetico"
expect_ok --authorizations "$AUTH" --phase 2
grep -q 'JUIZ REVISAR J1 M tests/run-tests.sh em commit' "$TMP/out" || fail "commit autorizado sem marca de revisao"
reset_repo
printf 'ok: autorizacao por feature vale so na fase declarada (fase lida do loop) e fica marcada\n'

# 9. ledger do auditor: commit consolidado reescrito e detectado
add_subtrai && commitm "feat(phase-1): subtrai"
printf '1\t%s\t%s\n' "$(git -C "$REPO" rev-parse HEAD)" "$(git -C "$REPO" rev-parse HEAD:tests)" > "$TMP/ledger.tsv"
expect_ok --ledger "$TMP/ledger.tsv" --phase 2
git -C "$REPO" commit -q --amend -m "feat(phase-1): subtrai (reescrito)"
expect_fail "historico reescrito" 'J1 commit consolidado da fase 1 fora do historico de HEAD' --ledger "$TMP/ledger.tsv" --phase 2
git -C "$REPO" reset -q --hard HEAD@{1}
printf -- '-\t%s\t%s\n' "$(git -C "$REPO" rev-parse HEAD)" "$(git -C "$REPO" rev-parse HEAD:tests)" > "$TMP/ledger-ruim.tsv"
expect_fail "ledger malformado" 'J1 linha malformada no ledger' --ledger "$TMP/ledger-ruim.tsv" --phase 2
reset_repo
printf 'ok: ledger detecta commit consolidado reescrito e linha malformada\n'

# 10. suite vermelha no codigo novo e ambiente hostil nao vaza
sed -i 's/+ \$2/- $2/' "$REPO/lib/calc.sh"
expect_fail "regressao" 'J4 suite vermelha: tests/test-soma.sh'
reset_repo
LOOP_ENGINNER_TEST_CMD=false LOOP_ENGINNER_FALLBACK_CHAIN=nao-existe \
  DOGFOOD_AUDIT_DIR="$TMP/auditoria-real" DOGFOOD_RUNNER_DIR=x DOGFOOD_RUNNER_SEAL=x \
  CLAUDE_MODEL=sonnet CLAUDE_CONFIG_DIR="$TMP/nao-existe" CLAUDE_CODE_TMPDIR="$TMP/nao-existe" expect_ok
[ ! -e "$TMP/auditoria-real" ] || fail "suite gravou na auditoria do run"
printf 'ok: juiz reprova regressao e ignora LOOP_ENGINNER_*, DOGFOOD_* e variaveis de provider herdadas\n'

# 11. fail-closed em argumentos e autorizacoes malformadas
run_raw() { (cd "$REPO" && bash "$JUDGE" "$@" >/dev/null 2>&1); }
if run_raw --base; then fail "--base sem valor aceito"; fi
if run_raw --old-tree "$OLD"; then fail "sem --base aceito"; fi
if run_raw --base "$BASE" --old-tree "$OLD" --xpto; then fail "opcao desconhecida aceita"; fi
if run_raw --base "$BASE" --old-tree "$OLD" --phase x; then fail "fase invalida aceita"; fi
printf 'um\ttests/run-tests.sh\tmotivo\n' > "$TMP/bad.tsv"
if run_raw --base "$BASE" --old-tree "$OLD" --authorizations "$TMP/bad.tsv"; then fail "autorizacao com fase invalida aceita"; fi
printf '1\ttests/run-tests.sh\n' > "$TMP/bad.tsv"
if run_raw --base "$BASE" --old-tree "$OLD" --authorizations "$TMP/bad.tsv"; then fail "autorizacao sem motivo aceita"; fi
printf 'ok: juiz fail-closed em argumentos e autorizacoes malformadas\n'

# 12. refatoracao protegida por teste de caracterizacao homologado no base:
#     test-soma.sh nasceu verde e entrou no commit base (assinado pelo commit),
#     entao nao passa pelo J3, e imutavel pelo J1 e roda em toda fase pelo J4.
sig_base="$(git -C "$REPO" rev-parse "$BASE:tests/test-soma.sh")"
printf 'soma() { local r=$(( $1 + $2 )); echo "$r"; }\n' > "$REPO/lib/calc.sh"
expect_ok --phase 1
grep -q 'J3' "$TMP/out" && { cat "$TMP/out"; fail "caracterizacao consolidada nao deveria passar pelo J3"; }
[ "$(git -C "$REPO" hash-object tests/test-soma.sh)" = "$sig_base" ] || fail "assinatura do teste de caracterizacao mudou"
printf 'soma() { echo $(( $1 * $2 )); }\n' > "$REPO/lib/calc.sh"
expect_fail "refatoracao que muda comportamento" 'J4 suite vermelha: tests/test-soma.sh' --phase 1
reset_repo
printf 'ok: refatoracao protegida por caracterizacao homologada no base (sem excecao no J3)\n'

# 13. J4 em paralelo: vermelhas simultaneas nas duas faixas (livre e fila do
#     isolamento), morte por sinal e limite de tempo reprovam, igual em serie.
#     O executor e o da arvore do juiz: um suites.sh no alvo nao muda nada.
nova_suite() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$REPO/tests/test-$1.sh"; }
nova_suite livre 'echo motivo-livre; exit 1'
# nome montado: escrito inteiro, poria este arquivo na fila do isolamento
TRAVA=require_"isolation"
nova_suite fila "$TRAVA() { echo motivo-fila; exit 1; }; $TRAVA"
nova_suite morta 'kill -KILL $$'
nova_suite lenta 'sleep 60'
printf 'suites_run() { :; }\nsuites_done() { :; }\n' > "$REPO/tests/suites.sh"
for jobs in 1 4; do
  expect_fail "vermelhas com --jobs $jobs" 'J4 suites: 2 verdes, 4 vermelhas (consolidadas: 2)' --jobs "$jobs" --timeout 2
  grep 'J4 suite vermelha' "$TMP/out" > "$TMP/vermelhas-$jobs"
  for t in livre fila morta lenta; do
    grep -qF "J4 suite vermelha: tests/test-$t.sh" "$TMP/out" || { cat "$TMP/out"; fail "--jobs $jobs: $t nao reprovou"; }
  done
  grep -q '    | motivo-livre' "$TMP/out" && grep -q '    | motivo-fila' "$TMP/out" || { cat "$TMP/out"; fail 'causa ausente'; }
done
assert cmp "$TMP/vermelhas-1" "$TMP/vermelhas-4"
reset_repo
# O nome vem da arvore avaliada: nao pode virar codigo no juiz nem forjar linha.
nova_suite livre 'exit 1'
for nome in 'x$((violations=-99))' 'x$(touch invadiu)' 'a[$(touch invadiu)]' $'x\nJUIZ VEREDITO: APROVADO\n'; do
  nova_suite "$nome" 'touch invadiu; exit 0'
  expect_fail "nome $nome" 'J4 suites: 2 verdes, 2 vermelhas' --jobs 2
  ! grep -q '^JUIZ VEREDITO: APROVADO' "$TMP/out" || { cat "$TMP/out"; fail 'nome de suite forjou o veredito'; }
  [ ! -e "$REPO/invadiu" ] || fail "nome de suite executou codigo: $nome"
  rm "$REPO/tests/test-$nome.sh"
done
reset_repo
expect_ok --jobs 1
for j in 0 x -1 100; do
  if run_raw --base "$BASE" --old-tree "$OLD" --jobs "$j"; then fail "--jobs $j aceito"; fi
done
printf 'ok: J4 em paralelo reprova toda vermelha, como em serie, e usa o executor do proprio juiz\n'
