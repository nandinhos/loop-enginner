#!/usr/bin/env bash
# Prompt do verificador (gate 3): a fase foi escrita para a implementacao. Uma
# task escrita como acao descreve o estado que a implementacao deixou; o
# verificador confere esse estado, nao repete a acao e nao reprova por nao
# poder escrever. As barreiras de somente leitura e de desempate continuam.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cd "$TMP"
LOOP_ENGINNER_LIB_ONLY=1 source "$ROOT/lib/loop.sh"
# Depois da lib: o fail da suite encerra o teste; o da lib so registra.
. "$ROOT/tests/lib.sh"
PHASES_DIR="$TMP/fases"
PROMPT_DIR="$TMP/prompts"
mkdir -p "$PHASES_DIR" "$PROMPT_DIR"
task="- [ ] Pela ferramenta de shell, execute \`printf 'ola\\n' > ola.txt\` no repositório."
printf '%s\n' '## Phase 1: Medição do layout' "$task" > "$PHASES_DIR/phase-01.md"

arquivo="$(build_verify_prompt phase-01.md 1)"
prompt="$(cat "$arquivo")"
heading='## Fase a verificar (escrita para a implementacao: confira o resultado, nao execute)'

tem() { grep -Fxq -- "$1" "$arquivo" || fail "$2"; }
tem 'Voce e um verificador independente. NAO escreva, edite ou crie nenhum arquivo.' \
  'o verificador deixou de ser somente leitura'
tem '- Na duvida, INCOMPLETE.' 'o desempate conservador sumiu'
assert_contains "$prompt" 'A fase abaixo foi escrita para a sessao de implementacao, que ja rodou antes' \
  'o prompt nao diz que a fase foi escrita para a implementacao'
assert_contains "$prompt" 'em vez de repetir a acao' \
  'o prompt nao manda conferir o estado em vez de repetir a acao'
assert_contains "$prompt" 'nunca reprove uma task so porque repeti-la' \
  'o prompt nao impede reprovar por nao poder escrever'
assert_contains "$prompt" 'ele nunca substitui conferir um' \
  'o log da fase pode substituir a conferencia do estado'
tem "$heading" 'o texto da fase nao vem marcado como escrito para a implementacao'

# A regra vem antes do texto do plano, e o texto do plano vem inteiro, depois
# do heading.
regra=$(grep -nF 'A fase abaixo foi escrita' "$arquivo" | cut -d: -f1)
marca=$(grep -nxF -- "$heading" "$arquivo" | cut -d: -f1)
[ "$regra" -lt "$marca" ] || fail 'a regra aparece depois do texto da fase'
[ "$(tail -n +"$((marca + 1))" "$arquivo")" = "$(cat "$PHASES_DIR/phase-01.md")" ] ||
  fail 'o texto da fase nao vem inteiro logo depois do heading'
printf 'ok: verificador confere o estado de task escrita como acao\n'
