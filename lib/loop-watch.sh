#!/usr/bin/env bash
#
# loop-watch.sh — painel do Loop Enginner (fork MIT; ver NOTICE)
#
# Painel de acompanhamento do loop.sh em tempo real.
#
# Le o estado publicado pelo loop-enginner em .loop-enginner/state/ e redesenha o painel.
# Leitor de acompanhamento; a tecla p escreve/remove o pedido de pausa. Pode rodar num
# segundo terminal enquanto o loop-enginner trabalha, ou ser embutido pelo proprio
# loop-enginner via `loop.sh --dashboard`.
#
# Uso:
#   ./loop-watch.sh [opcoes] [caminho-do-repo]
#
# Opcoes:
#   --once              desenha um frame e sai (util em script/teste)
#   --interval N        segundos entre frames (default: 1); com o run terminado
#                       (finished, failed ou paused) o painel so redesenha quando
#                       muda o estado, chega uma tecla ou a janela muda de tamanho
#   --embedded          modo chamado pelo loop-enginner: nao troca a tela alternativa
#                       (quem chamou ja trocou) e sai quando o run termina
#   --no-color          desliga ANSI
#   --color             forca ANSI mesmo sem terminal (teste)
#
# Layout: o topo (identificacao, barras, trabalho atual) e fixo; a tabela de
# fases e tasks rola dentro de uma janela que cabe na altura do terminal. Sem
# isso, num plano com dezenas de tasks o cabecalho subia para fora da tela
# alternativa — onde o scroll do terminal nao alcanca.
#
# Teclas (quando ha /dev/tty, inclusive rodando embutido no loop-enginner):
#   ↑/↓ ou k/j     rola uma linha        PgUp/PgDn ou b/espaco  rola uma pagina
#   Home/g         primeira linha        End/G                  ultima linha
#   f              volta a seguir a fase corrente (modo automatico)
#   q              sai do painel (nao interrompe o loop-enginner)
#
# Variaveis de ambiente:
#   LOOP_ENGINNER_WATCH_COLS   fixa a largura (teste, pipe, terminal que nao reporta)
#   LOOP_ENGINNER_WATCH_LINES  fixa a altura; com --once tambem liga a janela rolante
#
# Contrato de estado (escrito pelo loop-enginner, TSV, um escritor por arquivo):
#
#   .loop-enginner/state/run.tsv      escritor: processo principal do loop-enginner
#     META<TAB>chave<TAB>valor
#     PHASE<TAB>num<TAB>status<TAB>tentativa<TAB>"g0 g1 g2 g3"<TAB>titulo
#     TASK<TAB>fase<TAB>indice<TAB>status<TAB>titulo
#
#   .loop-enginner/state/live.tsv     escritor: watcher do stream da sessao corrente
#     PHASE<TAB>num
#     ACTIVITY<TAB>texto
#     LIVE<TAB>indice<TAB>status
#
# Dois arquivos com um escritor cada evitam corrida entre o loop principal e o
# watcher do stream, que roda em subprocesso. O merge acontece aqui, na leitura:
# live.tsv tem precedencia sobre run.tsv para as tasks da fase corrente.
#
# Vocabulario de status:
#   fase  pending | running | done | failed | skipped
#   task  pending | running | done | incomplete
#   gate  pending | run | pass | fail | skip

set -uo pipefail

# shellcheck source=lib/term.sh
source "$(dirname "${BASH_SOURCE[0]}")/term.sh" || exit 1
# shellcheck source=lib/log-model.sh
source "$(dirname "${BASH_SOURCE[0]}")/log-model.sh" || exit 1

# Locale: o padding mede com ${#s}, que so conta caracteres (e nao bytes) num
# LC_CTYPE UTF-8. Sob POSIX/C (container, cron, ssh sem LANG) cada box-drawing
# ou acento valeria 2-3 colunas: o painel desalinhava e o truncamento cortava
# caracteres no meio. Se o locale efetivo nao for UTF-8, escolhe um UTF-8
# disponivel so para a classificacao de caracteres; sem nenhum, segue como esta.
ensure_utf8_ctype() {
  local cur="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" avail cand
  case "$cur" in *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) return 0 ;; esac
  command -v locale >/dev/null 2>&1 || return 0
  avail="$(locale -a 2>/dev/null)" || return 0
  for cand in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8; do
    grep -qxF "$cand" <<< "$avail" && break
    cand=""
  done
  [ -n "$cand" ] || cand="$(grep -iE '\.utf-?8$' <<< "$avail" | head -n 1)"
  [ -n "$cand" ] || return 0
  # LC_ALL nao vazio sobrepoe LC_CTYPE: nesse caso so trocar LC_ALL resolve.
  if [ -n "${LC_ALL:-}" ]; then export LC_ALL="$cand"; else export LC_CTYPE="$cand"; fi
}
ensure_utf8_ctype

REPO="."
ONCE=false
EMBEDDED=false
INTERVAL=1
USE_COLOR=true
FORCE_COLOR=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --once)       ONCE=true; shift ;;
    --embedded)   EMBEDDED=true; shift ;;
    --interval)   INTERVAL="$2"; shift 2 ;;
    --interval=*) INTERVAL="${1#*=}"; shift ;;
    --no-color)   USE_COLOR=false; shift ;;
    --color)      FORCE_COLOR=true; shift ;;
    -h|--help)    sed -n '2,58p' "$0"; exit 0 ;;
    *)            REPO="$1"; shift ;;
  esac
done

# --color mantem o ANSI quando a saida nao e um terminal (teste, arquivo).
$FORCE_COLOR || [ -t 1 ] || USE_COLOR=false

STATE_DIR="$REPO/.loop-enginner/state"
RUN_STATE="$STATE_DIR/run.tsv"
LIVE_STATE="$STATE_DIR/live.tsv"
PAUSE_FILE="$STATE_DIR/pause.request"
LOG_DIR="$REPO/.loop-enginner/logs"
LOG_PANEL_LINES=4


watch_process_count() {
  local pid="${META[pid]:-}" expected="${META[pid_start]:-}" stat rest actual cwd repo
  [[ "$pid" =~ ^[1-9][0-9]*$ && "$expected" =~ ^[0-9]+$ ]] || { printf '0'; return; }
  [ -r "/proc/$pid/stat" ] || { printf '0'; return; }
  stat="$(cat "/proc/$pid/stat" 2>/dev/null)" || { printf '0'; return; }
  rest="${stat##*) }"
  actual="$(awk '{print $20}' <<< "$rest")"
  cwd="$(readlink -f "/proc/$pid/cwd" 2>/dev/null || true)"
  repo="$(cd "$REPO" && pwd -P)"
  [ "$actual" = "$expected" ] && [ "$cwd" = "$repo" ] || { printf '0'; return; }
  ps -eo pid=,ppid= 2>/dev/null | awk -v root="$pid" '
    {parent[$1]=$2; ids[++n]=$1}
    function belongs(p, depth) {
      if(p==root) return 1
      if(p<=1 || depth>128) return 0
      return belongs(parent[p]+0, depth+1)
    }
    END {for(i=1;i<=n;i++) if(belongs(ids[i],0)) count++; print count+0}'
}

watch_dirty_count() {
  # Uma sessao isolada pode alterar controles que o git do host executaria.
  # Nao informe zero: a contagem fica indisponivel ate a revisao do operador.
  if [ "${META[isolate]:-}" = bwrap ] || [ -e "$STATE_DIR/isolate.alert" ] || [ -L "$STATE_DIR/isolate.alert" ]; then
    printf '—'; return
  fi
  git -C "$REPO" status --porcelain=v1 2>/dev/null | awk 'NF { count++ } END { print count + 0 }'
}

watch_health() {
  local status="${META[status]:-unknown}" processes="$1" recovery="${RECOVERY[supervisor_state]:-idle}"
  [ "$recovery" = recovery_required ] && { printf 'recovery_required'; return; }
  case "$status" in
    failed)  printf 'recovery_required' ;;
    running) if [ "$processes" -gt 0 ]; then printf 'active'; else printf 'heartbeat_stale'; fi ;;
    paused)  printf 'healthy' ;;
    *)       printf 'healthy' ;;
  esac
}

watch_health_label() {
  case "$1" in
    active)            printf 'processo ativo' ;;
    recovery_required) printf 'RECOVERY_REQUIRED' ;;
    heartbeat_stale)   printf 'heartbeat parado' ;;
    *)                 printf 'estável' ;;
  esac
}

# ---------------------------------------------------------------------------
# Cores
# ---------------------------------------------------------------------------

if $USE_COLOR; then
  # Aerospace Tactical — tokens canônicos do tema (true color ANSI).
  C_RESET=$'\033[39m'; C_LINE_RESET=$'\033[0m'; C_DIM=$'\033[2m'; C_BOLD=$'\033[1m'
  C_BG=$'\033[48;2;7;17;29m'             # background.base #07111D
  C_SURFACE=$'\033[48;2;11;23;37m'         # background.surface #0B1725
  C_SURFACE_RAISED=$'\033[48;2;16;32;51m'  # background.surface_raised #102033
  C_BORDER=$'\033[38;2;38;56;77m'          # border.default #26384D
  C_BORDER_ACTIVE=$'\033[38;2;96;165;250m' # border.active #60A5FA
  C_BORDER_SUBTLE=$'\033[38;2;27;42;58m'   # border.subtle #1B2A3A
  C_TEXT_PRIMARY=$'\033[38;2;229;237;247m' # text.primary #E5EDF7
  C_TEXT_SECONDARY=$'\033[38;2;155;170;189m' # text.secondary #9BAABD
  C_MUTED=$'\033[38;2;101;117;138m'       # text.muted / pending #65758A
  C_DISABLED=$'\033[38;2;69;85;104m'       # text.disabled #455568
  C_PRIMARY=$'\033[38;2;96;165;250m'       # accent.primary / cyan labels #60A5FA
  C_RUNNING=$'\033[38;2;56;189;248m'       # status.running / accent.cyan #38BDF8
  C_SUCCESS=$'\033[38;2;52;211;153m'       # status.success #34D399
  C_WARNING=$'\033[38;2;251;191;36m'       # status.warning #FBBF24
  C_DANGER=$'\033[38;2;251;113;133m'       # status.danger #FB7185
  C_SKIPPED=$'\033[38;2;82;97;116m'        # status.skipped #526174
  C_SELECTION_BG=$'\033[48;2;20;45;75m'    # selection.background #142D4B
  C_SELECTION_FG=$'\033[38;2;229;237;247m' # selection.foreground #E5EDF7
  C_PROGRESS_FILLED=$'\033[38;2;96;165;250m' # progress.filled #60A5FA
  C_PROGRESS_EMPTY=$'\033[38;2;38;56;77m'   # progress.empty #26384D

  # Aliases legados mantidos para os pontos de desenho existentes.
  C_CYAN="$C_PRIMARY"; C_GREEN="$C_SUCCESS"; C_YELLOW="$C_WARNING"
  C_RED="$C_DANGER"; C_GREY="$C_MUTED"; C_WHITE="$C_TEXT_PRIMARY"
  C_HILITE="$C_SELECTION_BG"
