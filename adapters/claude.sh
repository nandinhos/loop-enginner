#!/usr/bin/env bash
# Adapter do provider Claude Code (claude) para o Loop Enginner.
# Contrato de sessao: impl (autonomo, stream-json) e verify (somente-leitura).
# Este arquivo e carregado via `source` por lib/loop.sh.

# shellcheck source=lib/duration.sh
source "$(dirname "${BASH_SOURCE[0]}")/../lib/duration.sh" || return 1

# Variaveis que o Claude Code define sozinho nos subprocessos dele, segundo a
# referencia oficial (code.claude.com/docs/en/env-vars, 2026-12-15). Lancado de
# dentro de uma sessao, o loop as herda, e elas descrevem a sessao de quem
# lancou: id, pid, esforco, caixa de mensagens e o token dela. Nenhuma e opcao
# do usuario, entao a sessao filha roda sem elas. A lista e por nome
# documentado: um prefixo CLAUDE_* levaria junto a configuracao do usuario.
ADAPTER_CLAUDE_PARENT_VARS=(
  CLAUDECODE CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
  CLAUDE_CODE_BRIDGE_SESSION_ID CLAUDE_CODE_MESSAGING_SOCKET
  CLAUDE_CODE_MESSAGING_TOKEN CLAUDE_EFFORT CLAUDE_PID
)

adapter_claude_check() {
  local inactivity="${LOOP_ENGINNER_CLAUDE_INACTIVITY_TIMEOUT:-}"
  if ! command -v claude >/dev/null 2>&1; then
    printf "Claude Code CLI nao encontrado. Instale com: npm install -g @anthropic-ai/claude-code\n" >&2
    return 1
  fi
  if [ -n "$inactivity" ] && ! duration_to_seconds "$inactivity" >/dev/null; then
    printf "Valor invalido para LOOP_ENGINNER_CLAUDE_INACTIVITY_TIMEOUT: '%s'. Use inteiro com sufixo s, m ou h (ex: 300s).\n" "$inactivity" >&2
    return 1
  fi
  return 0
}

# Campos opcionais do contrato:
#   verify_default_model  verificador barato quando LOOP_ENGINNER_VERIFY_MODEL vazio
#   task_protocol         on = o prompt pede marcadores LOOP-TASK (stream ao vivo)
#   limit_pattern         frases de limite de uso no fim do log (espera por reset)
adapter_claude_meta() {
  local field="${1:-}"
  local inactivity="${LOOP_ENGINNER_CLAUDE_INACTIVITY_TIMEOUT:-${LOOP_ENGINNER_PROVIDER_INACTIVITY_TIMEOUT:-300}}"

  case "$field" in
    provider)             printf 'claude' ;;
    output_mode)          printf 'streaming' ;;
    model)                printf '%s' "${CLAUDE_MODEL:-—}" ;;
    reasoning_effort)     printf '%s' "${LOOP_ENGINNER_CLAUDE_EFFORT:-—}" ;;
    # o que a sessao verify recebe no argv ('—' = sem o flag)
    verify_model)         printf '%s' "${LOOP_ENGINNER_VERIFY_MODEL:-$(adapter_claude_meta verify_default_model)}" ;;
    verify_effort)        printf '%s' "${LOOP_ENGINNER_VERIFY_EFFORT:-—}" ;;
    # fatos lidos pela CLI (config, status, doctor)
    bin)                  printf 'claude' ;;
    model_var)            printf 'CLAUDE_MODEL' ;;
    effort_var)           printf 'LOOP_ENGINNER_CLAUDE_EFFORT' ;;
    effort_kind)          printf 'levels' ;;
    inactivity_timeout)   duration_to_seconds "$inactivity" | tr -d '\n' || printf '300' ;;
    verify_default_model) printf 'sonnet' ;;
    task_protocol)        printf 'on' ;;
    # O Claude Code nao tem UMA mensagem de limite. Ja foram vistas:
    #   "Claude AI usage limit reached|1753362600"          (epoch cru)
    #   "You've hit your session limit · resets 11:10am"    (horario humano)
    #   "5-hour limit reached"
    # O denominador comum e api_error_status 429 no JSON de resultado — casar so
    # a frase deixa o limite passar por gate 0 e queima todos os ciclos de
    # correcao em segundos, que e exatamente o que o invariante 4 evita.
    limit_pattern)        printf '%s' 'usage limit reached|hit your (session|usage|[0-9]+-hour) limit|[0-9]+-hour limit reached|"api_error_status"[[:space:]]*:[[:space:]]*429' ;;
    # variaveis fora de LOOP_ENGINNER_* que a sessao isolada precisa receber
    env_vars)             printf '%s' 'CLAUDE_MODEL CLAUDE_CODE_TMPDIR CLAUDE_CONFIG_DIR' ;;
    # Com CLAUDE_CONFIG_DIR, o .claude.json fica dentro dele.
    state_dirs)
      if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then printf '%s\n' "$CLAUDE_CONFIG_DIR"
      else printf '%s\n' "$HOME/.claude" "$HOME/.claude.json"; fi
      printf '%s\n' "${XDG_STATE_HOME:-$HOME/.local/state}/claude"
      [ -z "${CLAUDE_CODE_TMPDIR:-}" ] || printf '%s\n' "$CLAUDE_CODE_TMPDIR"
      ;;
    layout_version)     printf '2.1.346' ;;
    # Em 2026-12-08, tools/measure-layout.sh (strace -ff de impl e verify
    # sob --isolate) nao achou escrita recusada no estado do provider.
    # Remedido em 2026-12-09 (r5) e em 2026-12-10 (r6), com o mesmo resultado.
    # strace de impl e verify (2026-12-06): escritas em
    # projects, sessions, plugins/store e locks sob o state do XDG. O OAuth
    # usa .credentials.json e locks vizinhos. Caches, tarefas, histórico,
    # snapshots, ambiente de sessão, locks e temporários são descartáveis.
    # A sonda concluiu mesmo com a criação do temporário para substituir
    # ~/.claude.json na HOME recusada pelo sandbox.
    # Em 2026-12-07, strace -ff das sessões isoladas impl e verify não
    # mostrou escritas recusadas dentro dos diretórios de estado.
    state_layout)
      local config="${CLAUDE_CONFIG_DIR:-$HOME/.claude}" entry
      printf 'cred\t%s/.credentials.json\n' "$config"
      for entry in projects sessions plugins cache statsig todos shell-snapshots \
                   session-env history.jsonl .credentials.lock .hybrid_oauth_refresh.lock \
                   '*.lock' '*.tmp.*'; do
        printf 'scratch\t%s/%s\n' "$config" "$entry"
      done
      printf 'scratch\t%s\n' "${XDG_STATE_HOME:-$HOME/.local/state}/claude"
      ;;
    *)                    printf '—' ;;
  esac
}

