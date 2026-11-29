#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin" "$TMP/repo/.git" "$TMP/repo/.loop-enginner/state" "$TMP/repo/sub"
printf 'pendente\n' > "$TMP/repo/.loop-enginner/state/isolate.alert"
cat > "$TMP/bin/git" <<'EOF'
#!/usr/bin/env bash
printf 'chamado\n' >> "$PROVA_GIT"
exit 1
EOF
chmod +x "$TMP/bin/git"
for cmd in run resume supervise; do
  if ( cd "$TMP/repo/sub" && PATH="$TMP/bin:$PATH" PROVA_GIT="$TMP/git" \
    bash "$ROOT/bin/loop-enginner" "$cmd" ) > "$TMP/saida" 2>&1; then
    printf 'FAIL: %s aceitou alerta pendente\n' "$cmd" >&2; exit 1
  fi
  [ ! -e "$TMP/git" ] || { printf 'FAIL: %s chamou Git antes de verificar alerta\n' "$cmd" >&2; exit 1; }
  grep -q 'alerta de isolamento' "$TMP/saida" || { cat "$TMP/saida"; printf 'FAIL: diagnostico ausente\n' >&2; exit 1; }
done
printf 'ok: CLI detecta alerta em diretorio ancestral antes de chamar Git\n'