else
  C_RESET=""; C_LINE_RESET=""; C_DIM=""; C_BOLD=""
  C_BG=""; C_SURFACE=""; C_SURFACE_RAISED=""; C_BORDER=""; C_BORDER_ACTIVE=""; C_BORDER_SUBTLE=""
  C_TEXT_PRIMARY=""; C_TEXT_SECONDARY=""; C_MUTED=""; C_DISABLED=""
  C_PRIMARY=""; C_RUNNING=""; C_SUCCESS=""; C_WARNING=""; C_DANGER=""; C_SKIPPED=""
  C_SELECTION_BG=""; C_SELECTION_FG=""; C_PROGRESS_FILLED=""; C_PROGRESS_EMPTY=""
  C_CYAN=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_GREY=""; C_WHITE=""; C_HILITE=""
fi

# ---------------------------------------------------------------------------
# Estado lido
# ---------------------------------------------------------------------------

declare -A META RECOVERY PH_STATUS PH_ATTEMPT PH_GATES PH_TITLE
declare -A PH_HISTORY
declare -A TK_STATUS TK_TITLE TK_COUNT
declare -a PHASE_NUMS
LIVE_PHASE=""

reset_state() {
  META=(); RECOVERY=(); PH_STATUS=(); PH_ATTEMPT=(); PH_GATES=(); PH_TITLE=(); PH_HISTORY=()
  TK_STATUS=(); TK_TITLE=(); TK_COUNT=()
  PHASE_NUMS=()
  LIVE_PHASE=""
}

read_state() {
  reset_state
  [ -f "$RUN_STATE" ] || return 1

  local kind a b c d e
  while IFS=$'\t' read -r kind a b c d e; do
    case "$kind" in
      META)  META[$a]="$b" ;;
      PHASE)
        PHASE_NUMS+=("$a")
        PH_STATUS[$a]="$b"; PH_ATTEMPT[$a]="$c"; PH_GATES[$a]="$d"; PH_TITLE[$a]="$e"
        TK_COUNT[$a]="${TK_COUNT[$a]:-0}"
        ;;
      TASK)
        TK_STATUS[$a:$b]="$c"; TK_TITLE[$a:$b]="$d"
        TK_COUNT[$a]="$b"
        ;;
    esac
  done < <(term_plain < "$RUN_STATE")

  LOG_DIR="$REPO/.loop-enginner/logs"
  if [ -n "${META[schema_version]:-}" ]; then
    LOG_DIR="$REPO/.loop-enginner/logs/.indisponivel"
    local logical="${META[logical_run]:-}" attempt="${META[run]:-}" path
    if [[ "$logical" =~ ^[a-zA-Z0-9_-][a-zA-Z0-9._-]*$ && "$attempt" =~ ^[a-zA-Z0-9_-][a-zA-Z0-9._-]*$ ]] &&
       [ "${META[log_dir]:-}" = ".loop-enginner/logs/$logical/$attempt" ]; then
      path="$(realpath -m "$REPO/${META[log_dir]}")"
      case "$path" in "$(cd "$REPO" && pwd -P)/.loop-enginner/logs/"*) LOG_DIR="$path" ;; esac
    fi
  fi

  # live.tsv vence para a fase corrente: e o que a sessao esta fazendo agora.
  if [ -f "$LIVE_STATE" ]; then
    while IFS=$'\t' read -r kind a b c; do
      case "$kind" in
        PHASE)    LIVE_PHASE="$a" ;;
        ACTIVITY) [ -n "$a" ] && META[activity]="$a" ;;
        LIVE)
          if [ -n "$LIVE_PHASE" ] && [ -n "${TK_STATUS[$LIVE_PHASE:$a]+x}" ]; then
            # nao rebaixa uma task ja confirmada pelo verificador (gate 3)
            case "${TK_STATUS[$LIVE_PHASE:$a]}" in
              done|incomplete) ;;
              *) TK_STATUS[$LIVE_PHASE:$a]="$b" ;;
            esac
          fi
          ;;
      esac
    done < <(term_plain < "$LIVE_STATE")
  fi

  if [ -f "$STATE_DIR/recovery.tsv" ]; then
    while IFS=$'\t' read -r kind a b; do
      [ "$kind" = META ] || continue
      RECOVERY[$a]="$b"
    done < <(term_plain < "$STATE_DIR/recovery.tsv")
  fi

  if [ -f "$STATE_DIR/history.tsv" ]; then
    local ts event phase detail plan logical attempt
    while IFS=$'\t' read -r ts event phase detail plan logical attempt; do
      [ -n "${META[plan]:-}" ] && [ "$plan" = "${META[plan]}" ] &&
        [ -n "${META[logical_run]:-}" ] && [ "$logical" = "${META[logical_run]}" ] || continue
      case "$event" in
        phase_done|phase_already_done)
          [ -n "$phase" ] || continue
          PH_HISTORY[$phase]="$event"
          ;;
      esac
    done < <(term_plain < "$STATE_DIR/history.tsv")
  fi
  return 0
}

# ---------------------------------------------------------------------------
# Primitivas de desenho
# ---------------------------------------------------------------------------

# As funcoes *_v escrevem o resultado na variavel nomeada em $1 em vez de na
# saida: `printf -v` nao abre subshell, e e isso que permite montar uma linha da
# tabela sem os ~15 forks que o `$(pad ...)` custava. O build_rows monta TODAS as
# linhas a cada frame, entao ali a diferenca e de ~500ms para alguns ms por
# quadro — e o quadro e redesenhado tambem a cada tecla de rolagem.
#
# Toda variavel interna daqui leva prefixo __: o destino vem do chamador, e um
# `pad_v out ...` com um `local out` aqui dentro escreveria na local da funcao em
# vez da do chamador — falha silenciosa, com a saida saindo vazia.

# pad_v <destino> <texto> <largura> — o pad, escrevendo numa variavel.

# pad <texto> <largura> — trunca com reticencia ou completa com espacos.
# Em locale UTF-8 ${#s} conta caracteres, nao bytes: e o que mantem o
# alinhamento das colunas com acentos e box-drawing.
pad() {
  local REPLY_PAD
  pad_v REPLY_PAD "$1" "$2"
  printf '%s' "$REPLY_PAD"
}

# cell_v <destino> <colorido> <plain> <largura> — celula colorida com padding
# correto: mede o texto SEM ANSI (plain) e completa a diferenca. Colorir depois
# de padear inflaria a largura visivel, porque o ANSI conta em ${#s}.
cell_v() {
  local __n=${#3}
  if [ "$__n" -gt "$4" ]; then pad_v "$1" "$3" "$4"; return; fi
  printf -v "$1" '%s%*s' "$2" $(( $4 - __n )) ''
}


bar_v() { # <destino> <feito> <total> <largura>
  local __done="$2" __total="$3" __width="$4"
  local __filled=0 __f __e
  [ "$__total" -gt 0 ] && __filled=$(( __done * __width / __total ))
  [ "$__filled" -gt "$__width" ] && __filled=$__width
  repeat_v __f '█' "$__filled"
  repeat_v __e '░' $(( __width - __filled ))
  printf -v "$1" '%s%s%s%s%s' "$C_PROGRESS_FILLED" "$__f" "$C_PROGRESS_EMPTY" "$__e" "$C_RESET"
}

pct_v() { # <destino> <n> <total>
  if [ "$3" -gt 0 ]; then printf -v "$1" '%d%%' $(( $2 * 100 / $3 ))
  else printf -v "$1" '0%%'; fi
}


# ---------------------------------------------------------------------------
# Vocabulario -> rotulo colorido
# ---------------------------------------------------------------------------

status_label() {
  case "$1" in
    done)       printf '%s✓ Concluída%s'   "$C_GREEN"  "$C_RESET" ;;
    done_hist)  printf '%s✓ Concluída (*)%s' "$C_GREEN" "$C_RESET" ;;
    running)    printf '%s▶ Em execução%s' "$C_RUNNING" "$C_RESET" ;;
    failed)     printf '%s✗ Falhou%s'      "$C_RED"    "$C_RESET" ;;
    incomplete) printf '%s! Incompleta%s'  "$C_RED"    "$C_RESET" ;;
    skipped)    printf '%s– Pulada%s'      "$C_SKIPPED" "$C_RESET" ;;
    *)          printf '%s· Pendente%s'    "$C_MUTED"   "$C_RESET" ;;
  esac
}

status_plain() {
  case "$1" in
    done)       printf '✓ Concluída' ;;
    done_hist)  printf '✓ Concluída (*)' ;;
    running)    printf '▶ Em execução' ;;
    failed)     printf '✗ Falhou' ;;
    incomplete) printf '! Incompleta' ;;
    skipped)    printf '– Pulada' ;;
    *)          printf '· Pendente' ;;
  esac
}

gate_mark() {
  case "$1" in
    pass) printf '%s✓%s' "$C_GREEN"  "$C_RESET" ;;
    fail) printf '%s✗%s' "$C_RED"    "$C_RESET" ;;
    run)  printf '%s⋯%s' "$C_RUNNING" "$C_RESET" ;;
    skip) printf '%s⊘%s' "$C_SKIPPED" "$C_RESET" ;;
    *)    printf '%s·%s' "$C_MUTED"   "$C_RESET" ;;
  esac
}

gate_mark_plain() {
  case "$1" in
    pass) printf '✓' ;; fail) printf '✗' ;; run) printf '⋯' ;;
    skip) printf '⊘' ;; *) printf '·' ;;
  esac
}

# Rotulos memoizados. O vocabulario e fechado (6 status, 5 marcas de gate), e as
# funcoes acima continuam sendo a unica fonte de verdade: a tabela e derivada
# delas uma vez no startup, entao mudar um rotulo continua sendo mexer em um
# lugar so. Quem monta linha le da tabela e nao paga fork nenhum.
declare -A ST_LABEL ST_PLAIN GM_LABEL GM_PLAIN
init_labels() {
  local s
  for s in done done_hist running failed incomplete skipped pending; do
    ST_LABEL[$s]=$(status_label "$s")
    ST_PLAIN[$s]=$(status_plain "$s")
  done
  for s in pass fail run skip pending; do
    GM_LABEL[$s]=$(gate_mark "$s")
    GM_PLAIN[$s]=$(gate_mark_plain "$s")
  done
}
init_labels