# Chamada de verificacao do `config --check` (somente leitura, sem
# ferramentas): argv em ADAPTER_ARGS, executado pela CLI sob timeout.
adapter_claude_probe_args() {
  local model="${1:-}" effort="${2:-}" prompt="${3:-}"
  ADAPTER_ARGS=(env "${ADAPTER_CLAUDE_PARENT_VARS[@]/#/-u}" claude --no-session-persistence --tools "")
  [ -z "$model" ] || ADAPTER_ARGS+=(--model "$model")
  [ -z "$effort" ] || ADAPTER_ARGS+=(--effort "$effort")
  ADAPTER_ARGS+=(--print "$prompt")
}

# Autenticacao informada pela propria CLI (doctor): argv em ADAPTER_ARGS.
adapter_claude_auth_args() {
  ADAPTER_ARGS=(claude auth status)
}

adapter_claude_set_model() {
  CLAUDE_MODEL="$1"
  export CLAUDE_MODEL
}

adapter_claude_set_effort() {
  LOOP_ENGINNER_CLAUDE_EFFORT="$1"
  export LOOP_ENGINNER_CLAUDE_EFFORT
}

# CLAUDE_CODE_EFFORT_LEVEL prevalece sobre --effort na CLI (documentacao de
# env-vars; medido em 2026-12-10: a variavel em low com --effort high deu os
# pedidos em low). Quando o loop passa --effort, a sessao roda sem ela; sem
# --effort, a escolha do usuario continua valendo. Usa unset_env do chamador.
adapter_claude_effort_env() {
  [ -z "$1" ] || unset_env+=(-u CLAUDE_CODE_EFFORT_LEVEL)
}

