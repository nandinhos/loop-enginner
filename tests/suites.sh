#!/usr/bin/env bash
# suites.sh — executa as suites em paralelo (run-tests.sh e J4 do juiz).
# Carregado com '.': nao altera opcoes do shell chamador nem executa nada.
#
#   suites_run <paralelos> <limite em s> <dir de saida> <suite>...
#
# Preenche SUITES_RC[suite] e SUITES_SECS[suite], e chama suites_done <suite> no
# fim de cada uma. O codigo de saida vem do wait do processo, na memoria deste
# shell: nenhum arquivo que uma suite alcance decide o veredito. Suite sem
# entrada em SUITES_RC nao terminou: quem chama a trata como vermelha. A de nome
# fora do padrao nem roda: o bash avalia de novo, como codigo, o indice de um vetor
# em conta e no unset, e o nome vem da arvore avaliada.
#
# As que pegam a trava do isolamento (require_isolation ou _isolation_lock, em
# tests/lib.sh) nao disputam a vez: primeiro as compartilhadas, juntas; depois as
# exclusivas, uma por vez. Isso so evita a espera; quem garante a exclusao e a trava.

# shellcheck source=lib/proc.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/proc.sh"

SUITES_NOME='^test-[A-Za-z0-9._-]+\.sh$'
declare -A SUITES_RC=() SUITES_SECS=() SUITES_ATIVAS=()

suites_jobs_ok() { [[ "$1" =~ ^[1-9][0-9]?$ ]]; }

# Um por nucleo, ate 8: acima disso a fila do isolamento ja e o que resta.
suites_jobs_padrao() {
  local n
  n="$(nproc 2>/dev/null)" && suites_jobs_ok "$n" || n=1
  [ "$n" -le 8 ] || n=8
  printf '%s\n' "$n"
}

# Encerra as suites em andamento e tudo que elas abriram.
suites_stop() {
  local pid
  for pid in "${!SUITES_ATIVAS[@]}"; do kill_tree "$pid" TERM; done
  [ "${#SUITES_ATIVAS[@]}" -eq 0 ] || sleep 1
  for pid in "${!SUITES_ATIVAS[@]}"; do
    kill_tree "$pid" KILL
    wait "$pid" 2>/dev/null || true
  done
  SUITES_ATIVAS=()
}

suites_run() {
  local jobs="$1" limite="$2" dir="$3" t pid rc ini
  shift 3
  local -a fila=() livres=() juntas=()
  local -A inicio=() com_trava=()
  SUITES_RC=() SUITES_SECS=() SUITES_ATIVAS=()
  for t in "$@"; do
    [[ "${t##*/}" =~ $SUITES_NOME ]] || continue
    if grep -qE '^[^#]*(require_isolation|_isolation_lock).* compartilhada' -- "$t"; then juntas+=("$t")
    elif grep -qE '^[^#]*(require_isolation|_isolation_lock)' -- "$t"; then fila+=("$t")
    else livres+=("$t"); fi
  done
  while [ $((${#juntas[@]} + ${#fila[@]} + ${#livres[@]} + ${#SUITES_ATIVAS[@]})) -gt 0 ]; do
    while [ "${#SUITES_ATIVAS[@]}" -lt "$jobs" ]; do
      if [ "${#juntas[@]}" -gt 0 ]; then
        t="${juntas[0]}"; juntas=("${juntas[@]:1}"); com_trava[$t]=1
      elif [ "${#com_trava[@]}" -eq 0 ] && [ "${#fila[@]}" -gt 0 ]; then
        t="${fila[0]}"; fila=("${fila[@]:1}"); com_trava[$t]=1
      elif [ "${#livres[@]}" -gt 0 ]; then
        t="${livres[0]}"; livres=("${livres[@]:1}")
      else
        break
      fi
      # O segundo plano deixa INT e QUIT ignorados. O timeout do GNU devolve o INT
      # a suite, o do uutils (Ubuntu 26.04) nao: o padrao volta antes dele.
      (trap - INT QUIT; exec timeout -k 10 "$limite" bash "$t") </dev/null > "$dir/${t##*/}.out" 2>&1 &
      SUITES_ATIVAS[$!]="$t"
      inicio[$t]=$SECONDS
    done
    for pid in "${!SUITES_ATIVAS[@]}"; do
      ! kill -0 "$pid" 2>/dev/null || continue
      t="${SUITES_ATIVAS[$pid]}"
      rc=0; wait "$pid" 2>/dev/null || rc=$?
      unset "SUITES_ATIVAS[$pid]"
      SUITES_RC[$t]=$rc
      ini="${inicio[$t]}"
      SUITES_SECS[$t]=$((SECONDS - ini))
      unset 'com_trava[$t]'
      suites_done "$t"
    done
    [ "${#SUITES_ATIVAS[@]}" -eq 0 ] || sleep 0.1
  done
}
