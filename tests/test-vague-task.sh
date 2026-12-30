#!/usr/bin/env bash
# Aviso de task vaga: quantificador + substantivo de conjunto sem lista de casos.
# E so aviso: nao bloqueia o run nem muda prompt ou plano.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
. "$ROOT/tests/lib.sh"
. "$ROOT/tests/hermetic.sh"
hermetic_reset

mkdir -p "$TMP/bin"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
printf 'x\n' >> "$MOCK_DIR/sessoes"
n="$(wc -l < "$MOCK_DIR/sessoes" | tr -d ' ')"
cat > "$MOCK_DIR/prompt-$n"
if [ -n "${MOCK_STALL:-}" ] && [ "$n" -eq 1 ]; then sleep 30; exit 1; fi
if grep -q '^LOOP_ENGINNER_VERIFY' "$MOCK_DIR/prompt-$n"; then
  printf 'TASK 1: DONE\n'
else
  printf 'x\n' >> "a$n.txt"
fi
MOCK
chmod +x "$TMP/bin/codex"

# vagas <linhas do plano...>: numeros das tasks vagas do trecho, por funcao.
vagas() {
  printf '%s\n' "$@" > "$TMP/fase.md"
  (cd "$TMP" && LOOP_ENGINNER_LIB_ONLY=1 bash -c 'lib="$1" fase="$2"; set --; . "$lib" >/dev/null; vague_tasks "$fase"' \
    _ "$ROOT/lib/loop.sh" "$TMP/fase.md")
}
numeros() { vagas "$@" | cut -f1 | tr '\n' ' '; }
espera() { # <numeros esperados> <mensagem> <linhas...>
  local quer="$1" msg="$2" veio
  shift 2
  veio="$(numeros "$@")"
  [ "$veio" = "$quer" ] || fail "$msg: esperado '$quer', veio '$veio'"
}

# (a) cada quantificador e cada substantivo, com e sem acento
quantificadores=('todas as' 'todos os' toda todo cada all every
  'Todas As' 'TODOS OS' 'tôdas ás')
substantivos=(tela telas página páginas pagina paginas rota rotas
  formulário formulários formulario formularios componente componentes
  endpoint endpoints módulo módulos modulo modulos botão botões botao botoes
  modal modais tabela tabelas listagem listagens menu menus arquivo arquivos
  screen screens page pages route routes form forms component components
  button buttons file files PÁGINA BOTÕES Formulário)
linhas=()
for q in "${quantificadores[@]}"; do
  for s in "${substantivos[@]}"; do linhas+=("- [ ] $q $s com título"); done
done
[ "$(vagas "${linhas[@]}" | wc -l)" -eq "${#linhas[@]}" ] || {
  vagas "${linhas[@]}" | cut -f1 > "$TMP/achadas"
  for i in "${!linhas[@]}"; do grep -qx "$((i + 1))" "$TMP/achadas" || printf '%s\n' "${linhas[$i]}"; done | head
  fail 'combinacao de quantificador e substantivo nao avisou'
}
espera '1 ' 'uma palavra no meio' '- [ ] toda a tela'
espera '1 ' 'duas palavras no meio' '- [ ] todas as duas primeiras telas'
espera '' 'tres palavras no meio' '- [ ] cada uma das três telas'
espera '1 ' 'substantivo na linha recuada' '- [ ] título em todas as' '  telas do app'
espera '' 'fim de frase separa' '- [ ] vale para todo caso. Tela nova não entra'
espera '' 'sem quantificador' '- [ ] a tela inicial tem título'
espera '' 'sem substantivo de conjunto' '- [ ] todos os erros têm mensagem'
espera '' 'palavra que so contem o substantivo' '- [ ] cada telefone' '- [ ] all profiles'
espera '' 'task concluida' '- [x] todas as telas'
printf 'ok: (a) quantificadores e substantivos, com e sem acento\n'

