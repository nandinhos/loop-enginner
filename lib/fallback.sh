#!/usr/bin/env bash
# Cadeia de fallback configuravel, decisao pos-falha e vigia de progresso por provider.
# Carregado via `source` por lib/loop.sh.

FALLBACK_KNOWN_ORDER=(codex claude agy opencode)
FALLBACK_DEFAULT_PATTERN='rate limit reached|quota exceeded|quota reached|RESOURCE_EXHAUSTED|usage limit|hit your (session|usage|[0-9]+-hour) limit|[0-9]+-hour limit reached|insufficient[_ -]quota|too many requests|authentication failed|unauthorized|invalid (api )?key|service unavailable|upgrade to pro|purchase more credits|failed to refresh available models|turn\.failed'
FALLBACK_NOISE_PATTERN='retrying .*(stream|model)|^[[:space:]]*$'

fallback_duration_to_seconds() {
  local raw="${1:-}"
  [[ "$raw" =~ ^[0-9]+(s|m|h)?$ ]] || return 1
  case "$raw" in
    *h) printf '%d\n' $(( 10#${raw%h} * 3600 )) ;;
    *m) printf '%d\n' $(( 10#${raw%m} * 60 )) ;;
    *s) printf '%d\n' $(( 10#${raw%s} )) ;;
    *)  printf '%d\n' $(( 10#$raw )) ;;
  esac
}

fallback_provider_exists() {
  is_adapter_engine "${1:-}"
}

# Garante o adapter carregado (metadados podem ser lidos antes do check).
fallback_adapter_ready() {
  local name="${1:-}"
  is_adapter_engine "$name" || return 1
  declare -F "adapter_${name}_meta" >/dev/null 2>&1 || load_adapter "$name"
}

fallback_provider_check() {
  local name="${1:-}"
  if ! is_adapter_engine "$name"; then
    printf "Provider invalido na cadeia de fallback: '%s'. Use codex, claude, agy ou opencode.\n" "$name" >&2
    return 1
  fi
  load_adapter "$name" || { printf "Falha ao carregar adapter: %s\n" "$name" >&2; return 1; }
  "adapter_${name}_check"
}

fallback_provider_inactivity_timeout() {
  local provider="${1:-}"
  if fallback_adapter_ready "$provider"; then
    "adapter_${provider}_meta" inactivity_timeout
    return 0
  fi
  fallback_duration_to_seconds "${LOOP_ENGINNER_PROVIDER_INACTIVITY_TIMEOUT:-300}" || printf '300\n'
}

fallback_provider_meta() {
  local provider="${1:-}" field="${2:-}"
  if fallback_adapter_ready "$provider"; then
    "adapter_${provider}_meta" "$field"
    return $?
  fi
  case "$field" in
    state_dirs|env_vars|state_layout) return 1 ;;
    provider)           printf '%s' "$provider" ;;
    output_mode)        printf 'streaming' ;;
    inactivity_timeout) fallback_provider_inactivity_timeout "$provider" | tr -d '\n' ;;
    *)                  printf '—' ;;
  esac
}

# Campo opcional do contrato do adapter; vazio quando ausente ('—').
fallback_provider_meta_opt() {
  local value
  value="$(fallback_provider_meta "${1:-}" "${2:-}")" || return $?
  [ "$value" = '—' ] || printf '%s' "$value"
}

fallback_watchdog_active_for() {
  local provider="${1:-}" limit
  limit="$(fallback_provider_inactivity_timeout "$provider")"
  [[ "$limit" =~ ^[0-9]+$ ]] && [ "$limit" -gt 0 ] || return 1

  if [ "${#FALLBACK_PROVIDERS[@]}" -gt 1 ]; then
    return 0
  fi
  if [ -n "${LOOP_ENGINNER_PROVIDER_INACTIVITY_TIMEOUT:-}" ]; then
    return 0
  fi
  local var="LOOP_ENGINNER_${provider^^}_INACTIVITY_TIMEOUT"
  [[ "$provider" =~ ^[a-z0-9_]+$ ]] && [ -n "${!var:-}" ] && return 0
  return 1
}

fallback_validate_timeouts() {
  local name val
  # O timeout proprio de cada provider e validado no adapter_<nome>_check.
  for name in LOOP_ENGINNER_PROVIDER_INACTIVITY_TIMEOUT; do
    val="${!name:-}"
    if [ -n "$val" ] && ! fallback_duration_to_seconds "$val" >/dev/null; then
      printf "Valor invalido para %s: '%s'. Use inteiro com sufixo s, m ou h (ex: 300s).\n" "$name" "$val" >&2
      return 1
    fi
  done
  if [ -n "${LOOP_ENGINNER_WATCHDOG_POLL:-}" ]; then
    if ! [[ "$LOOP_ENGINNER_WATCHDOG_POLL" =~ ^[0-9]+$ ]] || [ "$LOOP_ENGINNER_WATCHDOG_POLL" -lt 1 ]; then
      printf "Valor invalido para LOOP_ENGINNER_WATCHDOG_POLL: '%s'. Use inteiro >= 1.\n" "$LOOP_ENGINNER_WATCHDOG_POLL" >&2
      return 1
    fi
  fi
  return 0
}

