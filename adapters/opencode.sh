#!/usr/bin/env bash
# Adapter do provider OpenCode (opencode) para o Loop Enginner.
# Contrato de sessao: impl (autonomo) e verify (somente-leitura).
# Este arquivo e carregado via `source` por lib/loop.sh.

# shellcheck source=lib/duration.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/duration.sh" || return 1

adapter_opencode_bin() {
  printf '%s' "${LOOP_ENGINNER_OPENCODE_BIN:-opencode}"
}

adapter_opencode_models() {
  local bin catalog
  bin="$(adapter_opencode_bin)"
  catalog="$(timeout 10s "$bin" models opencode-go 2>/dev/null)" || return 1
  tr -d '\r' <<< "$catalog" | grep -E '^opencode-go/[A-Za-z0-9._/-]+$'
}

adapter_opencode_check() {
  local bin inactivity
  bin="$(adapter_opencode_bin)"

  if ! command -v "$bin" >/dev/null 2>&1; then
    printf "OpenCode CLI ('%s') nao encontrado no PATH. Defina LOOP_ENGINNER_OPENCODE_BIN ou instale o opencode.\n" "$bin" >&2
    return 1
  fi

  inactivity="${LOOP_ENGINNER_OPENCODE_INACTIVITY_TIMEOUT:-900s}"
  if ! duration_to_seconds "$inactivity" >/dev/null; then
    printf "Valor invalido para LOOP_ENGINNER_OPENCODE_INACTIVITY_TIMEOUT: '%s'. Use inteiro com sufixo s, m ou h (ex: 900s).\n" "$inactivity" >&2
    return 1
  fi

  return 0
}

adapter_opencode_meta() {
  local field="${1:-}"
  local inactivity
  inactivity="${LOOP_ENGINNER_OPENCODE_INACTIVITY_TIMEOUT:-900s}"

  case "$field" in
    provider)           printf 'opencode' ;;
    output_mode)        printf 'batch' ;;
    model)              printf '%s' "${LOOP_ENGINNER_OPENCODE_MODEL:-—}" ;;
    reasoning_effort)   printf '%s' "${LOOP_ENGINNER_OPENCODE_VARIANT:-—}" ;;
    # o que a sessao verify recebe no argv ('—' = sem o flag)
    verify_model)       printf '%s' "${LOOP_ENGINNER_VERIFY_MODEL:-${LOOP_ENGINNER_OPENCODE_MODEL:-—}}" ;;
    verify_effort)      printf '%s' "${LOOP_ENGINNER_VERIFY_EFFORT:-${LOOP_ENGINNER_OPENCODE_VARIANT:-—}}" ;;
    # fatos lidos pela CLI (config, status, doctor)
    bin)                adapter_opencode_bin ;;
    model_var)          printf 'LOOP_ENGINNER_OPENCODE_MODEL' ;;
    effort_var)         printf 'LOOP_ENGINNER_OPENCODE_VARIANT' ;;
    effort_kind)        printf 'variant' ;;
    profile)            printf '%s' "${LOOP_ENGINNER_OPENCODE_AGENT:-—}" ;;
    inactivity_timeout) duration_to_seconds "$inactivity" | tr -d '\n' || printf '900' ;;
    layout_version)     printf '1.18.33' ;;
    # estado gravavel sob --isolate (medido no aceite A2)
    state_dirs)         printf '%s\n' "${XDG_DATA_HOME:-$HOME/.local/share}/opencode" "${XDG_CACHE_HOME:-$HOME/.cache}/opencode" "${XDG_STATE_HOME:-$HOME/.local/state}/opencode" ;;
    # strace (2026-12-06, impl e verify): banco SQLite e auxiliares, log e
    # snapshots nos dados; cache de modelos por temporario e rename; locks
    # no state. A credencial fica em auth.json. A sonda concluiu com
    # as gravacoes no cache do npm e em ~/.opencode bloqueadas.
    # Em 2026-12-07, strace -ff das sessões isoladas impl e verify não
    # mostrou escritas recusadas dentro dos diretórios de estado.
    state_layout)
      local data="${XDG_DATA_HOME:-$HOME/.local/share}/opencode" entry
      printf 'cred\t%s/auth.json\n' "$data"
      for entry in 'opencode.db*' log snapshot storage tool-output; do
        printf 'scratch\t%s/%s\n' "$data" "$entry"
      done
      printf 'scratch\t%s/models.json*\n' "${XDG_CACHE_HOME:-$HOME/.cache}/opencode"
      printf 'scratch\t%s/locks\n' "${XDG_STATE_HOME:-$HOME/.local/state}/opencode"
      ;;
    *)                  printf '—' ;;
  esac
}

