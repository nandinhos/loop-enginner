#!/usr/bin/env bash
# Adapter do provider Codex CLI (codex) para o Loop Enginner.
# Contrato de sessao: impl (autonomo) e verify (somente-leitura).
# Este arquivo e carregado via `source` por lib/loop.sh.

# shellcheck source=lib/duration.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/duration.sh" || return 1

adapter_codex_check() {
  local inactivity="${LOOP_ENGINNER_CODEX_INACTIVITY_TIMEOUT:-}"
  if ! command -v codex >/dev/null 2>&1; then
    printf "codex CLI nao encontrado. Instale com: npm install -g @openai/codex\n" >&2
    return 1
  fi
  if [ -n "$inactivity" ] && ! duration_to_seconds "$inactivity" >/dev/null; then
    printf "Valor invalido para LOOP_ENGINNER_CODEX_INACTIVITY_TIMEOUT: '%s'. Use inteiro com sufixo s, m ou h (ex: 300s).\n" "$inactivity" >&2
    return 1
  fi
  return 0
}

adapter_codex_meta() {
  local field="${1:-}"
  local inactivity="${LOOP_ENGINNER_CODEX_INACTIVITY_TIMEOUT:-${LOOP_ENGINNER_PROVIDER_INACTIVITY_TIMEOUT:-300}}"

  case "$field" in
    provider)           printf 'codex' ;;
    output_mode)        printf 'streaming' ;;
    model)              printf '%s' "${LOOP_ENGINNER_CODEX_MODEL:-—}" ;;
    reasoning_effort)   printf '%s' "${LOOP_ENGINNER_CODEX_REASONING_EFFORT:-—}" ;;
    # o que a sessao verify recebe no argv ('—' = sem o flag)
    verify_model)       printf '%s' "${LOOP_ENGINNER_VERIFY_MODEL:-—}" ;;
    verify_effort)      printf '%s' "${LOOP_ENGINNER_VERIFY_EFFORT:-—}" ;;
    # fatos lidos pela CLI (config, status, doctor)
    bin)                printf 'codex' ;;
    model_var)          printf 'LOOP_ENGINNER_CODEX_MODEL' ;;
    effort_var)         printf 'LOOP_ENGINNER_CODEX_REASONING_EFFORT' ;;
    effort_kind)        printf 'levels' ;;
    profile)            printf '%s' "${LOOP_ENGINNER_CODEX_PROFILE:-—}" ;;
    inactivity_timeout) duration_to_seconds "$inactivity" | tr -d '\n' || printf '300' ;;
    layout_version)     printf '0.172.0' ;;
    # transcript em texto da sessao impl: cada bloco abre com uma linha de
    # papel. O agente fala nos blocos "codex"; os outros sao o prompt, os
    # comandos com a saida, os patches, o raciocinio e o rodape (medido nos
    # logs reais da 0.172.0). O painel so le marcadores no bloco do agente.
    transcript_agent)   printf 'codex' ;;
    transcript_other)   printf 'user|exec|thinking|apply patch|tokens used' ;;
    # estado gravavel sob --isolate (medido no aceite A2)
    state_dirs)         printf '%s\n' "${CODEX_HOME:-$HOME/.codex}" ;;
    # protecao do estado sob --isolate: o resto do diretorio fica somente
    # leitura (config, skills, plugins, rules). Descartaveis = escritas
    # observadas no trace A2-CODEX (2026-11-29) + locks e IPC. installation_id
    # e aberto O_RDWR na inicializacao (sonda L1: EROFS abortou o app-server);
    # cada sessao isolada recebe um id novo, descartado.
    # Em 2026-12-07, strace -ff das sessões isoladas impl e verify mostrou
    # a remoção recusada de snapshots antigos em shell_snapshots.
    state_layout)
      local d="${CODEX_HOME:-$HOME/.codex}" n
      printf 'cred\t%s/auth.json\n' "$d"
      for n in tmp .tmp cache log sessions thread-writer-locks ipc 'mcp-oauth-locks' \
               '*.sqlite' '*.sqlite-wal' '*.sqlite-shm' models_cache.json \
               history.jsonl session_index.jsonl auth.lock auth.json.lock \
               installation_id shell_snapshots; do
        printf 'scratch\t%s/%s\n' "$d" "$n"
      done ;;
    *)                  printf '—' ;;
  esac
}