# gates_cell_v <destino> <spec> <colorido:0|1> — o gates_cell sem subshell.
gates_cell_v() {
  # splitting direto no lugar de `read -r -a`: o spec vem do vocabulario fechado
  # de gates (pending|run|pass|fail|skip), sem espaco nem metacaractere de glob.
  # shellcheck disable=SC2206
  local -a __g=( $2 )
  local __i __out="" __st
  for __i in 0 1 2 3; do
    [ "$__i" -gt 0 ] && __out+=" "
    __st="${__g[$__i]:-pending}"
    if [ "$3" = "1" ]; then
      __out+="${C_MUTED}G$__i${C_RESET} ${GM_LABEL[$__st]:-${GM_LABEL[pending]}}"
    else
      __out+="G$__i ${GM_PLAIN[$__st]:-${GM_PLAIN[pending]}}"
    fi
  done
  printf -v "$1" '%s' "$__out"
}

# ---------------------------------------------------------------------------
# Frame
# ---------------------------------------------------------------------------

W=100
H=24

# Estado da janela rolante da tabela. FOLLOW=true deixa o painel escolher o
# recorte sozinho (segue a fase corrente); qualquer tecla de rolagem passa o
# controle para o usuario ate ele apertar `f`.
OFF=0
FOLLOW=true
QUIT=false
VIS=0
TOTAL=0
MAX_OFF=0
FOOTER=0
HEAD=""
LAST_W=0
LAST_H=0
RESIZED=false

# LOOP_ENGINNER_WATCH_COLS fixa a largura (teste, pipe, terminal que nao reporta).
#
# `tput cols` sozinho nao basta: com --embedded o painel roda em background
# (`&`) a partir do loop-enginner, e ali o tput pode nao enxergar o terminal — o painel
# caia para a largura minima e truncava os titulos num terminal largo.
# /dev/tty responde mesmo em background, entao serve de segunda fonte.
calc_width() {
  local cols="${LOOP_ENGINNER_WATCH_COLS:-}"

  # stty PRIMEIRO: le o tamanho real do terminal por ioctl. `tput cols` parece
  # funcionar mas devolve o 80 do terminfo quando nao consegue determinar o
  # tamanho — e 80 e um numero plausivel, entao passava batido e o painel
  # ficava com metade da largura num terminal largo.
  if ! [[ "$cols" =~ ^[0-9]+$ ]]; then
    cols=$(stty size 2>/dev/null < /dev/tty | cut -d' ' -f2 || true)
  fi
  if ! [[ "$cols" =~ ^[0-9]+$ ]] || [ "$cols" -lt 40 ]; then
    cols=$(tput cols 2>/dev/null || true)
  fi
  if ! [[ "$cols" =~ ^[0-9]+$ ]] || [ "$cols" -lt 40 ]; then
    cols="${COLUMNS:-}"
  fi
  [[ "$cols" =~ ^[0-9]+$ ]] || cols=100

  # Sem teto artificial: o painel acompanha o terminal. calc_width roda a cada
  # frame, entao redimensionar a janela reflete no desenho seguinte.
  W=$cols
  [ "$W" -lt 64 ] && W=64
}

# Mesma escada do calc_width, pelas mesmas razoes: stty le o tamanho real por
# ioctl e responde mesmo com o painel em background; tput cai para o 24 do
# terminfo quando nao sabe.
calc_height() {
  local lines="${LOOP_ENGINNER_WATCH_LINES:-}"

  if ! [[ "$lines" =~ ^[0-9]+$ ]]; then
    lines=$(stty size 2>/dev/null < /dev/tty | cut -d' ' -f1 || true)
  fi
  if ! [[ "$lines" =~ ^[0-9]+$ ]] || [ "$lines" -lt 10 ]; then
    lines=$(tput lines 2>/dev/null || true)
  fi
  if ! [[ "$lines" =~ ^[0-9]+$ ]] || [ "$lines" -lt 10 ]; then
    lines="${LINES:-}"
  fi
  [[ "$lines" =~ ^[0-9]+$ ]] || lines=24

  H=$lines
  [ "$H" -lt 12 ] && H=12
}

# As versoes _v nao levam o \n final: quem monta os dois boxes lado a lado
# precisa das bordas como texto, nao como linha impressa.
box_top_v() { # <destino> <largura> <titulo>
  term_box_top_v "$1" "$2" "$3" "$C_SURFACE$C_BORDER" "$C_PRIMARY" "$C_BORDER" "$C_LINE_RESET"
}

box_bottom_v() { # <destino> <largura>
  term_box_bottom_v "$1" "$2" "$C_SURFACE$C_BORDER" "$C_LINE_RESET"
}

phase_counts() {
  local num st
  PH_DONE=0; PH_TOTAL=0
  for num in "${PHASE_NUMS[@]}"; do
    PH_TOTAL=$((PH_TOTAL + 1))
    st="${PH_STATUS[$num]}"
    case "$st" in done|done_hist) PH_DONE=$((PH_DONE + 1)) ;; esac
  done
}

# Todas as tasks do run, nao so as da fase corrente: a barra mede o progresso
# do trabalho inteiro, do mesmo jeito que a de fases.
# Conta como feitas: status done no TSV OU tasks de fase done/done_hist
# (retomada --from marca pending no soquete, mas o painel mostra Concluída (*)).
task_counts() {
  local num i st tst
  TK_DONE=0; TK_TOTAL=0
  for num in "${PHASE_NUMS[@]}"; do
    st="${PH_STATUS[$num]}"
    for ((i=1; i<=${TK_COUNT[$num]:-0}; i++)); do
      TK_TOTAL=$((TK_TOTAL + 1))
      tst="${TK_STATUS[$num:$i]:-pending}"
      if [ "$st" = "done" ] || [ "$st" = "done_hist" ] || [ "$tst" = "done" ]; then
        TK_DONE=$((TK_DONE + 1))
      fi
    done
  done
}

run_status_label() {
  case "${META[status]:-running}" in
    running)
      if [ -f "$PAUSE_FILE" ]; then
        printf '%s⏸ Pausando após o ciclo atual%s' "$C_WARNING" "$C_RESET"
      else
        printf '%s▶ Em execução%s' "$C_RUNNING" "$C_RESET"
      fi
      ;;
    waiting)  printf '%s⏸ Aguardando reset de limite%s' "$C_YELLOW" "$C_RESET" ;;
    paused)   printf '%s⏸ Pausado%s' "$C_WARNING" "$C_RESET" ;;
    finished) printf '%s✓ Concluído%s' "$C_GREEN" "$C_RESET" ;;
    failed)   printf '%s✗ Falhou%s' "$C_RED" "$C_RESET" ;;
    *)        printf '%s· %s%s' "$C_MUTED" "${META[status]:-?}" "$C_RESET" ;;
  esac
}

run_status_plain() {
  case "${META[status]:-running}" in
    running)
      if [ -f "$PAUSE_FILE" ]; then
        printf '⏸ Pausando após o ciclo atual'
      else
        printf '▶ Em execução'
      fi
      ;;
    waiting)  printf '⏸ Aguardando reset de limite' ;;
    paused)   printf '⏸ Pausado' ;;
    finished) printf '✓ Concluído' ;;
    failed)   printf '✗ Falhou' ;;
    *)        printf '· %s' "${META[status]:-?}" ;;
  esac
}

# Banner do topo: "Loop Engineer" em ANSI Shadow (bloco cheio).
# 6 linhas x ~102 colunas; mais largo que a arte anterior (78), entao exige
# terminal >=102 para a linha mais longa nao quebrar no modo live.
banner_iterate() {
  printf '%s\n' \
    '██╗      ██████╗  ██████╗ ██████╗     ███████╗███╗   ██╗ ██████╗ ██╗███╗   ██╗███████╗███████╗██████╗' \
    '██║     ██╔═══██╗██╔═══██╗██╔══██╗    ██╔════╝████╗  ██║██╔════╝ ██║████╗  ██║██╔════╝██╔════╝██╔══██╗' \
    '██║     ██║   ██║██║   ██║██████╔╝    █████╗  ██╔██╗ ██║██║  ███╗██║██╔██╗ ██║█████╗  █████╗  ██████╔╝' \
    '██║     ██║   ██║██║   ██║██╔═══╝     ██╔══╝  ██║╚██╗██║██║   ██║██║██║╚██╗██║██╔══╝  ██╔══╝  ██╔══██╗' \
    '███████╗╚██████╔╝╚██████╔╝██║         ███████╗██║ ╚████║╚██████╔╝██║██║ ╚████║███████╗███████╗██║  ██║' \
    '╚══════╝ ╚═════╝  ╚═════╝ ╚═╝         ╚══════╝╚═╝  ╚═══╝ ╚═════╝ ╚═╝╚═╝  ╚═══╝╚══════╝╚══════╝╚═╝  ╚═╝'
}

# Centraliza o banner em relacao a largura W da tela: mede a maior linha
# do banner e prefixa TODAS as linhas com o mesmo numero de espacos,
# deslocando o bloco para o centro. Se W < largura do banner, pad = 0 (
# nao ha espaco para centralizar; o banner fica alinhado a esquerda).
banner_centered() {
  local -a raw=()
  local line max=0 pad out=""
  while IFS= read -r line; do
    raw+=("$line")
    [ "${#line}" -gt "$max" ] && max=${#line}
  done <<< "$(banner_iterate)"
  pad=$(( (W - max) / 2 )); [ "$pad" -lt 0 ] && pad=0
  for line in "${raw[@]}"; do out+="$(printf '%*s' "$pad" '')$line"$'\n'; done
  printf '%s' "${out%$'\n'}"
}

# meta_choice_v <destino> <chave>: modelo ou esforco como a caixa ENGINE mostra.
# '—' no run.tsv quer dizer que nenhum flag foi passado (vale o padrao do
# provider); chave ausente e run antigo, que nao registrou nada.
meta_choice_v() {
  case "${META[$2]:-}" in
    '—') printf -v "$1" '%s' 'padrão' ;;
    '')  printf -v "$1" '%s' '—' ;;
    *)   printf -v "$1" '%s' "${META[$2]}" ;;
  esac
}

