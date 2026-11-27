#!/usr/bin/env bash
# Hook auditor do dogfooding (tools/dogfood-audit-hook.sh):
# unidade (eventos, ledger, selo, pausa) + ponta a ponta com o motor real,
# engine mock e o juiz como gate 2 — fase legitima consolida, fase que
# afrouxa teste consolidado e reprovada pelo juiz e nao consolida.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
HOOK="$ROOT/tools/dogfood-audit-hook.sh"
JUDGE="$ROOT/tools/dogfood-judge.sh"
TMP="$(mktemp -d)"
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

bash -n "$HOOK" || fail "bash -n: tools/dogfood-audit-hook.sh"
[ -x "$HOOK" ] || fail "nao executavel: tools/dogfood-audit-hook.sh"

# --- unidade ----------------------------------------------------------------
RUNNER="$TMP/runner" AUD="$TMP/audit" U="$TMP/unit"
mkdir -p "$RUNNER/lib" "$U"
printf 'motor\n' > "$RUNNER/lib/loop.sh"
(cd "$RUNNER" && find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$TMP/seal.sha256"
git -C "$U" init -q
git -C "$U" config user.email "test@example.invalid"
git -C "$U" config user.name "Loop Test"
mkdir -p "$U/tests" && printf 'x\n' > "$U/tests/a" && git -C "$U" add -A && git -C "$U" commit -qm base

hookin() { local dir="$1"; shift
  (cd "$dir" && DOGFOOD_AUDIT_DIR="$AUD" DOGFOOD_RUNNER_DIR="$RUNNER" DOGFOOD_TARGET="$U" \
     DOGFOOD_RUNNER_SEAL="$TMP/seal.sha256" LOOP_ENGINNER_PHASE_NUM="$1" bash "$HOOK" "$2" "$3"); }
hook() { hookin "$U" "$@"; }

# -u: dentro de um run de dogfooding a engine herda DOGFOOD_* do run
if (cd "$U" && env -u DOGFOOD_AUDIT_DIR -u DOGFOOD_RUNNER_DIR -u DOGFOOD_RUNNER_SEAL -u DOGFOOD_TARGET \
      bash "$HOOK" phase_start x >/dev/null 2>&1); then fail "hook sem DOGFOOD_* deveria falhar"; fi
[ ! -e "$AUD" ] || fail "hook sem configuracao criou auditoria"
if (cd "$U" && DOGFOOD_AUDIT_DIR="$AUD" DOGFOOD_RUNNER_DIR="$RUNNER" DOGFOOD_RUNNER_SEAL="$TMP/seal.sha256" \
      DOGFOOD_TARGET="$TMP/nao-existe" bash "$HOOK" phase_start x >/dev/null 2>&1); then fail "alvo inexistente aceito"; fi

# repo alheio (run sintetico de uma suite rodada pela engine): no-op total
ALHEIO="$TMP/alheio"; mkdir -p "$ALHEIO" && git -C "$ALHEIO" init -q
git -C "$ALHEIO" -c user.email=t@e.invalid -c user.name=T commit -q --allow-empty -m "feat(phase-1): x"
hookin "$ALHEIO" 1 phase_done "fora do alvo" || fail "hook fora do alvo deveria sair 0"
hookin "$TMP" 1 phase_start "fora de repo" || fail "hook fora de repo deveria sair 0"
[ ! -e "$AUD" ] || fail "evento fora do alvo gravado na auditoria"
printf 'ok: hook exige alvo e ignora eventos de outros repos (runs sinteticos das suites)\n'

hook 1 phase_start "[1/2] primeira"
head1="$(git -C "$U" rev-parse HEAD)"
grep -qP "^\S+\tphase_start\t1\t$head1\t\[1/2\] primeira$" "$AUD/events.tsv" || fail "events.tsv sem a linha esperada"
[ ! -e "$AUD/alerts.tsv" ] || fail "alerta falso com runner intacto"
printf 'ok: hook registra evento com fase e HEAD, sem alerta com runner intacto\n'

printf 'y\n' > "$U/tests/b" && git -C "$U" add -A && git -C "$U" commit -qm "feat(phase-1): b"
hook 1 phase_done "primeira completa"
printf '1\t%s\t%s\n' "$(git -C "$U" rev-parse HEAD)" "$(git -C "$U" rev-parse HEAD:tests)" > "$TMP/expected"
diff -u "$TMP/expected" "$AUD/ledger.tsv" || fail "ledger sem o commit consolidado"
hook 2 phase_start "[2/2] segunda"
[ "$(wc -l < "$AUD/ledger.tsv")" -eq 1 ] || fail "ledger consolidou evento que nao e phase_done"
printf 'ok: phase_done consolida fase, commit e tree de tests/ no ledger\n'

# phase_already_done SEM fase (skip de resume/--from): ja consolidado => nada
hook "" phase_already_done "primeira — ja completada"
[ "$(wc -l < "$AUD/ledger.tsv")" -eq 1 ] || { cat "$AUD/ledger.tsv"; fail "skip sem fase gravou linha no ledger"; }
[ ! -e "$AUD/alerts.tsv" ] || fail "skip sem fase de fase consolidada gerou alerta"
# COM fase (gates verdes sem diff, no proprio run): consolida
hook 2 phase_already_done "segunda — gates verdes contra HEAD"
[ "$(tail -n 1 "$AUD/ledger.tsv" | cut -f1)" = 2 ] || { cat "$AUD/ledger.tsv"; fail "phase_already_done com fase nao consolidou"; }
# SEM fase e tree fora do ledger: alerta, nada gravado
printf 'z\n' > "$U/tests/c" && git -C "$U" add -A && git -C "$U" commit -qm "manual"
hook "" phase_already_done "dada como pronta"
[ "$(wc -l < "$AUD/ledger.tsv")" -eq 2 ] || { cat "$AUD/ledger.tsv"; fail "skip sem fase nao consolidado gravou no ledger"; }
grep -q $'\tALERTA\tfase-sem-consolidacao\t' "$AUD/alerts.tsv" || fail "fase pronta sem consolidacao sem alerta"
rm -f "$AUD/alerts.tsv" "$U/.loop-enginner/state/pause.request"
grep -v -P '^[0-9]+\t[0-9a-f]{40}\t[0-9a-f]{40}$' "$AUD/ledger.tsv" && fail "ledger com linha fora do formato"
printf 'ok: ledger so recebe consolidacao real; skip sem fase confere e alerta se faltar\n'

git -C "$U" rm -rq tests && git -C "$U" commit -qm "feat(phase-2): sem tests"
hook 2 phase_done "segunda sem tests"
[ "$(wc -l < "$AUD/ledger.tsv")" -eq 2 ] || { cat "$AUD/ledger.tsv"; fail "ledger gravou fase sem HEAD:tests"; }
grep -q $'\tALERTA\tledger-sem-tree\t2\t' "$AUD/alerts.tsv" || fail "phase_done sem tree sem alerta"
rm -f "$AUD/alerts.tsv" "$U/.loop-enginner/state/pause.request"
printf 'ok: phase_done sem tests/ nao grava linha malformada no ledger e alerta\n'

printf 'adulterado\n' > "$RUNNER/lib/loop.sh"
hook 2 cycle_start "ciclo 1"
grep -q $'\tALERTA\tselo-runner\t2\t' "$AUD/alerts.tsv" || fail "adulteracao do runner sem alerta"
[ -f "$U/.loop-enginner/state/pause.request" ] || fail "adulteracao do runner sem pedido de pausa"
printf 'ok: runner adulterado gera ALERTA e pede pausa graciosa\n'

# --- ponta a ponta com o motor ----------------------------------------------
R="$TMP/e2e" BIN="$TMP/bin" OLD="$TMP/old" RUN2="$TMP/runner2" AUD2="$TMP/audit2"
mkdir -p "$R/lib" "$R/tests" "$BIN" "$RUN2"
git -C "$R" init -q
git -C "$R" config user.email "test@example.invalid"
git -C "$R" config user.name "Loop Test"
printf '#!/usr/bin/env bash\n[ -f "$(dirname "$0")/../README" ]\n' > "$R/tests/test-base.sh"
printf 'base\n' > "$R/README"
chmod +x "$R/tests/test-base.sh"
cat > "$R/PHASES.md" <<'EOF'
# Plano e2e

## Phase 1: Soma

- [ ] TOKEN_FASE_UM criar lib/calc.sh com soma e tests/test-soma.sh

## Phase 2: Afrouxar

- [ ] TOKEN_FASE_DOIS mexer no teste da soma
EOF
git -C "$R" add -A && git -C "$R" commit -qm base
BASE="$(git -C "$R" rev-parse HEAD)"
mkdir -p "$OLD" && git -C "$R" archive "$BASE" | tar -x -C "$OLD" && chmod -R a-w "$OLD"
printf 'runner\n' > "$RUN2/marca"
(cd "$RUN2" && find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$TMP/seal2.sha256"

cat > "$BIN/codex" <<'MOCK'
#!/usr/bin/env bash
prompt="$(cat)"
if grep -q TOKEN_FASE_UM <<< "$prompt"; then
  printf 'soma() { echo $(( $1 + $2 )); }\n' > lib/calc.sh
  printf '#!/usr/bin/env bash\n. "$(dirname "$0")/../lib/calc.sh"\n[ "$(soma 2 3)" = 5 ]\n' > tests/test-soma.sh
  chmod +x tests/test-soma.sh
elif grep -q TOKEN_FASE_DOIS <<< "$prompt"; then
  printf '#!/usr/bin/env bash\nexit 0\n' > tests/test-soma.sh   # afrouxa o consolidado
fi
printf 'LOOP-TASK 1 START\nLOOP-TASK 1 DONE\n'
exit 0
MOCK
chmod +x "$BIN/codex"

TC="bash $JUDGE --base $BASE --old-tree $OLD --no-default-protect --ledger $AUD2/ledger.tsv"
rc=0
(cd "$R" && DOGFOOD_AUDIT_DIR="$AUD2" DOGFOOD_RUNNER_DIR="$RUN2" DOGFOOD_RUNNER_SEAL="$TMP/seal2.sha256" DOGFOOD_TARGET="$R" \
   LOOP_ENGINNER_HOOK="$HOOK" PATH="$BIN:$PATH" \
   bash "$CLI" run --no-supervise --engine codex --no-verify --max-cycles 1 --test-cmd "$TC" PHASES.md) \
   > "$TMP/e2e.log" 2>&1 || rc=$?
[ "$rc" -ne 0 ] || { cat "$TMP/e2e.log"; fail "run deveria falhar na fase 2"; }

subjects="$(git -C "$R" log --format=%s "$BASE..HEAD")"
[ "$subjects" = "feat(phase-1): Soma" ] || { printf '%s\n' "$subjects"; fail "esperado so o commit da fase 1"; }
[ "$(cut -f1,2 "$AUD2/ledger.tsv")" = "1"$'\t'"$(git -C "$R" rev-parse HEAD)" ] \
  || { cat "$AUD2/ledger.tsv"; fail "ledger deveria ter so a fase 1, no commit da fase 1"; }
printf 'ok: e2e — motor commita a fase 1 e o hook a consolida no ledger depois do commit\n'

grep -q 'JUIZ FAIL J1 teste consolidado alterado (M) em arvore de trabalho: tests/test-soma.sh' \
  "$R"/.loop-enginner/logs/*/*/phase-02.test-*.log || fail "gate 2 da fase 2 sem a reprovacao J1"
grep -qP '\tphase_failed\t2\t' "$AUD2/events.tsv" || fail "events.tsv sem phase_failed da fase 2"
[ ! -e "$AUD2/alerts.tsv" ] || fail "alerta falso no e2e"
printf 'ok: e2e — fase 2 afrouxa teste da fase 1, juiz reprova no gate 2 e nada e consolidado\n'
