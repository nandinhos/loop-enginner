#!/usr/bin/env bash
# hermetic.sh — isolamento de ambiente da suite de testes.
# Desfaz quaisquer variaveis LOOP_ENGINNER_* herdadas do shell chamador.
set -euo pipefail

hermetic_reset() {
  local v
  while IFS= read -r v; do
    [ -n "$v" ] && unset -v "$v"
  done < <(compgen -v LOOP_ENGINNER_ || true)
}
