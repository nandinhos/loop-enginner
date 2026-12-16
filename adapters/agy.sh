#!/usr/bin/env bash
# Adapter do provider Antigravity (agy) para o Loop Enginner.
# Contrato de sessao: impl (autonomo) e verify (somente-leitura).
# Este arquivo e carregado via `source` por lib/loop.sh.

# shellcheck source=lib/duration.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/duration.sh" || return 1
# shellcheck source=lib/provider-version.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/provider-version.sh" || return 1

adapter_agy_bin() {
  printf '%s' "${LOOP_ENGINNER_AGY_BIN:-agy}"
}

adapter_agy_models() {
  local bin models=() line
  bin="$(adapter_agy_bin)"
  if command -v "$bin" >/dev/null 2>&1; then
    while IFS= read -r line; do
      [ -n "$line" ] && models+=("$line")
    done < <("$bin" models 2>/dev/null | tr -d '\r' | sed 's/\x1b\[[0-9;]*[a-zA-Z]//g' | grep -v 'Fetching available models' | awk '{print $1}')
  fi
  [ "${#models[@]}" -gt 0 ] || return 1
  printf '%s\n' "${models[@]}"
}

adapter_agy_check() {
  local bin timeout inactivity effort
  bin="$(adapter_agy_bin)"

  if ! command -v "$bin" >/dev/null 2>&1; then
    printf "Antigravity CLI ('%s') nao encontrado no PATH. Defina LOOP_ENGINNER_AGY_BIN ou instale o agy.\n" "$bin" >&2
    return 1
  fi

  timeout="${LOOP_ENGINNER_AGY_PRINT_TIMEOUT:-30m}"
  if ! duration_to_seconds "$timeout" >/dev/null; then
    printf "Valor invalido para LOOP_ENGINNER_AGY_PRINT_TIMEOUT: '%s'. Use inteiro com sufixo s, m ou h (ex: 30m).\n" "$timeout" >&2
    return 1
  fi

  if [ -n "${LOOP_ENGINNER_AGY_INACTIVITY_TIMEOUT:-}" ]; then
    inactivity="$LOOP_ENGINNER_AGY_INACTIVITY_TIMEOUT"
    if ! duration_to_seconds "$inactivity" >/dev/null; then
      printf "Valor invalido para LOOP_ENGINNER_AGY_INACTIVITY_TIMEOUT: '%s'. Use inteiro com sufixo s, m ou h (ex: 30m).\n" "$inactivity" >&2
      return 1
    fi
  fi

  if [ -n "${LOOP_ENGINNER_AGY_EFFORT:-}" ]; then
    effort="$LOOP_ENGINNER_AGY_EFFORT"
    case "$effort" in
      low|medium|high|xhigh|max) ;;
      *)
        printf "Valor invalido para LOOP_ENGINNER_AGY_EFFORT: '%s'. Use low, medium, high, xhigh ou max.\n" "$effort" >&2
        return 1
        ;;
    esac
  fi

  return 0
}

