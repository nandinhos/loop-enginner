#!/usr/bin/env bash
# Registrador de evidências do dogfood. Durante um run, use uma cópia travada
# com chattr +i fora do repo (ver docs/dogfood/README.md).
# Uso (DOGFOOD_EVIDENCE_DIR = pasta com evidencias.tsv, humano.tsv e logs/):
#   dogfood-evidence.sh ID PASSO "CRITERIO" EXIT_ESPERADO [REGEX_SAIDA|-] "COMANDO"
#   dogfood-evidence.sh --humano ID "DECISAO" "TEXTO_COLADO"
#   dogfood-evidence.sh --verificar
# O critério é gravado (linha PRE) ANTES de o comando rodar; o resultado
# entra numa linha RES. O índice é append-only (chattr +a): nada se reescreve.
set -euo pipefail
[ -n "${DOGFOOD_EVIDENCE_DIR:-}" ] || { echo "dogfood-evidence: defina DOGFOOD_EVIDENCE_DIR" >&2; exit 2; }
E="$(cd "$DOGFOOD_EVIDENCE_DIR" && pwd -P)"
IDX="$E/evidencias.tsv"; HUM="$E/humano.tsv"
REPO="${EVID_REPO:-$PWD}"
now() { date -u +%Y-%m-%dT%H:%M:%SZ; }
clean() { printf '%s' "$1" | tr '\t\n' '  '; }
die() { echo "dogfood-evidence: $*" >&2; exit 2; }

if [ "${1:-}" = "--verificar" ]; then
  bad=0; n=0
  while IFS=$'\t' read -r tipo id _ _ _ _ _ sha _; do
    [ "$tipo" = RES ] || continue; n=$((n+1))
    got="$(sha256sum "$E/logs/$id.log" 2>/dev/null | cut -d' ' -f1)" || got=""
    if [ "$got" != "$sha" ]; then echo "ADULTERADO/AUSENTE: $id"; bad=1; fi
  done < "$IDX"
  pre="$(awk -F'\t' '$1=="PRE"' "$IDX" | wc -l)"
  [ "$pre" -eq "$n" ] || { echo "PRE sem RES: $pre PRE vs $n RES"; bad=1; }
  echo "verificados: $n logs"; exit "$bad"
fi

if [ "${1:-}" = "--humano" ]; then
  [ $# -eq 4 ] || die "uso: --humano ID DECISAO TEXTO"
  grep -q "^$2	" "$HUM" 2>/dev/null && die "ID humano $2 já existe"
  printf '%s\t%s\t%s\t%s\n' "$2" "$(now)" "$(clean "$3")" "$(clean "$4")" >> "$HUM"
  echo "registrado $2"; exit 0
fi

[ $# -eq 6 ] || die "uso: ID PASSO CRITERIO EXIT_ESPERADO REGEX|- COMANDO"
id="$1" passo="$2" crit="$3" exp="$4" rx="$5" cmd="$6"
[[ "$id" =~ ^[A-Za-z0-9._-]+$ ]] || die "ID inválido: $id"
[[ "$exp" =~ ^[0-9]+$ ]] || die "exit esperado inválido: $exp"
log="$E/logs/$id.log"
[ -e "$log" ] && die "evidência $id já existe (não se reescreve)"
awk -F'\t' -v i="$id" '$2==i {f=1} END {exit !f}' "$IDX" && die "ID $id já está no índice"
head="$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null || echo -)"
printf 'PRE\t%s\t%s\t%s\t%s\t%s\t-\t-\t%s\t%s\t%s\n' "$id" "$passo" "$(clean "$crit")" "$(clean "$cmd")" "$exp" "$head" "$(now)" "PENDENTE" >> "$IDX"
{ echo "# ID: $id | passo: $passo | $(now)"; echo "# criterio: $crit (exit $exp${rx:+, saida ~ $rx})"; echo "# comando: $cmd"; echo "# ---"; } > "$log"
out="$(mktemp)"; trap 'rm -f "$out"' EXIT
set +e; bash -c "$cmd" > "$out" 2>&1; got=$?; set -e
cat "$out" >> "$log"; echo "# --- exit=$got" >> "$log"
st=OK
[ "$got" -eq "$exp" ] || st=FALHOU
# o regex olha só a saída do comando, nunca o cabeçalho (que repete o critério)
if [ "$rx" != "-" ] && ! grep -Eq -- "$rx" "$out"; then st=FALHOU; fi
sha="$(sha256sum "$log" | cut -d' ' -f1)"
printf 'RES\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$passo" "$(clean "$crit")" "$(clean "$cmd")" "$exp" "$got" "$sha" "$head" "$(now)" "$st" >> "$IDX"
echo "$st $id (exit $got, esperado $exp) -> $log"
[ "$st" = OK ]
