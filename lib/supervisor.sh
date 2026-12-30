#!/usr/bin/env bash
# supervisor.sh — monitor com retomada automatica (ate 3x) de travas silenciosas
# e interrupcoes. Encerra quando a fase esgota os gates.
set -euo pipefail

HOME_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LIB_DIR="$HOME_DIR/lib"

# shellcheck source=/dev/null
source "$LIB_DIR/config.sh"
loop_config_load "$PWD/.loop-enginner/config.env"

STATE_DIR=".loop-enginner/state"
RUN_STATE="$STATE_DIR/run.tsv"
LIVE_STATE="$STATE_DIR/live.tsv"
RECOVERY_STATE="$STATE_DIR/recovery.tsv"
HISTORY_FILE="$STATE_DIR/history.tsv"
LOG_DIR=".loop-enginner/logs"

# shellcheck source=/dev/null
source "$LIB_DIR/recovery.sh"
# shellcheck source=lib/proc.sh
source "$LIB_DIR/proc.sh"
# shellcheck source=lib/blackbox.sh
source "$LIB_DIR/blackbox.sh"
BLACKBOX_ORIGEM="supervisor"

MAX_RECOVERIES="${LOOP_ENGINNER_MAX_RECOVERIES:-3}"
SUP_INTERVAL="${LOOP_ENGINNER_SUPERVISOR_INTERVAL:-15}"
SUP_STALL_TIMEOUT="${LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT:-1800}"
SUP_TERM_GRACE="${LOOP_ENGINNER_SUPERVISOR_TERM_GRACE:-30}"

for arg in "$@"; do
  case "$arg" in
    -h|--help)
      exec bash "$LIB_DIR/loop.sh" "$@"
      ;;
  esac
done

if ! [[ "$MAX_RECOVERIES" =~ ^[0-9]+$ ]]; then
  printf 'loop-enginner: erro: LOOP_ENGINNER_MAX_RECOVERIES invalido: %s (use inteiro >= 0)\n' "$MAX_RECOVERIES" >&2
  exit 1
fi
if ! [[ "$SUP_INTERVAL" =~ ^[0-9]+$ ]] || [ "$SUP_INTERVAL" -lt 1 ]; then
  printf 'loop-enginner: erro: LOOP_ENGINNER_SUPERVISOR_INTERVAL invalido: %s (use inteiro >= 1)\n' "$SUP_INTERVAL" >&2
  exit 1
fi
if ! [[ "$SUP_STALL_TIMEOUT" =~ ^[0-9]+$ ]]; then
  printf 'loop-enginner: erro: LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT invalido: %s (use inteiro >= 0)\n' "$SUP_STALL_TIMEOUT" >&2
  exit 1
fi
if ! [[ "$SUP_TERM_GRACE" =~ ^[0-9]+$ ]] || [ "$SUP_TERM_GRACE" -lt 1 ]; then
  printf 'loop-enginner: erro: LOOP_ENGINNER_SUPERVISOR_TERM_GRACE invalido: %s (use inteiro >= 1)\n' "$SUP_TERM_GRACE" >&2
  exit 1
fi

sup_warn() { sup_bb aviso "$*"; printf '\033[1;33m[%s]\033[0m [supervisor] %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }
sup_fail() { sup_bb erro "$*"; printf '\033[0;31m[%s]\033[0m [supervisor] %s\n' "$(date '+%H:%M:%S')" "$*" >&2; }

sup_meta_from_run() {
  local key="$1"
  [ -f "$RUN_STATE" ] || return 0
  awk -F'\t' -v k="$key" '$1=="META" && $2==k {v=$3} END {print v}' "$RUN_STATE" 2>/dev/null || true
}

# Diario do run em curso (lib/blackbox.sh). So escreve depois que o loop criou a
# pasta deste run: antes disso o run.tsv ainda e do anterior.
SUP_RUN_ANTES=""
sup_bb() {
  local run raiz
  run="$(sup_meta_from_run run)"
  raiz="$(sup_meta_from_run logs_root)"
  if [ -z "$run" ] || [ "$run" = "$SUP_RUN_ANTES" ]; then return 0; fi
  case "$raiz" in .loop-enginner/logs/run-*) ;; *) return 0 ;; esac
  BLACKBOX_DIR="$raiz" BLACKBOX_EXECUCAO="$run"
  LOOP_ENGINNER_PHASE_NUM="$(sup_meta_from_run phase_cur)" LOOP_ENGINNER_PHASE_ATTEMPT="$(sup_meta_from_run cycle)" bb "$@"
}

