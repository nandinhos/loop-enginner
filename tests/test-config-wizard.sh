#!/usr/bin/env bash
# Exercita o assistente num pseudoterminal com respostas pela entrada padrão.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

command -v script >/dev/null || fail 'script (util-linux) ausente'
export HOME="$TMP/home" LC_ALL=C
export LOOP_ENGINNER_AGY_BIN="$TMP/bin/agy"
export LOOP_ENGINNER_OPENCODE_BIN="$TMP/ausente"
mkdir -p "$HOME" "$TMP/bin"
cat > "$TMP/bin/agy" <<'MOCK'
#!/bin/sh
exit 0
MOCK
cat > "$TMP/bin/codex" <<'MOCK'
#!/bin/sh
[ "$*" = 'login status' ] && ! ( : </dev/tty ) 2>/dev/null
MOCK
cat > "$TMP/bin/claude" <<'MOCK'
#!/bin/sh
exit 1
MOCK
chmod +x "$TMP/bin/"*
REPO="$TMP/repo"
git_init_repo "$REPO"
CFG="$REPO/.loop-enginner/config.env"
mkdir -p "${CFG%/*}"
printf '# comentário preservado\nLOOP_ENGINNER_ENGINE=agy\n' > "$CFG"
cp "$CFG" "$TMP/anterior"

wizard() {
  printf '%s\n' "$@" > "$TMP/respostas"
  local rc=0
  PATH="$TMP/bin:/usr/bin:/bin" timeout 30 script -qec \
    "bash '$CLI' config --target '$REPO' < '$TMP/respostas'" /dev/null < /dev/null > "$TMP/saída" || rc=$?
  tr -d '\r' < "$TMP/saída"
  return "$rc"
}

# Exibe estado de instalação e login, com a coluna de login alinhada.
out="$(wizard claude modelo-cancelado high '' '' '' n)"
assert grep -qE '^  1\) agy       instalada      login não verificável( |$)' <<< "$out"
assert grep -qE '^  2\) opencode  não instalada *$' <<< "$out"
assert grep -qE '^  3\) codex     instalada      login confirmado( |$)' <<< "$out"
assert grep -qE '^  4\) claude    instalada      login não confirmado( |$)' <<< "$out"
assert_contains "$out" 'Salvar? [S/n]' 'faltou pedir confirmação'
assert cmp -s "$TMP/anterior" "$CFG"
assert_contains "$out" 'Configuração não gravada' 'faltou informar o cancelamento'

# Reabre a pergunta inválida e mantém as escolhas dos passos anteriores.
out="$(wizard desconhecida codex 99 1 'modelo inválido' modelo-teste 9 'fora-da-lista' high 9 3 'test -f arquivo' talvez n)"
assert_contains "$out" 'engine invalida: desconhecida' 'faltou o motivo da recusa'
assert_contains "$out" 'Escolha um número entre 1 e' 'faltou o motivo da opção fora da faixa'
assert_contains "$out" 'modelo invalido: modelo inválido' 'faltou o motivo da recusa do modelo manual'
assert_contains "$out" 'esforco invalido: fora-da-lista' 'faltou o motivo da recusa do esforço'
assert_contains "$out" 'Responda S ou n.' 'faltou o motivo da recusa na pergunta de quota'
quota_prompts="$(grep -oF 'quota? [s/N]: ' <<< "$out" | wc -l)"
assert test "$quota_prompts" -eq 2
assert_contains "$out" 'Resumo da configuração' 'faltou mostrar o resumo'
assert_contains "$out" "Configuração gravada em $CFG" 'faltou informar onde gravou'
assert grep -qx 'LOOP_ENGINNER_ENGINE=codex' "$CFG"
assert grep -qx 'LOOP_ENGINNER_CODEX_MODEL=modelo-teste' "$CFG"
assert grep -qx 'LOOP_ENGINNER_CODEX_REASONING_EFFORT=high' "$CFG"
assert grep -qxF "LOOP_ENGINNER_FALLBACK_CHAIN=''" "$CFG"
assert grep -qxF 'LOOP_ENGINNER_TEST_CMD=test\ -f\ arquivo' "$CFG"

# Três recusas consecutivas encerram a etapa, mesmo com mais respostas na fila.
cp "$CFG" "$TMP/anterior"
rc=0
out="$(wizard 9 desconhecida opencode codex '' '' '' '' '' '')" || rc=$?
[ "$rc" -eq 1 ] || fail "assistente retornou $rc após três respostas inválidas: $out"
assert_contains "$out" 'engine não instalada: opencode' 'faltou o motivo da terceira recusa'
assert_contains "$out" 'três tentativas' 'faltou informar o limite de tentativas'
assert cmp -s "$TMP/anterior" "$CFG"

# Três recusas na pergunta de quota encerram antes da confirmação de gravação.
rc=0
out="$(wizard codex '' '' '' '' talvez 1 qualquer s)" || rc=$?
[ "$rc" -eq 1 ] || fail "assistente retornou $rc após três respostas inválidas sobre quota: $out"
assert_contains "$out" 'três tentativas' 'faltou informar o limite na pergunta de quota'
assert cmp -s "$TMP/anterior" "$CFG"

# Fim da entrada conserva o provider configurado mesmo com o binário ausente.
printf 'LOOP_ENGINNER_ENGINE=opencode\n' > "$CFG"
out="$(wizard opencode)"
assert_contains "$out" 'engine não instalada: opencode' 'faltou rejeitar a escolha explícita'
assert_contains "$out" "Configuração gravada em $CFG" 'fim da entrada impediu gravar o padrão'
assert grep -qx 'LOOP_ENGINNER_ENGINE=opencode' "$CFG"
printf 'ok: assistente mostra estado, repete perguntas e só grava com confirmação\n'