fallback_resolve_chain() {
  local primary="$1" spec="${2:-}"
  FALLBACK_PROVIDERS=("$primary")
  FALLBACK_INDEX=0
  ACTIVE_PROVIDER="$primary"

  [ -n "$spec" ] || return 0

  if [ "$spec" = "auto" ]; then
    local p
    for p in "${FALLBACK_KNOWN_ORDER[@]}"; do
      [ "$p" = "$primary" ] && continue
      if fallback_provider_exists "$p" && fallback_provider_check "$p" >/dev/null 2>&1; then
        FALLBACK_PROVIDERS+=("$p")
      fi
    done
    return 0
  fi

  local norm="${spec//,/ }"
  local -a tokens=()
  local tok seen existing
  read -ra tokens <<< "$norm"
  for tok in "${tokens[@]}"; do
    [ -n "$tok" ] || continue
    if ! fallback_provider_exists "$tok"; then
      printf "Provider desconhecido em LOOP_ENGINNER_FALLBACK_CHAIN: '%s'. Use codex, claude, agy ou opencode.\n" "$tok" >&2
      return 1
    fi
    fallback_provider_check "$tok" || return 1
    seen=0
    for existing in "${FALLBACK_PROVIDERS[@]}"; do
      if [ "$existing" = "$tok" ]; then
        seen=1
        break
      fi
    done
    [ "$seen" -eq 0 ] && FALLBACK_PROVIDERS+=("$tok")
  done

  return 0
}

# Falha do provider: exit != 0 ou, se o adapter souber, erro estruturado
# com exit 0 (adapter_<nome>_result_failed RC LOG).
fallback_result_failed() {
  local provider="$1" rc="$2" log_file="$3"
  [ "$rc" -ne 0 ] && return 0
  declare -F "adapter_${provider}_result_failed" >/dev/null 2>&1 || return 1
  "adapter_${provider}_result_failed" "$rc" "$log_file"
}

fallback_should_escalate() {
  local provider="$1" rc="$2" log_file="$3" stalled="${4:-0}"
  if [ "$stalled" -eq 1 ]; then
    printf 'travamento-sem-progresso'
    return 0
  fi

  local pattern="${LOOP_ENGINNER_FALLBACK_PATTERN:-$FALLBACK_DEFAULT_PATTERN}"

  # Adapter com decisao propria (adapter_<nome>_escalate RC LOG PADRAO).
  if declare -F "adapter_${provider}_escalate" >/dev/null 2>&1; then
    "adapter_${provider}_escalate" "$rc" "$log_file" "$pattern"
    return $?
  fi

  # Guarda absoluta: sessao que terminou com sucesso (rc=0) nunca dispara fallback.
  [ "$rc" -ne 0 ] || return 1

  if tail -n 60 "$log_file" 2>/dev/null | grep -qiE "$pattern"; then
    printf 'indisponivel-ou-limite'
    return 0
  fi
  return 1
}

fallback_kill_tree() {
  local pid="$1" sig="${2:-TERM}" child
  while IFS= read -r child; do
    child="${child//[[:space:]]/}"
    [ -n "$child" ] || continue
    fallback_kill_tree "$child" "$sig"
  done < <(ps -o pid= --ppid "$pid" 2>/dev/null || true)
  kill "-$sig" "$pid" 2>/dev/null || true
}

fallback_watchdog_start() {
  local log_file="$1" stamp="$2" limit_secs="$3" poll="${4:-${LOOP_ENGINNER_WATCHDOG_POLL:-5}}"
  (
    local last_count=0 since cur idle target_pid
    since="$(date +%s)"
    while sleep "$poll"; do
      [ -f "$stamp.done" ] && exit 0
      cur="$(grep -cvE "$FALLBACK_NOISE_PATTERN" "$log_file" 2>/dev/null || true)"
      [[ "$cur" =~ ^[0-9]+$ ]] || cur=0
      if [ "$cur" -gt "$last_count" ]; then
        last_count="$cur"
        since="$(date +%s)"
        continue
      fi
      idle=$(( $(date +%s) - since ))
      if [ "$idle" -ge "$limit_secs" ]; then
        printf '%s\n' "$idle" > "$stamp.stalled"
        if [ -f "$stamp.pid" ]; then
          target_pid="$(cat "$stamp.pid" 2>/dev/null || true)"
          if [ -n "$target_pid" ]; then
            fallback_kill_tree "$target_pid" TERM
            sleep 1
            fallback_kill_tree "$target_pid" KILL
          fi
        fi
        exit 0
      fi
    done
  ) </dev/null >/dev/null 2>&1 &
  printf '%s\n' "$!"
}

fallback_watchdog_stop() {
  local wd_pid="$1" stamp="$2"
  : > "$stamp.done"
  fallback_kill_tree "$wd_pid" TERM
  wait "$wd_pid" 2>/dev/null || true
}