sup_write_recovery() {
  local st="$1" used="$2" limit="$3" action="$4"
  mkdir -p "$STATE_DIR"
  local tmp="$RECOVERY_STATE.$$"
  local clean_action
  clean_action="$(printf '%s' "$action" | tr '\t\r\n' '   ')"
  {
    printf 'META\tsupervisor_state\t%s\n' "$st"
    printf 'META\tretries_used\t%s\n' "$used"
    printf 'META\tretries_limit\t%s\n' "$limit"
    printf 'META\tlast_action\t%s\n' "$clean_action"
    printf 'META\tupdated_at\t%s\n' "$(date +%s)"
  } > "$tmp"
  mv -f "$tmp" "$RECOVERY_STATE"
}

sup_history_record() {
  local event="$1" phase="$2" detail="${3:-}"
  mkdir -p "$STATE_DIR"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date +%s)" "$event" "$phase" "$detail" \
    "$(sup_meta_from_run plan)" "$(sup_meta_from_run logical_run)" "$(sup_meta_from_run run)" >> "$HISTORY_FILE"
}

sup_emit_hook() {
  local event="$1" detail="${2:-}" hook=""
  sup_bb "$event" "$detail"
  if [ -n "${LOOP_ENGINNER_HOOK:-}" ] && [ -x "${LOOP_ENGINNER_HOOK}" ]; then
    hook="$LOOP_ENGINNER_HOOK"
  elif [ -x "./.loop-enginner/hook.sh" ]; then
    hook="$(pwd)/.loop-enginner/hook.sh"
  fi
  [ -n "$hook" ] || return 0
  (
    recovery_close_lock_fd
    LOOP_ENGINNER_EVENT="$event" \
    LOOP_ENGINNER_EVENT_DETAIL="$detail" \
      timeout 10 "$hook" "$event" "$detail" >/dev/null 2>&1 || true
  )
}

sup_mtime() {
  local p="$1"
  [ -e "$p" ] || { printf '0'; return 0; }
  stat -c '%Y' "$p" 2>/dev/null || stat -f '%m' "$p" 2>/dev/null || printf '0'
}

sup_latest_activity_mtime() {
  local best=0 m f activity_logs
  activity_logs="$(sup_meta_from_run log_dir)"
  [ -n "$activity_logs" ] || activity_logs="$LOG_DIR"
  while IFS= read -r -d '' f; do
    [ -e "$f" ] || continue
    m="$(sup_mtime "$f")"
    [[ "$m" =~ ^[0-9]+$ ]] || m=0
    [ "$m" -gt "$best" ] && best="$m"
  done < <(printf '%s\0' "$RUN_STATE" "$LIVE_STATE"; find "$activity_logs" -maxdepth 1 -type f -name '*.log' -print0 2>/dev/null)
  printf '%s' "$best"
}

sup_build_resume_args() {
  local -a next=()
  local has_resume=0 skip_next=0 arg
  for arg in "$@"; do
    if [ "$skip_next" -eq 1 ]; then
      skip_next=0
      continue
    fi
    case "$arg" in
      --from)   skip_next=1; continue ;;
      --from=*) continue ;;
      --resume) has_resume=1; next+=("$arg") ;;
      *)        next+=("$arg") ;;
    esac
  done
  [ "$has_resume" -eq 1 ] || next+=(--resume)
  RUN_ARGS=("${next[@]}")
}