draw_header() {
  local now elapsed
  now=$(date +%s)
  elapsed=$(( now - ${META[started]:-$now} ))
  [ "${META[status]:-running}" != "running" ] && [ -n "${META[ended]:-}" ] \
    && elapsed=$(( ${META[ended]} - ${META[started]:-$now} ))

  if [ "$H" -lt 34 ]; then
    printf '%s%s══ LOOP ENGINEER ══%s\n' "$C_BOLD" "$C_CYAN" "$C_RESET"
  elif [ "$H" -lt 48 ]; then
    printf '%s%s%s%s\n' "$C_BOLD" "$C_CYAN" "$(banner_centered)" "$C_RESET"
  else
    printf '\n%s%s%s%s\n\n' "$C_BOLD" "$C_CYAN" "$(banner_centered)" "$C_RESET"
  fi

  local lw=$(( (W - 1) / 2 )) rw=$(( W - ((W - 1) / 2) - 2 ))
  local li=$(( lw - 2 )) ri=$(( rw - 2 ))
  local -a L=() R=() LP=() RP=()
  local tmp

  printf -v tmp '%sProjeto:%s %s%s%s' "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "${META[project]:-?}" "$C_RESET"
  L+=("$tmp"); printf -v tmp 'Projeto: %s' "${META[project]:-?}"; LP+=("$tmp")
  printf -v tmp '%sDuração:%s %s%s%s' "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "$(fmt_duration "$elapsed")" "$C_RESET"
  L+=("$tmp"); printf -v tmp 'Duração: %s' "$(fmt_duration "$elapsed")"; LP+=("$tmp")
  printf -v tmp '%sPID:%s %s%s%s' "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "${META[pid]:-?}" "$C_RESET"
  L+=("$tmp"); printf -v tmp 'PID: %s' "${META[pid]:-?}"; LP+=("$tmp")
  printf -v tmp '%sRun:%s %s%s%s' "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "${META[run]:-?}" "$C_RESET"
  L+=("$tmp"); printf -v tmp 'Run: %s' "${META[run]:-?}"; LP+=("$tmp")
  printf -v tmp '%sStatus:%s %s' "$C_PRIMARY" "$C_RESET" "$(run_status_label)"
  L+=("$tmp"); printf -v tmp 'Status: %s' "$(run_status_plain)"; LP+=("$tmp")

  local effective_provider="${META[provider]:-${META[engine]:-—}}"
  local prov_color="$C_TEXT_PRIMARY"
  [ "$effective_provider" != "${META[engine]:-—}" ] && prov_color="$C_WARNING"
  printf -v tmp '%sEngine:%s %s%s%s' "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "${META[engine]:-—}" "$C_RESET"
  R+=("$tmp"); printf -v tmp 'Engine: %s' "${META[engine]:-—}"; RP+=("$tmp")
  printf -v tmp '%sProvider:%s %s%s%s' "$C_PRIMARY" "$C_RESET" "$prov_color" "$effective_provider" "$C_RESET"
  R+=("$tmp"); printf -v tmp 'Provider: %s' "$effective_provider"; RP+=("$tmp")
  local model seen effort verifier v_model v_effort
  meta_choice_v model model
  # O modelo que a CLI anunciou no log do ciclo atual so aparece quando difere
  # do configurado. O OpenCode o anuncia sem o provider na frente: openai/x
  # configurado e x observado batem.
  seen="$(log_model "$(current_log_file)")"
  case "${META[model]:-}" in
    "$seen"|*/"$seen") ;;
    *) [ -z "$seen" ] || model+=" → $seen" ;;
  esac
  [ -n "${META[profile]:-}" ] && [ "${META[profile]}" != '—' ] && model+=" · profile ${META[profile]}"
  meta_choice_v effort reasoning_effort
  if [ "${META[verify_mode]:-}" = off ]; then
    verifier='desligado'
  elif [ -z "${META[verify_model]:-}${META[verify_effort]:-}" ]; then
    verifier='—'
  else
    meta_choice_v v_model verify_model
    meta_choice_v v_effort verify_effort
    verifier="$v_model, esforço $v_effort"
  fi
  printf -v tmp '%sModelo:%s %s%s%s' "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "$model" "$C_RESET"
  R+=("$tmp"); printf -v tmp 'Modelo: %s' "$model"; RP+=("$tmp")
  printf -v tmp '%sEsforço:%s %s%s%s' "$C_PRIMARY" "$C_RESET" "$C_WARNING" "$effort" "$C_RESET"
  R+=("$tmp"); printf -v tmp 'Esforço: %s' "$effort"; RP+=("$tmp")
  printf -v tmp '%sVerificador:%s %s%s%s' "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "$verifier" "$C_RESET"
  R+=("$tmp"); printf -v tmp 'Verificador: %s' "$verifier"; RP+=("$tmp")

  local top_l top_r bot_l bot_r
  box_top_v top_l "$li" 'EXECUÇÃO'; box_top_v top_r "$ri" 'ENGINE'
  box_bottom_v bot_l "$li";          box_bottom_v bot_r "$ri"
  printf '%s %s\n' "$top_l" "$top_r"

  local i n=${#L[@]}
  [ "${#R[@]}" -gt "$n" ] && n=${#R[@]}
  for ((i=0; i<n; i++)); do
    local lc="${L[$i]:-}" lp="${LP[$i]:-}" rc="${R[$i]:-}" rp="${RP[$i]:-}"
    if [ "${#lp}" -gt $(( li - 2 )) ]; then pad_v lc "$lp" $(( li - 2 )); lp="$lc"; fi
    if [ "${#rp}" -gt $(( ri - 2 )) ]; then pad_v rc "$rp" $(( ri - 2 )); rp="$rc"; fi
    printf '%s%s│%s %s%*s %s│%s %s│%s %s%*s %s│%s\n' \
      "$C_SURFACE_RAISED" "$C_BORDER" "$C_RESET" "$lc" $((li - 2 - ${#lp})) '' "$C_BORDER" "$C_RESET" \
      "$C_BORDER" "$C_RESET" "$rc" $((ri - 2 - ${#rp})) '' "$C_BORDER" "$C_LINE_RESET"
  done
  printf '%s %s\n' "$bot_l" "$bot_r"
}

draw_panels() {
  phase_counts
  task_counts

  local lw=$(( (W - 1) / 2 )) rw
  rw=$(( W - lw - 2 ))
  local li=$(( lw - 2 )) ri=$(( rw - 2 ))

  local -a L=() R=() LP=() RP=()
  local bw=$(( li - 26 ))
  [ "$bw" -lt 8 ] && bw=8

  local l1 l2 p_ph p_tk n_ph n_tk b_ph b_tk blank tmp
  pad_v n_ph "$PH_DONE/$PH_TOTAL" 7
  pad_v n_tk "$TK_DONE/$TK_TOTAL" 7
  pct_v p_ph "$PH_DONE" "$PH_TOTAL"
  pct_v p_tk "$TK_DONE" "$TK_TOTAL"
  bar_v b_ph "$PH_DONE" "$PH_TOTAL" "$bw"
  bar_v b_tk "$TK_DONE" "$TK_TOTAL" "$bw"
  repeat_v blank ' ' "$bw"

  printf -v l1 'Fases  %s  [%s]  %s' "$n_ph" "$b_ph" "$p_ph"
  printf -v l2 'Tasks  %s  [%s]  %s' "$n_tk" "$b_tk" "$p_tk"
  L+=("$l1"); printf -v tmp 'Fases  %s  [%s]  %s' "$n_ph" "$blank" "$p_ph"; LP+=("$tmp")
  L+=("$l2"); printf -v tmp 'Tasks  %s  [%s]  %s' "$n_tk" "$blank" "$p_tk"; LP+=("$tmp")
  L+=(""); LP+=("")
  printf -v tmp '%sTeste:%s %s%s%s' "$C_TEXT_SECONDARY" "$C_RESET" "$C_TEXT_SECONDARY" "${META[test_cmd]:-—}" "$C_RESET"; L+=("$tmp")
  printf -v tmp 'Teste: %s' "${META[test_cmd]:-—}"; LP+=("$tmp")

  local cur="${META[phase_cur]:-}"
  local fase_txt="—"
  [ -n "$cur" ] && fase_txt="$cur · ${PH_TITLE[$cur]:-}"

  local current_log log_lines log_age live_age dirty_files processes health health_color recovery retries
  current_log=$(current_log_file)
  log_lines=0
  [ -f "$current_log" ] && log_lines=$(wc -l < "$current_log")
  log_age=$(watch_file_age "$current_log")
  live_age=$(watch_file_age "$LIVE_STATE")
  dirty_files=$(watch_dirty_count)
  processes=$(watch_process_count)
  health=$(watch_health "$processes")
  recovery="${RECOVERY[supervisor_state]:-idle}"
  retries="${RECOVERY[retries_used]:-0}/${RECOVERY[retries_limit]:-1}"
  health_color="$C_SUCCESS"
  [ "$health" = "active" ] && health_color="$C_RUNNING"
  [ "$health" != "active" ] && [ "$health" != "healthy" ] && health_color="$C_DANGER"

  local cyc="${META[cycle]:-—}/${META[cycle_max]:-—}"
  if [ -n "${META[debug_round]:-}" ]; then
    cyc="${META[cycle_max]:-—}/${META[cycle_max]:-—} · debug ${META[debug_round]}"
  fi
  printf -v tmp '%sFase:%s      %s%s%s' "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "$fase_txt" "$C_RESET"; R+=("$tmp")
  printf -v tmp 'Fase:      %s' "$fase_txt"; RP+=("$tmp")
  printf -v tmp '%sCiclo:%s     %s%s%s    %sGate:%s %s%s%s' \
    "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "$cyc" "$C_RESET" "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "${META[gate]:-—}" "$C_RESET"; R+=("$tmp")
  printf -v tmp 'Ciclo:     %s    Gate: %s' "$cyc" "${META[gate]:-—}"; RP+=("$tmp")
  printf -v tmp '%sAtividade:%s %s%s%s' "$C_PRIMARY" "$C_RESET" "$C_TEXT_PRIMARY" "${META[activity]:-—}" "$C_RESET"; R+=("$tmp")
  printf -v tmp 'Atividade: %s' "${META[activity]:-—}"; RP+=("$tmp")
  printf -v tmp '%sÚltimo erro:%s %s%s%s' \
    "$C_PRIMARY" "$C_RESET" "$C_DANGER" "${META[last_error]:-—}" "$C_RESET"; R+=("$tmp")
  printf -v tmp 'Último erro: %s' "${META[last_error]:-—}"; RP+=("$tmp")
  printf -v tmp '%sSaúde:%s %s%s%s' "$C_CYAN" "$C_RESET" "$health_color" "$(watch_health_label "$health")" "$C_RESET"; R+=("$tmp")
  printf -v tmp 'Saúde: %s' "$(watch_health_label "$health")"; RP+=("$tmp")
  printf -v tmp '%sSinais:%s proc %s · dirty %s · log %s linhas · live %ss · retry %s' \
    "$C_CYAN" "$C_RESET" "$processes" "$dirty_files" "$log_lines" "$live_age" "$retries"; R+=("$tmp")
  printf -v tmp 'Sinais: proc %s · dirty %s · log %s linhas · live %ss · retry %s' \
    "$processes" "$dirty_files" "$log_lines" "$live_age" "$retries"; RP+=("$tmp")

  # Cabecalhos e rodapes dos dois boxes, lado a lado
  local top_l top_r bot_l bot_r
  box_top_v top_l "$li" "PROGRESSO"; box_top_v top_r "$ri" "TRABALHO ATUAL"
  box_bottom_v bot_l "$li";          box_bottom_v bot_r "$ri"
  printf '%s %s\n' "$top_l" "$top_r"

  local i n=${#L[@]}
  [ "${#R[@]}" -gt "$n" ] && n=${#R[@]}
  for ((i=0; i<n; i++)); do
    local lc="${L[$i]:-}" lp="${LP[$i]:-}" rc="${R[$i]:-}" rp="${RP[$i]:-}"
    # trunca pelo texto sem cor e reaplica o conteudo colorido
    if [ "${#lp}" -gt $(( li - 2 )) ]; then pad_v lc "$lp" $(( li - 2 )); lp="$lc"; fi
    if [ "${#rp}" -gt $(( ri - 2 )) ]; then pad_v rc "$rp" $(( ri - 2 )); rp="$rc"; fi
    printf '%s%s│%s %s%*s %s│%s %s│%s %s%*s %s│%s\n' \
      "$C_SURFACE" "$C_BORDER" "$C_RESET" "$lc" $(( li - 2 - ${#lp} )) '' "$C_BORDER" "$C_RESET" \
      "$C_BORDER" "$C_RESET" "$rc" $(( ri - 2 - ${#rp} )) '' "$C_BORDER" "$C_LINE_RESET"
  done
  printf '%s %s\n' "$bot_l" "$bot_r"
}

# Linhas da tabela montadas uma vez por frame, antes de saber o recorte: quem
# rola escolhe o intervalo, nao remonta o conteudo.
declare -a ROWS ROW_HL
declare -A PHASE_ROW PHASE_END
RUN_ROW=-1

build_rows() {
  ROWS=(); ROW_HL=(); PHASE_ROW=(); PHASE_END=(); RUN_ROW=-1

  # c_gates=19 cabe "G0 ✓ G1 ✓ G2 ✓ G3 ✓" inteiro; c_status=18 cabe o rotulo
  # mais longo ("✓ Concluída (*)"). Encolher qualquer um deles corta a informacao.
  COL_ID=4; COL_STATUS=18; COL_TRY=9; COL_GATES=19
  COL_NAME=$(( W - COL_ID - COL_STATUS - COL_TRY - COL_GATES - 17 ))
  [ "$COL_NAME" -lt 16 ] && COL_NAME=16

  local V="${C_BORDER}│${C_RESET}"

  # Os tracinhos de tentativa e gates das linhas de task nao dependem da fase:
  # padeia uma vez por frame em vez de uma vez por linha.
  local dash_try dash_gates c_try_tk c_gates_tk
  pad_v dash_try   '–' "$COL_TRY"
  pad_v dash_gates '–' "$COL_GATES"
  cell_v c_try_tk   "${C_GREY}${dash_try}${C_RESET}"   "$dash_try"   "$COL_TRY"
  cell_v c_gates_tk "${C_GREY}${dash_gates}${C_RESET}" "$dash_gates" "$COL_GATES"

  local num i st tries row phase_disp
  local t_name c_name c_id c_st c_try g_col g_pln c_gates
  for num in "${PHASE_NUMS[@]}"; do
    st="${PH_STATUS[$num]}"
    # Retomada com --from: skipped no soquete, mas history prova conclusão prévia.
    phase_disp="$st"
    st="$phase_disp"
    tries="${PH_ATTEMPT[$num]}"
    [ "$tries" = "0" ] && tries="–"

    PHASE_ROW[$num]=${#ROWS[@]}

    pad_v t_name "${PH_TITLE[$num]}" "$COL_NAME"
    cell_v c_name "${C_WHITE}${t_name}${C_RESET}" "$t_name" "$COL_NAME"
    cell_v c_st "${ST_LABEL[$st]:-${ST_LABEL[pending]}}" \
                "${ST_PLAIN[$st]:-${ST_PLAIN[pending]}}" "$COL_STATUS"
    pad_v c_id "F$num" "$COL_ID"
    pad_v c_try "$tries" "$COL_TRY"
    gates_cell_v g_col "${PH_GATES[$num]}" 1
    gates_cell_v g_pln "${PH_GATES[$num]}" 0
    cell_v c_gates "$g_col" "$g_pln" "$COL_GATES"

    # a linha guarda tudo menos a borda direita: ali vai a barra de rolagem
    printf -v row '%s %s %s %s %s %s %s %s %s %s' "$V" \
      "$c_id" "$V" "$c_name" "$V" "$c_st" "$V" "$c_try" "$V" "$c_gates"
    ROWS+=("$row")
    if [ "$st" = "running" ]; then
      ROW_HL+=("$C_HILITE")
      [ "$RUN_ROW" -lt 0 ] && RUN_ROW=$(( ${#ROWS[@]} - 1 ))
    else
      ROW_HL+=("")
    fi

    local tst ttitle t_id
    for ((i=1; i<=${TK_COUNT[$num]:-0}; i++)); do
      tst="${TK_STATUS[$num:$i]:-pending}"
      # Tasks de fase já concluída (*) não podem aparecer como Pendente.
      if [ "$phase_disp" = "done_hist" ] && [ "$tst" = "pending" ]; then
        tst="done_hist"
      elif [ "$phase_disp" = "done" ] && [ "$tst" = "pending" ]; then
        tst="done"
      fi
      pad_v ttitle "  ↳ ${TK_TITLE[$num:$i]}" "$COL_NAME"
      pad_v t_id "T$i" "$COL_ID"
      cell_v c_id "${C_GREY}${t_id}${C_RESET}" "$t_id" "$COL_ID"
      cell_v c_st "${ST_LABEL[$tst]:-${ST_LABEL[pending]}}" \
                  "${ST_PLAIN[$tst]:-${ST_PLAIN[pending]}}" "$COL_STATUS"
      printf -v row '%s %s %s %s %s %s %s %s %s %s' "$V" \
        "$c_id" "$V" "$ttitle" "$V" "$c_st" "$V" "$c_try_tk" "$V" "$c_gates_tk"
      ROWS+=("$row")
      if [ "$tst" = "running" ]; then
        ROW_HL+=("$C_HILITE")
        # a task em execucao e a ancora preferida: e o que o usuario quer ver
        RUN_ROW=$(( ${#ROWS[@]} - 1 ))
      else
        ROW_HL+=("")
      fi
    done
    PHASE_END[$num]=$(( ${#ROWS[@]} - 1 ))
  done
}

clamp_off() {
  [ "$OFF" -gt "$MAX_OFF" ] && OFF=$MAX_OFF
  [ "$OFF" -lt 0 ] && OFF=0
}

# Recorte automatico: mostra o bloco da fase corrente inteiro quando ele cabe;
# quando nao cabe, centra a task em execucao.
follow_offset() {
  local cur="${META[phase_cur]:-}"
  if [ -z "$cur" ] || [ -z "${PHASE_ROW[$cur]:-}" ]; then
    # sem fase corrente (run terminado, por exemplo): mantem o comeco a vista
    OFF=0
    [ "${META[status]:-running}" = "failed" ] && [ "$RUN_ROW" -ge 0 ] \
      && OFF=$(( RUN_ROW - VIS / 2 ))
    clamp_off
    return
  fi
  local s="${PHASE_ROW[$cur]}" e="${PHASE_END[$cur]}"
  if [ $(( e - s + 1 )) -le "$VIS" ]; then
    OFF=$(( s - 1 ))   # uma linha de contexto acima da fase
  elif [ "$RUN_ROW" -ge "$s" ] && [ "$RUN_ROW" -le "$e" ]; then
    OFF=$(( RUN_ROW - VIS / 2 ))
  else
    OFF=$s
  fi
  clamp_off
}

# Define HEAD, VIS, TOTAL, MAX_OFF, FOOTER e OFF para o frame. Roda no shell
# principal (nao em subshell) porque as teclas precisam do VIS e do MAX_OFF
# calculados aqui para paginar.
build_frame() {
  calc_width
  calc_height
  build_rows

  HEAD=$(draw_header; draw_panels)
  TOTAL=${#ROWS[@]}

  local head_n note_n=0 budget table_full
  head_n=$(printf '%s\n' "$HEAD" | wc -l)
  [ -n "${META[note]:-}" ] && note_n=2

  # Orcamento vertical disponivel para Tabela + Paineis Inferiores
  budget=$(( H - head_n - note_n - 1 ))
  [ "$budget" -lt 8 ] && budget=8

  # Tabela completa (4 linhas de moldura/cabecalho + total de tarefas)
  table_full=$(( TOTAL + 4 ))

  # Se todas as tarefas cabem deixando espaco para os paineis inferiores (>= 6 linhas),
  # exibe a tabela inteira sem rolagem, sem rodape de corte e sem estourar a tela.
  if [ $(( table_full + 6 )) -le "$budget" ] || { $ONCE && [ -z "${LOOP_ENGINNER_WATCH_LINES:-}" ]; }; then
    VIS=$TOTAL; MAX_OFF=0; FOOTER=0; OFF=0
    LOG_PANEL_LINES=$(( budget - table_full ))
    [ "$LOG_PANEL_LINES" -gt 13 ] && LOG_PANEL_LINES=13
    [ "$H" -lt 24 ] && [ "$LOG_PANEL_LINES" -gt 7 ] && LOG_PANEL_LINES=7
    [ "$H" -lt 20 ] && LOG_PANEL_LINES=0
    return
  fi

  # Caso a tabela nao caiba inteira: divide o orcamento entre paineis e linhas visiveis
  if [ "$budget" -ge 16 ]; then
    LOG_PANEL_LINES=9
  elif [ "$budget" -ge 12 ]; then
    LOG_PANEL_LINES=7
  elif [ "$budget" -ge 8 ]; then
    LOG_PANEL_LINES=5
  else
    LOG_PANEL_LINES=0
  fi
  [ "$H" -lt 20 ] && LOG_PANEL_LINES=0

  # 5 = topo, cabecalho de coluna, separador, rodape da tabela e linha de scroll
  local avail=$(( budget - LOG_PANEL_LINES - 5 ))
  [ "$avail" -lt 3 ] && avail=3
  [ "$avail" -gt "$TOTAL" ] && avail=$TOTAL

  FOOTER=1
  VIS=$avail
  MAX_OFF=$(( TOTAL - VIS ))
  [ "$MAX_OFF" -lt 0 ] && MAX_OFF=0
  if $FOLLOW; then follow_offset; else clamp_off; fi
}

# Borda direita da linha visivel i: vira barra de rolagem quando ha corte.
# Chamada uma vez por linha desenhada, entao a versao _v (sem subshell) importa:
# era um fork por linha da tabela, a cada frame e a cada tecla de rolagem.
scroll_edge_v() { # <destino> <indice da linha>
  local __i="$2"
  if [ "$FOOTER" -eq 0 ]; then
    printf -v "$1" '%s│%s' "$C_BORDER" "$C_RESET"
    return
  fi
  local __th __top __rel
  __th=$(( VIS * VIS / TOTAL )); [ "$__th" -lt 1 ] && __th=1
  __top=0
  [ "$MAX_OFF" -gt 0 ] && __top=$(( OFF * (VIS - __th) / MAX_OFF ))
  __rel=$(( __i - OFF ))
  if [ "$__rel" -ge "$__top" ] && [ "$__rel" -lt $(( __top + __th )) ]; then
    printf -v "$1" '%s█%s' "$C_BORDER" "$C_RESET"
  else
    printf -v "$1" '%s│%s' "$C_BORDER_SUBTLE" "$C_RESET"
  fi
}

draw_table() {
  local r_id r_name r_status r_try r_gates
  repeat_v r_id     '─' $((COL_ID+2))
  repeat_v r_name   '─' $((COL_NAME+2))
  repeat_v r_status '─' $((COL_STATUS+2))
  repeat_v r_try    '─' $((COL_TRY+2))
  repeat_v r_gates  '─' $((COL_GATES+2))

  local sep_t sep_m sep_b
  printf -v sep_t '%s%s┌%s┬%s┬%s┬%s┬%s┐%s' "$C_SURFACE" "$C_BORDER" \
    "$r_id" "$r_name" "$r_status" "$r_try" "$r_gates" "$C_LINE_RESET"
  printf -v sep_m '%s%s├%s┼%s┼%s┼%s┼%s┤%s' "$C_SURFACE" "$C_BORDER" \
    "$r_id" "$r_name" "$r_status" "$r_try" "$r_gates" "$C_LINE_RESET"
  printf -v sep_b '%s%s└%s┴%s┴%s┴%s┴%s┘%s' "$C_SURFACE" "$C_BORDER" \
    "$r_id" "$r_name" "$r_status" "$r_try" "$r_gates" "$C_LINE_RESET"

  local V="${C_BORDER}│${C_RESET}"

  local h_id h_name h_status h_try h_gates
  pad_v h_id     'ID'          "$COL_ID"
  pad_v h_name   'Fase / Task' "$COL_NAME"
  pad_v h_status 'Status'      "$COL_STATUS"
  pad_v h_try    'Tentativa'   "$COL_TRY"
  pad_v h_gates  'Gates'       "$COL_GATES"

  printf '%s\n' "$sep_t"
  printf '%s%s %s %s %s %s %s %s %s %s %s %s%s\n' "$C_SURFACE" "$V" \
    "${C_CYAN}${h_id}${C_RESET}" "$V" \
    "${C_CYAN}${h_name}${C_RESET}" "$V" \
    "${C_CYAN}${h_status}${C_RESET}" "$V" \
    "${C_CYAN}${h_try}${C_RESET}" "$V" \
    "${C_CYAN}${h_gates}${C_RESET}" "$V" "$C_LINE_RESET"
  printf '%s\n' "$sep_m"

  local i hl body edge
  for ((i=OFF; i<OFF+VIS && i<TOTAL; i++)); do
    hl="${ROW_HL[$i]}"
    body="${ROWS[$i]}"
    scroll_edge_v edge "$i"
    if [ -n "$hl" ]; then
      # C_RESET (\033[0m) zera tambem o fundo. Sem reinjetar o realce depois de
      # cada reset, o destaque da linha em execucao morria no primeiro separador
      # e so pintava um caractere — o efeito util (achar a linha viva de
      # relance) desaparecia justamente na tabela cheia.
      body="${body//"$C_RESET"/$C_RESET$hl}"
      edge="${edge//"$C_RESET"/$C_RESET$hl}"
      body="${body//"$C_BORDER"/$C_BORDER_ACTIVE}"
      edge="${edge//"$C_BORDER"/$C_BORDER_ACTIVE}"
    fi
    local row_bg="$C_SURFACE"
    [ -n "$hl" ] && row_bg="$C_SELECTION_BG"
    printf '%s%s %s%s%s\n' "$row_bg" "$body" "$edge" "$C_RESET" "$C_LINE_RESET"
  done
  printf '%s\n' "$sep_b"

  [ "$FOOTER" -eq 1 ] && draw_scroll_footer
}

watch_file_age() {
  local path="$1" now mtime
  [ -f "$path" ] || { printf '%s' '-1'; return 0; }
  now=$(date +%s)
  mtime=$(stat -c '%Y' "$path" 2>/dev/null || stat -f '%m' "$path" 2>/dev/null || printf '%s' "$now")
  [ "$now" -ge "$mtime" ] && printf '%s' "$((now - mtime))" || printf '%s' '0'
}

current_log_file() {
  local phase="${META[phase_cur]:-}" cycle="${META[cycle]:-1}"
  [ -n "$phase" ] || return 0
  printf '%s/phase-%02d.cycle-%s.log' "$LOG_DIR" "$phase" "$cycle"
}

resolve_footer_log_file() {
  local f newest=""
  f="$(current_log_file)"
  if [ -n "$f" ] && [ -s "$f" ]; then
    printf '%s' "$f"
    return 0
  fi
  for f in "$LOG_DIR"/phase-*.log; do
    [ -s "$f" ] || continue
    if [ -z "$newest" ] || [ "$f" -nt "$newest" ]; then
      newest="$f"
    fi
  done
  if [ -n "$newest" ]; then
    printf '%s' "$newest"
    return 0
  fi
  if [ -s "$LOG_DIR/loop.log" ]; then
    printf '%s/loop.log' "$LOG_DIR"
  fi
}

log_is_error() {
  printf '%s\n' "$1" | grep -qiE 'error|failed|falhou|exception|traceback|rejected|incomplete|timeout|blocked|recovery_required|exit[ =:-]+[1-9]'
}

gates_target_phase() {
  local cur="${META[phase_cur]:-}" num candidate=""
  if [ -n "$cur" ] && [ -n "${PH_GATES[$cur]+x}" ]; then
    printf '%s' "$cur"
    return 0
  fi
  for num in "${PHASE_NUMS[@]}"; do
    case "${PH_STATUS[$num]:-pending}" in
      running|failed|done) candidate="$num" ;;
    esac
  done
  if [ -n "$candidate" ]; then
    printf '%s' "$candidate"
    return 0
  fi
  if [ "${#PHASE_NUMS[@]}" -gt 0 ]; then
    printf '%s' "${PHASE_NUMS[$((${#PHASE_NUMS[@]} - 1))]}"
  fi
}

gate_panel_sym() {
  case "$1" in
    pass) printf '✓' ;;
    fail) printf '✗' ;;
    run)  printf '▶' ;;
    skip) printf '–' ;;
    *)    printf '·' ;;
  esac
}

gate_row_color() {
  case "$1" in
    pass) printf '%s' "$C_GREEN" ;;
    fail) printf '%s' "$C_RED" ;;
    run)  printf '%s' "$C_RUNNING" ;;
    skip) printf '%s' "$C_SKIPPED" ;;
    *)    printf '%s' "$C_MUTED" ;;
  esac
}

gate_short_name() {
  case "$1" in
    0) printf 'G0 Engine' ;;
    1) printf 'G1 Escrita' ;;
    2) printf 'G2 Testes' ;;
    3) printf 'G3 Verificador' ;;
    *) printf 'G%s' "$1" ;;
  esac
}

# "68 de 87 testes · nenhuma falha", pelas linhas "PASS|FAIL ... [n/total]" do log
# do gate 2 no ciclo atual. Falha quando o comando de teste nao as escreve.
gate2_progress_text() {
  local log
  log="$(current_log_file)"
  log="${log%.cycle-*}.test-${log##*.cycle-}"
  [ -f "$log" ] || return 1
  LC_ALL=C grep -aE '^(PASS|FAIL) .*\[[0-9]{1,6}/[0-9]{1,6}\]$' "$log" | LC_ALL=C awk '
    { split(substr($NF, 2), p, "/"); n = p[1] + 0; t = p[2] + 0
      if (t == 0 || n > t) next
      feitas = n; total = t; if ($1 == "FAIL") f++ }
    END { if (!total) exit 1
      printf "%d de %d testes · %s", feitas, total, f ? f (f == 1 ? " falha" : " falhas") : "nenhuma falha" }'
}

gate_detail_text() {
  local idx="$1" st="$2"
  case "$idx:$st" in
    0:pending) printf 'Sessão do engine (aguardando)' ;;
    0:run)     printf 'Executando sessão (%s)' "${META[provider]:-${META[engine]:-engine}}" ;;
    0:pass)    printf 'Sessão concluiu sem erro' ;;
    0:fail)    printf 'Engine falhou ou abortou' ;;
    0:skip)    printf 'Pulado' ;;
    1:pending) printf 'Verifica alterações na árvore' ;;
    1:run)     printf 'Verificando diff na árvore' ;;
    1:pass)    printf 'Alterações detectadas no repo' ;;
    1:fail)    printf 'Falha na checagem de escrita' ;;
    1:skip)    printf 'Sem escrita (valida HEAD)' ;;
    2:pending) printf 'Suíte externa de testes' ;;
    2:run)     gate2_progress_text || printf 'Rodando testes (%s)' "${META[test_cmd]:-suite}" ;;
    2:pass)    printf 'Suíte de testes verde' ;;
    2:fail)    printf 'Suíte de testes falhou' ;;
    2:skip)    printf 'Sem comando de teste' ;;
    3:pending) printf 'Revisão independente task a task' ;;
    3:run)     printf 'Auditando task a task' ;;
    3:pass)    printf 'Todas as tasks confirmadas' ;;
    3:fail)    printf 'Tasks incompletas detectadas' ;;
    3:skip)    printf 'Verificação pulada' ;;
    *)         printf '%s' "$st" ;;
  esac
}

