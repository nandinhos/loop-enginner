#!/usr/bin/env bash
# Executor paralelo (tests/suites.sh) pelo run-tests.sh, numa arvore sintetica:
# nenhuma vermelha some, a fila do isolamento roda uma por vez, o resultado e o
# mesmo em serie e em paralelo, e interromper nao deixa processo para tras.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

A="$TMP/arvore"
export MARCAS="$TMP/marcas"
mkdir -p "$A/tests" "$A/lib" "$MARCAS"
cp "$ROOT"/tests/{run-tests,suites,hermetic}.sh "$A/tests/"
cp "$ROOT/lib/proc.sh" "$A/lib/"
suite() { { printf '#!/usr/bin/env bash\n'; cat; } > "$A/tests/test-$1.sh"; }
# roda <paralelos>: saida em $TMP/out, codigo em $rc
roda() { rc=0; rm -f "$MARCAS"/*; SUITE_JOBS="$1" bash "$A/tests/run-tests.sh" > "$TMP/out" 2>&1 || rc=$?; }
tem() { grep -qE -- "$1" "$TMP/out" || { cat "$TMP/out"; fail "saida sem: $1"; }; }

# Duas livres que so passam juntas: cada uma espera a marca da outra.
for par in 'a b' 'b a'; do
  suite "junto-${par% *}" <<EOF
: > "\$MARCAS/junto-${par% *}"
for _ in \$(seq 100); do [ -e "\$MARCAS/junto-${par#* }" ] && exit 0; sleep 0.1; done
exit 1
EOF
done
# Tres da fila, pelos dois nomes da trava: falham se outra estiver no meio. Os
# nomes sao montados: escritos inteiros, poriam este arquivo na fila.
TRAVA=require_"isolation" TRAVA2=_isolation_"lock"
for n in "1 $TRAVA" "2 $TRAVA2" "3 $TRAVA"; do
  suite "fila-${n% *}" <<EOF
${n#* }() { mkdir "\$MARCAS/dentro" || exit 1; sleep 0.5; rmdir "\$MARCAS/dentro"; }
${n#* }
EOF
done
# Duas compartilhadas que so passam juntas, e nunca com uma exclusiva no meio.
for par in 'a b' 'b a'; do
  suite "compart-${par% *}" <<EOF
$TRAVA() { :; }
$TRAVA compartilhada
: > "\$MARCAS/compart-${par% *}"
for _ in \$(seq 100); do
  [ ! -e "\$MARCAS/dentro" ] || exit 2
  [ ! -e "\$MARCAS/compart-${par#* }" ] || { sleep 0.5; [ ! -e "\$MARCAS/dentro" ]; exit; }
  sleep 0.1
done
exit 1
EOF
done
roda 6
[ "$rc" -eq 0 ] || { cat "$TMP/out"; fail "arvore verde saiu com $rc"; }
tem '^RESULT: 7 passaram, 0 falharam$'
printf 'ok: livres e compartilhadas rodam juntas; as exclusivas, uma por vez\n'

# Vermelhas nas duas faixas, ao mesmo tempo, e uma morta por sinal.
rm "$A"/tests/test-junto-*.sh "$A"/tests/test-compart-*.sh
suite livre-ruim <<< 'echo motivo-livre; exit 3'
suite fila-ruim <<< "$TRAVA() { :; }; $TRAVA; echo motivo-fila; exit 4"
suite morta <<< 'kill -KILL $$'
suite verde <<< 'exit 0'
for jobs in 1 6; do
  roda "$jobs"
  [ "$rc" -eq 1 ] || { cat "$TMP/out"; fail "vermelhas com $jobs em paralelo sairam com $rc"; }
  tem '^VERMELHAS: test-fila-ruim.sh test-livre-ruim.sh test-morta.sh$'
  tem '^RESULT: 4 passaram, 3 falharam$'
  tem '^motivo-livre$'
  tem '^motivo-fila$'
  tem '^FAIL test-livre-ruim.sh \(exit 3, '
  tem '^FAIL test-morta.sh \(exit 137, '
done
printf 'ok: toda vermelha aparece, com o mesmo resultado em serie e em paralelo\n'

# A suite consegue tratar INT, que o segundo plano deixaria ignorado, e nao le
# a entrada de quem chamou.
rm "$A"/tests/test-*.sh
suite sinal <<< 'trap "exit 0" INT; kill -INT $$; exit 1'
suite entrada <<< '! read -r _'
rc=0; printf 'x\n' | SUITE_JOBS=2 bash "$A/tests/run-tests.sh" > "$TMP/out" 2>&1 || rc=$?
[ "$rc" -eq 0 ] || { cat "$TMP/out"; fail 'INT ignorado ou entrada do chamador lida pela suite'; }
printf 'ok: sinais no padrao e entrada vazia\n'

for ruim in 0 -1 x 100; do
  roda "$ruim"
  [ "$rc" -eq 2 ] || fail "SUITE_JOBS=$ruim: esperava saida 2, veio $rc"
done
printf 'ok: SUITE_JOBS invalido recusado\n'

# Interromper encerra as suites e o que elas abriram.
rm "$A"/tests/test-*.sh
for n in 1 2; do
  suite "longa-$n" <<EOF
sleep 600 & echo \$! > "\$MARCAS/neto-$n.tmp"
mv "\$MARCAS/neto-$n.tmp" "\$MARCAS/neto-$n"
wait
EOF
done
rm -f "$MARCAS"/*
SUITE_JOBS=2 bash "$A/tests/run-tests.sh" > "$TMP/out" 2>&1 & corrida=$!
for _ in $(seq 100); do [ -e "$MARCAS/neto-1" ] && [ -e "$MARCAS/neto-2" ] && break; sleep 0.1; done
netos=("$(cat "$MARCAS/neto-1")" "$(cat "$MARCAS/neto-2")")
kill -0 "${netos[@]}" || fail 'controle: as suites longas nao estavam rodando'
kill -TERM "$corrida"
rc=0; wait "$corrida" || rc=$?
[ "$rc" -eq 143 ] || fail "interrompida: esperava saida 143, veio $rc"
for pid in "${netos[@]}"; do
  ! kill -0 "$pid" 2>/dev/null || { kill -KILL "$pid"; fail "processo $pid sobrou depois da interrupcao"; }
done
! grep -q '^RESULT' "$TMP/out" || fail 'interrompida imprimiu resultado'
printf 'ok: interromper encerra as suites e os processos delas\n'