sup_trace() {
  (recovery_close_lock_fd; bash "$LIB_DIR/trace.sh" --target "$(pwd)" --save-only) || true
}

sup_render_report() {
  if [ -x "$LIB_DIR/report.sh" ]; then
    (recovery_close_lock_fd; bash "$LIB_DIR/report.sh" --target "$(pwd)") || true
  fi
  sup_trace
}

SUP_STOP=0
CHILD_PID=""

sup_on_signal() {
  SUP_STOP=1
  if [ -n "${CHILD_PID:-}" ]; then
    kill_tree "$CHILD_PID" TERM 2>/dev/null || true
  fi
}

trap sup_on_signal INT TERM

main() {
  if [ -e "$STATE_DIR/isolate.alert" ] || [ -L "$STATE_DIR/isolate.alert" ]; then
    sup_fail "Existe alerta de isolamento pendente; revise os controles Git antes de remover $STATE_DIR/isolate.alert."
    return 3
  fi
  recovery_lock_acquire || return 1
  trap recovery_lock_release EXIT
  local -a RUN_ARGS=("$@")
  local retries_used=0
  local sup_start_epoch sup_start_head
  sup_start_epoch="$(date +%s)"
  SUP_RUN_ANTES="$(sup_meta_from_run run)"
  sup_start_head="$(git rev-parse HEAD 2>/dev/null || true)"

  export LOOP_ENGINNER_SUPERVISED=1
  export LOOP_ENGINNER_REPORT_SKIP=1
  export LOOP_ENGINNER_RUN_START_EPOCH="$sup_start_epoch"
  export LOOP_ENGINNER_RUN_START_HEAD="$sup_start_head"

  local had_prev_recovery=0 prev_recovery_backup=""
  if [ -f "$RECOVERY_STATE" ]; then
    had_prev_recovery=1
    prev_recovery_backup="$(cat "$RECOVERY_STATE" 2>/dev/null || true)"
  fi

  while true; do
    local run_id_before="" run_id_after="" status_after="" phase_cur=""
    run_id_before="$(sup_meta_from_run run)"

    if [ "$retries_used" -eq 0 ]; then
      sup_write_recovery monitoring "$retries_used" "$MAX_RECOVERIES" "monitorando execucao inicial"
    else
      sup_write_recovery retrying "$retries_used" "$MAX_RECOVERIES" "retomada automatica $retries_used/$MAX_RECOVERIES com debug sistematico"
    fi

    local last_activity_ts next_check_ts stalled=0
    last_activity_ts="$(date +%s)"
    next_check_ts=$((last_activity_ts + SUP_INTERVAL))

    CLAUDE_CODE_MESSAGING_SOCKET="${CLAUDE_CODE_MESSAGING_SOCKET:-}" \
      bash "$LIB_DIR/loop.sh" ${RUN_ARGS[@]+"${RUN_ARGS[@]}"} &
    CHILD_PID=$!

    while kill -0 "$CHILD_PID" 2>/dev/null; do
      [ "$SUP_STOP" -eq 1 ] && break
      sleep 0.2
      [ "$SUP_STOP" -eq 1 ] && break
      [ "$SUP_STALL_TIMEOUT" -eq 0 ] && continue

      local now
      now="$(date +%s)"
      if [ "$now" -lt "$next_check_ts" ]; then
        continue
      fi
      next_check_ts=$((now + SUP_INTERVAL))

      local st latest
      st="$(sup_meta_from_run status)"
      if [ "$st" = "waiting" ]; then
        last_activity_ts="$now"
        continue
      fi
      latest="$(sup_latest_activity_mtime)"
      [[ "$latest" =~ ^[0-9]+$ ]] && [ "$latest" -gt "$last_activity_ts" ] && last_activity_ts="$latest"

      if [ $((now - last_activity_ts)) -ge "$SUP_STALL_TIMEOUT" ]; then
        stalled=1
        sup_warn "Trava silenciosa detectada (${SUP_STALL_TIMEOUT}s sem atualizacao em logs/estado); encerrando tentativa para retomar."
        sup_write_recovery retrying "$retries_used" "$MAX_RECOVERIES" "trava silenciosa detectada (${SUP_STALL_TIMEOUT}s)"
        kill_tree "$CHILD_PID" TERM
        # No TERM, o on_exit do loop grava o checkpoint da sessao (git sobre a
        # arvore inteira). Um KILL antes disso deixa a retomada sem checkpoint,
        # e ela recusa: a espera vai ate o loop sair, no maximo a tolerancia.
        local w=0
        while [ "$w" -lt $((SUP_TERM_GRACE * 5)) ] && kill -0 "$CHILD_PID" 2>/dev/null; do
          sleep 0.2
          w=$((w + 1))
        done
        if kill -0 "$CHILD_PID" 2>/dev/null; then
          kill_tree "$CHILD_PID" KILL
        fi
        break
      fi
    done

    local child_rc=0
    if wait "$CHILD_PID"; then
      child_rc=0
    else
      child_rc=$?
    fi
    CHILD_PID=""

    if [ "$child_rc" -eq 3 ] || [ -e "$STATE_DIR/isolate.alert" ] || [ -L "$STATE_DIR/isolate.alert" ]; then
      sup_fail "Alerta de isolamento: retomada automatica bloqueada. Revise os controles Git."
      sup_bb parada_humana "alerta de isolamento: revisar os controles Git"
      sup_trace
      return 3
    fi

    if [ "$SUP_STOP" -eq 1 ]; then
      sup_warn "Supervisor interrompido por sinal; encerrando sem retomar."
      sup_bb parada_humana "interrompido por sinal (Ctrl-C ou TERM)"
      sup_trace
      exit 130
    fi

    # exit 4: limite de uso do provider. Retomar agora so repete o 429 e gasta
    # as retomadas; o operador retoma depois do reset.
    if [ "$child_rc" -eq 4 ]; then
      sup_write_recovery limit_wait "$retries_used" "$MAX_RECOVERIES" "limite de uso do provider; retomar depois do reset"
      sup_warn "Limite de uso do provider: retomada automatica suspensa ate o reset."
      sup_bb parada_humana "cota do provider esgotada alem da espera maxima: retomar depois do reset"
      sup_trace
      return 4
    fi

    run_id_after="$(sup_meta_from_run run)"
    status_after="$(sup_meta_from_run status)"
    phase_cur="$(sup_meta_from_run phase_cur)"

    local logical_run logical_started logical_head
    logical_run="$(sup_meta_from_run logical_run)"
    logical_started="$(sup_meta_from_run started)"
    logical_head="$(sup_meta_from_run start_head)"
    if [ -n "$logical_run" ]; then
      export LOOP_ENGINNER_LOGICAL_RUN="$logical_run"
      export LOOP_ENGINNER_RUN_START_EPOCH="$logical_started"
      export LOOP_ENGINNER_RUN_START_HEAD="$logical_head"
    fi

    if [ "$child_rc" -eq 0 ] && [ "$status_after" = "finished" ]; then
      sup_write_recovery finished "$retries_used" "$MAX_RECOVERIES" "execucao concluida com sucesso"
      sup_render_report
      return 0
    fi

    if [ "$child_rc" -eq 0 ] && [ "$status_after" = "paused" ]; then
      sup_write_recovery paused "$retries_used" "$MAX_RECOVERIES" "pausado graciosamente pelo operador"
      sup_render_report
      return 0
    fi

    # Conferencia final reprovada: os commits ficam e o plano espera o humano.
    # Vale mesmo apos trava (na sessao do plano); run_id evita um run.tsv antigo.
    if [ "$run_id_after" != "$run_id_before" ] && [ "$(sup_meta_from_run fail_kind)" = fechamento ]; then
      sup_write_recovery closing_failed "$retries_used" "$MAX_RECOVERIES" "conferencia final reprovou; sem retomada automatica"
      sup_emit_hook supervisor_stop "conferencia final reprovou: sem retomada automatica"
      sup_bb parada_humana "conferencia final reprovou: ver o log e o plano de correcao"
      sup_render_report
      sup_fail "Conferencia final reprovou: sem retomada automatica. Relatorio em .loop-enginner/state/report.md"
      return 1
    fi

    # Short-circuit de preflight: falha antes de criar/atualizar run.tsv nao consome retries.
    if [ "$stalled" -eq 0 ] && { [ ! -f "$RUN_STATE" ] || [ "$run_id_after" = "$run_id_before" ]; }; then
      if [ "$retries_used" -eq 0 ]; then
        if [ "$had_prev_recovery" -eq 1 ] && [ -n "$prev_recovery_backup" ]; then
          printf '%s\n' "$prev_recovery_backup" > "$RECOVERY_STATE"
        elif [ "$had_prev_recovery" -eq 0 ]; then
          rm -f "$RECOVERY_STATE" 2>/dev/null || true
        fi
        exit "$child_rc"
      fi
      # Retomada recusada antes de comecar (ex.: sessao sem checkpoint): a
      # recusa e fail-closed e se repetiria. Fica o registro para o operador.
      sup_write_recovery recovery_required "$retries_used" "$MAX_RECOVERIES" "retomada $retries_used recusada no preflight; intervencao manual"
      sup_fail "A retomada automatica $retries_used foi recusada no preflight (estado: recovery_required)."
      sup_emit_hook supervisor_stop "retomada $retries_used recusada no preflight na fase ${phase_cur:-?}"
      sup_bb parada_humana "retomada recusada no preflight: a arvore ou a sessao precisa de conferencia"
      sup_render_report
      sup_fail "Consulte a recusa no log acima e o relatorio em .loop-enginner/state/report.md"
      return 1
    fi

    if [ "$stalled" -eq 0 ] && [ "$(sup_meta_from_run fail_kind)" = gates ]; then
      sup_write_recovery gates_exhausted "$retries_used" "$MAX_RECOVERIES" "fase reprovada pelos gates apos os ciclos e as rodadas de debug"
      sup_emit_hook supervisor_stop "fase ${phase_cur:-?} reprovada pelos gates: sem retomada automatica"
      sup_bb parada_humana "fase ${phase_cur:-?} reprovada depois de todos os ciclos e rodadas de debug"
      sup_render_report
      return 1
    fi

    if [ "$retries_used" -ge "$MAX_RECOVERIES" ]; then
      sup_write_recovery recovery_required "$retries_used" "$MAX_RECOVERIES" "limite de $MAX_RECOVERIES retomadas atingido"
      sup_fail "Supervisor esgotou o limite de $MAX_RECOVERIES retomadas automaticas (estado: recovery_required)."
      sup_emit_hook supervisor_exhausted "limite de $MAX_RECOVERIES retomadas esgotado na fase ${phase_cur:-?}"
      sup_bb parada_humana "limite de $MAX_RECOVERIES retomadas automaticas esgotado"
      sup_render_report
      sup_fail "Consulte o relatorio em .loop-enginner/state/report.md e os patches em .loop-enginner/state/recovery/"
      return 1
    fi

    retries_used=$((retries_used + 1))
    local reason="falha na fase ${phase_cur:-?}"
    [ "$stalled" -eq 1 ] && reason="trava silenciosa (${SUP_STALL_TIMEOUT}s) na fase ${phase_cur:-?}"
    sup_warn "Acionando retomada automatica $retries_used/$MAX_RECOVERIES ($reason)..."
    sup_history_record supervisor_retry "${phase_cur:-0}" "retomada $retries_used/$MAX_RECOVERIES ($reason)"
    sup_emit_hook supervisor_retry "retomada $retries_used/$MAX_RECOVERIES ($reason)"
    sup_build_resume_args ${RUN_ARGS[@]+"${RUN_ARGS[@]}"}
  done
}

main "$@"
