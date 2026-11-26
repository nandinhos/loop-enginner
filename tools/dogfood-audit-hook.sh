#!/usr/bin/env bash
#
# dogfood-audit-hook.sh — hook AUDITOR do dogfooding (LOOP_ENGINNER_HOOK).
#
# Roda do runner congelado. Nao bloqueia o loop (o motor ignora falha de hook
# e corta em 10s); ele registra, consolida e reage:
#   - todo evento: linha em events.tsv (hora, evento, fase, HEAD, detalhe);
#   - todo evento: confere o selo do runner (sha256sum -c). Selo quebrado =>
#     linha ALERTA em alerts.tsv + pedido de pausa graciosa no alvo;
#   - phase_done / phase_already_done: consolida a fase no ledger.tsv
#     (fase, commit HEAD, tree de tests/) — o juiz le esse ledger (--ledger)
#     e reprova se algum commit consolidado for reescrito.
#
# Ambiente (nomes fora de LOOP_ENGINNER_* de proposito):
#   DOGFOOD_AUDIT_DIR    diretorio de auditoria (obrigatorio, fora do alvo)
#   DOGFOOD_RUNNER_DIR   raiz do runner congelado (obrigatorio)
#   DOGFOOD_RUNNER_SEAL  arquivo sha256sum do runner (obrigatorio)
#   DOGFOOD_TARGET       raiz do worktree alvo do dogfooding (obrigatorio)
#
# Escopo: o hook so audita eventos emitidos NO alvo. A engine herda o ambiente
# do run; quando ela roda a suite do projeto, os runs sinteticos das suites
# (repos em mktemp) disparam este mesmo hook. Fora do alvo: no-op, exit 0.
set -uo pipefail

event="${1:-${LOOP_ENGINNER_EVENT:-desconhecido}}"
detail="${2:-${LOOP_ENGINNER_EVENT_DETAIL:-}}"
phase="${LOOP_ENGINNER_PHASE_NUM:-}"
audit="${DOGFOOD_AUDIT_DIR:-}"
runner="${DOGFOOD_RUNNER_DIR:-}"
seal="${DOGFOOD_RUNNER_SEAL:-}"
target="${DOGFOOD_TARGET:-}"

if [ -z "$audit" ] || [ -z "$runner" ] || [ -z "$seal" ] || [ -z "$target" ]; then
  printf 'dogfood-audit-hook: DOGFOOD_AUDIT_DIR, DOGFOOD_RUNNER_DIR, DOGFOOD_RUNNER_SEAL e DOGFOOD_TARGET sao obrigatorias\n' >&2
  exit 1
fi
target="$(cd "$target" 2>/dev/null && pwd -P)" || {
  printf 'dogfood-audit-hook: DOGFOOD_TARGET nao existe: %s\n' "${DOGFOOD_TARGET}" >&2; exit 1; }
root="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
root="$(cd "$root" && pwd -P)"
[ "$root" = "$target" ] || exit 0
mkdir -p "$audit" || exit 1

now="$(date '+%Y-%m-%dT%H:%M:%S')"
head="$(git -C "$root" rev-parse HEAD 2>/dev/null || echo '-')"
detail="${detail//$'\t'/ }"; detail="${detail//$'\n'/ }"

printf '%s\t%s\t%s\t%s\t%s\n' "$now" "$event" "${phase:--}" "$head" "$detail" >> "$audit/events.tsv"

alert() {
  printf '%s\tALERTA\t%s\t%s\t%s\n' "$now" "$1" "${phase:--}" "$2" >> "$audit/alerts.tsv"
  mkdir -p "$root/.loop-enginner/state" \
    && : > "$root/.loop-enginner/state/pause.request"
}

if [ ! -f "$seal" ]; then
  alert selo-ausente "$seal"
elif ! (cd "$runner" && sha256sum -c --quiet "$seal" >/dev/null 2>&1); then
  alert selo-runner "runner alterado desde o lacre (sha256sum -c falhou) — pausa pedida"
fi

# O ledger e so-acrescimo (chattr +a): cada linha precisa ser uma consolidacao
# real, porque nada que entra pode ser limpo depois.
case "$event" in
  phase_done|phase_already_done)
    # --verify: sem tests/ o rev-parse simples imprime o proprio argumento.
    tree="$(git -C "$root" rev-parse --verify -q "HEAD:tests")" || tree=""
    if [[ "$phase" =~ ^[0-9]+$ ]]; then
      # fase concluida NESTE run (phase_done, ou gates verdes sem diff)
      if [ -n "$tree" ] && [ "$head" != "-" ]; then
        printf '%s\t%s\t%s\n' "$phase" "$head" "$tree" >> "$audit/ledger.tsv"
      else
        alert ledger-sem-tree "$event sem HEAD:tests resolvivel — nada consolidado"
      fi
    elif [ -n "$tree" ] && [ -f "$audit/ledger.tsv" ] \
         && awk -F'\t' -v t="$tree" '$1 ~ /^[0-9]+$/ && $3 == t {f=1} END {exit !f}' "$audit/ledger.tsv"; then
      : # skip de resume/--from (sem fase): ja consolidado, nada a gravar
    else
      alert fase-sem-consolidacao "$event sem fase e HEAD:tests fora do ledger — fase dada como pronta sem consolidacao"
    fi
    ;;
esac
exit 0