# Chamada de verificacao do `config --check` (somente leitura, sem
# ferramentas): argv em ADAPTER_ARGS, executado pela CLI sob timeout.
adapter_opencode_probe_args() {
  local model="${1:-}" effort="${2:-}" prompt="${3:-}"
  ADAPTER_ARGS=("$(adapter_opencode_bin)" run --agent plan --format default)
  [ -z "$model" ] || ADAPTER_ARGS+=(--model "$model")
  [ -z "$effort" ] || ADAPTER_ARGS+=(--variant "$effort")
  ADAPTER_ARGS+=("$prompt")
}

adapter_opencode_set_model() {
  LOOP_ENGINNER_OPENCODE_MODEL="$1"
  export LOOP_ENGINNER_OPENCODE_MODEL
}

adapter_opencode_set_effort() {
  LOOP_ENGINNER_OPENCODE_VARIANT="$1"
  export LOOP_ENGINNER_OPENCODE_VARIANT
}

adapter_opencode_run() {
  local mode="$1" prompt_file="$2" verify_model="${3:-}"
  local bin eff_model
  bin="$(adapter_opencode_bin)"

  if [ ! -f "$prompt_file" ]; then
    printf "Adapter opencode: arquivo de prompt nao encontrado: %s\n" "$prompt_file" >&2
    return 1
  fi

  local args=(run --format default)
  local variant="${LOOP_ENGINNER_OPENCODE_VARIANT:-}"

  case "$mode" in
    verify)
      args+=(--agent "${LOOP_ENGINNER_OPENCODE_VERIFY_AGENT:-plan}")
      eff_model="${verify_model:-${LOOP_ENGINNER_OPENCODE_MODEL:-}}"
      if [ -n "$eff_model" ]; then
        args+=(--model "$eff_model")
      fi
      variant="${LOOP_ENGINNER_VERIFY_EFFORT:-$variant}"
      ;;
    impl)
      args+=(--auto)
      if [ -n "${LOOP_ENGINNER_OPENCODE_AGENT:-}" ]; then
        args+=(--agent "$LOOP_ENGINNER_OPENCODE_AGENT")
      fi
      if [ -n "${LOOP_ENGINNER_OPENCODE_MODEL:-}" ]; then
        args+=(--model "$LOOP_ENGINNER_OPENCODE_MODEL")
      fi
      ;;
    *)
      printf "Adapter opencode: modo invalido '%s'. Use 'impl' ou 'verify'.\n" "$mode" >&2
      return 2
      ;;
  esac

  if [ -n "$variant" ]; then
    args+=(--variant "$variant")
  fi

  if [ "${LOOP_ENGINNER_ALLOW_MCP:-0}" = 1 ]; then
    "$bin" "${args[@]}" < "$prompt_file" 2>&1
    return
  fi
  # Sem humano no meio, a sessao nao carrega a config global do usuario (MCP,
  # plugins): XDG_CONFIG_HOME proprio e vazio. A autenticacao fica no diretorio
  # de dados; a config do projeto continua valendo. O modelo vem de
  # LOOP_ENGINNER_OPENCODE_MODEL. LOOP_ENGINNER_ALLOW_MCP=1 devolve a config.
  local xdg rc=0
  xdg="$(mktemp -d "${TMPDIR:-/tmp}/loop-enginner-opencode-xdg.XXXXXX")" || return 1
  XDG_CONFIG_HOME="$xdg" "$bin" "${args[@]}" < "$prompt_file" 2>&1 || rc=$?
  rm -rf -- "$xdg"
  return "$rc"
}

adapter_opencode_gate0() {
  local log_file="$1" rc="$2"
  if [ "$rc" -ne 0 ]; then
    GATE_CAUSE="O engine (opencode) saiu com codigo $rc. Ultimas linhas do output:"$'\n'"$(tail -n 40 "$log_file")"
    return 1
  fi
  return 0
}