adapter_agy_meta() {
  local field="${1:-}"
  local timeout inactivity
  timeout="${LOOP_ENGINNER_AGY_PRINT_TIMEOUT:-30m}"
  inactivity="${LOOP_ENGINNER_AGY_INACTIVITY_TIMEOUT:-$timeout}"

  case "$field" in
    provider)           printf 'agy' ;;
    output_mode)        printf 'batch' ;;
    model)              printf '%s' "${LOOP_ENGINNER_AGY_MODEL:-—}" ;;
    reasoning_effort)   printf '%s' "${LOOP_ENGINNER_AGY_EFFORT:-—}" ;;
    # o que a sessao verify recebe no argv ('—' = sem o flag)
    verify_model)       printf '%s' "${LOOP_ENGINNER_VERIFY_MODEL:-${LOOP_ENGINNER_AGY_MODEL:-—}}" ;;
    verify_effort)      printf '%s' "${LOOP_ENGINNER_VERIFY_EFFORT:-${LOOP_ENGINNER_AGY_EFFORT:-—}}" ;;
    # fatos lidos pela CLI (config, status, doctor)
    bin)                adapter_agy_bin ;;
    model_var)          printf 'LOOP_ENGINNER_AGY_MODEL' ;;
    effort_var)         printf 'LOOP_ENGINNER_AGY_EFFORT' ;;
    effort_kind)        printf 'levels' ;;
    profile)            printf '—' ;;
    # cota esgotada (run A4 de 2026-11-29): "Individual quota reached ...
    # Resets in 118h44m9s" e AGY_ERROR RESOURCE_EXHAUSTED / error_code 429
    limit_pattern)      printf '%s' 'Individual quota reached|RESOURCE_EXHAUSTED|"error_code"[[:space:]]*:[[:space:]]*429' ;;
    print_timeout)      printf '%s' "$timeout" ;;
    inactivity_timeout) duration_to_seconds "$inactivity" | tr -d '\n' || printf '1800' ;;
    layout_version)     printf '1.5.31' ;;
    # Em 2026-12-08, tools/measure-layout.sh (strace -ff de impl e verify
    # sob --isolate) nao achou escrita recusada no estado do provider.
    # Remedido em 2026-12-09 (r5), em 2026-12-10 (r6) e em 2026-12-15 (r8,
    # com o token unificado declarado), com o mesmo resultado.
    # estado gravavel sob --isolate (medido no aceite A2)
    state_dirs)         printf '%s\n' "$HOME/.gemini/antigravity-cli" "$HOME/.gemini/antigravity" "$HOME/.config/antigravity" ;;
    # protecao do estado sob --isolate: o resto fica somente leitura (bin,
    # plugins, config). Descartaveis = escritas observadas no trace A2-AGY
    # (2026-11-29); a credencial e trocada por rename.
    # Em 2026-12-07, strace -ff das sessões isoladas impl e verify não
    # mostrou escritas recusadas dentro dos diretórios de estado.
    # Na 1.5.31 (remedição r7, 2026-12-15) o token OAuth passou a
    # antigravity-oauth-token-unified; o antigravity-oauth-token sumiu.
    state_layout)
      local c="$HOME/.gemini/antigravity-cli" a="$HOME/.gemini/antigravity" n
      printf 'cred\t%s\n' "$HOME/.config/antigravity/credential-user-scope" "$c/antigravity-oauth-token-unified"
      for n in conversations brain mcp cache implicit crashes log presence annotations \
               'cli.log*' '*.db' '*.db-wal' '*.db-shm' '*.db-journal' '*.pb' '*.tmp'; do
        printf 'scratch\t%s/%s\n' "$c" "$n"
      done
      for n in cache conversations brain annotations '*.db' '*.db-wal' '*.db-shm' '*.pb' '*.tmp' 'cli.log*'; do
        printf 'scratch\t%s/%s\n' "$a" "$n"
      done
      printf 'scratch\t%s\n' "$HOME/.config/antigravity/.credential-user-scope-*"
      # bin/agentapi e reescrito a cada sessao para o run_command (run A4 de
      # 2026-11-29: read-only file system); bin/ inteiro vira copia privada
      # descartada, com os executaveis do host intactos.
      printf 'copia\t%s\n' "$c/bin" "$a/bin" ;;
    *)                  printf '—' ;;
  esac
}

# Permissoes da sessao verify (--settings, nunca gravadas no settings.json do
# usuario). Em headless a agy nega automaticamente todo comando fora da
# allow-list e uma unica negacao derruba o turno inteiro: o verificador sai
# sem nenhuma linha 'TASK n:' e o gate 3 reprova. Lista por comando e fragil
# (cada projeto tem seus executaveis: o dogfood v0.7.0 foi negado em
# `bin/loop-enginner version`), entao a sessao libera terminal com
# `command(*)`. A barreira de escrita e o --sandbox: a arvore do repo vira
# read-only ("Read-only file system", verificado com o agy real) e /tmp
# continua gravavel para as suites (mktemp). Ferramentas de escrita de
# arquivo seguem fora da allow-list (modo plan).
adapter_agy_verify_settings() {
  if [ "${LOOP_ENGINNER_ALLOW_MCP:-0}" = 1 ]; then
    printf '%s' '{"permissions":{"allow":["command(*)"]}}'
  else
    printf '%s' '{"permissions":{"allow":["command(*)"],"deny":["mcp(*)"]}}'
  fi
}

# Sessao impl: --dangerously-skip-permissions libera tambem as ferramentas MCP
# do usuario (conectores, sistemas externos). Sem humano no meio, o loop nega
# MCP por padrao; LOOP_ENGINNER_ALLOW_MCP=1 devolve o comportamento anterior.

# Chamada de verificacao do `config --check` (somente leitura, sem
# ferramentas): argv em ADAPTER_ARGS, executado pela CLI sob timeout.
adapter_agy_probe_args() {
  local model="${1:-}" effort="${2:-}" prompt="${3:-}"
  ADAPTER_ARGS=("$(adapter_agy_bin)" --mode plan --sandbox --output-format text)
  [ -z "$model" ] || ADAPTER_ARGS+=(--model "$model")
  [ -z "$effort" ] || ADAPTER_ARGS+=(--effort "$effort")
  ADAPTER_ARGS+=("--print=$prompt")
}

adapter_agy_set_model() {
  LOOP_ENGINNER_AGY_MODEL="$1"
  export LOOP_ENGINNER_AGY_MODEL
}

adapter_agy_set_effort() {
  LOOP_ENGINNER_AGY_EFFORT="$1"
  export LOOP_ENGINNER_AGY_EFFORT
}