adapter_claude_run() {
  local mode="$1" prompt_file="$2" verify_model="${3:-}"
  local -a args=() unset_env=("${ADAPTER_CLAUDE_PARENT_VARS[@]/#/-u}")
  # Sem humano no meio, a sessao nao recebe MCP nem conectores do claude.ai do
  # usuario (e-mail, drive, sistemas externos): so servidores de --mcp-config,
  # e nenhum e passado. Tambem nao carrega os settings de usuario (hooks e
  # plugins dele); os do projeto continuam. O login OAuth nao depende deles.
  # LOOP_ENGINNER_ALLOW_MCP=1 devolve a config do usuario.
  [ "${LOOP_ENGINNER_ALLOW_MCP:-0}" = 1 ] || args+=(--strict-mcp-config --setting-sources project,local)

  case "$mode" in
    verify)
      [ -z "$verify_model" ] || args+=(--model "$verify_model")
      [ -z "${LOOP_ENGINNER_VERIFY_EFFORT:-}" ] || args+=(--effort "$LOOP_ENGINNER_VERIFY_EFFORT")
      adapter_claude_effort_env "${LOOP_ENGINNER_VERIFY_EFFORT:-}"
      # --tools restringe as ferramentas da sessao a leitura. O --allowedTools
      # so dispensaria a confirmacao: com --dangerously-skip-permissions, a
      # sessao ainda teria Bash, Edit e Write (medido em 2026-12-10).
      env "${unset_env[@]}" claude --dangerously-skip-permissions \
        "${args[@]}" \
        -p "$(cat "$prompt_file")" \
        --tools "Read,Glob,Grep" \
        --output-format text < /dev/null 2>&1
      ;;
    impl)
      [ -z "${CLAUDE_MODEL:-}" ] || args+=(--model "$CLAUDE_MODEL")
      [ -z "${LOOP_ENGINNER_CLAUDE_EFFORT:-}" ] || args+=(--effort "$LOOP_ENGINNER_CLAUDE_EFFORT")
      adapter_claude_effort_env "${LOOP_ENGINNER_CLAUDE_EFFORT:-}"
      env "${unset_env[@]}" claude --dangerously-skip-permissions \
        "${args[@]}" \
        -p "$(cat "$prompt_file")" \
        --output-format stream-json --verbose < /dev/null 2>&1
      ;;
    *)
      printf "Adapter claude: modo invalido '%s'. Use 'impl' ou 'verify'.\n" "$mode" >&2
      return 2
      ;;
  esac
}

# Ultimo evento de resultado do stream-json (vazio se nao houver).
adapter_claude_result_line() {
  local log_file="$1" line
  line="$(grep -F '"type":"result"' "$log_file" 2>/dev/null | tail -n 1 || true)"
  [ -n "$line" ] || line="$(grep -F '"type": "result"' "$log_file" 2>/dev/null | tail -n 1 || true)"
  printf '%s' "$line"
}

# Falha do provider mesmo com exit 0: is_error=true no evento de resultado.
adapter_claude_result_failed() {
  local rc="$1" log_file="$2" result_line=""
  [ "$rc" -ne 0 ] && return 0
  result_line="$(grep -E '"type"[[:space:]]*:[[:space:]]*"result"' "$log_file" 2>/dev/null | tail -n 1 || true)"
  [ -n "$result_line" ] && grep -qE '"is_error"[[:space:]]*:[[:space:]]*true' <<< "$result_line"
}

# Decisao de fallback: so escala com falha real e sinal de limite/indisponivel
# no resultado ou no fim do log. Imprime o motivo e retorna 0 para escalar.
adapter_claude_escalate() {
  local rc="$1" log_file="$2" pattern="$3" result_line claude_pat
  result_line="$(adapter_claude_result_line "$log_file")"
  adapter_claude_result_failed "$rc" "$log_file" || return 1

  claude_pat="${pattern}|\"api_error_status\"[[:space:]]*:[[:space:]]*429"
  if [ -n "$result_line" ] && grep -qiE "$claude_pat" <<< "$result_line"; then
    printf 'indisponivel-ou-limite'
    return 0
  fi
  if tail -n 60 "$log_file" 2>/dev/null | grep -qiE "$claude_pat"; then
    printf 'indisponivel-ou-limite'
    return 0
  fi
  return 1
}

adapter_claude_gate0() {
  local log_file="$1" rc="$2" result_line
  # is_error tem que sair do EVENTO DE RESULTADO, nunca do log inteiro.
  # Com --output-format stream-json o log carrega toda a conversa, e um
  # tool_result de ferramenta que falhou (um grep sem match, um teste
  # vermelho, um ls de arquivo inexistente) tambem traz "is_error":true.
  # Isso e trabalho normal do agente, nao falha do engine: varrer o arquivo
  # todo reprovava a fase inteira por causa de um comando que retornou 1.
  # Autocontida de proposito: o juiz do dogfood (J2) protege so este corpo.
  result_line=$(grep -F '"type":"result"' "$log_file" | tail -n 1)
  [ -z "$result_line" ] && result_line=$(grep -F '"type": "result"' "$log_file" | tail -n 1)

  if [ -z "$result_line" ]; then
    GATE_CAUSE="O engine terminou sem emitir um resultado. Ultimas linhas do output:"$'\n'"$(tail -n 40 "$log_file")"
    return 1
  fi
  if grep -qE '"is_error"[[:space:]]*:[[:space:]]*true' <<< "$result_line"; then
    GATE_CAUSE="O engine reportou is_error=true no resultado. Ultimas linhas do output:"$'\n'"$(tail -n 40 "$log_file")"
    return 1
  fi
  if [ "$rc" -ne 0 ]; then
    GATE_CAUSE="O engine saiu com codigo $rc. Ultimas linhas do output:"$'\n'"$(tail -n 40 "$log_file")"
    return 1
  fi
  return 0
}
