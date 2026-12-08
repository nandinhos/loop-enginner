#!/usr/bin/env bash
# Marcadores LOOP-TASK e lista de tarefas no painel: so o que o agente diz
# move as tasks. Texto que o engine imprime (saida de comando, codigo, patch,
# o proprio prompt) nao mexe no estado. O leitor recebe o provider da sessao
# (LOOP_ENGINNER_PROVIDER, exportado por run_engine). Formatos reais da
# auditoria:
# - Codex: blocos que abrem com "user", "exec", "apply patch", "codex"
#   (mensagem do agente) e "tokens used" (campos transcript_* do adapter);
# - Claude: stream JSON; texto do agente em {"type":"assistant"...
#   "content":[{"type":"text"...; saida de ferramenta em {"type":"user"...;
# - AGY e OpenCode: texto puro, sem cabecalho (comportamento mantido).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/tests/lib.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# estado <provider> <entrada>: as linhas LIVE finais do leitor, ordenadas.
estado() {
  # shellcheck disable=SC2016
  timeout 20 bash -c '
    set -euo pipefail
    root="$1"; provider="$2"; entrada="$3"; live="$4"; set --
    LOOP_ENGINNER_LIB_ONLY=1 source "$root/lib/loop.sh"
    LOOP_ENGINNER_PROVIDER="$provider" stream_watch "$live" 1 1 "" < "$entrada"
  ' _ "$ROOT" "$1" "$2" "$TMP/live.tsv"
  grep '^LIVE' "$TMP/live.tsv" | LC_ALL=C sort | tr '\t' ' ' | paste -sd'|'
}

# 1. Codex: o marcador do prompt, da saida de comando, do patch e da mensagem
# final repetida depois do rodape nao contam; o do bloco "codex" conta.
cat > "$TMP/codex.txt" <<'EOF'
OpenAI Codex v0.172.0
--------
workdir: /tmp/fixture
--------
user
Exemplo do protocolo: LOOP-TASK 3 START
exec
/usr/bin/zsh -lc "sed -n 1,5p tests/fixture.sh"
 succeeded in 0ms:
printf 'LOOP-TASK 2 DONE\n'
LOOP-TASK 3 DONE
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"TodoWrite","input":{"todos":[{"status":"completed"},{"status":"completed"},{"status":"completed"}]}}]}}
codex
Comecando a task 1.
LOOP-TASK 1 START
apply patch
+printf 'LOOP-TASK 1 DONE\n'
tokens used
12,345
LOOP-TASK 2 START
EOF
got="$(estado codex "$TMP/codex.txt")"
[ "$got" = 'LIVE 1 running' ] || fail "codex: texto impresso mexeu nas tasks (esperado 'LIVE 1 running', recebido '$got')"

# 2. Claude: so o texto do assistente conta; tool_result e o comando de um
# tool_use nao contam. A lista de tarefas (TodoWrite) do agente continua.
cat > "$TMP/claude.txt" <<'EOF'
{"type":"system","subtype":"init","cwd":"/tmp/fixture"}
{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"LOOP-TASK 1 START"}]}}
{"type":"user","message":{"content":[{"type":"tool_result","content":"printf 'LOOP-TASK 1 DONE'\nLOOP-TASK 2 START"}]}}
{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","name":"Bash","input":{"command":"printf 'LOOP-TASK 2 DONE'"}}]}}
EOF
got="$(estado claude "$TMP/claude.txt")"
[ "$got" = 'LIVE 1 running' ] || fail "claude: saida de ferramenta mexeu nas tasks (esperado 'LIVE 1 running', recebido '$got')"
cat > "$TMP/claude-lista.txt" <<'EOF'
{"type":"system","subtype":"init","cwd":"/tmp/fixture"}
{"type":"assistant","message":{"content":[{"type":"tool_use","name":"TodoWrite","input":{"todos":[{"status":"completed"},{"status":"in_progress"}]}}]}}
EOF
got="$(estado claude "$TMP/claude-lista.txt")"
[ "$got" = 'LIVE 1 done|LIVE 2 running' ] || fail "claude: a lista de tarefas do agente parou de valer (recebido '$got')"

# 3. Texto puro (AGY, OpenCode): os marcadores continuam valendo como hoje;
# JSON impresso no meio de uma linha nao e evento.
cat > "$TMP/texto.txt" <<'EOF'
Vou implementar a fase.
LOOP-TASK 1 START
LOOP-TASK 1 DONE
LOOP-TASK 2 START
saida do comando: {"type":"assistant","message":{"content":[{"type":"tool_use","name":"TodoWrite","input":{"todos":[{"status":"pending"},{"status":"pending"}]}}]}}
EOF
got="$(estado agy "$TMP/texto.txt")"
[ "$got" = 'LIVE 1 done|LIVE 2 running' ] || fail "texto puro: marcadores do agente perdidos ou JSON impresso aplicado (recebido '$got')"
printf 'ok: so o que o agente diz move as tasks do painel\n'