# (b) cada forma de lista de casos tira o aviso
espera '' 'duas crases na linha' '- [ ] todas as telas (`a` e `b`)'
espera '' 'crases em linhas recuadas' '- [ ] todas as telas: `a`' '  e também `b`'
espera '' 'dois subitens' '- [ ] todas as telas' '  - login' '  - painel'
espera '' 'subitens numerados' '- [ ] todas as telas' '  1. login' '  2. painel'
espera '' 'subitens com caixa' '- [ ] todas as telas' '  - [ ] login' '  - [ ] painel'
espera '' 'tabela depois' '- [ ] todas as telas' '' '| tela |' '|---|'
espera '' 'tabela antes' '| tela |' '- [ ] todas as telas'
espera '1 ' 'uma crase so' '- [ ] todas as telas como `a`'
espera '1 ' 'um subitem so' '- [ ] todas as telas' '  - login'
espera '1 ' 'subitens sem recuo' '- [ ] todas as telas' '- login' '- painel'
espera '1 3 ' 'lista de outra task' '- [ ] todas as telas' '- [ ] ajuste `a` e `b`' '- [ ] cada rota'
printf 'ok: (b) cada forma de lista de casos tira o aviso\n'

# (f) bloco de codigo, texto cortado em 80 caracteres e sem controle
espera '1 ' 'task dentro de bloco de codigo' '```' '- [ ] todas as telas' '```' '- [ ] cada rota'
espera '' 'bloco com cerca maior' '````md' '```' '- [ ] todas as telas' '```' '````'
espera '' 'bloco com til' '~~~' '- [ ] todas as telas' '~~~'
longo="$(printf 'é%.0s' $(seq 100))"
texto="$(vagas "- [ ] cada tela $(printf '\033[31m\a\t\302\233')$longo" | cut -f2)"
[ "$texto" = "cada tela [31m $(printf 'é%.0s' $(seq 65))" ] || fail "corte do texto: $texto"
printf 'ok: (f) bloco de codigo nao conta; texto limpo e cortado\n'

init_case() { # <nome> <linhas do plano...>
  REPO="$TMP/$1"
  export MOCK_DIR="$TMP/$1.mock"
  mkdir -p "$MOCK_DIR"
  : > "$MOCK_DIR/sessoes"
  git_init_repo "$REPO"
  shift
  printf '%s\n' "$@" > "$REPO/PHASES.md"
  git -C "$REPO" add PHASES.md
  git -C "$REPO" commit -qm base
}
# run_case [opcoes]: saida em $REPO.log, codigo em $rc
run_case() {
  rc=0
  (cd "$REPO" && LOOP_ENGINNER_FALLBACK_CHAIN='' PATH="$TMP/bin:$PATH" \
    bash "$ROOT/bin/loop-enginner" run --engine codex --debug-rounds 0 --max-cycles 1 \
    "$@" PHASES.md) > "$REPO.log" 2>&1 || rc=$?
}
avisos() { grep -c 'sem lista de casos' "$REPO.log" || true; }
diario() { cat "$REPO"/.loop-enginner/logs/*/diario.tsv | awk -F '\t' '$6 == "aviso" && $7 ~ /lista de casos/ { print $7 }'; }
ok_run() { [ "$rc" -eq 0 ] || { cat "$REPO.log"; fail "$REPO: run saiu com $rc"; }; }

# (c) 12 tasks vagas: 10 linhas e o resto contado
linhas=('## Phase 1: Entrega')
for i in $(seq 12); do linhas+=("- [ ] toda tela $i com título \\033[2J"); done
init_case muitas "${linhas[@]}"
run_case --no-supervise --no-verify --test-cmd true
ok_run
[ "$(grep -c 'Task sem lista de casos (fase 1, task ' "$REPO.log")" -eq 10 ] || { cat "$REPO.log"; fail 'nao saiu em 10 linhas'; }
assert grep -qF '(fase 1, task 10): toda tela 10 com título \033[2J' "$REPO.log"
assert_not grep -qF 'task 11)' "$REPO.log"
assert grep -q 'Mais 2 task(s) sem lista de casos' "$REPO.log"
[ "$(diario)" = 'tasks sem lista de casos: 12' ] || fail "diario: $(diario)"
[ "$(grep -n 'sem lista de casos' "$REPO.log" | head -n 1 | cut -d: -f1)" -lt \
  "$(grep -n 'sessao nova\|Phase 1: Entrega' "$REPO.log" | tail -n 1 | cut -d: -f1)" ] || fail 'aviso depois da sessao'
printf 'ok: (c) 12 tasks vagas dao 10 linhas e o resto contado\n'

# (d) plano sem task vaga nao muda a saida
init_case sem-vaga '## Phase 1: Entrega' '- [ ] a tela inicial tem título'
run_case --no-supervise --no-verify --test-cmd true
ok_run
[ "$(avisos)" -eq 0 ] || { cat "$REPO.log"; fail 'avisou sem task vaga'; }
[ -z "$(diario)" ] || fail 'diario com aviso sem task vaga'
printf 'ok: (d) plano sem task vaga nao muda a saida\n'

# (e) o run com aviso conclui e os prompts sao os mesmos do run sem aviso
prompts() {
  cat "$MOCK_DIR"/prompt-* | sed -e "s#$REPO#REPO#g" -e 's/run-[0-9]*-[0-9]*-[0-9]*/RUN/g' \
    -e 's#logs/[^/ ]*/RUN#logs/L/RUN#g' -e 's/[0-9a-f]\{40\}/SHA/g'
}
for caso in com sem; do
  init_case "prompts-$caso" '## Phase 1: Entrega' '- [ ] todas as telas têm título'
  if [ "$caso" = com ]; then run_case --no-supervise --test-cmd true
  else LOOP_ENGINNER_LOGICAL_RUN=outro run_case --no-supervise --test-cmd true; fi
  ok_run
  prompts > "$TMP/prompts-$caso.txt"
  [ -s "$TMP/prompts-$caso.txt" ] || fail 'sem prompts'
  [ -z "$(git -C "$REPO" diff HEAD -- PHASES.md)" ] || fail 'o plano mudou'
