#!/usr/bin/env bash
# Conversao de duracao ("90", "45s", "5m", "2h") para segundos.
# Carregado via `source` pelos adapters e por lib/fallback.sh. Cada adapter
# carrega este arquivo pelo proprio caminho: dentro do bwrap o adapter roda
# num bash novo, sem as funcoes do shell do motor.

duration_to_seconds() {
  local raw="${1:-}"
  [[ "$raw" =~ ^[0-9]+(s|m|h)?$ ]] || return 1
  case "$raw" in
    *h) printf '%d\n' $(( 10#${raw%h} * 3600 )) ;;
    *m) printf '%d\n' $(( 10#${raw%m} * 60 )) ;;
    *s) printf '%d\n' $(( 10#${raw%s} )) ;;
    *)  printf '%d\n' $(( 10#$raw )) ;;
  esac
}
