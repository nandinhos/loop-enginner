#!/usr/bin/env bash
# Consulta informativa da versão instalada, usada pelo doctor.

provider_version_parse() {
  local first_line="${1%%$'\n'*}"
  if [[ "$first_line" =~ [0-9]+(\.[0-9]+)+ ]]; then
    printf '%s\n' "${BASH_REMATCH[0]}"
  fi
}

provider_version_installed() {
  local output
  # Sessão sem terminal de controle, inclusive se houver um pseudoterminal.
  output="$(setsid -w timeout -k 2 10 "$1" --version </dev/null 2>/dev/null)" || return 0
  provider_version_parse "$output"
}
