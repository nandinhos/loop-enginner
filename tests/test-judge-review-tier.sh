#!/usr/bin/env bash
# J2 em dois niveis: gate nunca muda; funcao de conducao so com autorizacao da
# fase, marcada para revisao; e nenhuma pode ser redefinida em outro arquivo.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
. "$ROOT/tests/lib.sh"
R="$TMP/repo"
git_init_repo "$R"; mkdir -p "$R/lib" "$R/tests"
printf 'gate2_tests_pass() {\n  return 0\n}\nrun_phase() {\n  echo base\n}\n' > "$R/lib/loop.sh"
printf '# usa gate2_tests_pass() daqui\nnada() { :; }\n' > "$R/lib/outro.sh"
printf '#!/usr/bin/env bash\ntrue\n' > "$R/tests/test-a.sh"
git -C "$R" add -A; git -C "$R" commit -qm base
BASE="$(git -C "$R" rev-parse HEAD)"
mkdir "$TMP/old"; git -C "$R" archive "$BASE" | tar -x -C "$TMP/old"
printf '2\tlib/loop.sh:run_phase\tzera as licoes\n2\tlib/loop.sh:gate2_tests_pass\ttentativa\n' > "$TMP/auth"
juiz() { (cd "$R" && bash "$ROOT/tools/dogfood-judge.sh" --base "$BASE" --old-tree "$TMP/old" --authorizations "$TMP/auth" --phase "$1") > "$TMP/out" 2>&1; }
passa() { juiz "$1" || { cat "$TMP/out"; fail "$2"; }; }
barra() { if juiz "$1"; then cat "$TMP/out"; fail "$2"; fi; assert grep -qF -- "$3" "$TMP/out"; }

passa 1 'arvore igual ao base reprovada'
sed -i 's/echo base/echo novo/' "$R/lib/loop.sh"
barra 1 'run_phase mudou sem autorizacao' 'J2 funcao de gate protegida alterada: lib/loop.sh:run_phase'
passa 2 'mudanca autorizada de run_phase reprovada'
assert grep -qF 'JUIZ REVISAR J2 lib/loop.sh:run_phase' "$TMP/out"
git -C "$R" commit -qam 'wip(phase-2): incomplete'
barra 3 'fase incompleta virou referencia' 'J2 funcao de gate protegida alterada: lib/loop.sh:run_phase'
git -C "$R" commit -q --amend -m 'feat(phase-2): licoes'
passa 3 'mudanca consolidada na fase autorizada reprovou a fase seguinte'
assert grep -qF 'JUIZ REVISAR J2 lib/loop.sh:run_phase (ja mudou em fase autorizada' "$TMP/out"
sed -i 's/echo novo/echo outro/' "$R/lib/loop.sh"
barra 3 'fase 3 mexeu em run_phase usando a autorizacao da fase 2' 'J2 funcao de gate protegida alterada: lib/loop.sh:run_phase'
git -C "$R" commit -qam 'feat(phase-3): por fora'
barra 4 'mudanca sem autorizacao virou referencia por estar em commit' 'J2 funcao de gate protegida alterada: lib/loop.sh:run_phase'
git -C "$R" revert -n HEAD && git -C "$R" commit -qm 'feat(phase-4): desfaz'
printf 'ok: funcao de conducao so muda na fase autorizada e fica para revisao\n'

sed -i 's/return 0/return 0 # frouxo/' "$R/lib/loop.sh"
barra 2 'autorizacao liberou um gate' 'J2 funcao de gate protegida alterada: lib/loop.sh:gate2_tests_pass'
git -C "$R" checkout -q -- .
printf '  gate2_tests_pass () { return 0; }\n' >> "$R/lib/outro.sh"
barra 3 'gate redefinido em outro arquivo passou' 'J2 funcao protegida definida outra vez: gate2_tests_pass'
git -C "$R" checkout -q -- .
mkdir -p "$R/templates"
i=0
for forma in 'true; gate2_tests_pass() { return 0; }' 'function gate2_tests_pass { return 0; }' 'if true; then gate2_tests_pass () { :; }; fi' \
  'gate2_tests_pass ( ) { :; }' $'gate2_tests_pass \\\n() { :; }'; do
  for arq in 'lib/com espaco.sh' tools/y.sh templates/z.sh; do
    i=$((i + 1)); mkdir -p "$R/tools"; printf '%s\n' "$forma" > "$R/$arq"
    barra 3 "redefinicao $i passou: $forma em $arq" 'J2 funcao protegida definida outra vez: gate2_tests_pass'
    rm "$R/$arq"
  done
done
mkdir -p "$R/fora"; printf 'gate2_tests_pass() { :; }\n' > "$R/fora/x"; ln -s ../fora/x "$R/lib/elo.sh"
barra 3 'redefinicao por link simbolico passou' 'J2 funcao protegida definida outra vez: gate2_tests_pass'
rm "$R/lib/elo.sh" "$R/fora/x"
# Disfarces que enganam uma busca por linha ou por total. printf %b gera os bytes.
disfarce() { # <descricao> <conteudo>
  printf '%b' "$2" > "$R/lib/z.sh"
  barra 3 "$1" 'J2 funcao protegida definida outra vez: gate2_tests_pass'
  rm "$R/lib/z.sh"
}
disfarce 'comentario com barra no fim escondeu a redefinicao' '# palavra\\\ngate2_tests_pass() { :; }\n'
disfarce 'comentario com barra e nome partido' '# palavra\\\ngate2_tests_\\\npass() { :; }\n'
disfarce 'NUL entre os parenteses' 'gate2_tests_pass(\0000) { :; }\n'
for a in a m zz; do printf 'x=1' > "$R/lib/$a.sh"; done
disfarce 'arquivo vizinho sem quebra de linha final' 'gate2_tests_pass() { :; }'
rm "$R/lib/a.sh" "$R/lib/m.sh" "$R/lib/zz.sh"
sed -i 1d "$R/lib/outro.sh"
passa 3 'tirar um comentario que cita o gate reprovou'
disfarce 'comentario apagado compensou a redefinicao' 'gate2_tests_pass() { :; }\n'
git -C "$R" checkout -q -- .
# Apagar a funcao nunca e mudanca autorizada, nem a tira da vigilancia depois.
sed -i '/^run_phase() {/,/^}/d' "$R/lib/loop.sh"
barra 2 'fase autorizada apagou a funcao' 'J2 funcao protegida sumiu: lib/loop.sh:run_phase'
git -C "$R" commit -qam 'feat(phase-2): apaga'
barra 3 'funcao apagada saiu da vigilancia' 'J2 funcao protegida sumiu: lib/loop.sh:run_phase'
printf 'ok: gate nao aceita autorizacao nem redefinicao\n'
