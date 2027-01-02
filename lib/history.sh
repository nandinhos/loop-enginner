#!/usr/bin/env bash
# history.sh — compara os runs de um projeto: tempo por fase, retrabalho, suite e
# custo. Le so os logs dos runs; nao grava nada.
set -euo pipefail

LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/term.sh
source "$LIB/term.sh"
# shellcheck source=lib/run-times.sh
source "$LIB/run-times.sh"

ALVO="."
erro() { printf 'loop-enginner history: %s\n' "$*" >&2; exit 1; }
while [ "$#" -gt 0 ]; do
  case "$1" in
    --target) [ "$#" -ge 2 ] || erro "--target exige um valor"; ALVO="$2"; shift 2 ;;
    --target=*) ALVO="${1#*=}"; shift ;;
    -h|--help)
      cat <<'EOF'
Uso: loop-enginner history [--target DIR]
Compara os runs do projeto, do mais antigo ao mais novo: fases com commit, tempo,
tempo por fase, retrabalho, duracao media da suite e custo.
EOF
      exit 0 ;;
    *) erro "opcao desconhecida: $1" ;;
  esac
done

cd -P -- "$ALVO" 2> /dev/null || erro "diretorio inacessivel: $ALVO"
while [ ! -d .loop-enginner ] && [ "$PWD" != / ]; do cd ..; done
LOGS=.loop-enginner/logs
for p in .loop-enginner "$LOGS"; do [ ! -L "$p" ] || erro "$p e um link simbolico; recusado"; done
[ -d "$LOGS" ] || erro "sem logs de run em $PWD"

# "<custo> <logs com custo> <logs>": o ultimo evento de resultado de cada sessao.
# Codigo e fixtures impressos pelo engine nao comecam a linha com um evento JSON.
custo_do_run() {
  find "$1" -mindepth 2 -maxdepth 2 -type f \( -name 'phase-*.log' -o -name 'fechamento.plano*.log' \) \
    ! -name '*.test-*.log' -size +0c -print0 |
    LC_ALL=C xargs -0 -r awk '
      FNR == 1 { n++ }
      /^[{]/ && /"type"[[:space:]]*:[[:space:]]*"result"/ &&
        match($0, /"total_cost_usd"[[:space:]]*:[[:space:]]*[0-9][0-9.eE+-]*/) {
        v = substr($0, RSTART, RLENGTH); sub(/^[^:]*:[[:space:]]*/, "", v); c[n] = v + 0
      }
      END { for (i in c) { s += c[i]; k++ } printf "%.4f %d %d\n", s, k, n }' |
    LC_ALL=C awk '{ s += $1; k += $2; n += $3 } END { printf "%.2f %d %d\n", s, k, n }'
}

linhas="" sem_diario=0 parcial=0 aberto=0 n=0
st=0 sr=0 sf=0
for d in "$LOGS"/*/; do
  d="${d%/}"
  [ -d "$d" ] && [ ! -L "$d" ] || continue
  total="$(run_times "$d/diario.tsv" | grep '^TOTAL' || true)"
  if [ -z "$total" ]; then sem_diario=$((sem_diario + 1)); continue; fi
  IFS=$'\t' read -r _ _ _ corr teste rete _ _ _ relogio suites abertas commits inicio fim plano <<< "$total"
  por_fase="—" suite="—" custo="—" marca=""
  [ "$commits" -eq 0 ] || por_fase="$(fmt_duration $((relogio / commits)))"
  [ "$suites" -eq 0 ] || suite="$(fmt_duration $(((teste + rete) / suites)))"
  read -r valor com_custo sessoes < <(custo_do_run "$d")
  if [ "$com_custo" -gt 0 ]; then
    custo="US$ $valor"
    [ "$com_custo" -eq "$sessoes" ] || { custo+="*"; parcial=1; }
  fi
  [ "$fim" = 1 ] && [ "$abertas" -eq 0 ] || { marca="!"; aberto=1; }
  plano="$(term_plain <<< "$plano")"
  linhas+="$inicio"$'\t'"$(date -d "@$inicio" '+%d/%m/%Y %H:%M')"$'\t'"$commits"$'\t'"$(fmt_duration "$relogio")$marca"$'\t'"$por_fase"
  linhas+=$'\t'"$(run_pct $((corr + rete)) "$relogio")%"$'\t'"$suite"$'\t'"$custo"$'\t'"$plano"$'\n'
  n=$((n + 1)) st=$((st + relogio)) sr=$((sr + corr + rete)) sf=$((sf + commits))
done

if [ "$n" -gt 0 ]; then
  linha() {
    local c i=0 saida="" larguras=(16 5 12 12 10 11 11)
    for c in "${@:1:7}"; do pad_v c "$c" "${larguras[$i]}"; saida+="$c  "; i=$((i + 1)); done
    printf '%s%s\n' "$saida" "$8"
  }
  linha INICIO FASES TEMPO POR-FASE RETRABALHO SUITE CUSTO PLANO
  while IFS=$'\t' read -r _ a b c d e f g h; do linha "$a" "$b" "$c" "$d" "$e" "$f" "$g" "$h"; done < <(printf '%s' "$linhas" | sort -n)
  printf '\n%s run(s), %s fase(s) com commit, %s' "$n" "$sf" "$(fmt_duration "$st")"
  [ "$sf" -eq 0 ] || printf ', %s por fase' "$(fmt_duration $((st / sf)))"
  printf ', %s%% de retrabalho\n' "$(run_pct "$sr" "$st")"
  printf 'Retrabalho: correcao e suite repetida. SUITE: media por execucao.\n'
  [ "$parcial" = 0 ] || printf '* parte das sessoes nao informou o custo\n'
  [ "$aberto" = 0 ] || printf '! em andamento, ou interrompido sem registrar o fim: tempo incompleto\n'
fi
[ "$sem_diario" = 0 ] || printf '%s run(s) sem diario (anterior a v0.15.0) fora da tabela\n' "$sem_diario"
[ "$n" -gt 0 ] || [ "$sem_diario" -gt 0 ] || printf 'nenhum run em %s\n' "$PWD"
