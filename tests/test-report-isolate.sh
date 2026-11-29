#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/repo/.loop-enginner/state" "$TMP/repo/.git" "$TMP/repo/sub"
cat > "$TMP/bin/git" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$GIT_PROBE"
exit 1
EOF
chmod +x "$TMP/bin/git"
printf 'META\tisolate\tbwrap\nMETA\tstatus\tfailed\nMETA\trun\tr1\nMETA\tplan\tp1\nMETA\tlogical_run\tl1\nPHASE\t1\tdone\t1\tpass pass pass pass\tEntrega\n' > "$TMP/repo/.loop-enginner/state/run.tsv"
printf '1\tphase_commit\t1\tabcdef1|entrega|mock|1|1\tp1\tl1\tr1\n' > "$TMP/repo/.loop-enginner/state/history.tsv"
PATH="$TMP/bin:$PATH" GIT_PROBE="$TMP/chamadas" bash "$ROOT/lib/report.sh" --target "$TMP/repo" > "$TMP/saida" 2>&1 || {
  cat "$TMP/saida"; printf 'FAIL: relatorio isolado falhou\n' >&2; exit 1;
}
[ ! -e "$TMP/chamadas" ] || { printf 'FAIL: relatorio isolado executou Git no host\n' >&2; exit 1; }
[ -s "$TMP/repo/.loop-enginner/state/report.md" ] || { printf 'FAIL: relatorio nao foi gravado\n' >&2; exit 1; }
grep -q 'abcdef1' "$TMP/repo/.loop-enginner/state/report.md" || { printf 'FAIL: commit nao apareceu no relatorio\n' >&2; exit 1; }
printf 'pendente\n' > "$TMP/repo/.loop-enginner/state/isolate.alert"
sed -i 's/META\tisolate\tbwrap/META\tisolate\toff/' "$TMP/repo/.loop-enginner/state/run.tsv"
PATH="$TMP/bin:$PATH" GIT_PROBE="$TMP/chamadas" bash "$ROOT/lib/report.sh" --target "$TMP/repo" > "$TMP/saida" 2>&1 || exit 1
[ ! -e "$TMP/chamadas" ] || { printf 'FAIL: relatorio com alerta executou Git no host\n' >&2; exit 1; }
PATH="$TMP/bin:$PATH" GIT_PROBE="$TMP/chamadas" bash "$ROOT/lib/report.sh" --target "$TMP/repo/sub" > "$TMP/saida" 2>&1 || {
  printf 'FAIL: relatorio de subdiretorio com alerta falhou\n' >&2; exit 1;
}
[ ! -e "$TMP/chamadas" ] || { printf 'FAIL: relatorio de subdiretorio executou Git no host\n' >&2; exit 1; }
mkdir -p "$TMP/repo/aninhado/.git"
if PATH="$TMP/bin:$PATH" GIT_PROBE="$TMP/chamadas" bash "$ROOT/lib/report.sh" --target "$TMP/repo/aninhado" > "$TMP/saida" 2>&1; then
  printf 'FAIL: relatorio atravessou a fronteira de repositorio aninhado\n' >&2; exit 1
fi
printf 'ok: relatorio isolado usa estado sem chamar Git no host\n'
