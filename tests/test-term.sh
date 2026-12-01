#!/usr/bin/env bash
# Unidades de lib/term.sh que os snapshots nao alcancam (duracoes de horas e
# entrada nao numerica, que o relatorio pode receber de estado incompleto).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/term.sh
source "$ROOT/lib/term.sh"
falhas=0

confere() { # descricao esperado obtido
  if [ "$2" != "$3" ]; then
    printf 'FAIL: %s: esperado [%s], obtido [%s]\n' "$1" "$2" "$3" >&2
    falhas=$((falhas + 1))
  fi
}

confere 'horas'        '1h 02m 03s' "$(fmt_duration 3723)"
confere 'minutos'      '4m 07s'     "$(fmt_duration 247)"
confere 'segundos'     '9s'         "$(fmt_duration 9)"
confere 'vazio'        '0s'         "$(fmt_duration '')"
confere 'nao numerico' '?'          "$(fmt_duration abc)"
confere 'negativo'     '?'          "$(fmt_duration -5)"

[ "$falhas" -eq 0 ] || exit 1
printf 'ok: fmt_duration formata horas, minutos, segundos e recusa nao numerico\n'
