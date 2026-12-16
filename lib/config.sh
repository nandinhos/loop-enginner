#!/usr/bin/env bash
# Configuracao local e shell confiavel; ambiente exportado prevalece sobre arquivo.

# Variaveis que o Claude Code define sozinho nos subprocessos dele, segundo a
# referencia oficial (code.claude.com/docs/en/env-vars, 2026-12-15). Lancado de
# dentro de uma sessao, o loop as herda, e elas descrevem a sessao de quem
# lancou: id, pid, esforco, caixa de mensagens e o token dela. Saem aqui, no
# arquivo que a CLI, o loop e o supervisor carregam antes de lancar provider,
# teste ou hook. A lista e por nome documentado: um prefixo levaria junto a
# configuracao do usuario.
unset -v CLAUDECODE CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION \
  CLAUDE_CODE_BRIDGE_SESSION_ID CLAUDE_CODE_MESSAGING_TOKEN CLAUDE_EFFORT \
  CLAUDE_PID
# O endereco da caixa tambem nao passa, mas o --isolate precisa dele: e a unica
# pista de um socket que escuta em outro network namespace. Fica sem export, e
# so quem lanca o loop ou o supervisor o repassa, na propria linha.
export -n CLAUDE_CODE_MESSAGING_SOCKET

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