# Constroi linhas coloridas e em texto puro dos dois paineis inferiores em arrays globais.
collect_log_rows() { # <rows> <inner_width>
  local max_rows="$1" width="$2" log_file line plain color
  BOTTOM_L_RENDERED=()
  log_file="$(resolve_footer_log_file)"
  if [ -n "$log_file" ] && [ -s "$log_file" ]; then
    while IFS= read -r line; do
      plain=$(printf '%s' "$line" | term_plain)
      pad_v plain "$plain" "$width"
      color="$C_WHITE"
      log_is_error "$line" && color="$C_RED"
      BOTTOM_L_RENDERED+=("${color}${plain}${C_RESET}")
    done < <(tail -n "$max_rows" "$log_file")
  else
    pad_v plain 'aguardando saída da sessão atual' "$width"
    BOTTOM_L_RENDERED+=("${C_GREY}${plain}${C_RESET}")
  fi
  while [ "${#BOTTOM_L_RENDERED[@]}" -lt "$max_rows" ]; do
    pad_v plain '' "$width"
    BOTTOM_L_RENDERED+=("$plain")
  done
}

build_gate_rendered_row() { # <dst> <width> <idx> <status>
  local __width="$2" __idx="$3" __st="$4"
  local __sym __name __det __sc __nc __dc __prefix __max_d __dfit __plain __pfit
  __sym="$(gate_panel_sym "$__st")"
  __name="$(gate_short_name "$__idx")"
  __det="$(gate_detail_text "$__idx" "$__st")"
  __sc="$(gate_row_color "$__st")"
  __nc="$C_TEXT_PRIMARY"
  [ "$__st" = "pending" ] && __nc="$C_MUTED"
  [ "$__st" = "skip" ] && __nc="$C_SKIPPED"
  __dc="$C_TEXT_SECONDARY"
  [ "$__st" = "run" ] && __dc="$C_RUNNING"
  [ "$__st" = "fail" ] && __dc="$C_DANGER"
  [ "$__st" = "pass" ] && __dc="$C_TEXT_PRIMARY"
  [ "$__st" = "pending" ] && __dc="$C_MUTED"

  __prefix="$__sym $__name · "
  __max_d=$(( __width - ${#__prefix} ))
  if [ "$__max_d" -ge 6 ]; then
    pad_v __dfit "$__det" "$__max_d"
    printf -v "$1" '%s%s%s %s%s%s %s·%s %s%s%s' \
      "$__sc" "$__sym" "$C_RESET" \
      "$__nc" "$__name" "$C_RESET" \
      "$C_MUTED" "$C_RESET" \
      "$__dc" "$__dfit" "$C_RESET"
  else
    __plain="${__prefix}${__det}"
    pad_v __pfit "$__plain" "$__width"
    printf -v "$1" '%s%s%s' "$__sc" "$__pfit" "$C_RESET"
  fi
}

collect_gate_rows() { # <rows> <inner_width>
  local max_rows="$1" width="$2" target="$3"
  BOTTOM_R_RENDERED=()
  local spec=""
  [ -n "$target" ] && spec="${PH_GATES[$target]:-pending pending pending pending}"
  [ -z "$spec" ] && spec="pending pending pending pending"
  # shellcheck disable=SC2206
  local -a g=( $spec )
  local i row active_txt="" failed_txt="" st
  local passes=0 runs=0 fails=0 skips=0
  for i in 0 1 2 3; do
    st="${g[$i]:-pending}"
    build_gate_rendered_row row "$width" "$i" "$st"
    BOTTOM_R_RENDERED+=("$row")
    [ "$st" = "pass" ] && passes=$(( passes + 1 ))
    [ "$st" = "run" ]  && runs=$(( runs + 1 ))
    [ "$st" = "fail" ] && fails=$(( fails + 1 ))
    [ "$st" = "skip" ] && skips=$(( skips + 1 ))
    [ "$st" = "run" ]  && active_txt="$(gate_short_name "$i") (em curso)"
    [ "$st" = "fail" ] && failed_txt="$(gate_short_name "$i") (falhou)"
  done

  # Barra de progresso dos gates da fase atual
  if [ "$max_rows" -ge 6 ]; then
    local g_bar g_pct g_rendered p_pad pad_len g_bw text_w
    g_bw=$(( width - 26 ))
    [ "$g_bw" -lt 6 ] && g_bw=6
    [ "$g_bw" -gt 16 ] && g_bw=16
    bar_v g_bar "$passes" 4 "$g_bw"
    pct_v g_pct "$passes" 4
    text_w=$(( 20 + g_bw + ${#g_pct} ))
    pad_len=$(( width - text_w ))
    [ "$pad_len" -lt 0 ] && pad_len=0
    repeat_v p_pad ' ' "$pad_len"
    printf -v g_rendered '%sProgresso:%s [%s] %s%s%s (%d/4)%s' \
      "$C_PRIMARY" "$C_RESET" "$g_bar" "$C_CYAN" "$g_pct" "$C_RESET" "$passes" "$p_pad"
    BOTTOM_R_RENDERED+=("$g_rendered")
  fi

  local flow_p flow_c sum_p sum_c err_p err_c sup_p sup_c
  if [ "$max_rows" -ge 7 ]; then
    pad_v flow_p 'Fluxo: G0→G1→G2→G3 (commit só se verdes)' "$width"
    BOTTOM_R_RENDERED+=("${C_MUTED}${flow_p}${C_RESET}")
  fi

  local cyc="${META[cycle]:-—}/${META[cycle_max]:-—}"
  if [ -n "${META[debug_round]:-}" ]; then
    cyc="${META[cycle_max]:-—}/${META[cycle_max]:-—} · debug ${META[debug_round]}"
  fi
  local state_desc="aguardando"
  if [ -n "$active_txt" ]; then
    state_desc="$active_txt"
  elif [ -n "$failed_txt" ]; then
    state_desc="Bloqueado em $failed_txt"
  elif [ -n "${META[gate]:-}" ]; then
    state_desc="${META[gate]}"
  elif [ "${META[status]:-}" = "finished" ]; then
    state_desc="Todos os gates verdes"
  fi
  pad_v sum_p "Ciclo: $cyc · Ativo: $state_desc" "$width"
  sum_c="${C_TEXT_SECONDARY}${sum_p}${C_RESET}"
  BOTTOM_R_RENDERED+=("$sum_c")

  if [ -n "${META[last_error]:-}" ] && [ "${#BOTTOM_R_RENDERED[@]}" -lt "$max_rows" ]; then
    pad_v err_p "Último erro: ${META[last_error]}" "$width"
    err_c="${C_DANGER}${err_p}${C_RESET}"
    BOTTOM_R_RENDERED+=("$err_c")
  fi

  if [ -n "${RECOVERY[supervisor_state]:-}" ] && [ "${#BOTTOM_R_RENDERED[@]}" -lt "$max_rows" ]; then
    pad_v sup_p "Supervisor: ${RECOVERY[supervisor_state]} (${RECOVERY[retries_used]:-0}/${RECOVERY[retries_limit]:-3})" "$width"
    sup_c="${C_CYAN}${sup_p}${C_RESET}"
    BOTTOM_R_RENDERED+=("$sup_c")
  fi

  while [ "${#BOTTOM_R_RENDERED[@]}" -lt "$max_rows" ]; do
    pad_v row '' "$width"
    BOTTOM_R_RENDERED+=("$row")
  done
}

draw_single_bottom_box() { # <title> <body_width> <panel_inner_width> <items...>
  local title="$1" bwidth="$2" pwidth="$3"
  shift 3
  local top bot row
  box_top_v top "$pwidth" "$title"
  printf '%s\n' "$top"
  for row in "$@"; do
    printf '%s%s│%s %s %s│%s\n' "$C_SURFACE" "$C_BORDER" "$C_RESET" "$row" "$C_BORDER" "$C_LINE_RESET"
  done
  box_bottom_v bot "$pwidth"
  printf '%s\n' "$bot"
}

draw_bottom_panels() {
  [ "$LOG_PANEL_LINES" -gt 0 ] || return 0

  local target g_title="GATES"
  target="$(gates_target_phase)"
  [ -n "$target" ] && g_title="GATES (FASE $target)"

  local -a BOTTOM_L_RENDERED=() BOTTOM_R_RENDERED=()

  if [ "$W" -ge 96 ]; then
    local lw=$(( (W - 1) / 2 )) rw
    rw=$(( W - lw - 2 ))
    local li=$(( lw - 2 )) ri=$(( rw - 2 ))
    local l_body=$(( li - 2 )) r_body=$(( ri - 2 ))
    local body_rows=$(( LOG_PANEL_LINES - 2 ))
    [ "$body_rows" -lt 5 ] && body_rows=5

    collect_log_rows "$body_rows" "$l_body"
    collect_gate_rows "$body_rows" "$r_body" "$target"

    local top_l top_r bot_l bot_r i
    box_top_v top_l "$li" 'LOGS RECENTES'
    box_top_v top_r "$ri" "$g_title"
    box_bottom_v bot_l "$li"
    box_bottom_v bot_r "$ri"
    printf '%s %s\n' "$top_l" "$top_r"
    for ((i = 0; i < body_rows; i++)); do
      printf '%s%s│%s %s %s│%s %s│%s %s %s│%s\n' \
        "$C_SURFACE" "$C_BORDER" "$C_RESET" "${BOTTOM_L_RENDERED[$i]}" "$C_BORDER" "$C_RESET" \
        "$C_BORDER" "$C_RESET" "${BOTTOM_R_RENDERED[$i]}" "$C_BORDER" "$C_LINE_RESET"
    done
    printf '%s %s\n' "$bot_l" "$bot_r"
    return 0
  fi

  # Largura estreita (< 96): empilha sem quebrar bordas, respeitando o orcamento de linhas.
  local panel_width=$(( W - 1 ))
  local pinner=$(( panel_width - 2 ))
  local bwidth=$(( panel_width - 4 ))
  collect_gate_rows 5 "$bwidth" "$target"
  draw_single_bottom_box "$g_title" "$bwidth" "$pinner" "${BOTTOM_R_RENDERED[@]}"
  if [ "$LOG_PANEL_LINES" -ge 7 ] || [ "$H" -ge 28 ]; then
    collect_log_rows 4 "$bwidth"
    draw_single_bottom_box 'LOGS RECENTES' "$bwidth" "$pinner" "${BOTTOM_L_RENDERED[@]}"
  fi
}

draw_scroll_footer() {
  local above=$OFF below=$(( TOTAL - OFF - VIS )) mode help=""
  if $FOLLOW; then
    mode="seguindo a fase atual"
  else
    mode="rolagem manual"
  fi
  if [ -n "${KEY_FD:-}" ]; then
    help=" · ↑↓ PgUp/PgDn rolam · f segue a fase · p pausa"
    $EMBEDDED || help+=" · q sai"
  fi
  printf '%s  ▲ %d acima · ▼ %d abaixo · %s%s%s\n' \
    "$C_TEXT_SECONDARY" "$above" "$below" "$mode" "$help" "$C_RESET"
}

render() {
  printf '%s\n' "$HEAD"
  draw_table
  draw_bottom_panels
  if [ -n "${META[note]:-}" ]; then
    printf '\n%s%s%s\n' "$C_YELLOW" "${META[note]}" "$C_RESET"
  fi
}

# clamp_lines <destino> <texto> <max> — corta o texto nas primeiras <max> linhas
# e sem \n no fim. Rede de seguranca do desenho: um frame com mais linhas que a
# tela faz o terminal ROLAR, e a partir dai o \033[H passa a escrever numa tela
# deslocada — o topo do quadro anterior fica para tras e nenhum \033[K alcanca,
# so o \033[2J do redimensionamento. Acontece de verdade em terminal baixo: o
# piso de 3 linhas de tabela mantem o frame em 20 linhas mesmo numa tela de 12.
# Cortar o rodape e feio; rolar corrompe o painel inteiro e nao se recupera.
clamp_lines() {
  local __s="$2" __max="$3" __out="" __n=0
  while [ "$__n" -lt "$__max" ]; do
    case "$__s" in
      *$'\n'*) __out+="${__s%%$'\n'*}"$'\n'; __s="${__s#*$'\n'}" ;;
      *)       __out+="$__s"; __s=""; break ;;
    esac
    __n=$(( __n + 1 ))
  done
  printf -v "$1" '%s' "${__out%$'\n'}"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

cleanup() {
  $EMBEDDED || { $ONCE || tput rmcup 2>/dev/null; }
  printf '%s' "$C_LINE_RESET"
  tput cnorm 2>/dev/null || true
}

# Assinatura dos arquivos de estado: nome, inode, tamanho e mtime (com fracao de
# segundo) dos que existem. Se o stat falhar, sai um valor novo a cada chamada:
# sem saber se algo mudou, o painel redesenha.
state_signature_v() { # <destino>
  local __f __sig=""
  local -a __files=()
  for __f in "$RUN_STATE" "$LIVE_STATE" "$STATE_DIR/recovery.tsv" \
             "$STATE_DIR/history.tsv" "$PAUSE_FILE"; do
    [ -e "$__f" ] && __files+=("$__f")
  done
  if [ "${#__files[@]}" -gt 0 ]; then
    __sig="$(stat -c '%n %i %s %y' -- "${__files[@]}" 2>/dev/null)" || __sig="?$SECONDS $RANDOM"
  fi
  printf -v "$1" '%s' "$__sig"
}

# Teclado pelo /dev/tty, nao pelo stdin: com --embedded o painel e iniciado com
# `&` pelo loop-enginner, que roda sem job control — o filho fica no mesmo grupo de
# processo em foreground, entao ler o terminal e permitido (nao ha SIGTTIN). O
# loop-enginner ja da `< /dev/null` no engine e nos testes e le o manifest pelo fd 3,
# entao ninguem mais disputa essas teclas.
KEY_FD=""

open_keyboard() {
  $ONCE && return 0
  exec 3< /dev/tty 2>/dev/null && KEY_FD=3
  return 0
}

scroll_by() { # <delta em linhas>
  [ "${MAX_OFF:-0}" -gt 0 ] || return 0
  FOLLOW=false
  OFF=$(( OFF + $1 ))
  clamp_off
}

handle_key() { # <char lido>
  local c="$1" seq="" tail=""
  if [ "$c" = $'\033' ]; then
    IFS= read -rsn2 -t 0.05 -u "$KEY_FD" seq || true
    case "$seq" in
      '[A') scroll_by -1 ;;
      '[B') scroll_by 1 ;;
      '[H') FOLLOW=false; OFF=0 ;;
      '[F') FOLLOW=false; OFF=$MAX_OFF ;;
      '[5'|'[6'|'[1'|'[4')
        IFS= read -rsn1 -t 0.05 -u "$KEY_FD" tail || true   # engole o '~'
        case "$seq" in
          '[5') scroll_by -"$VIS" ;;
          '[6') scroll_by "$VIS" ;;
          '[1') FOLLOW=false; OFF=0 ;;
          '[4') FOLLOW=false; OFF=$MAX_OFF ;;
        esac
        ;;
    esac
    return
  fi
  case "$c" in
    k|K)   scroll_by -1 ;;
    j|J)   scroll_by 1 ;;
    b|B)   scroll_by -"$VIS" ;;
    ' ')   scroll_by "$VIS" ;;
    g)     FOLLOW=false; OFF=0 ;;
    G)     FOLLOW=false; OFF=$MAX_OFF ;;
    f|F)   FOLLOW=true ;;
    p|P)
      mkdir -p "$STATE_DIR" 2>/dev/null || true
      if [ -f "$PAUSE_FILE" ]; then
        rm -f "$PAUSE_FILE" 2>/dev/null || true
      else
        date +%s > "$PAUSE_FILE" 2>/dev/null || true
      fi
      ;;
    # embutido no loop-enginner o painel e dono da tela alternativa que o loop-enginner abriu:
    # sair aqui deixaria a tela congelada com o run ainda em andamento.
    q|Q)   $EMBEDDED || QUIT=true ;;
  esac
}

