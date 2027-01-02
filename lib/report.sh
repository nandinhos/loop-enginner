#!/usr/bin/env bash
# report.sh — gera .loop-enginner/state/report.md e exibe relatorio estilizado
# pos-execucao a partir de evidencias observadas (estado TSV, git e logs).
set -euo pipefail

# shellcheck source=lib/term.sh
source "$(dirname "${BASH_SOURCE[0]}")/term.sh" || exit 1
# shellcheck source=lib/lessons.sh
source "$(dirname "${BASH_SOURCE[0]}")/lessons.sh" || exit 1
# shellcheck source=lib/log-model.sh
source "$(dirname "${BASH_SOURCE[0]}")/log-model.sh" || exit 1
# shellcheck source=lib/stream-result.sh
source "$(dirname "${BASH_SOURCE[0]}")/stream-result.sh" || exit 1
# shellcheck source=lib/run-times.sh
source "$(dirname "${BASH_SOURCE[0]}")/run-times.sh" || exit 1

TARGET="."
OUTPUT_MD=false
SAVE_ONLY=false
USE_COLOR=true
FORCE_COLOR=false

while [ "$#" -gt 0 ]; do
  case "$1" in
    --target)
      [ "$#" -ge 2 ] || { printf 'loop-enginner report: --target exige um diretorio\n' >&2; exit 1; }
      TARGET="$2"; shift 2 ;;
    --target=*) TARGET="${1#*=}"; shift ;;
    --md)       OUTPUT_MD=true; shift ;;
    --save-only) SAVE_ONLY=true; shift ;;
    --no-color) USE_COLOR=false; shift ;;
    --color)    FORCE_COLOR=true; shift ;;
    -h|--help)
      cat <<'EOF'
Uso: loop-enginner report [--target DIR] [--md] [--color] [--no-color] [--save-only]
Gera e exibe o relatorio detalhado do ultimo run em .loop-enginner/state/report.md.
EOF
      exit 0
      ;;
    *) TARGET="$1"; shift ;;
  esac
done

$FORCE_COLOR || [ -t 1 ] || USE_COLOR=false

REPO=""
candidate="$(cd "$TARGET" 2>/dev/null && pwd -P)" || candidate=""
while [ -n "$candidate" ]; do
  if [ -f "$candidate/.loop-enginner/state/run.tsv" ]; then
    REPO="$candidate"
    break
  fi
  if [ -e "$candidate/.git" ] || [ -L "$candidate/.git" ] || [ "$candidate" = / ]; then
    break
  fi
  candidate="${candidate%/*}"
  [ -n "$candidate" ] || candidate=/
done
if [ -z "$REPO" ]; then
  REPO="$(git -C "$TARGET" rev-parse --show-toplevel 2>/dev/null || true)"
fi
if [ -z "$REPO" ]; then
  if [ -d "$TARGET/.loop-enginner/state" ]; then
    REPO="$(cd "$TARGET" && pwd)"
  else
    printf 'loop-enginner report: erro: diretorio nao e repositorio git nem possui .loop-enginner/state: %s\n' "$TARGET" >&2
    exit 1
  fi
fi

STATE_DIR="$REPO/.loop-enginner/state"
RUN_STATE="$STATE_DIR/run.tsv"
HISTORY_FILE="$STATE_DIR/history.tsv"
RECOVERY_STATE="$STATE_DIR/recovery.tsv"
SESSION_FILE="$STATE_DIR/session.tsv"
RECOVERY_DIR="$STATE_DIR/recovery"
LOG_DIR="$REPO/.loop-enginner/logs"
REPORT_MD="$STATE_DIR/report.md"

[ -f "$RUN_STATE" ] || {
  printf 'loop-enginner report: nenhum estado em %s\n' "$RUN_STATE" >&2
  exit 1
}

if $USE_COLOR; then
  C_RESET=$'\033[0m'
  C_BOLD=$'\033[1m'
  C_BORDER=$'\033[38;2;38;56;77m'
  C_PRIMARY=$'\033[38;2;96;165;250m'
  C_CYAN=$'\033[38;2;56;189;248m'
  C_SUCCESS=$'\033[38;2;52;211;153m'
  C_WARNING=$'\033[38;2;251;191;36m'
  C_DANGER=$'\033[38;2;251;113;133m'
  C_WHITE=$'\033[38;2;229;237;247m'
  C_MUTED=$'\033[38;2;155;170;189m'
else
  C_RESET=""; C_BOLD=""; C_BORDER=""; C_PRIMARY=""; C_CYAN=""
  C_SUCCESS=""; C_WARNING=""; C_DANGER=""; C_WHITE=""; C_MUTED=""
fi

declare -A META RECOVERY SESSION PH_STATUS PH_ATTEMPT PH_GATES PH_TITLE
declare -A PH_HIST_DONE PH_COMMIT_HASH PH_COMMIT_SUBJ PH_COMMIT_PROV PH_COMMIT_DUR PH_COMMIT_CYCLES
declare -A PH_TASK_TOTAL PH_TASK_DONE
declare -A PH_LOG_CYCLES PH_LOG_RUNS PH_STOPPED_SECS PH_WAIT_SECS
declare -a PHASE_NUMS=() FALLBACK_EVENTS=() RETRY_EVENTS=() PHASE_EVENTS=() UNVERIFIED=()
CLOSING_BAD_LOG=""


rep_fmt_epoch() {
  local ep="${1:-}"
  [[ "$ep" =~ ^[0-9]+$ ]] || { printf '—'; return 0; }
  date -d "@$ep" '+%d/%m/%Y %H:%M:%S' 2>/dev/null || printf '%s' "$ep"
}


rep_md() {
  local text="$1"
  text="${text//\\/\\\\}"
  text="${text//&/\&amp;}"
  text="${text//</\&lt;}"
  text="${text//>/\&gt;}"
  text="${text//|/\\|}"
  text="${text//\`/\\\`}"
  text="${text//$'\n'/ }"
  printf '%s' "$text"
}

