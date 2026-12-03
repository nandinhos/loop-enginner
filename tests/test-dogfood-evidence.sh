#!/usr/bin/env bash
# test-dogfood-evidence.sh — registrador de evidencias: PRE antes de RES, so-acrescimo e verificacao.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOL="$ROOT/tools/dogfood-evidence.sh"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
ok() { printf 'ok: %s\n' "$*"; }

[ -x "$TOOL" ] || fail "tools/dogfood-evidence.sh ausente ou sem +x"

T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
E="$T/evidencia"; mkdir -p "$E/logs"; touch "$E/evidencias.tsv" "$E/humano.tsv"
reg() { DOGFOOD_EVIDENCE_DIR="$E" EVID_REPO="$T" "$TOOL" "$@"; }

if env -u DOGFOOD_EVIDENCE_DIR "$TOOL" --verificar >/dev/null 2>&1; then
  fail "sem DOGFOOD_EVIDENCE_DIR devia recusar"
fi
ok "sem DOGFOOD_EVIDENCE_DIR recusa (fail-closed)"

reg X1 1 "eco" 0 PRONTO "echo PRONTO" >/dev/null || fail "X1 devia dar OK"
awk -F'\t' '$1=="PRE" && $2=="X1"{p=NR} $1=="RES" && $2=="X1" && $NF=="OK"{r=NR} END{exit !(p && r && p<r)}' "$E/evidencias.tsv" \
  || fail "PRE de X1 tem que vir antes do RES OK"
grep -qx 'PRONTO' "$E/logs/X1.log" || fail "log de X1 sem a saida do comando"
ok "PRE gravado antes do RES, saida no log"

if reg X2 1 "exit errado" 0 - "exit 3" >/dev/null; then fail "X2 devia FALHAR"; fi
awk -F'\t' '$1=="RES" && $2=="X2" && $7=="3" && $NF=="FALHOU"{f=1} END{exit !f}' "$E/evidencias.tsv" \
  || fail "RES de X2 devia ter exit 3 e FALHOU"
ok "exit diferente do esperado vira FALHOU"

if reg X3 1 "regex so na saida: CRITERIO-NO-CABECALHO" 0 CRITERIO-NO-CABECALHO "echo outra-coisa" >/dev/null; then
  fail "X3: regex nao pode casar com o cabecalho do log"
fi
ok "regex confere so a saida do comando"

if reg X1 1 "repetido" 0 - "true" >/dev/null 2>&1; then fail "ID repetido devia ser recusado"; fi
ok "ID repetido recusado (nao se reescreve)"

reg --humano H1 "decisao" "texto colado" >/dev/null || fail "H1 devia registrar"
if reg --humano H1 "de novo" "x" >/dev/null 2>&1; then fail "H1 repetido devia ser recusado"; fi
ok "confirmacao humana registrada uma vez"

reg --verificar >/dev/null || fail "--verificar devia passar com logs intactos"
echo adulterado >> "$E/logs/X1.log"
out="$(reg --verificar 2>&1)" && fail "--verificar devia acusar adulteracao"
printf '%s\n' "$out" | grep -q 'ADULTERADO/AUSENTE: X1' || fail "--verificar nao citou X1: $out"
ok "--verificar acusa log adulterado"