# Teto de teclas absorvidas num tick. Segurar uma tecla ou colar texto pode
# encher o buffer; alem disso desenha o que ja acumulou e volta na proxima volta,
# para o painel nao parar de atualizar enquanto drena.
DRAIN_MAX=64
KEY_PRESSED=false

# Espera INTERVAL segundos, mas acorda na hora se o usuario apertar algo — e o
# que faz a rolagem responder sem esperar o proximo frame.
wait_tick() {
  local c rc
  if [ -z "$KEY_FD" ]; then
    sleep "$INTERVAL"
    return
  fi
  IFS= read -rsn1 -t "$INTERVAL" -u "$KEY_FD" c
  rc=$?
  if [ "$rc" -eq 0 ]; then
    KEY_PRESSED=true
    handle_key "$c"
    # Drena o resto do buffer antes de devolver o controle ao loop. Sem isso o
    # autorepeat do terminal enfileirava dezenas de eventos e cada um pagava um
    # frame inteiro: a rolagem chegava ao destino muito depois da tecla soltar.
    # Absorve tudo que ja esta pendente e deixa o loop desenhar UM frame com o
    # deslocamento final. O -t curto e o que distingue "buffer vazio" de "ainda
    # chegando"; `read -t 0` nao serve, porque testa sem consumir o byte.
    local drained=0
    while [ "$drained" -lt "$DRAIN_MAX" ] \
      && IFS= read -rsn1 -t 0.01 -u "$KEY_FD" c; do
      handle_key "$c"
      drained=$(( drained + 1 ))
    done
  elif [ "$rc" -le 128 ] && [ ! -t "$KEY_FD" ]; then
    # Nao foi timeout e o fd nao e mais um terminal: o tty sumiu de verdade.
    # (Um sinal — SIGWINCH ao redimensionar — tambem interrompe o read; ali o
    # fd continua sendo tty e o teclado precisa continuar de pe.)
    KEY_FD=""
    exec 3<&- 2>/dev/null || true
  fi
}