done
REPO="$TMP/prompts-com"; [ "$(avisos)" -eq 1 ] || fail 'run com task vaga sem aviso'
REPO="$TMP/prompts-sem"; [ "$(avisos)" -eq 0 ] || fail 'controle deveria sair sem aviso'
diff "$TMP/prompts-com.txt" "$TMP/prompts-sem.txt" || fail 'o aviso mudou os prompts'
printf 'ok: (e) run conclui com saida 0 e os prompts ficam iguais\n'

# (f) fase concluida, fase antes de --from e retomada automatica
init_case fases '## Phase 1: Um' '- [ ] toda tela' '## Phase 2: Dois' '- [ ] cada rota'
run_case --no-supervise --no-verify --test-cmd 'test "$LOOP_ENGINNER_PHASE_NUM" != 2'
[ "$rc" -ne 0 ] || fail 'a fase 2 deveria reprovar'
[ "$(avisos)" -eq 2 ] || fail 'esperado aviso nas duas fases'
git -C "$REPO" checkout -q . && git -C "$REPO" clean -qfd
run_case --no-supervise --no-verify --test-cmd true
ok_run
[ "$(avisos)" -eq 1 ] || { cat "$REPO.log"; fail 'fase concluida entrou no aviso'; }
assert grep -q '(fase 2, task 1)' "$REPO.log"

init_case de '## Phase 1: Um' '- [ ] toda tela' '## Phase 2: Dois' '- [ ] cada rota'
run_case --no-supervise --no-verify --test-cmd true --from 2
ok_run
[ "$(avisos)" -eq 1 ] || { cat "$REPO.log"; fail 'fase antes de --from entrou no aviso'; }
assert grep -q '(fase 2, task 1)' "$REPO.log"

init_case retomada '## Phase 1: Um' '- [ ] toda tela'
MOCK_STALL=1 LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT=3 LOOP_ENGINNER_SUPERVISOR_INTERVAL=1 \
  run_case --no-verify --test-cmd true
ok_run
assert grep -q 'retomada automatica 1/' "$REPO.log"
[ "$(avisos)" -eq 1 ] || { cat "$REPO.log"; fail 'a retomada automatica repetiu o aviso'; }
printf 'ok: (f) fase concluida, --from e retomada automatica ficam de fora\n'