rep_load_state() {
  local kind a b c d e
  while IFS=$'\t' read -r kind a b c d e; do
    case "$kind" in
      META) META["$a"]="${b:-}" ;;
      PHASE)
        PHASE_NUMS+=("$a")
        PH_STATUS["$a"]="${b:-pending}"
        PH_ATTEMPT["$a"]="${c:-0}"
        PH_GATES["$a"]="${d:-pending pending pending pending}"
        PH_TITLE["$a"]="${e:-}"
        PH_TASK_TOTAL["$a"]=0
        PH_TASK_DONE["$a"]=0
        ;;
      TASK)
        PH_TASK_TOTAL["$a"]=$(( ${PH_TASK_TOTAL["$a"]:-0} + 1 ))
        [ "${c:-}" = "done" ] && PH_TASK_DONE["$a"]=$(( ${PH_TASK_DONE["$a"]:-0} + 1 ))
        ;;
    esac
  done < <(term_plain < "$RUN_STATE")

  if [ -f "$RECOVERY_STATE" ]; then
    while IFS=$'\t' read -r kind a b; do
      [ "$kind" = "META" ] || continue
      RECOVERY["$a"]="${b:-}"
    done < <(term_plain < "$RECOVERY_STATE")
  fi

  if [ -f "$SESSION_FILE" ]; then
    while IFS=$'\t' read -r a b; do
      [ -n "$a" ] || continue
      SESSION["$a"]="${b:-}"
    done < <(term_plain < "$SESSION_FILE")
  fi

  if [ -f "$HISTORY_FILE" ]; then
    local ts ev ph det plan logical attempt closing_ok=""
    while IFS=$'\t' read -r ts ev ph det plan logical attempt; do
      [ -n "${META[plan]:-}" ] && [ "$plan" = "${META[plan]}" ] &&
        [ -n "${META[logical_run]:-}" ] && [ "$logical" = "${META[logical_run]}" ] || continue
      case "$ev" in
        phase_done|phase_already_done)
          [ -n "$ph" ] && PH_HIST_DONE["$ph"]="$ev"
          ;;
        phase_commit)
          local ch cs cp cd cc
          IFS='|' read -r ch cs cp cd cc <<< "${det:-}"
          [ -n "$ph" ] || continue
          [ "${PH_STATUS[$ph]:-pending}" = done ] || continue
          [[ "$ch" =~ ^[0-9a-f]{7,40}$ ]] || continue
          PH_COMMIT_HASH["$ph"]="$ch"
          PH_COMMIT_SUBJ["$ph"]="$cs"
          PH_COMMIT_PROV["$ph"]="$cp"
          PH_COMMIT_DUR["$ph"]="$cd"
          PH_COMMIT_CYCLES["$ph"]="$cc"
          ;;
        provider_fallback)
          FALLBACK_EVENTS+=("Fase ${ph:-?}: ${det:-}")
          ;;
        gate2_instavel)
          PHASE_EVENTS+=("Fase ${ph:-?}: gate 2 instavel, passou so na repeticao")
          ;;
        fechamento_ok)
          closing_ok="${det:-}"
          ;;
        fechamento_reprovado)
          CLOSING_BAD_LOG="${det:-}"
          ;;
        supervisor_retry)
          RETRY_EVENTS+=("${det:-}")
          ;;
        # Tentativas que pararam antes do commit e esperas por cota, em segundos.
        phase_stopped|limit_wait)
          [ -n "$ph" ] && [[ "$det" =~ ^[0-9]+$ ]] || continue
          if [ "$ev" = limit_wait ]; then PH_WAIT_SECS["$ph"]=$((${PH_WAIT_SECS[$ph]:-0} + 10#$det))
          else PH_STOPPED_SECS["$ph"]=$((${PH_STOPPED_SECS[$ph]:-0} + 10#$det)); fi
          ;;
      esac
    done < <(term_plain < "$HISTORY_FILE")
    # Reprovacao vale pelo estado atual: uma retomada pode te-la superado.
    if [ "${META[fail_kind]:-}" = fechamento ]; then
      PHASE_EVENTS+=("Conferencia final REPROVOU: a suite completa sobre o codigo final nao confirmou a entrega")
      PHASE_EVENTS+=("Log da conferencia: ${CLOSING_BAD_LOG:-—}")
      if [ -f "$STATE_DIR/plano-de-correcao.md" ]; then
        PHASE_EVENTS+=("Plano de correcao: .loop-enginner/state/plano-de-correcao.md")
      else
        PHASE_EVENTS+=("Nao ha plano de correcao")
      fi
    elif [ "${META[status]:-}" = finished ] && [ -n "$closing_ok" ]; then
      PHASE_EVENTS+=("Conferencia final passou (log: $closing_ok)")
    fi
  fi
}

TOK_HAS_DATA=0
TOK_IN=0
TOK_OUT=0
TOK_CACHE_READ=0
TOK_CACHE_CREATE=0
TOK_TOTAL=0
TOK_COST="0"
TOK_MODELS=""
TOK_LOGS=0
TOK_COVERED=0

# Pasta dos logs do run logico; falha sem identidade verificavel.
rep_logs_path() {
  local logical="${META[logical_run]:-}" path
  [ "${META[schema_version]:-}" = 2 ] || return 1
  [[ "$logical" =~ ^[a-zA-Z0-9_-][a-zA-Z0-9._-]*$ ]] || return 1
  [ "${META[logs_root]:-}" = ".loop-enginner/logs/$logical" ] || return 1
  path="$(realpath -m "$REPO/${META[logs_root]}")"
  case "$path" in "$REPO/.loop-enginner/logs/"*) ;; *) return 1 ;; esac
  [ -d "$path" ] || return 1
  printf '%s' "$path"
}

# Ciclos e execucoes de cada fase, contados pelos logs de todas as execucoes do
# run logico: o phase_commit so conhece os ciclos da ultima.
rep_load_attempts() {
  local path f num dir c
  local -A seen=()
  if path="$(rep_logs_path)"; then
    while IFS= read -r -d '' f; do
      [[ "${f##*/}" =~ ^phase-([0-9]+)\.cycle-[0-9]+\.log$ ]] || continue
      num=$((10#${BASH_REMATCH[1]})); dir="${f%/*}"
      PH_LOG_CYCLES["$num"]=$((${PH_LOG_CYCLES[$num]:-0} + 1))
      [ -z "${seen["$num $dir"]:-}" ] || continue
      seen["$num $dir"]=1
      PH_LOG_RUNS["$num"]=$((${PH_LOG_RUNS[$num]:-0} + 1))
    done < <(find "$path" -mindepth 2 -maxdepth 2 -type f -name 'phase-*.cycle-*.log' -print0)
  fi
  for num in "${PHASE_NUMS[@]}"; do
    c="$(rep_phase_cycles "$num")"
    if [[ "$c" =~ ^[0-9]+$ ]] && [ "$c" -gt 1 ]; then
      if [ "${PH_LOG_RUNS[$num]:-1}" -gt 1 ]; then
        PHASE_EVENTS+=("Fase $num: $c ciclos em ${PH_LOG_RUNS[$num]} execucoes")
      else
        PHASE_EVENTS+=("Fase $num: $c ciclos")
      fi
    fi
    [ -z "${PH_WAIT_SECS[$num]:-}" ] ||
      PHASE_EVENTS+=("Fase $num: espera por cota de $(fmt_duration "${PH_WAIT_SECS[$num]}")")
  done
}

# Tempo por etapa (lib/run-times.sh). Run sem diario fica sem esta parte.
STEP_ROWS="" STEP_TOTAL=""
rep_load_steps() {
  local path linhas
  path="$(rep_logs_path)" || return 0
  linhas="$(run_times "$path/diario.tsv")"
  STEP_ROWS="$(grep '^FASE' <<< "$linhas" || true)"
  STEP_TOTAL="$(grep '^TOTAL' <<< "$linhas" || true)"
}

rep_steps_markdown() {
  [ -n "$STEP_TOTAL" ] || return 0
  local _ num impl corr teste rete verif espera outros relogio abertas v
  printf '### Tempo por etapa\n\n'
  printf '| Fase | Implementacao | Correcao | Testes | Testes repetidos | Verificador | Espera por cota |\n|---|---|---|---|---|---|---|\n'
  while IFS=$'\t' read -r _ num impl corr teste rete verif espera; do
    [ -n "$num" ] || continue
    printf '| F%s' "$num"
    for v in "$impl" "$corr" "$teste" "$rete" "$verif" "$espera"; do printf ' | %s' "$(fmt_duration "$v")"; done
    printf ' |\n'
  done <<< "$STEP_ROWS"
  IFS=$'\t' read -r _ _ impl corr teste rete verif espera outros relogio _ abertas _ <<< "$STEP_TOTAL"
  printf '| **Total**'
  for v in "$impl" "$corr" "$teste" "$rete" "$verif" "$espera"; do
    printf ' | %s (%s%%)' "$(fmt_duration "$v")" "$(run_pct "$v" "$relogio")"
  done
  printf ' |\n\n- Soma das execucoes, sem as pausas entre elas: %s; fora das etapas acima: %s.\n' "$(fmt_duration "$relogio")" "$(fmt_duration "$outros")"
  printf -- '- Retrabalho (correcao e testes repetidos): %s (%s%%).\n' "$(fmt_duration $((corr + rete)))" "$(run_pct $((corr + rete)) "$relogio")"
  [ "$abertas" -eq 0 ] || printf -- '- %s etapa(s) sem fim registrado: o tempo delas esta incompleto.\n' "$abertas"
  printf '\n'
}

rep_steps_terminal() { # <largura>
  [ -n "$STEP_TOTAL" ] || return 0
  local _ impl corr teste rete verif espera relogio abertas cor="$C_WHITE"
  IFS=$'\t' read -r _ _ impl corr teste rete verif espera _ relogio _ abertas _ <<< "$STEP_TOTAL"
  rep_box_kv "$1" "Etapas:" "implementacao $(fmt_duration "$impl") · testes $(fmt_duration "$teste") · verificador $(fmt_duration "$verif")" "$C_WHITE"
  [ $((corr + rete)) -eq 0 ] || cor="$C_WARNING"
  rep_box_kv "$1" "Retrabalho:" "$(run_pct $((corr + rete)) "$relogio")% · correcao $(fmt_duration "$corr") · testes repetidos $(fmt_duration "$rete")" "$cor"
  [ "$espera" -eq 0 ] || rep_box_kv "$1" "Espera:" "$(fmt_duration "$espera") por cota" "$C_WARNING"
  [ "$abertas" -eq 0 ] || rep_box_kv "$1" "Incompleto:" "$abertas etapa(s) sem fim registrado" "$C_WARNING"
}

# Declaracoes LOOP-UNVERIFIED de cada ciclo, sem repetir. So da mensagem final:
# o resto do log traz codigo, prompt e arquivos lidos pela sessao.
rep_load_unverified() {
  local path f num text line
  local -A seen=()
  path="$(rep_logs_path)" || return 0
  while IFS= read -r -d '' f; do
    [[ "${f##*/}" =~ ^phase-([0-9]+)\.cycle-[0-9]+\.log$ ]] || continue
    num=$((10#${BASH_REMATCH[1]}))
    text="$(stream_result texto < "$f")"
    [ -n "$text" ] || text="$(tail -n 40 "$f")"
    while IFS= read -r line; do
      line="${line#LOOP-UNVERIFIED}"
      line="${line#"${line%%[![:space:]:]*}"}"
      line="${line:0:300}"
      if [ -z "$line" ] || [ "${line:0:1}" = '<' ] || [ -n "${seen["$num $line"]:-}" ]; then continue; fi
      seen["$num $line"]=1
      UNVERIFIED+=("Fase $num: $line")
    done < <(term_plain <<< "$text" | grep -E '^LOOP-UNVERIFIED[[:space:]:]' || true)
  done < <(find "$path" -mindepth 2 -maxdepth 2 -type f -name 'phase-*.cycle-*.log' -print0 | sort -z)
}

rep_phase_cycles() {
  local num="$1" c
  c="${PH_COMMIT_CYCLES[$num]:-${PH_ATTEMPT[$num]:-0}}"
  if [[ "$c" =~ ^[0-9]+$ ]] && [ "${PH_LOG_CYCLES[$num]:-0}" -gt "$c" ]; then c="${PH_LOG_CYCLES[$num]}"; fi
  printf '%s' "$c"
}

# Duracao somada das tentativas; a espera por cota esta dentro dela. Sem o
# registro das anteriores (run antigo ou processo morto), diz que e parcial.
rep_phase_duration() {
  local num="$1" d
  d="${PH_COMMIT_DUR[$num]:-}"
  if [[ "$d" =~ ^[0-9]+$ ]] || { [ -z "$d" ] && [ -n "${PH_STOPPED_SECS[$num]:-}" ]; }; then
    d="$(fmt_duration $((10#${d:-0} + ${PH_STOPPED_SECS[$num]:-0})))"
  fi
  if [ -n "$d" ] && [ "${PH_LOG_RUNS[$num]:-1}" -gt 1 ] && [ -z "${PH_STOPPED_SECS[$num]:-}" ]; then
    d+=" (so a ultima execucao)"
  fi
  [ -z "${PH_WAIT_SECS[$num]:-}" ] || d="${d:-—} (espera por cota: $(fmt_duration "${PH_WAIT_SECS[$num]}"))"
  printf '%s' "${d:-—}"
}

# Houve algo a contar na trilha de recuperacao?
rep_has_trail() {
  [ "${#RETRY_EVENTS[@]}" -gt 0 ] || [ "${#PHASE_EVENTS[@]}" -gt 0 ] || [ "${#FALLBACK_EVENTS[@]}" -gt 0 ] ||
    [ "${META[status]:-unknown}" != finished ] || [ -n "${SESSION[last_diff_file]:-}" ]
}

rep_parse_tokens() {
  local f path
  local -a logs=()
  path="$(rep_logs_path)" || return 0
  # Cada log e lido pelo formato do provider que o escreveu, decidido pelo
  # inicio do arquivo, que o provider escreve antes de qualquer saida do
  # modelo: um objeto JSON nas 10 primeiras linhas faz "j" (stream JSON: so
  # linhas que sao objetos JSON contam); o resto faz "t" (transcript em
  # texto: so o ultimo rodape "tokens used" conta, com ou sem o prefixo
  # "[<provider>] " que o adapter poe no verify). Codigo, fixtures e logs
  # antigos impressos pelo engine nao entram na contagem.
  # O modelo do formato "t" e o que a CLI anuncia no comeco do log (log_model);
  # no "j", e o do evento de resultado. "-" = log sem anuncio.
  local modos="" modelos="" modelo
  while IFS= read -r -d '' f; do
    [ -s "$f" ] || continue
    case "$f" in *.test-*.log) continue ;; esac
    logs+=("$f")
    TOK_LOGS=$((TOK_LOGS+1))
    if awk 'NR > 10 { exit } /^\{"/ { j = 1; exit } END { exit !j }' "$f"; then
      modos+="j "; modelos+="- "
    else
      modelo="$(log_model "$f")"
      modos+="t "; modelos+="${modelo:--} "
    fi
  done < <(find "$path" -mindepth 2 -maxdepth 2 -type f \( -name 'phase-*.log' -o -name 'fechamento.plano*.log' \) -print0)
  [ "${#logs[@]}" -gt 0 ] || return 0

  local parsed
  parsed="$(awk -v modos="$modos" -v modelos="$modelos" '
    BEGIN { split(modos, modo_de, " "); split(modelos, modelo_de, " ") }
    function clean_num(s) {
      gsub(/,/, "", s)
      return s + 0
    }
    function add_model(m) {
      if (m != "" && !(m in seen_m)) {
        seen_m[m] = 1
        models = (models == "" ? m : models ", " m)
      }
    }
    function extract_int(line, key,    tmp) {
      if (match(line, "\"" key "\"[[:space:]]*:[[:space:]]*[0-9]+")) {
        tmp = substr(line, RSTART, RLENGTH)
        sub(/^[^:]*:[[:space:]]*/, "", tmp)
        return tmp + 0
      }
      return -1
    }
    function extract_float(line, key,    tmp) {
      if (match(line, "\"" key "\"[[:space:]]*:[[:space:]]*[0-9]+(\\.[0-9]+)?")) {
        tmp = substr(line, RSTART, RLENGTH)
        sub(/^[^:]*:[[:space:]]*/, "", tmp)
        return tmp + 0.0
      }
      return -1
    }
    # Fecha o arquivo anterior: no formato "t", soma o ultimo rodape.
    function fim_arquivo() {
      if (narq == 0) return
      if (modo == "t" && rodape >= 0) { tot_tok += rodape; has_data = 1; com_dados = 1 }
      if (com_dados) cobertos++
    }
    FNR == 1 {
      fim_arquivo()
      narq++; modo = modo_de[narq]
      begin_in=in_tok; begin_out=out_tok; begin_cr=cr_tok; begin_cc=cc_tok
      begin_total=tot_tok; begin_cost=cost; begin_has=has_data
      result_seen=0; expect_codex_val=0; rodape=-1; com_dados=0
      rodape_pfx=""; espera=0
      if (modelo_de[narq] != "-") add_model(modelo_de[narq])
    }
    modo == "t" {
      linha = $0
      pfx = ""
      if (match(linha, /^\[[a-z0-9_-]+\] /)) {
        pfx = substr(linha, 1, RLENGTH)
        linha = substr(linha, RLENGTH + 1)
      }
      # O numero do rodape e a proxima linha com o MESMO prefixo: no verify,
      # o stdout sem prefixo pode sair intercalado ("[codex] tokens used",
      # "TASK 3: DONE", "[codex] 31,395"; run 1 do spadaer, 2026-12-09).
      if (expect_codex_val) {
        if (pfx != rodape_pfx && ++espera <= 20) next
        expect_codex_val = 0
        if (pfx == rodape_pfx && linha ~ /^[[:space:]]*[0-9][0-9,]*[[:space:]]*$/) { rodape = clean_num(linha); next }
      }
      if (linha ~ /^tokens used[[:space:]]*$/) { expect_codex_val = 1; rodape_pfx = pfx; espera = 0 }
      else if (linha ~ /^tokens used[[:space:]:]+[0-9][0-9,]*[[:space:]]*$/) {
        sub(/^tokens used[[:space:]:]+/, "", linha)
        rodape = clean_num(linha)
      }
      next
    }
    $0 !~ /^[{]"/ { next }
    {
      if ($0 ~ /"type"[[:space:]]*:[[:space:]]*"result"/) {
        in_tok=begin_in; out_tok=begin_out; cr_tok=begin_cr; cc_tok=begin_cc
        tot_tok=begin_total; cost=begin_cost; has_data=begin_has; result_seen=1
        vi = extract_int($0, "input_tokens")
        if (vi >= 0) { in_tok += vi; has_data = 1 }
        vo = extract_int($0, "output_tokens")
        if (vo >= 0) { out_tok += vo; has_data = 1 }
        vt = extract_int($0, "total_tokens")
        if (vt >= 0) tot_tok += vt
        else {if (vi >= 0) tot_tok += vi; if (vo >= 0) tot_tok += vo}
        v = extract_int($0, "cache_read_input_tokens")
        if (v >= 0) { cr_tok += v; has_data = 1 }
        v = extract_int($0, "cache_creation_input_tokens")
        if (v >= 0) { cc_tok += v; has_data = 1 }
        c = extract_float($0, "total_cost_usd")
        if (c >= 0) { cost += c; has_data = 1 }
        if (has_data) com_dados = 1
        if (match($0, /"modelUsage"[[:space:]]*:[[:space:]]*[{][[:space:]]*"[^"]+"/)) {
          m = substr($0, RSTART, RLENGTH)
          sub(/^"modelUsage"[[:space:]]*:[[:space:]]*[{][[:space:]]*"/, "", m)
          sub(/"$/, "", m)
          add_model(m)
        } else if (match($0, /"model"[[:space:]]*:[[:space:]]*"[^"]+"/)) {
          m = substr($0, RSTART, RLENGTH)
          sub(/^"model"[[:space:]]*:[[:space:]]*"/, "", m)
          sub(/"$/, "", m)
          add_model(m)
        }
        next
      }

      if (result_seen) next

      vi = extract_int($0, "input_tokens")
      vo = extract_int($0, "output_tokens")
      vt = extract_int($0, "total_tokens")
      if (vi >= 0 || vo >= 0 || vt >= 0) {
        if (vi >= 0) in_tok += vi
        if (vo >= 0) out_tok += vo
        if (vt >= 0) tot_tok += vt
        else {if (vi >= 0) tot_tok += vi; if (vo >= 0) tot_tok += vo}
        has_data = 1
        com_dados = 1
        next
      }
    }
    END {
      fim_arquivo()
      if (tot_tok == 0 && (in_tok + out_tok) > 0) {
        tot_tok = in_tok + out_tok
      }
      printf "%d\t%d\t%d\t%d\t%d\t%d\t%.4f\t%d\t%s\n", has_data, in_tok, out_tok, cr_tok, cc_tok, tot_tok, cost, cobertos, models
    }
  ' "${logs[@]}" 2>/dev/null || true)"

  if [ -n "$parsed" ]; then
    IFS=$'\t' read -r TOK_HAS_DATA TOK_IN TOK_OUT TOK_CACHE_READ TOK_CACHE_CREATE TOK_TOTAL TOK_COST TOK_COVERED TOK_MODELS <<< "$parsed"
    TOK_MODELS="$(printf '%s' "$TOK_MODELS" | term_plain)"
  fi
}

rep_format_tokens() {
  local eff="${META[provider]:-${META[engine]:-engine}}"
  if [ "$TOK_HAS_DATA" -eq 1 ]; then
    local parts="total=${TOK_TOTAL}"
    [ $((TOK_IN + TOK_OUT)) -gt 0 ] && parts="in=${TOK_IN} · out=${TOK_OUT} · ${parts}"
    [ "$TOK_CACHE_READ" -gt 0 ] && parts+=" · cache_read=${TOK_CACHE_READ}"
    if [ "$TOK_COST" != "0.0000" ] && [ "$TOK_COST" != "0" ]; then
      parts+=" · custo=\$${TOK_COST}"
    fi
    if [ "$TOK_COVERED" -lt "$TOK_LOGS" ]; then
      parts+=" · parcial ($TOK_COVERED/$TOK_LOGS logs com contagem)"
    fi
    printf '%s' "$parts"
  elif [ "${META[schema_version]:-}" != 2 ]; then
    printf 'n/d (estado legado sem identidade verificavel dos logs)'
  else
    printf 'n/d (modo text — %s nao reporta contagem)' "$eff"
  fi
}

rep_gate_marks() {
  local spec="${1:-pending pending pending pending}" st out="" i=0
  # shellcheck disable=SC2206
  local -a g=( $spec )
  for i in 0 1 2 3; do
    st="${g[$i]:-pending}"
    [ "$i" -gt 0 ] && out+=" "
    case "$st" in
      pass) out+="G${i}✓" ;;
      fail) out+="G${i}✗" ;;
      skip) out+="G${i}–" ;;
      run)  out+="G${i}▶" ;;
      *)    out+="G${i}·" ;;
    esac
  done
  printf '%s' "$out"
}

rep_phase_diffstat() {
  local hash="$1"
  if [ "${META[isolate]:-}" = bwrap ] || [ -e "$STATE_DIR/isolate.alert" ] || [ -L "$STATE_DIR/isolate.alert" ]; then
    printf '—'; return 0
  fi
  [ -n "$hash" ] || { printf '—'; return 0; }
  local stat
  stat="$(git -C "$REPO" show --shortstat --format='' "$hash" 2>/dev/null | sed 's/^[[:space:]]*//' | tr '\n' ' ' | sed 's/[[:space:]]*$//' || true)"
  [ -n "$stat" ] && printf '%s' "$stat" || printf 'sem mudancas'
}

rep_branch() {
  if [ -n "${META[branch]:-}" ]; then
    printf '%s' "${META[branch]}"
  elif [ "${META[isolate]:-}" = bwrap ] || [ -e "$STATE_DIR/isolate.alert" ] || [ -L "$STATE_DIR/isolate.alert" ]; then
    printf '—'
  else
    git -C "$REPO" branch --show-current 2>/dev/null || printf 'detached'
  fi
}

rep_write_markdown() {
  local total_ph="$1" done_ph="$2" skip_ph="$3" fail_ph="$4" total_tk="$5" done_tk="$6"
  local started="${META[started]:-0}" ended="${META[ended]:-$(date +%s)}"
  local dur="0"
  if [[ "$started" =~ ^[0-9]+$ ]] && [[ "$ended" =~ ^[0-9]+$ ]] && [ "$ended" -ge "$started" ]; then
    dur="$((ended - started))"
  fi

  local st="${META[status]:-unknown}"
  local sup_st="${RECOVERY[supervisor_state]:-desativado}"
  local retries="${RECOVERY[retries_used]:-0}/${RECOVERY[retries_limit]:-${LOOP_ENGINNER_MAX_RECOVERIES:-3}}"
  local eff_prov="${META[provider]:-${META[engine]:-—}}"
  local model_disp="${META[model]:-—}"
  local tok_str
  tok_str="$(rep_format_tokens)"

  mkdir -p "$STATE_DIR"
  local tmp="$REPORT_MD.$$"
  {
    printf '# Relatorio Pos-Execucao — Loop Enginner\n\n'
    printf -- '- **Projeto:** %s\n' "$(rep_md "${META[project]:-$(basename "$REPO")}")"
    printf -- '- **Branch:** %s\n' "$(rep_md "$(rep_branch)")"
    printf -- '- **Run ID:** `%s`\n' "${META[run]:-?}"
    printf -- '- **Status Final:** `%s` (supervisor: `%s`)\n' "$st" "$sup_st"
    printf -- '- **Documento de Fases:** %s\n\n' "$(rep_md "${META[input]:-?}")"

    printf '## Metricas de Tempo e Execucao\n\n'
    printf '| Metrica | Valor |\n|---|---|\n'
    printf '| Inicio | %s |\n' "$(rep_fmt_epoch "$started")"
    printf '| Fim | %s |\n' "$(rep_fmt_epoch "$ended")"
    printf '| Duracao total | %s |\n' "$(fmt_duration "$dur")"
    printf '| Fases | %s/%s concluidas (%s falharam, %s puladas) |\n' "$done_ph" "$total_ph" "$fail_ph" "$skip_ph"
    printf '| Tasks | %s/%s |\n' "$done_tk" "$total_tk"
    printf '| Retomadas do supervisor | %s |\n\n' "$(rep_md "$retries")"
    rep_steps_markdown

    printf '## Modelo, Provider e Tokens\n\n'
    printf '| Campo | Valor |\n|---|---|\n'
    printf '| Engine primaria | %s |\n' "$(rep_md "${META[engine]:-—}")"
    printf '| Provider efetivo | %s |\n' "$(rep_md "$eff_prov")"
    printf '| Cadeia de fallback | %s |\n' "$(rep_md "${META[fallback_chain]:-—}")"
    printf '| Modelo configurado | `%s` |\n' "$(rep_md "$model_disp")"
    printf '| Modelos observados nos logs | `%s` |\n' "$(rep_md "${TOK_MODELS:-n/d}")"
    printf '| Esforco / Profile | %s / %s |\n' "$(rep_md "${META[reasoning_effort]:-—}")" "$(rep_md "${META[profile]:-—}")"
    printf '| Tokens observados | %s |\n\n' "$tok_str"

    if [ "${#FALLBACK_EVENTS[@]}" -gt 0 ]; then
      printf '### Transicoes de Fallback\n\n'
      local fb
      for fb in "${FALLBACK_EVENTS[@]}"; do printf -- '- %s\n' "$(rep_md "$fb")"; done
      printf '\n'
    fi

    printf '## Entregas por Fase\n\n'
    printf '| Fase | Titulo | Status | Commit | Diff | Duracao | Ciclos | Provider | Gates |\n'
    printf '|---|---|---|---|---|---|---|---|---|\n'
    local num pst eff_st ch cs diff_s pdur pcyc pprov pgates
    for num in "${PHASE_NUMS[@]}"; do
      pst="${PH_STATUS[$num]}"
      eff_st="$pst"
      ch="${PH_COMMIT_HASH[$num]:-—}"
      cs="${PH_COMMIT_SUBJ[$num]:-—}"
      diff_s="$(rep_phase_diffstat "${PH_COMMIT_HASH[$num]:-}")"
      pdur="$(rep_phase_duration "$num")"
      pcyc="$(rep_phase_cycles "$num")"
      pprov="${PH_COMMIT_PROV[$num]:-$eff_prov}"
      pgates="$(rep_gate_marks "${PH_GATES[$num]:-}")"
      printf '| F%s | %s | %s | `%s` %s | %s | %s | %s | `%s` | `%s` |\n' \
        "$num" "$(rep_md "${PH_TITLE[$num]}")" "$eff_st" "$ch" "$(rep_md "${cs# }")" "$diff_s" "$pdur" "$pcyc" "$(rep_md "$pprov")" "$pgates"
    done
    printf '\n'

    printf '## Trilha de Recuperacao e Debug Sistematico\n\n'
    if rep_has_trail; then
      printf -- '- **Ultima acao do supervisor:** %s\n' "${RECOVERY[last_action]:-nenhuma}"
      [ -n "${META[last_error]:-}" ] && printf -- '- **Ultimo erro:** `%s`\n' "${META[last_error]}"
      [ -n "${SESSION[last_gate]:-}" ] && printf -- '- **Ultimo gate reprovado:** `%s`\n' "${SESSION[last_gate]}"
      local rv
      for rv in "${PHASE_EVENTS[@]}" "${RETRY_EVENTS[@]}"; do
        printf -- '- %s\n' "$rv"
      done
      if [ -d "$RECOVERY_DIR" ]; then
        local rf
        for rf in "$RECOVERY_DIR"/*.patch "$RECOVERY_DIR"/*-lessons.md; do
          [ -e "$rf" ] || continue
          printf -- '- Evidencia local: `%s`\n' "${rf#"$REPO"/}"
        done
      fi
    else
      printf -- '- Nenhuma falha ou retomada necessaria nesta execucao.\n'
    fi
    if [ "${#UNVERIFIED[@]}" -gt 0 ]; then
      printf '\n## Nao verificado pelo implementador\n\n'
      local uv
      for uv in "${UNVERIFIED[@]}"; do printf -- '- %s\n' "$(rep_md "$uv")"; done
    fi
    if [ -n "$pending_lessons" ]; then
      printf '\n## Licoes aprendidas (curadoria pendente)\n\n%s\n\n' "$pending_lessons"
      lessons_decision
    fi
  } > "$tmp"
  mv -f "$tmp" "$REPORT_MD"
}



rep_box_open() {
  local line
  term_box_top_v line $(($1 - 2)) "$2" "$C_BORDER" "$C_PRIMARY$C_BOLD" "$C_RESET$C_BORDER" "$C_RESET"
  printf '%s\n' "$line"
}

rep_box_close() {
  local line
  term_box_bottom_v line $(($1 - 2)) "$C_BORDER" "$C_RESET"
  printf '%s\n' "$line"
}

rep_box_line() {
  local w="$1" text="$2" color="${3:-$C_WHITE}" fit
  local bw=$((w - 4))
  pad_v fit "$text" "$bw"
  printf '%s│%s %s%s%s %s│%s\n' "$C_BORDER" "$C_RESET" "$color" "$fit" "$C_RESET" "$C_BORDER" "$C_RESET"
}

rep_box_kv() {
  local w="$1" key="$2" val="$3" val_color="${4:-$C_WHITE}"
  local bw=$((w - 4))
  local rem=$(( bw - ${#key} - 1 ))
  local fit
  if [ "$rem" -lt 4 ]; then
    rep_box_line "$w" "$key $val" "$val_color"
    return 0
  fi
  pad_v fit "$val" "$rem"
  printf '%s│%s %s%s%s %s%s%s %s│%s\n' \
    "$C_BORDER" "$C_RESET" "$C_PRIMARY" "$key" "$C_RESET" "$val_color" "$fit" "$C_RESET" "$C_BORDER" "$C_RESET"
}

rep_render_terminal() {
  local total_ph="$1" done_ph="$2" skip_ph="$3" fail_ph="$4" total_tk="$5" done_tk="$6"
  local cols="${LOOP_ENGINNER_WATCH_COLS:-${COLUMNS:-}}"
  if ! [[ "$cols" =~ ^[0-9]+$ ]]; then
    cols="$(tput cols 2>/dev/null || printf '92')"
  fi
  local w="$cols"
  [ "$w" -lt 76 ] && w=76
  [ "$w" -gt 100 ] && w=100

  local started="${META[started]:-0}" ended="${META[ended]:-$(date +%s)}" dur=0
  if [[ "$started" =~ ^[0-9]+$ ]] && [[ "$ended" =~ ^[0-9]+$ ]] && [ "$ended" -ge "$started" ]; then
    dur="$((ended - started))"
  fi

  local st="${META[status]:-unknown}"
  local badge="· $st" st_color="$C_MUTED"
  case "$st" in
    finished) badge="✓ CONCLUIDO"; st_color="$C_SUCCESS" ;;
    paused)   badge="⏸ PAUSADO"; st_color="$C_WARNING" ;;
    failed)   badge="✗ FALHOU"; st_color="$C_DANGER" ;;
  esac

  local sup_st="${RECOVERY[supervisor_state]:-desativado}"
  local retries="${RECOVERY[retries_used]:-0}/${RECOVERY[retries_limit]:-${LOOP_ENGINNER_MAX_RECOVERIES:-3}}"
  local branch
  branch="$(rep_branch)"
  local eff_prov="${META[provider]:-${META[engine]:-—}}"
  local model_disp="${META[model]:-—}"

  echo ""
  rep_box_open "$w" "RELATORIO POS-EXECUCAO · LOOP ENGINNER"
  rep_box_kv "$w" "Status:" "$badge (supervisor: $sup_st)" "$st_color"
  rep_box_kv "$w" "Projeto:" "${META[project]:-$(basename "$REPO")} · branch: $branch · run: ${META[run]:-?}" "$C_WHITE"
  rep_box_kv "$w" "Plano:" "${META[input]:-?}" "$C_MUTED"
  rep_box_close "$w"

  rep_box_open "$w" "TEMPO & EXECUCAO"
  rep_box_kv "$w" "Janela:" "$(rep_fmt_epoch "$started") -> $(rep_fmt_epoch "$ended") (total: $(fmt_duration "$dur"))" "$C_WHITE"
  rep_steps_terminal "$w"
  rep_box_kv "$w" "Fases/Tasks:" "$done_ph/$total_ph fases ($fail_ph falharam, $skip_ph puladas) · $done_tk/$total_tk tasks" "$C_WHITE"
  rep_box_kv "$w" "Retomadas:" "$retries (ultima acao: ${RECOVERY[last_action]:-nenhuma})" "$C_CYAN"
  rep_box_close "$w"

  rep_box_open "$w" "MODELO, PROVIDER & TOKENS"
  rep_box_kv "$w" "Engine/Prov:" "${META[engine]:-—} -> efetivo: $eff_prov (cadeia: ${META[fallback_chain]:-—})" "$C_WHITE"
  rep_box_kv "$w" "Configurado:" "$model_disp · esforco: ${META[reasoning_effort]:-—} · perfil: ${META[profile]:-—}" "$C_WHITE"
  rep_box_kv "$w" "Observado:" "${TOK_MODELS:-n/d nos logs}" "$C_MUTED"
  rep_box_kv "$w" "Tokens:" "$(rep_format_tokens)" "$C_WARNING"
  if [ "${#FALLBACK_EVENTS[@]}" -gt 0 ]; then
    local fb
    for fb in "${FALLBACK_EVENTS[@]}"; do
      rep_box_kv "$w" "Fallback:" "$fb" "$C_WARNING"
    done
  fi
  rep_box_close "$w"

  rep_box_open "$w" "ENTREGAS POR FASE"
  local num pst eff_st sym lc ch cs diff_s pdur pcyc pprov pgates
  for num in "${PHASE_NUMS[@]}"; do
    pst="${PH_STATUS[$num]}"
    eff_st="$pst"
    sym="·"; lc="$C_MUTED"
    case "$eff_st" in
      done|"done (*)") sym="✓"; lc="$C_SUCCESS" ;;
      failed)          sym="✗"; lc="$C_DANGER" ;;
      incomplete)      sym="!"; lc="$C_WARNING" ;;
      skipped)         sym="–"; lc="$C_MUTED" ;;
    esac
    rep_box_line "$w" "$sym Phase $num: ${PH_TITLE[$num]} [$eff_st]" "$lc"
    ch="${PH_COMMIT_HASH[$num]:-—}"
    cs="${PH_COMMIT_SUBJ[$num]:-}"
    diff_s="$(rep_phase_diffstat "${PH_COMMIT_HASH[$num]:-}")"
    pdur="$(rep_phase_duration "$num")"
    pcyc="$(rep_phase_cycles "$num")"
    pprov="${PH_COMMIT_PROV[$num]:-$eff_prov}"
    pgates="$(rep_gate_marks "${PH_GATES[$num]:-}")"
    if [ -n "$cs" ]; then
      rep_box_line "$w" "  Commit $ch · $diff_s" "$C_MUTED"
    fi
    rep_box_line "$w" "  Duracao: $pdur · Ciclos: $pcyc · Prov: $pprov · $pgates" "$C_MUTED"
  done
  rep_box_close "$w"

  if rep_has_trail; then
    rep_box_open "$w" "RECUPERACAO & DEBUG SISTEMATICO"
    [ -n "${META[last_error]:-}" ] && rep_box_kv "$w" "Ultimo erro:" "${META[last_error]}" "$C_DANGER"
    [ -n "${SESSION[last_gate]:-}" ] && rep_box_kv "$w" "Ultimo gate:" "${SESSION[last_gate]}" "$C_WARNING"
    local rv
    for rv in "${PHASE_EVENTS[@]}" "${RETRY_EVENTS[@]}"; do
      rep_box_line "$w" "  $rv" "$C_WHITE"
    done
    if [ -d "$RECOVERY_DIR" ]; then
      local rf
      for rf in "$RECOVERY_DIR"/*.patch "$RECOVERY_DIR"/*-lessons.md; do
        [ -e "$rf" ] || continue
        rep_box_line "$w" "  Evidencia: ${rf#"$REPO"/}" "$C_MUTED"
      done
    fi
    [ "$st" = "paused" ] && rep_box_kv "$w" "Proximo passo:" "loop-enginner resume" "$C_SUCCESS"
    rep_box_close "$w"
  fi

  if [ "${#UNVERIFIED[@]}" -gt 0 ]; then
    rep_box_open "$w" "NAO VERIFICADO PELO IMPLEMENTADOR"
    local uv
    for uv in "${UNVERIFIED[@]}"; do rep_box_line "$w" "  $uv" "$C_WARNING"; done
    rep_box_close "$w"
  fi

  if [ -n "$pending_lessons" ]; then
    printf '\nLicoes aprendidas (curadoria pendente)\n\n%s\n\n' "$pending_lessons"
    lessons_decision
    printf '\n'
  fi

  # Fora das caixas: o caminho nao pode sair cortado.
  if [ "${META[fail_kind]:-}" = fechamento ]; then
    printf '\nConferencia final reprovou. Log: %s\n' "${CLOSING_BAD_LOG:-—}"
    [ ! -f "$STATE_DIR/plano-de-correcao.md" ] || printf 'Plano de correcao: .loop-enginner/state/plano-de-correcao.md\n'
  fi

  printf '%sRelatorio completo salvo em:%s .loop-enginner/state/report.md\n\n' "$C_CYAN" "$C_RESET"
}

main() {
  rep_load_state
  rep_load_attempts
  rep_load_steps
  rep_load_unverified
  rep_parse_tokens
  local pending_lessons
  pending_lessons="$(LESSONS_DIR="$REPO/.loop-enginner" lessons_pending)" || return 1

  local total_ph=0 done_ph=0 skip_ph=0 fail_ph=0 total_tk=0 done_tk=0 num pst
  for num in "${PHASE_NUMS[@]}"; do
    total_ph=$((total_ph + 1))
    pst="${PH_STATUS[$num]}"
    case "$pst" in
      done) done_ph=$((done_ph + 1)) ;;
      skipped) skip_ph=$((skip_ph + 1)) ;;
      failed|incomplete) fail_ph=$((fail_ph + 1)) ;;
    esac
    total_tk=$((total_tk + ${PH_TASK_TOTAL[$num]:-0}))
    if [ "$pst" = "done" ]; then
      done_tk=$((done_tk + ${PH_TASK_TOTAL[$num]:-0}))
    else
      done_tk=$((done_tk + ${PH_TASK_DONE[$num]:-0}))
    fi
  done

  rep_write_markdown "$total_ph" "$done_ph" "$skip_ph" "$fail_ph" "$total_tk" "$done_tk"

  if $SAVE_ONLY; then
    return 0
  fi
  if $OUTPUT_MD; then
    cat "$REPORT_MD"
    return 0
  fi
  rep_render_terminal "$total_ph" "$done_ph" "$skip_ph" "$fail_ph" "$total_tk" "$done_tk"
}

main
