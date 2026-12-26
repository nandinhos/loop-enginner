#!/usr/bin/env bash
# blackbox.sh — diario so-acrescimo do run (caixa-preta), gravado na hora do
# fato para sobreviver a um KILL. Carregado por loop.sh e supervisor.sh.
#
# Uma linha por fato em .loop-enginner/logs/<run logico>/diario.tsv:
#   epoch.ms  origem  execucao  fase  ciclo  evento  detalhe  arquivo
# Guarda ponteiros para os arquivos, nunca o conteudo. Best-effort por contrato:
# falha do diario nao altera o resultado do run (a lacuna aparece no trace).

BLACKBOX_DIR=""
BLACKBOX_ORIGEM="loop"
BLACKBOX_EXECUCAO=""
BLACKBOX_PENDENTE=()

bb() { # evento detalhe [arquivo]
  local agora="${EPOCHREALTIME:-}" detalhe="${2:-}" linha
  [ -n "$agora" ] || agora="$(date +%s).000000"
  agora="${agora/,/.}"
  detalhe="${detalhe//[$'\t\r\n']/ }"
  printf -v linha '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s' "${agora%???}" "$BLACKBOX_ORIGEM" \
    "${BLACKBOX_EXECUCAO:-—}" "${LOOP_ENGINNER_PHASE_NUM:-—}" "${LOOP_ENGINNER_PHASE_ATTEMPT:-—}" \
    "$1" "${detalhe:-—}" "${3:-—}"
  if [ -z "$BLACKBOX_DIR" ]; then
    # Antes de o run ter pasta (preflight): guarda e grava quando ela existir.
    BLACKBOX_PENDENTE+=("$linha")
    return 0
  fi
  { printf '%s\n' "$linha" >> "$BLACKBOX_DIR/diario.tsv"; } 2> /dev/null || true
}

# bb_abre <logs_root> <execucao>: passa a gravar na pasta do run logico.
bb_abre() {
  [ -d "$1" ] || return 0
  BLACKBOX_DIR="$1"
  BLACKBOX_EXECUCAO="$2"
  [ "${#BLACKBOX_PENDENTE[@]}" -eq 0 ] ||
    { printf '%s\n' "${BLACKBOX_PENDENTE[@]}" >> "$1/diario.tsv"; } 2> /dev/null || true
  BLACKBOX_PENDENTE=()
}

# bb_guarda <origem> <destino>: copia que o proximo ciclo ou run sobrescreveria.
bb_guarda() { cp -- "$1" "$2" 2> /dev/null || bb lacuna "nao foi possivel guardar $1"; }
