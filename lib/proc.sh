#!/usr/bin/env bash
# Sinal para uma arvore de processos. Carregado via `source` por
# lib/fallback.sh (vigia por provider) e lib/supervisor.sh (trava silenciosa).

kill_tree() { # <pid> [sinal=TERM]: sinaliza os descendentes antes do proprio pid
  local pid="$1" sig="${2:-TERM}" child
  while IFS= read -r child; do
    child="${child//[[:space:]]/}"
    [ -n "$child" ] || continue
    kill_tree "$child" "$sig"
  done < <(ps -o pid= --ppid "$pid" 2>/dev/null || true)
  kill "-$sig" "$pid" 2>/dev/null || true
}
