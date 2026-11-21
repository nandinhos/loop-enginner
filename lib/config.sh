#!/usr/bin/env bash
# Configuracao local e shell confiavel; ambiente exportado prevalece sobre arquivo.

loop_config_load() {
  local _loop_cfg_file="$1" _loop_cfg_name _loop_cfg_rc
  [ "${LOOP_ENGINNER_CONFIG_LOADED_FILE:-}" != "$_loop_cfg_file" ] || return 0
  [ -f "$_loop_cfg_file" ] || return 0
  [ ! -L "$_loop_cfg_file" ] || { printf 'loop-enginner: config.env nao pode ser symlink\n' >&2; return 1; }
  bash -n "$_loop_cfg_file" || return 1
  local -A _loop_cfg_environment=()
  while IFS= read -r _loop_cfg_name; do
    case "$_loop_cfg_name" in
      LOOP_ENGINNER_*|CLAUDE_MODEL) _loop_cfg_environment["$_loop_cfg_name"]="${!_loop_cfg_name}" ;;
    esac
  done < <(compgen -e)
  local _loop_cfg_allexport=0
  [[ "$-" == *a* ]] && _loop_cfg_allexport=1
  set -a
  # shellcheck source=/dev/null
  source "$_loop_cfg_file"
  _loop_cfg_rc=$?
  [ "$_loop_cfg_allexport" -eq 1 ] || set +a
  [ "$_loop_cfg_rc" -eq 0 ] || return "$_loop_cfg_rc"
  for _loop_cfg_name in "${!_loop_cfg_environment[@]}"; do
    printf -v "$_loop_cfg_name" '%s' "${_loop_cfg_environment[$_loop_cfg_name]}"
    export "$_loop_cfg_name"
  done
  export LOOP_ENGINNER_CONFIG_LOADED_FILE="$_loop_cfg_file"
}
