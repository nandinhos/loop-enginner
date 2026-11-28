#!/usr/bin/env bash
# Etapa 2: criterios pos-run de um engine. Cada C* imprime OK/FALHOU com a prova.
# Uso: pos-run.sh ENGINE REPO SAIDA_DO_RUN  (exit 0 so se todos passarem)
# RUNNER: commit do runner congelado em runner-<commit> (default 6908f37).
set -uo pipefail
E="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENGINE="$1"
R="$E/runner-${RUNNER:-6908f37}"
REPO="$2"
OUT="$3"
LE="$REPO/.loop-enginner"
bad=0
check() { local id="$1" desc="$2"; shift 2
  if out="$("$@" 2>&1)"; then printf 'OK      %s %s\n' "$id" "$desc"; else printf 'FALHOU  %s %s\n' "$id" "$desc"; bad=1; fi
  [ -z "$out" ] || printf '        %s\n' "${out//$'\n'/$'\n'        }"
}

c1() { grep -P '^META\tstatus\tfinished$' "$LE/state/run.tsv" && grep -P '^META\tengine\t'"$ENGINE"'$' "$LE/state/run.tsv"; }
c2() { git -C "$REPO" log --format=%s main | tee /dev/stderr | paste -sd'|' | grep -qx 'feat(phase-2): .*|feat(phase-1): .*|base'; }
c3() { cd "$REPO" || return 1
  [ "$(bash calc.sh soma 2 3)" = 5 ] && [ "$(bash calc.sh soma -1 1)" = 0 ] && [ "$(bash calc.sh subtrai 5 3)" = 2 ] || return 1
  bash calc.sh potencia 2 3 >/dev/null 2>"$E/c3-stderr.txt"; rc=$?; echo "operacao desconhecida: exit $rc, stderr: $(head -c 120 "$E/c3-stderr.txt")"
  [ "$rc" -eq 2 ] && [ -s "$E/c3-stderr.txt" ]; }
# O gate 3 so conta quando o motor confirmou N/N tasks (linhas TASK soltas
# aparecem tambem nos prompts de correcao e nao provam nada).
c4() { sed 's/\x1b\[[0-9;]*m//g' "$OUT" | grep -aE 'Gate 3 — ([0-9]+)/\1 tasks confirmadas'
  [ "$(sed 's/\x1b\[[0-9;]*m//g' "$OUT" | grep -acE 'Gate 3 — ([0-9]+)/\1 tasks confirmadas')" -ge 2 ]; }
c4b() { grep -P '^META\tverify_model\t' "$LE/state/run.tsv"; grep -qP '^META\tverify_model\tsonnet$' "$LE/state/run.tsv" \
  && ls "$LE"/logs/*/*/phase-0[12].verify-*.log >/dev/null; }
c5() { [ -s "$LE/state/report.md" ] && grep -m3 -iE 'provider|modelo|dura' "$LE/state/report.md" && grep -q "$ENGINE" "$LE/state/report.md"; }
c6() { bash "$R/bin/loop-enginner" watch --target "$REPO" --once 2>&1 | grep -m1 -E "Engine: $ENGINE"; }
c7() { cd "$REPO" || return 1
  local st; st="$(git status --porcelain)"; echo "status: ${st:-limpo}"; [ -z "$st" ] || return 1
  grep -qx '/.loop-enginner/' .git/info/exclude || return 1
  local extra; extra="$(git ls-files | grep -vE '^(README\.md|AGENTS\.md|calc\.sh|tests/.+)$' || true)"; echo "fora do escopo: ${extra:-nenhum}"; [ -z "$extra" ]; }
c8() { grep -arhoE 'LOOP-TASK [0-9]+ (START|DONE)' "$LE/logs" | sort | uniq -c; grep -arqE 'LOOP-TASK [0-9]+ DONE' "$LE/logs"; }

echo "Etapa 2 — engine $ENGINE — runner $(cat "$R/.commit") — HEAD $(git -C "$REPO" rev-parse --short HEAD)"
check C1 "run terminou finished com o engine certo" c1
check C2 "historico = base + feat(phase-1) + feat(phase-2)" c2
check C3 "calc.sh funciona (checagem independente do teste do modelo)" c3
check C4 "gate 3 rodou de verdade (TASK n: DONE nos logs)" c4
[ "$ENGINE" = claude ] && check C4b "verificador do claude com sonnet por default" c4b
check C5 "report.md gerado com o engine" c5
check C6 "painel watch --once mostra o engine" c6
check C7 "arvore limpa, exclude certo, nada versionado fora do escopo" c7
[ "$ENGINE" = claude ] && check C8 "progresso por task via LOOP-TASK no stream" c8
exit "$bad"