# Argumentos da sessao, sem o prompt, em ADAPTER_ARGS. A sessao e a sonda do
# preflight partem daqui: montada a parte, a sonda provaria outro comando.
adapter_agy_session_args() {
  local mode="$1" verify_model="${2:-}"
  local model="${LOOP_ENGINNER_AGY_MODEL:-}" effort="${LOOP_ENGINNER_AGY_EFFORT:-}"
  ADAPTER_ARGS=("$(adapter_agy_bin)" --print-timeout "${LOOP_ENGINNER_AGY_PRINT_TIMEOUT:-30m}" --output-format text)

  case "$mode" in
    verify)
      ADAPTER_ARGS+=(--mode plan --sandbox --settings "$(adapter_agy_verify_settings)")
      model="${verify_model:-$model}"
      effort="${LOOP_ENGINNER_VERIFY_EFFORT:-$effort}"
      ;;
    impl)
      ADAPTER_ARGS+=(--dangerously-skip-permissions)
      [ "${LOOP_ENGINNER_ALLOW_MCP:-0}" = 1 ] || ADAPTER_ARGS+=(--settings '{"permissions":{"deny":["mcp(*)"]}}')
      ;;
    *)
      printf "Adapter agy: modo invalido '%s'. Use 'impl' ou 'verify'.\n" "$mode" >&2
      return 2
      ;;
  esac

  [ -z "$model" ] || ADAPTER_ARGS+=(--model "$model")
  [ -z "$effort" ] || ADAPTER_ARGS+=(--effort "$effort")
}

# Confirma com a CLI a selecao da sessao MODE. No AGY o esforco faz parte do
# nome do modelo, e uma combinacao que diverge so falharia na sessao. '/model'
# com --print responde 'id<TAB>rotulo' sem turno do agente nem cota (provado na
# 1.5.31 e na 1.5.32); numa CLI que nao o conheca, viraria um prompt pago.
# Roda fora do repo, e a saida vai para arquivo: um processo que a CLI deixe
# vivo seguraria a substituicao de comando.
adapter_agy_preflight() (
  mode="$1" since=1.5.31 rc=0
  adapter_agy_session_args "$mode" "${2:-}" || exit 1
  case " ${ADAPTER_ARGS[*]} " in *' --model '*|*' --effort '*) ;; *) exit 0 ;; esac
  case "${ADAPTER_ARGS[0]}" in /*) ;; */*) ADAPTER_ARGS[0]="$PWD/${ADAPTER_ARGS[0]}" ;; esac
  dir="$(mktemp -d)" || exit 1
  trap 'rm -rf -- "$dir"' EXIT
  cd "$dir" || exit 1

  version="$(provider_version_installed "${ADAPTER_ARGS[0]}")"
  # versao nao lida (vazia) ordena antes de qualquer outra
  if [ "$(printf '%s\n' "$since" "$version" | sort -V | head -n 1)" != "$since" ]; then
    printf 'Aviso: modelo e esforco do AGY nao conferidos (%s): versao %s, e a conferencia exige %s ou mais nova.\n' \
      "$mode" "${version:-nao lida}" "$since" >&2
    exit 0
  fi

  setsid -w timeout -k 2 30 "${ADAPTER_ARGS[@]}" --print=/model < /dev/null > out 2>&1 || rc=$?
  if [ "$rc" -eq 0 ] && grep -qE $'^[^[:space:]]+\t[^\t]+$' out; then exit 0; fi
  printf 'Preflight: o AGY nao confirmou a sessao %s (saida %s). Resposta da CLI:\n' "$mode" "$rc" >&2
  head -n 40 out | tr -d '\000-\010\013-\037\177' | sed 's/^/    /' >&2
  printf 'Confira modelo, esforco e rede. No AGY o esforco faz parte do nome do modelo: use a familia com o esforco, ou o nome completo sem esforco. Nomes: agy models.\n' >&2
  exit 1
)

adapter_agy_run() {
  local mode="$1" prompt_file="$2" verify_model="${3:-}"

  if [ ! -f "$prompt_file" ]; then
    printf "Adapter agy: arquivo de prompt nao encontrado: %s\n" "$prompt_file" >&2
    return 1
  fi

  adapter_agy_session_args "$mode" "$verify_model" || return
  "${ADAPTER_ARGS[@]}" --print="$(cat "$prompt_file")" < /dev/null 2>&1
}

adapter_agy_gate0() {
  local log_file="$1" rc="$2"
  if [ "$rc" -ne 0 ]; then
    GATE_CAUSE="O engine (agy) saiu com codigo $rc. Ultimas linhas do output:"$'\n'"$(tail -n 40 "$log_file")"
    return 1
  fi
  return 0
}