# Chamada de verificacao do `config --check` (somente leitura, sem
# ferramentas): argv em ADAPTER_ARGS, executado pela CLI sob timeout.
adapter_codex_probe_args() {
  local model="${1:-}" effort="${2:-}" prompt="${3:-}"
  ADAPTER_ARGS=(codex exec --sandbox read-only --skip-git-repo-check --ephemeral)
  [ -z "$model" ] || ADAPTER_ARGS+=(--model "$model")
  [ -z "$effort" ] || ADAPTER_ARGS+=(-c "model_reasoning_effort=$effort")
  ADAPTER_ARGS+=("$prompt")
}

# Autenticacao informada pela propria CLI (doctor): argv em ADAPTER_ARGS.
adapter_codex_auth_args() {
  ADAPTER_ARGS=(codex login status)
}

adapter_codex_set_model() {
  LOOP_ENGINNER_CODEX_MODEL="$1"
  export LOOP_ENGINNER_CODEX_MODEL
}

adapter_codex_set_effort() {
  LOOP_ENGINNER_CODEX_REASONING_EFFORT="$1"
  export LOOP_ENGINNER_CODEX_REASONING_EFFORT
}

adapter_codex_run() {
  local mode="$1" prompt_file="$2" verify_model="${3:-}"
  local -a args=() user_cfg=()
  # Sem humano no meio, a sessao nao carrega o config.toml do usuario (MCP,
  # plugins, hooks); a autenticacao continua em CODEX_HOME. O modelo vem de
  # LOOP_ENGINNER_CODEX_MODEL. LOOP_ENGINNER_ALLOW_MCP=1 devolve a config.
  [ "${LOOP_ENGINNER_ALLOW_MCP:-0}" = 1 ] || user_cfg=(--ignore-user-config)

  case "$mode" in
    verify)
      args=(--sandbox read-only)
      [ -z "$verify_model" ] || args+=(--model "$verify_model")
      [ -z "${LOOP_ENGINNER_VERIFY_EFFORT:-}" ] || args+=(-c "model_reasoning_effort=$LOOP_ENGINNER_VERIFY_EFFORT")
      ;;
    impl)
      args=(--sandbox danger-full-access)
      [ -z "${LOOP_ENGINNER_CODEX_MODEL:-}" ] || args+=(--model "$LOOP_ENGINNER_CODEX_MODEL")
      [ -z "${LOOP_ENGINNER_CODEX_REASONING_EFFORT:-}" ] || args+=(-c "model_reasoning_effort=$LOOP_ENGINNER_CODEX_REASONING_EFFORT")
      ;;
    *)
      printf "Adapter codex: modo invalido '%s'. Use 'impl' ou 'verify'.\n" "$mode" >&2
      return 2
      ;;
  esac

  if [ "$mode" = verify ]; then
    # O codex exec manda o transcript (que ecoa a resposta) ao stderr e so a
    # mensagem final ao stdout. Sem o prefixo, o gate 3 contava cada veredito
    # duas vezes ("cobriu 4 de 2 tasks") e nunca passava. O transcript fica no
    # log (depuracao e vigia de inatividade), prefixado para nao ser veredito.
    { codex exec "${user_cfg[@]}" "${args[@]}" - < "$prompt_file" 2>&1 1>&3 3>&- | sed -u 's/^/[codex] /'; } 3>&1
    return "${PIPESTATUS[0]}"
  fi
  codex exec "${user_cfg[@]}" "${args[@]}" - < "$prompt_file" 2>&1
}