# Run terminado: segura o ultimo quadro, sem escrever nada no terminal, ate
# mudar um arquivo de estado, chegar uma tecla ou a janela mudar de tamanho.
wait_change() { # <assinatura de antes da leitura do quadro>
  local now
  while true; do
    KEY_PRESSED=false
    wait_tick
    if $QUIT || $KEY_PRESSED || $RESIZED; then return; fi
    calc_width
    calc_height
    [ "$W" = "$LAST_W" ] && [ "$H" = "$LAST_H" ] || return 0
    state_signature_v now
    [ "$now" = "$1" ] || return 0
  done
}

main() {
  if ! $ONCE && ! $EMBEDDED; then
    tput smcup 2>/dev/null || true
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    tput civis 2>/dev/null || true
  elif $EMBEDDED; then
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    tput civis 2>/dev/null || true
  fi

  if $ONCE; then
    if ! read_state; then
      echo "Nenhum estado em $RUN_STATE — o loop-enginner ja rodou neste repo?" >&2
      exit 1
    fi
    build_frame
    local once_frame
    once_frame="$(render)"
    if [ -n "${LOOP_ENGINNER_WATCH_LINES:-}" ]; then clamp_lines once_frame "$once_frame" "$H"; fi
    printf '%s\n' "$once_frame"
    exit 0
  fi

  open_keyboard

  # Redimensionar reflui o painel inteiro: as linhas do frame anterior, que o
  # terminal quebrou na largura antiga, sobram na tela e embaralham o topo.
  # \033[H + \033[J so limpam do cursor para baixo — o que ficou acima
  # permanece. Numa mudanca de tamanho, limpa a tela toda antes de redesenhar.
  trap 'RESIZED=true' WINCH
  local frame signature idle
  while true; do
    idle=false
    # antes da leitura: mudanca durante o desenho ainda provoca outro quadro
    state_signature_v signature
    if read_state; then
      build_frame
      local built_w="$W" built_h="$H"
      frame=$(render)
      calc_width
      calc_height
      if [ "$W" != "$built_w" ] || [ "$H" != "$built_h" ]; then
        RESIZED=true
        continue
      fi
      if $RESIZED || [ "$W" != "$LAST_W" ] || [ "$H" != "$LAST_H" ]; then
        printf '\033[2J'
        LAST_W=$W; LAST_H=$H; RESIZED=false
      fi
      # Nunca imprime mais linhas do que a tela tem: H - 1 evita auto-scroll no terminal
      local clamp_target=$H
      [ "$H" -gt 6 ] && clamp_target=$(( H - 1 ))
      clamp_lines frame "$frame" "$clamp_target"
      # \033[K no INICIO de cada linha: \033[J so limpa do fim do frame para
      # baixo, entao uma linha nova mais curta que a antiga deixava o rabo dela
      # na tela e uma linha nova EM BRANCO nao apagava nada. O cabecalho alterna
      # linhas em branco com as do banner ITERATE: eram justamente as posicoes
      # onde o quadro anterior aparecia por baixo do novo, e o lixo ficava ali
      # ate alguem redimensionar a janela.
      # No inicio e nao no fim da linha: W e a largura cheia do terminal, e uma
      # linha de exatamente W colunas deixa o cursor com wrap pendente na ultima
      # coluna — um \033[K ali apagaria o proprio caractere que acabou de sair.
      printf '\033[H%s\033[J' $'\033[K'"${frame//$'\n'/$'\n\033[K'}"
      case "${META[status]:-running}" in
        finished|failed|paused)
          $EMBEDDED && break
          idle=true
          ;;
      esac
    else
      printf '\033[H\033[K%sAguardando o loop-enginner iniciar (%s)…%s\033[J\n' "$C_GREY" "$RUN_STATE" "$C_RESET"
    fi
    if $idle; then wait_change "$signature"; else wait_tick; fi
    $QUIT && break
  done
}

# Mesma convencao do loop.sh: LOOP_ENGINNER_LIB_ONLY=1 carrega as funcoes sem desenhar,
# para a suite testar unidades (ex: clamp_lines) sem precisar de um terminal.
[ "${LOOP_ENGINNER_LIB_ONLY:-0}" = "1" ] || main
